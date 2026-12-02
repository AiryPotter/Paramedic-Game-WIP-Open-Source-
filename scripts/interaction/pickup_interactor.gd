extends Node
class_name PickupInteractor

## What the player is aiming at, and what the action buttons do with it.
##
##   - The touch UI calls request_*() when a button is tapped. The request is carried out
##     on the next physics tick, so it never races the physics engine.
##   - Only one request is kept at a time; a newer tap replaces an older one.
##   - get_*_label(), get_status_text() and can_*() tell the UI what each button and the
##     status panel should say, and whether a button is enabled.
##   - Aiming at an ambulance rear door offers OPEN / LATCH OPEN / CLOSE; aiming at its
##     shelves offers TAKE <item>, or STOW <item> while holding one.
##   - Aiming at a vehicle offers DRIVE AMBULANCE / CAR / TRUCK; while driving, INTERACT
##     gets out once stopped and VIEW changes camera (the joystick drives; see
##     DrivableVehicle).
## Child of the Player node. See documentation/ARCHITECTURE.md.

enum Request { NONE, INTERACT, TOSS, PUSH, CHANGE_HEIGHT }

@export var bag_interaction_distance: float = 2.8       ## m reach for bags, KOLE and the patient
@export var stretcher_interaction_distance: float = 5.5 ## m reach for the stretcher (maintainer decision)
@export var vehicle_interaction_distance: float = 4.0 ## m reach to get into a vehicle
@export var shelf_interaction_distance: float = 4.5   ## m reach to the ambulance shelves (from the rear)
@export_range(0.5, 4.0, 0.1) var maximum_toss_speed: float = 2.8

const PATIENT_AIM_LAYER: int = 2           ## the patient's InteractionArea is on layer 2
const TOSS_UPWARD_SHARE: float = 0.35      ## gives tosses a slight arc
const DROP_INHERITED_VELOCITY: float = 0.25 ## share of walking speed a dropped item keeps

var player: PlayerController
var player_camera: Camera3D
var hold_point: Node3D
var held_object: HoldableObject             ## item in hand, or null
var grabbed_stretcher: StretcherController   ## stretcher being operated, or null

var _pending_request: Request = Request.NONE
var _aimed_collider: Object                 ## what the center of the screen points at
var _aimed_distance: float = INF
var _aimed_point: Vector3 = Vector3.ZERO     ## where the aim ray hit
var _training_patient: TrainingPatient
var _stretcher: StretcherController         ## the scene's stretcher, for patient hints
var _ambulance: AmbulanceController         ## may be null in scenes without one


func _ready() -> void:
	player = get_parent() as PlayerController
	player_camera = player.get_node("Camera3D") as Camera3D
	hold_point = player_camera.get_node("HoldPoint") as Node3D
	_training_patient = get_tree().get_first_node_in_group("training_patient") as TrainingPatient
	_stretcher = get_tree().get_first_node_in_group("grabbable_stretcher") as StretcherController
	_ambulance = get_tree().get_first_node_in_group("ambulance") as AmbulanceController


# ======================================================================================
# Requests from the touch UI
# ======================================================================================

func request_interaction() -> void:
	_pending_request = Request.INTERACT


func request_toss() -> void:
	if is_instance_valid(held_object):
		_pending_request = Request.TOSS


func request_push() -> void:
	if is_instance_valid(grabbed_stretcher) and can_push_stretcher():
		_pending_request = Request.PUSH


func request_height_toggle() -> void:
	if can_change_stretcher_height():
		_pending_request = Request.CHANGE_HEIGHT


func toggle_front_caster_lock() -> void:
	if is_instance_valid(grabbed_stretcher):
		grabbed_stretcher.toggle_front_caster_lock()


func toggle_rear_caster_lock() -> void:
	if is_instance_valid(grabbed_stretcher):
		grabbed_stretcher.toggle_rear_caster_lock()


# ======================================================================================
# Button labels and states for the touch UI
# ======================================================================================

func has_held_object() -> bool:
	return is_instance_valid(held_object)


func is_stretcher_grabbed() -> bool:
	return is_instance_valid(grabbed_stretcher)


func is_driving() -> bool:
	return player.is_driving()


## Always false: the right-hand pad orbits the camera while operating the stretcher.
## (Kept because ui/mobile_controls.gd still checks it.)
func look_control_moves() -> bool:
	return false


## Text for the main INTERACT button, based on what is held or aimed at.
func get_action_label() -> String:
	if is_driving():
		var vehicle := player.driving_vehicle
		return "EXIT %s" % vehicle.display_name if vehicle.can_stop_driving() else "STOP TO EXIT"
	if is_instance_valid(held_object):
		if _is_aiming_at_free_shelf():
			return "STOW %s" % held_object.display_name
		return "DROP ITEM"
	if is_instance_valid(grabbed_stretcher):
		if is_instance_valid(_ambulance):
			var load_action := _ambulance.get_load_action_label(grabbed_stretcher)
			if not load_action.is_empty():
				return load_action
		return "RELEASE STRETCHER"
	var patient := _get_aimed_patient()
	if is_instance_valid(patient):
		if _aimed_distance > bag_interaction_distance:
			return "APPROACH PATIENT"
		if patient.is_loaded:
			return "PATIENT SECURED"
		if not patient.assessment_started:
			return "ASSESS PATIENT"
		return patient.get_transfer_hint(_stretcher)
	var door := _get_aimed_door()
	if door != null:
		if _player_is_inside_ambulance() and door.get_action_label().begins_with("CLOSE "):
			return "EXIT AMBULANCE FIRST"
		return door.get_action_label()
	var shelf_item := _get_aimed_shelf_item()
	if shelf_item != null:
		return "TAKE %s" % shelf_item.display_name
	var aimed_vehicle := _get_aimed_vehicle()
	if aimed_vehicle != null:
		return "DRIVE %s" % aimed_vehicle.display_name
	return "INTERACT"


## Text for the status panel at the top of the screen. Walks through the mission in
## order: driving, transfer, ambulance loading, then the patient's own text.
func get_status_text() -> String:
	if is_driving():
		return _get_driving_status_text()
	if is_instance_valid(_ambulance) and _ambulance.arrived_at_hospital:
		return "Mission complete. The ambulance is parked in the hospital bay."
	if is_instance_valid(_training_patient) and _training_patient.is_loading_to_stretcher:
		return "Transferring the mannequin onto the stretcher..."
	if is_instance_valid(_stretcher) and _stretcher.is_being_loaded:
		return "Loading the stretcher into the ambulance..."
	if is_instance_valid(_stretcher) and _stretcher.is_loaded_in_ambulance:
		return "Stretcher secured in the ambulance. Aim at the ambulance and tap DRIVE AMBULANCE."
	if is_instance_valid(_training_patient) and _training_patient.is_loaded:
		if is_instance_valid(grabbed_stretcher) and is_instance_valid(_ambulance):
			var loading_hint := _ambulance.get_loading_hint(grabbed_stretcher)
			if not loading_hint.is_empty():
				return "Ambulance loading: %s" % loading_hint
		if is_instance_valid(_stretcher) and _stretcher.is_lowered:
			return "Mannequin secured. Raise the stretcher deck before transport."
		return "Mannequin secured. Wheel the stretcher to the ambulance rear."
	if not is_instance_valid(_training_patient):
		return "TRAINING CASE 01\nFind the patient and assess them."
	if not _training_patient.assessment_started:
		return _training_patient.get_hud_text()
	if not is_instance_valid(_stretcher):
		return "Assessment recorded. Bring the stretcher to the mannequin."
	var transfer_hint := _training_patient.get_transfer_hint(_stretcher)
	match transfer_hint:
		"LOWER STRETCHER":
			return "Assessment recorded. Lower the stretcher before transfer."
		"STOP STRETCHER":
			return "Stop the stretcher before transferring the mannequin."
		"LINE UP STRETCHER":
			return "Bring the lowered stretcher alongside the mannequin and line up its center."
		"ALIGN STRETCHER":
			return "Align the stretcher's long axis with the mannequin."
		"TRANSFER PATIENT":
			return "Stretcher aligned. Tap TRANSFER to move the mannequin onto it."
		"BRING STRETCHER":
			return "Assessment recorded. Bring the stretcher alongside the mannequin."
	return "Assessment recorded. %s." % transfer_hint.capitalize()


## Speed, gear, camera and where to go. Shown instead of the mission text while driving.
func _get_driving_status_text() -> String:
	var vehicle := player.driving_vehicle
	var speed_line := "DRIVING · %d km/h" % roundi(absf(vehicle.get_speed_kmh()))
	if vehicle.is_reversing():
		speed_line += " · REVERSE"
	speed_line += " · %s" % vehicle.display_name
	return "%s\nJoystick: up to drive, back to brake or reverse, sideways to steer.\n%s" % [
		speed_line, vehicle.get_drive_hint()
	]


func get_view_label() -> String:
	if is_driving():
		return "VIEW: %s" % player.driving_vehicle.get_camera_view_label()
	return "VIEW: 3RD" if player.third_person else "VIEW: 1ST"


## VIEW: while driving, CHASE / CAB / OVERHEAD; while walking, first / third person.
func cycle_vehicle_view() -> void:
	if is_driving():
		player.driving_vehicle.cycle_camera_view()
	else:
		player.toggle_view()


## Milestone 20: SIREN while driving the ambulance.
func can_use_siren() -> bool:
	return is_driving() and player.driving_vehicle is AmbulanceController


func get_siren_label() -> String:
	if can_use_siren() and (player.driving_vehicle as AmbulanceController).siren_on:
		return "SIREN: ON"
	return "SIREN: OFF"


func toggle_siren() -> void:
	if can_use_siren():
		(player.driving_vehicle as AmbulanceController).toggle_siren()


func can_change_view() -> bool:
	return is_driving() or not is_instance_valid(grabbed_stretcher)


func can_change_stretcher_height() -> bool:
	return is_instance_valid(grabbed_stretcher) and grabbed_stretcher.can_change_height()


func get_stretcher_height_label() -> String:
	if is_instance_valid(grabbed_stretcher):
		return grabbed_stretcher.get_height_action_label()
	return "LOWER"


## PUSH works as usual, but becomes LOAD STRETCHER when the stretcher is at the
## ambulance's rear and ready to load (ChatGPT's 2026-11-28 loading fix).
func can_push_stretcher() -> bool:
	if not is_instance_valid(grabbed_stretcher):
		return false
	if is_instance_valid(_ambulance) and _ambulance.is_ready_to_load(grabbed_stretcher):
		return true
	return grabbed_stretcher.can_push_from_operator(player)


func get_push_label() -> String:
	if is_instance_valid(grabbed_stretcher):
		if is_instance_valid(_ambulance) and _ambulance.is_ready_to_load(grabbed_stretcher):
			return "LOAD STRETCHER"
		if grabbed_stretcher.is_lowered:
			return "RAISE TO MOVE"
	return "PUSH" if can_push_stretcher() else "FACE ALONG TO PUSH"


func get_front_lock_label() -> String:
	if is_instance_valid(grabbed_stretcher):
		return grabbed_stretcher.get_front_lock_label()
	return "FRONT: FREE"


func get_rear_lock_label() -> String:
	if is_instance_valid(grabbed_stretcher):
		return grabbed_stretcher.get_rear_lock_label()
	return "REAR: FREE"


# ======================================================================================
# Physics tick: carry out the pending request
# ======================================================================================

func _physics_process(_delta: float) -> void:
	_refresh_aim_target()
	if is_instance_valid(held_object):
		held_object.follow_hold_point(player.get_hold_transform())

	var request := _pending_request
	_pending_request = Request.NONE
	match request:
		Request.CHANGE_HEIGHT:
			if is_instance_valid(grabbed_stretcher):
				grabbed_stretcher.toggle_height()
		Request.PUSH:
			_push_stretcher()
		Request.TOSS:
			if is_instance_valid(held_object):
				_toss_held_object()
		Request.INTERACT:
			_interact()


## INTERACT does one thing, in this order: get out of the ambulance (once stopped); drop
## what is held; while operating the stretcher, LOAD it into the ambulance if ready,
## otherwise let go; or act on what is aimed at.
func _interact() -> void:
	if is_driving():
		_try_exit_ambulance()
	elif is_instance_valid(held_object):
		if _is_aiming_at_free_shelf():
			_stow_held_object()
		else:
			_release_held_object()
	elif is_instance_valid(grabbed_stretcher):
		if _try_load_stretcher():
			return
		grabbed_stretcher.release(player)
		grabbed_stretcher = null
	else:
		_try_pick_up_object()


## Casts a ray from the camera's center up to the stretcher reach, hitting bodies and the
## patient's interaction area.
func _refresh_aim_target() -> void:
	_aimed_collider = null
	_aimed_distance = INF
	# From the camera's center, but reach is measured from the paramedic's head, so third
	# person (camera behind the avatar) reaches exactly as far as first person.
	var origin := player_camera.global_position
	var forward := -player_camera.global_basis.z
	var head := player.get_head_position()
	var query := PhysicsRayQueryParameters3D.create(
		origin,
		origin + forward * (stretcher_interaction_distance + origin.distance_to(head)),
		player.collision_mask | PATIENT_AIM_LAYER,
		[player.get_rid()]
	)
	query.collide_with_areas = true
	var hit := player.get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return
	_aimed_collider = hit.get("collider")
	_aimed_point = hit.get("position")
	_aimed_distance = head.distance_to(_aimed_point)


## An ambulance rear door if the ray hit its aim area within reach.
func _get_aimed_door() -> AmbulanceRearDoor:
	if is_instance_valid(held_object) or is_instance_valid(grabbed_stretcher):
		return null
	if _aimed_distance > bag_interaction_distance or not _aimed_collider is Node:
		return null
	# The aim Area3D and the player-only door collider are both children of the hinge.
	# Resolve either hit so the solid closed panel remains interactable.
	var target := _aimed_collider as Node
	while target != null:
		if target is AmbulanceRearDoor:
			return target as AmbulanceRearDoor
		target = target.get_parent()
	return null


func _player_is_inside_ambulance() -> bool:
	return is_instance_valid(_ambulance) and _ambulance.is_player_in_cargo_bay()


## True while aiming at the ambulance shelves, within reach, with a slot free.
func _is_aiming_at_free_shelf() -> bool:
	return (
		is_instance_valid(_ambulance)
		and _ambulance.is_shelf_aim(_aimed_collider)
		and _aimed_distance <= shelf_interaction_distance
		and _ambulance.has_free_shelf_slot()
		and not _ambulance.is_being_driven()
	)


## The stowed item nearest the aim point, while empty-handed and aiming at the shelves.
func _get_aimed_shelf_item() -> HoldableObject:
	if is_instance_valid(held_object) or is_instance_valid(grabbed_stretcher):
		return null
	if not is_instance_valid(_ambulance) or not _ambulance.is_shelf_aim(_aimed_collider):
		return null
	if _aimed_distance > shelf_interaction_distance or _ambulance.is_being_driven():
		return null
	return _ambulance.get_stowed_item_near(_aimed_point)


func _stow_held_object() -> void:
	var item := held_object
	item.release(player.get_hold_transform(), Vector3.ZERO)
	held_object = null
	if not _ambulance.stow_item(item):
		item.linear_velocity = Vector3.ZERO  # no room after all: it just drops


## The vehicle (ambulance, car or truck) if the ray hit it within reach and it can be
## driven right now.
func _get_aimed_vehicle() -> DrivableVehicle:
	if is_instance_valid(held_object) or is_instance_valid(grabbed_stretcher):
		return null
	var vehicle := _aimed_collider as DrivableVehicle
	if vehicle == null or _aimed_distance > vehicle_interaction_distance:
		return null
	return vehicle if vehicle.can_start_driving() else null


## The patient if the ray hit the patient or any of its child areas.
func _get_aimed_patient() -> TrainingPatient:
	if not _aimed_collider is Node:
		return null
	var target := _aimed_collider as Node
	while target != null:
		if target is TrainingPatient:
			return target as TrainingPatient
		target = target.get_parent()
	return null


func _try_pick_up_object() -> void:
	if not is_instance_valid(_aimed_collider):
		return

	var patient := _get_aimed_patient()
	if is_instance_valid(patient):
		# Patients are never picked up: first ASSESS, then TRANSFER when lined up.
		if _aimed_distance > bag_interaction_distance:
			return
		if not patient.assessment_started:
			patient.assess_patient()
			return
		patient.transfer_to_stretcher(_stretcher)
		return

	var door := _get_aimed_door()
	if door != null:
		if _player_is_inside_ambulance() and door.get_action_label().begins_with("CLOSE "):
			return  # never close a rear door on the player inside the cargo bay
		door.operate()
		return
	if _get_aimed_shelf_item() != null:
		var item := _ambulance.take_item_near(_aimed_point)
		if item != null:
			held_object = item
			item.pick_up(player.get_hold_transform())
		return
	var vehicle := _get_aimed_vehicle()
	if vehicle != null:
		if vehicle.start_driving(player):
			player.enter_driving_mode(vehicle)
		return

	if _aimed_collider is HoldableObject:
		if _aimed_distance <= bag_interaction_distance:
			held_object = _aimed_collider as HoldableObject
			held_object.pick_up(player.get_hold_transform())
	elif _aimed_collider is StretcherController:
		var stretcher := _aimed_collider as StretcherController
		if _aimed_distance <= stretcher_interaction_distance and stretcher.grab(player):
			grabbed_stretcher = stretcher


## Out of the vehicle, beside the driver's door. Only once it has (nearly) stopped.
func _try_exit_ambulance() -> void:
	var vehicle := player.driving_vehicle
	if vehicle.stop_driving():
		player.exit_driving_mode(vehicle.get_driver_exit_transform())


## LOAD: only when the ambulance says the stretcher is ready at its rear.
func _try_load_stretcher() -> bool:
	if not is_instance_valid(grabbed_stretcher) or not is_instance_valid(_ambulance):
		return false
	if not _ambulance.is_ready_to_load(grabbed_stretcher):
		return false
	if not _ambulance.load_stretcher(grabbed_stretcher):
		return false
	grabbed_stretcher = null  # the stretcher released the operator itself
	return true


func _push_stretcher() -> void:
	if not is_instance_valid(grabbed_stretcher):
		grabbed_stretcher = null
		return
	# At the ambulance's rear and ready: PUSH loads instead of pushing away.
	if _try_load_stretcher():
		return
	if not grabbed_stretcher.can_push_from_operator(player):
		return

	var stretcher_to_push := grabbed_stretcher
	grabbed_stretcher = null
	stretcher_to_push.push_from_operator(player)


func _release_held_object() -> void:
	if not is_instance_valid(held_object):
		held_object = null
		return

	held_object.release(player.get_hold_transform(), player.velocity * DROP_INHERITED_VELOCITY)
	held_object = null


func _toss_held_object() -> void:
	var forward := -player_camera.global_basis.z
	forward.y = 0.0
	forward = forward.normalized()
	var toss_velocity := (forward + Vector3.UP * TOSS_UPWARD_SHARE).normalized() * maximum_toss_speed
	held_object.release(player.get_hold_transform(), toss_velocity)
	held_object = null
