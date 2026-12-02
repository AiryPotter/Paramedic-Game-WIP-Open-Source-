extends DrivableVehicle
class_name AmbulanceController

## The ambulance: a DrivableVehicle (driving, cameras, getting in and out; see
## scripts/vehicles/drivable_vehicle.gd) plus rear LOAD of the stretcher.
##
## LOADING (ChatGPT's 2026-11-28 loading fix, merged by Claude Code)
##   - LOAD is offered as soon as the stretcher's body touches LoadZone (the box behind
##     the rear ramp) and it points at the rear within 20 degrees, either way round.
##   - It must also be raised, stopped, and carrying the secured mannequin, and the
##     ambulance must be parked. get_loading_hint() explains whatever is still missing.
##   - The stretcher then animates to CargoPose and becomes cargo (out of physics), so it
##     rides along exactly while the ambulance drives.
##   - The visible body sits 0.3 m up, under "Body"; the ramp slopes to the ground and is
##     stowed while driving.
##
## REAR DOORS AND CARGO SECURITY (Milestone 16)
##   - Two AmbulanceRearDoor hinges under Body. LOAD needs both latched open.
##   - Maintainer decision: if the ambulance moves with the stretcher loaded and either door
##     not closed and latched, the stretcher falls out AT ONCE: it slides out the back, the
##     mannequin ends up on the road (non-graphic), the game pauses and the touch UI offers
##     RETRY FROM THE AMBULANCE (retry_after_cargo_fall). Logged as "cargo_fell_out".
##
## SHELVES (Milestone 16)
##   - Three shelf slots on the right wall. Items with starts_stowed begin there. STOW and
##     TAKE (PickupInteractor) put a held item on a free slot or take one off. Stowed items
##     are out of physics and ride exactly with the ambulance.
##
## SIREN AND LIGHTS (Milestone 20)
##   - toggle_siren() while driving: the roof light bar flashes red and blue (glowing
##     meshes, no real-time lights) and AudioManager plays the generated siren. Traffic
##     pulls over for it (scripts/traffic/traffic_car.gd). Off when the driver gets out.
##     Logged as siren_on / siren_off.
## See documentation/ARCHITECTURE.md, section 8.

const LOAD_ALIGNMENT_ANGLE: float = 0.35         ## rad; stretcher pointing at the rear
const CARGO_FALL_SPEED: float = 0.3              ## m/s; "at once" = as soon as it really moves
const CARGO_FALL_TIME: float = 0.9               ## s for the slide out of the back
const REAR_STANDING_LOCAL: Vector3 = Vector3(0.6, 0.05, 4.4)   ## behind the ramp, for RETRY

signal cargo_incident(message: String)           ## the touch UI shows it with a RETRY button

@onready var _cargo_pose: Marker3D = $CargoPose
@onready var _load_zone: Area3D = $LoadZone
@onready var _loading_ramp: MeshInstance3D = $Body/LoadingRamp
@onready var _loading_ramp_collision: CollisionShape3D = $Body/LoadingRampCollision/RampCollision
@onready var _cargo_bay_area: Area3D = $CargoBayArea
@onready var _doors: Array[AmbulanceRearDoor] = [$Body/RearDoorLeft as AmbulanceRearDoor, $Body/RearDoorRight as AmbulanceRearDoor]
@onready var _shelf_slots: Array[Marker3D] = [$ShelfSlotLow1 as Marker3D, $ShelfSlotLow2 as Marker3D, $ShelfSlotHigh1 as Marker3D]
@onready var _shelf_aim: Area3D = $ShelfAim

var arrived_at_hospital: bool = false            ## set by the drive world's hospital bay
var siren_on: bool = false
var _light_red: StandardMaterial3D               ## own materials, so only this bar flashes
var _light_blue: StandardMaterial3D
var _flash_time: float = 0.0
const FLASH_PERIOD: float = 0.5                  ## s for one red-blue cycle

var _is_loading: bool = false
var _loaded_stretcher: StretcherController
var cargo_incident_active: bool = false          ## the stretcher has fallen out; waiting for RETRY
var _slot_items: Array = [null, null, null]      ## HoldableObject on each shelf slot, or null
var _previous_speed: float = 0.0
var _fallen_patient: Node3D
var _fallen_patient_local: Transform3D           ## its place on the deck, for RETRY


func _ready() -> void:
	super._ready()
	if not Engine.is_editor_hint():
		# Fewer draw calls: the fixed body boxes and shelves become one mesh per material.
		# The ramp (hidden while driving) and the roof (measured by QA) stay separate.
		MeshMerger.merge_children($Body as Node3D, ["LoadingRamp", "CargoRoof"])
		MeshMerger.merge_children($Body/Shelves as Node3D)
		_build_light_bar()
		call_deferred("_sync_access_collision_transforms")
		call_deferred("_stow_starting_equipment")


# ======================================================================================
# LOAD the stretcher
# ======================================================================================

## What still stops a LOAD, or "LOAD STRETCHER" when ready. Empty when the stretcher is
## not at the rear at all.
func get_loading_hint(stretcher: StretcherController) -> String:
	if not is_instance_valid(stretcher):
		return ""
	if not _is_stretcher_touching_load_zone(stretcher):
		return ""
	if _is_loading:
		return "LOADING STRETCHER..."
	if stretcher.is_loaded_in_ambulance:
		return "STRETCHER ALREADY LOADED"
	if is_being_driven() or not is_stopped():
		return "STOP THE AMBULANCE BEFORE LOADING"
	if not are_rear_doors_latched_open():
		return "LATCH BOTH REAR DOORS OPEN FIRST"
	var patient := get_tree().get_first_node_in_group("training_patient")
	if not is_instance_valid(patient) or not bool(patient.get("is_loaded")):
		return "SECURE THE MANNEQUIN ON THE STRETCHER FIRST"
	if bool(patient.get("is_loading_to_stretcher")):
		return "WAIT FOR THE MANNEQUIN TO SECURE"
	if patient.get_parent() != stretcher.get_node_or_null("DeckAssembly"):
		return "SECURE THE MANNEQUIN ON THIS STRETCHER FIRST"
	if stretcher.is_lowered:
		return "RAISE THE STRETCHER DECK BEFORE LOADING"
	if stretcher.is_height_transitioning():
		return "WAIT FOR THE STRETCHER DECK TO FINISH MOVING"
	if Vector2(stretcher.linear_velocity.x, stretcher.linear_velocity.z).length() > 0.2:
		return "STOP THE STRETCHER BEFORE LOADING"
	if absf(stretcher.angular_velocity.y) > 0.15:
		return "LET THE STRETCHER SETTLE BEFORE LOADING"
	if not _is_facing_rear_entrance(stretcher):
		return "TURN THE STRETCHER TOWARD THE REAR RAMP"
	return "LOAD STRETCHER"


func get_load_action_label(stretcher: StretcherController) -> String:
	return "LOAD STRETCHER" if is_ready_to_load(stretcher) else ""


func is_ready_to_load(stretcher: StretcherController) -> bool:
	return get_loading_hint(stretcher) == "LOAD STRETCHER"


func load_stretcher(stretcher: StretcherController) -> bool:
	if not is_ready_to_load(stretcher):
		return false
	_is_loading = true
	if not stretcher.begin_ambulance_load(self, _cargo_pose):
		_is_loading = false
		return false
	GameState.record_event("stretcher_loading_started")
	return true


func is_stretcher_loaded(stretcher: StretcherController) -> bool:
	return is_instance_valid(_loaded_stretcher) and _loaded_stretcher == stretcher


func has_loaded_stretcher() -> bool:
	return is_instance_valid(_loaded_stretcher)


func notify_stretcher_loaded(stretcher: StretcherController) -> void:
	_loaded_stretcher = stretcher
	_is_loading = false


## Any part of the stretcher's body inside LoadZone counts; its center need not be.
func _is_stretcher_touching_load_zone(stretcher: StretcherController) -> bool:
	if not is_instance_valid(_load_zone) or not _load_zone.monitoring:
		return false
	return _load_zone.get_overlapping_bodies().has(stretcher)


## Either end may go in first, but the stretcher must point at the rear doors.
func _is_facing_rear_entrance(stretcher: StretcherController) -> bool:
	var yaw_difference := wrapf(stretcher.global_rotation.y - global_rotation.y, -PI, PI)
	var yaw_error := minf(absf(yaw_difference), absf(PI - absf(yaw_difference)))
	return yaw_error <= LOAD_ALIGNMENT_ANGLE


# ======================================================================================
# Driving: ambulance-specific parts (the rest is in DrivableVehicle)
# ======================================================================================

func can_start_driving() -> bool:
	return super.can_start_driving() and not _is_loading and not is_player_in_cargo_bay()


func _on_driving_started() -> void:
	_loading_ramp.visible = false  # stowed for the road
	_loading_ramp_collision.set_deferred("disabled", true)


func _on_driving_stopped() -> void:
	_loading_ramp.visible = true
	_loading_ramp_collision.set_deferred("disabled", false)
	if siren_on:
		toggle_siren()


## While the stretcher is out on the road, the ambulance stays exactly where it is.
## Velocity must be changed here: set anywhere else, the physics step overwrites it.
func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	if cargo_incident_active:
		state.linear_velocity = Vector3.ZERO
		state.angular_velocity = Vector3.ZERO


func get_drive_hint() -> String:
	if has_loaded_stretcher() and not are_rear_doors_secured():
		return "REAR DOORS NOT CLOSED AND LATCHED: the stretcher will fall out if you move."
	if arrived_at_hospital:
		return "Mission complete. Tap EXIT AMBULANCE."
	if not has_loaded_stretcher():
		return "The stretcher is not loaded yet. Drive back to the training lot."
	return "Follow the road north to the hospital bay and stop inside the yellow box."


# ======================================================================================
# Rear doors and cargo security
# ======================================================================================

func get_rear_doors() -> Array[AmbulanceRearDoor]:
	return _doors


## Physics bodies under the parked VehicleBody must be synced before the player reaches
## them; otherwise their collision may only appear after the ambulance/door first moves.
func _sync_access_collision_transforms() -> void:
	force_update_transform()
	var body := get_node_or_null("Body") as Node3D
	if body != null:
		body.force_update_transform()
	var ramp_body := get_node_or_null("Body/LoadingRampCollision") as AnimatableBody3D
	if ramp_body != null:
		ramp_body.force_update_transform()
		var ramp_shape := ramp_body.get_node_or_null("RampCollision") as CollisionShape3D
		if ramp_shape != null:
			ramp_shape.force_update_transform()
	for door in _doors:
		door.force_update_transform()
		var door_body := door.get_node_or_null("DoorCollisionBody") as AnimatableBody3D
		if door_body != null:
			door_body.force_update_transform()
			var door_shape := door_body.get_node_or_null("CollisionShape") as CollisionShape3D
			if door_shape != null:
				door_shape.force_update_transform()


## The rear bay/ramp sensor tracks the player through the entrance, preventing the door
## from closing or the driver's-seat interaction from starting until they are clear.
func is_player_in_cargo_bay() -> bool:
	if not is_instance_valid(_cargo_bay_area) or not _cargo_bay_area.monitoring:
		return false
	for body in _cargo_bay_area.get_overlapping_bodies():
		if body.is_in_group("student_player"):
			return true
	return false


func are_rear_doors_secured() -> bool:
	for door in _doors:
		if not door.is_secured_for_transport():
			return false
	return true


func are_rear_doors_latched_open() -> bool:
	for door in _doors:
		if not door.is_latched_open():
			return false
	return true


func _physics_process(delta: float) -> void:
	if Engine.is_editor_hint():
		return
	if cargo_incident_active:
		# Stopped where it is until the student taps RETRY.
		engine_force = 0.0
		brake = parking_brake
		return
	super._physics_process(delta)
	var speed := forward_speed()
	var forward_acceleration := (speed - _previous_speed) / maxf(delta, 0.0001)
	_previous_speed = speed
	for door in _doors:
		door.apply_vehicle_motion(forward_acceleration, angular_velocity.y, delta)
	if has_loaded_stretcher() and absf(speed) > CARGO_FALL_SPEED and not are_rear_doors_secured():
		cargo_incident_active = true
		call_deferred("_drop_cargo")  # reparents the mannequin: never inside the physics step



## The stretcher slides out of the back and the mannequin ends up on the road. The
## ambulance stops; RETRY (retry_after_cargo_fall) puts everything back.
func _drop_cargo() -> void:
	cargo_incident_active = true  # also stops the ambulance in _integrate_forces
	var open_doors: Array[String] = []
	for door in _doors:
		if not door.is_secured_for_transport():
			open_doors.append(door.door_label)
	GameState.record_event("cargo_fell_out", {"unsecured_doors": open_doors})
	Services.play_sound("thud", "[stretcher falls out]")
	var stretcher := _loaded_stretcher
	_fallen_patient = stretcher.get_node("DeckAssembly").get_node_or_null("TrainingPatient") as Node3D
	var fall := create_tween().set_parallel(true)
	fall.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	var ground_behind := to_global(Vector3(0.0, 0.0, 5.4))
	ground_behind.y = 0.0
	fall.tween_property(stretcher, "position", to_local(ground_behind), CARGO_FALL_TIME)
	fall.tween_property(stretcher, "rotation", Vector3(0.0, 0.25, 0.3), CARGO_FALL_TIME)
	if is_instance_valid(_fallen_patient):
		_fallen_patient_local = _fallen_patient.transform
		_fallen_patient.reparent(get_parent(), true)
		var road_spot := to_global(Vector3(1.5, 0.0, 6.2))
		road_spot.y = 0.0
		fall.tween_property(_fallen_patient, "global_position", road_spot, CARGO_FALL_TIME)
	fall.chain().tween_callback(_on_cargo_fall_finished)


func _on_cargo_fall_finished() -> void:
	GameState.set_paused(true)
	cargo_incident.emit(
		"The stretcher fell out of the ambulance. Both rear doors must be closed and latched before the ambulance moves."
	)


## RETRY FROM THE AMBULANCE: cargo back in its place, the player at the rear doors.
func retry_after_cargo_fall() -> void:
	if not cargo_incident_active:
		return
	var stretcher := _loaded_stretcher
	stretcher.position = _cargo_pose.position
	stretcher.rotation = _cargo_pose.rotation
	if is_instance_valid(_fallen_patient):
		_fallen_patient.reparent(stretcher.get_node("DeckAssembly"), false)
		_fallen_patient.transform = _fallen_patient_local
	var player := driver
	if is_instance_valid(player) and stop_driving():
		var rear_basis := Basis(Vector3.UP, global_rotation.y)
		var rear_position := to_global(REAR_STANDING_LOCAL)
		rear_position.y = global_position.y + REAR_STANDING_LOCAL.y
		player.call("exit_driving_mode", Transform3D(rear_basis, rear_position))
	cargo_incident_active = false
	_previous_speed = 0.0
	GameState.record_event("cargo_retry")
	GameState.set_paused(false)


# ======================================================================================
# Shelves
# ======================================================================================

func _stow_starting_equipment() -> void:
	for node in get_tree().get_nodes_in_group("pickupable"):
		var item := node as HoldableObject
		if item != null and item.starts_stowed and not item.is_stowed:
			stow_item(item)


func is_shelf_aim(collider: Object) -> bool:
	return collider == _shelf_aim


func has_free_shelf_slot() -> bool:
	return _slot_items.has(null)


func get_stowed_items() -> Array[HoldableObject]:
	var items: Array[HoldableObject] = []
	for item in _slot_items:
		if is_instance_valid(item):
			items.append(item)
	return items


## Puts an item on a free slot (the KOLE prefers the upper shelf). False if full.
func stow_item(item: HoldableObject) -> bool:
	if item == null or item.is_stowed or not has_free_shelf_slot():
		return false
	var slot_index := _slot_items.find(null)
	if item is Defibrillator and _slot_items[2] == null:
		slot_index = 2
	var slot := _shelf_slots[slot_index]
	# Lengthways along the shelf, sitting on it.
	var local_transform := Transform3D(Basis(Vector3.UP, PI * 0.5), slot.position + Vector3(0.0, _half_height(item), 0.0))
	item.stow_on_shelf(self, local_transform)
	_slot_items[slot_index] = item
	GameState.record_event("equipment_stowed", {"item": item.display_name})
	return true


## Takes the stowed item nearest to a point (where the player aims). Null if none.
func take_item_near(world_point: Vector3) -> HoldableObject:
	var best_index := -1
	var best_distance := INF
	for index in range(_slot_items.size()):
		var item: HoldableObject = _slot_items[index]
		if is_instance_valid(item):
			var distance := item.global_position.distance_to(world_point)
			if distance < best_distance:
				best_distance = distance
				best_index = index
	if best_index < 0:
		return null
	return take_item(_slot_items[best_index])


func take_item(item: HoldableObject) -> HoldableObject:
	var index := _slot_items.find(item)
	if index < 0:
		return null
	_slot_items[index] = null
	item.take_from_shelf()
	GameState.record_event("equipment_taken", {"item": item.display_name})
	return item


func get_stowed_item_near(world_point: Vector3) -> HoldableObject:
	var nearest: HoldableObject = null
	var best_distance := INF
	for item in get_stowed_items():
		var distance := item.global_position.distance_to(world_point)
		if distance < best_distance:
			best_distance = distance
			nearest = item
	return nearest


## Half the height of the item's first box collision shape.
func _half_height(item: HoldableObject) -> float:
	for child in item.get_children():
		var shape := child as CollisionShape3D
		if shape != null and shape.shape is BoxShape3D:
			return (shape.shape as BoxShape3D).size.y * 0.5 - shape.position.y
	return item.pad_resting_height * 0.5


# ======================================================================================
# Siren and emergency lights (Milestone 20)
# ======================================================================================

func toggle_siren() -> void:
	siren_on = not siren_on
	Services.set_siren_sound(siren_on)
	GameState.record_event("siren_on" if siren_on else "siren_off")
	if not siren_on:
		_set_light_glow(0.15, 0.15)


## A bar on the cab roof with a red and a blue light, under its own node so the mesh
## merger leaves it alone (it changes while the siren is on).
func _build_light_bar() -> void:
	var bar := Node3D.new()
	bar.name = "LightBar"
	bar.position = Vector3(0.0, 2.3, -3.5)
	$Body.add_child(bar)
	var base := MeshInstance3D.new()
	var base_mesh := BoxMesh.new()
	base_mesh.size = Vector3(1.6, 0.08, 0.32)
	base.mesh = base_mesh
	base.material_override = SurfaceMaterials.rubber()
	bar.add_child(base)
	_light_red = _light_material(Color(1.0, 0.08, 0.06))
	_light_blue = _light_material(Color(0.1, 0.3, 1.0))
	for side in [[-0.42, _light_red], [0.42, _light_blue]]:
		var light := MeshInstance3D.new()
		var light_mesh := BoxMesh.new()
		light_mesh.size = Vector3(0.62, 0.14, 0.28)
		light.mesh = light_mesh
		light.material_override = side[1]
		light.position = Vector3(side[0], 0.11, 0.0)
		bar.add_child(light)
	_set_light_glow(0.15, 0.15)


func _light_material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.emission_enabled = true
	material.emission = color
	material.roughness = 0.3
	return material


func _set_light_glow(red: float, blue: float) -> void:
	_light_red.emission_energy_multiplier = red
	_light_blue.emission_energy_multiplier = blue


func get_light_glow() -> Vector2:
	return Vector2(_light_red.emission_energy_multiplier, _light_blue.emission_energy_multiplier)


func _process(delta: float) -> void:
	super._process(delta)
	if siren_on and _light_red != null:
		_flash_time = fmod(_flash_time + delta, FLASH_PERIOD)
		var red_half := _flash_time < FLASH_PERIOD * 0.5
		_set_light_glow(4.0 if red_half else 0.15, 0.15 if red_half else 4.0)
