extends CharacterBody3D
class_name AmbulanceController

## Parked vehicle with rear loading and low-speed town-driving controls.

const LOAD_STAGING_Z: float = 3.4
const LOAD_ALIGNMENT_X: float = 0.42
const LOAD_ALIGNMENT_Z: float = 0.7
const LOAD_ALIGNMENT_ANGLE: float = 0.35
const CAMERA_VIEW_NAMES: Array[String] = ["CAB", "CHASE", "OVERHEAD"]
const WHEELBASE: float = 4.8
const WHEEL_RADIUS: float = 0.38
const CHASE_DISTANCE: float = 10.5
const CHASE_HEIGHT: float = 3.0
const CHASE_PITCH: float = 0.28
const CAMERA_FOLLOW_RATE: float = 7.5
const CAMERA_RECENTER_DELAY: float = 2.5

@export_range(4.0, 24.0, 0.5) var maximum_forward_speed: float = 16.0
@export_range(2.0, 9.0, 0.5) var maximum_reverse_speed: float = 5.0
@export_range(2.0, 12.0, 0.5) var drive_acceleration: float = 6.0
@export_range(4.0, 20.0, 0.5) var braking_deceleration: float = 10.0
@export_range(0.2, 4.0, 0.1) var coast_deceleration: float = 1.2
@export_range(0.2, 0.7, 0.05) var maximum_steering_angle: float = 0.5

@onready var _cargo_pose: Marker3D = $CargoPose
@onready var _driver_seat: Marker3D = $DriverSeat
@onready var _driver_entry: Marker3D = $DriverEntryMarker
@onready var _driver_exit: Marker3D = $DriverExitMarker
@onready var _driver_camera: Camera3D = $DriverCamera
@onready var _chase_camera: Camera3D = $ChaseCamera
@onready var _overhead_camera: Camera3D = $OverheadCamera
@onready var _cab_body: MeshInstance3D = $CabBody
@onready var _front_left_wheel: Node3D = $FrontLeftWheelPivot
@onready var _front_right_wheel: Node3D = $FrontRightWheelPivot
@onready var _rear_left_wheel: Node3D = $RearLeftWheelPivot
@onready var _rear_right_wheel: Node3D = $RearRightWheelPivot
@onready var _front_left_spin: Node3D = $FrontLeftWheelPivot/FrontLeftWheelSpin
@onready var _front_right_spin: Node3D = $FrontRightWheelPivot/FrontRightWheelSpin
@onready var _rear_left_spin: Node3D = $RearLeftWheelPivot/RearLeftWheelSpin
@onready var _rear_right_spin: Node3D = $RearRightWheelPivot/RearRightWheelSpin

var _is_loading: bool = false
var _loaded_stretcher: StretcherController
var arrived_at_hospital: bool = false
var _driver: CharacterBody3D
var _drive_input: Vector2 = Vector2.ZERO
var _pedal_input: float = 0.0
var _current_speed: float = 0.0
var _camera_view_index: int = 1
var _camera_views: Array[Camera3D] = []
var _wheel_spin_angle: float = 0.0
var _ground_height: float = 0.0
var _wheel_spin_nodes: Array[Node3D] = []
var _actual_world_velocity: Vector3 = Vector3.ZERO
var _last_collision_name: String = "none"
var _last_throttle: float = 0.0
var _last_steering_input: float = 0.0
var _chase_yaw_offset: float = 0.0
var _chase_pitch: float = CHASE_PITCH
var _chase_recenter_timer: float = 0.0
var _chase_camera_initialized: bool = false
var _chase_look_target: Vector3 = Vector3.ZERO


func _ready() -> void:
	_ground_height = global_position.y
	_chase_camera.top_level = true
	_camera_views.append(_driver_camera)
	_camera_views.append(_chase_camera)
	_camera_views.append(_overhead_camera)
	_wheel_spin_nodes.append(_front_left_spin)
	_wheel_spin_nodes.append(_front_right_spin)
	_wheel_spin_nodes.append(_rear_left_spin)
	_wheel_spin_nodes.append(_rear_right_spin)
	for child in get_children():
		if child is HoldableObject:
			child.freeze = true
			child.sleeping = true


func is_near_loading_zone(stretcher: StretcherController) -> bool:
	if not is_instance_valid(stretcher):
		return false
	var local_position := to_local(stretcher.global_position)
	return absf(local_position.x) <= 2.0 and absf(local_position.z - LOAD_STAGING_Z) <= 2.0


func get_loading_hint(stretcher: StretcherController) -> String:
	if not is_near_loading_zone(stretcher):
		return ""
	var local_position := to_local(stretcher.global_position)
	if _is_loading:
		return "LOADING STRETCHER..."
	if stretcher.is_loaded_in_ambulance:
		return "STRETCHER ALREADY LOADED"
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
	if not _is_aligned_for_loading(stretcher, local_position):
		return "ALIGN THE STRETCHER WITH THE REAR RAMP"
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


func notify_stretcher_loaded(stretcher: StretcherController) -> void:
	_loaded_stretcher = stretcher
	_is_loading = false


func has_loaded_stretcher() -> bool:
	return is_instance_valid(_loaded_stretcher) and _loaded_stretcher.is_loaded_in_ambulance


func is_stopped() -> bool:
	return Vector2(_actual_world_velocity.x, _actual_world_velocity.z).length() <= 0.45


func get_center_position() -> Vector3:
	return global_position


func can_enter(player: CharacterBody3D) -> bool:
	return (
		is_instance_valid(player)
		and not is_instance_valid(_driver)
		and player.global_position.distance_to(_driver_entry.global_position) <= 2.4
	)


func enter_vehicle(player: CharacterBody3D) -> bool:
	if not can_enter(player):
		return false
	_driver = player
	var parked_position := global_position
	parked_position.y = _ground_height
	global_position = parked_position
	_drive_input = Vector2.ZERO
	_pedal_input = 0.0
	_current_speed = 0.0
	_actual_world_velocity = Vector3.ZERO
	_camera_view_index = 1
	player.global_transform = _driver_seat.global_transform
	player.call("enter_vehicle_mode", self)
	player.visible = false
	player.collision_layer = 0
	player.collision_mask = 0
	_apply_camera_view()
	return true


func is_driver(player: CharacterBody3D) -> bool:
	return is_instance_valid(_driver) and _driver == player


func can_exit_vehicle(player: CharacterBody3D) -> bool:
	return is_driver(player) and absf(_current_speed) <= 0.45


func exit_vehicle(player: CharacterBody3D) -> bool:
	if not can_exit_vehicle(player):
		return false
	var exiting_driver := _driver
	exiting_driver.visible = true
	exiting_driver.global_transform = _driver_exit.global_transform
	exiting_driver.call("exit_vehicle_mode")
	for camera in _camera_views:
		camera.current = false
	_cab_body.visible = true
	_driver = null
	_drive_input = Vector2.ZERO
	_pedal_input = 0.0
	_current_speed = 0.0
	velocity = Vector3.ZERO
	return true


func set_drive_input(input_vector: Vector2) -> void:
	_drive_input = input_vector.limit_length(1.0)


func set_pedal_input(input_value: float) -> void:
	_pedal_input = clampf(input_value, -1.0, 1.0)


func apply_camera_look(look_delta: Vector2) -> void:
	if not is_instance_valid(_driver):
		return
	if _camera_view_index == 1:
		_chase_yaw_offset = wrapf(_chase_yaw_offset - look_delta.x, -PI, PI)
		_chase_pitch = clampf(_chase_pitch - look_delta.y, -0.12, 0.72)
		_chase_recenter_timer = CAMERA_RECENTER_DELAY
		return
	var camera := _camera_views[_camera_view_index]
	camera.rotation.y = wrapf(camera.rotation.y - look_delta.x, -PI, PI)
	if _camera_view_index == 2:
		camera.rotation.x = clampf(camera.rotation.x - look_delta.y, -1.48, -0.75)
	else:
		camera.rotation.x = clampf(camera.rotation.x - look_delta.y, -1.1, 0.45)


func cycle_camera_view() -> void:
	if not is_instance_valid(_driver):
		return
	_camera_view_index = (_camera_view_index + 1) % _camera_views.size()
	_apply_camera_view()


func get_camera_view_label() -> String:
	return CAMERA_VIEW_NAMES[_camera_view_index]


func get_camera_view_count() -> int:
	return _camera_views.size()


func get_drive_speed_kph() -> float:
	return Vector2(_actual_world_velocity.x, _actual_world_velocity.z).length() * 3.6


func get_drive_debug_state() -> Dictionary:
	var active_camera := _camera_views[_camera_view_index]
	return {
		"vehicle_path": str(get_path()),
		"vehicle_parent_path": str(get_parent().get_path()) if get_parent() != null else "none",
		"throttle_input": _last_throttle,
		"brake_reverse_input": maxf(-_last_throttle, 0.0),
		"pedal_input": _pedal_input,
		"steering_input": _last_steering_input,
		"target_speed_mps": _current_speed,
		"actual_world_velocity": _actual_world_velocity,
		"physics_body_velocity": velocity,
		"world_position": global_position,
		"world_rotation": global_rotation,
		"last_collision": _last_collision_name,
		"camera_position": _chase_camera.global_position,
		"active_camera_position": active_camera.global_position,
		"camera_target": _chase_look_target,
		"camera_top_level": _chase_camera.top_level,
		"camera_view": get_camera_view_label(),
	}


func get_drive_status() -> String:
	if arrived_at_hospital:
		return "HOSPITAL BAY · ARRIVAL COMPLETE"
	if not is_instance_valid(_driver):
		return "Approach the driver door and tap INTERACT to enter."
	return "DRIVING · %d km/h actual / %d target\nTap ACCELERATE for cruise; MOVE steers and adjusts speed.\nTHR %.1f · REV %.1f · STR %.1f · %s" % [
		int(round(get_drive_speed_kph())),
		int(round(absf(_current_speed) * 3.6)),
		maxf(_last_throttle, 0.0),
		maxf(-_last_throttle, 0.0),
		_last_steering_input,
		_last_collision_name,
	]


func _physics_process(delta: float) -> void:
	if not is_instance_valid(_driver):
		velocity = Vector3.ZERO
		_actual_world_velocity = Vector3.ZERO
		_drive_input = Vector2.ZERO
		_pedal_input = 0.0
		return

	var drive_axis := _drive_input
	if drive_axis.length_squared() < 0.01:
		drive_axis = Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down")
	var throttle := _pedal_input
	if absf(throttle) <= 0.05:
		throttle = clampf(-drive_axis.y, -1.0, 1.0)
	_last_throttle = throttle
	if absf(throttle) <= 0.05:
		# Releasing the stick lets the ambulance coast instead of instantly braking.
		_current_speed = move_toward(_current_speed, 0.0, coast_deceleration * delta)
	else:
		var target_speed := throttle * maximum_forward_speed if throttle > 0.0 else throttle * maximum_reverse_speed
		var changing_direction := absf(_current_speed) > 0.1 and signf(throttle) != signf(_current_speed)
		var speed_change := braking_deceleration if changing_direction else drive_acceleration
		_current_speed = move_toward(_current_speed, target_speed, speed_change * delta)

	# Front-wheel drive uses the throttle for propulsion; only the front axle steers.
	_last_steering_input = clampf(drive_axis.x, -1.0, 1.0)
	var steering_angle := -_last_steering_input * maximum_steering_angle
	_front_left_wheel.rotation.y = steering_angle
	_front_right_wheel.rotation.y = steering_angle
	_rear_left_wheel.rotation.y = 0.0
	_rear_right_wheel.rotation.y = 0.0
	if absf(_current_speed) > 0.05:
		rotation.y += (_current_speed / WHEELBASE) * tan(steering_angle) * delta

	var forward := -global_basis.z
	var previous_position := global_position
	velocity.x = forward.x * _current_speed
	velocity.z = forward.z * _current_speed
	# Keep the chassis on the flat course plane; vertical input is reserved for the suspension model.
	velocity.y = 0.0
	move_and_slide()
	var grounded_position := global_position
	grounded_position.y = _ground_height
	global_position = grounded_position
	velocity.y = 0.0
	_actual_world_velocity = (global_position - previous_position) / maxf(delta, 0.0001)
	_last_collision_name = "none"

	# Every tire rolls with actual travel; the rear axle never receives a steering angle.
	var travelled_distance := (global_position - previous_position).dot(forward)
	_wheel_spin_angle += travelled_distance / WHEEL_RADIUS
	for wheel_spin in _wheel_spin_nodes:
		wheel_spin.rotation.x = _wheel_spin_angle

	for collision_index in range(get_slide_collision_count()):
		var collision := get_slide_collision(collision_index)
		var collider := collision.get_collider()
		if collider is Node:
			_last_collision_name = str(collider.name)
		else:
			_last_collision_name = "world"
		if absf(forward.dot(collision.get_normal())) > 0.25:
			_current_speed = _actual_world_velocity.dot(forward)
			break


func _process(delta: float) -> void:
	if not is_instance_valid(_driver):
		return
	if _camera_view_index == 1:
		_update_chase_camera(delta)


func _update_chase_camera(delta: float, snap: bool = false) -> void:
	if _chase_recenter_timer > 0.0:
		_chase_recenter_timer = maxf(0.0, _chase_recenter_timer - delta)
	else:
		var recenter_weight := 1.0 - exp(-1.8 * delta)
		_chase_yaw_offset = lerp_angle(_chase_yaw_offset, 0.0, recenter_weight)
		_chase_pitch = lerpf(_chase_pitch, CHASE_PITCH, recenter_weight)

	var orbit_yaw := global_rotation.y + _chase_yaw_offset
	var horizontal_back := Vector3(sin(orbit_yaw), 0.0, cos(orbit_yaw))
	var horizontal_distance := CHASE_DISTANCE * cos(_chase_pitch)
	var desired_position := global_position + horizontal_back * horizontal_distance
	desired_position.y += CHASE_HEIGHT + CHASE_DISTANCE * sin(_chase_pitch)
	_chase_look_target = global_position + (-global_basis.z * 6.0) + Vector3.UP * 1.45

	var camera_query := PhysicsRayQueryParameters3D.create(_chase_look_target, desired_position)
	camera_query.exclude = [get_rid()]
	if is_instance_valid(_driver):
		camera_query.exclude.append(_driver.get_rid())
	var camera_hit := get_world_3d().direct_space_state.intersect_ray(camera_query)
	if not camera_hit.is_empty():
		desired_position = camera_hit.position + camera_hit.normal * 0.35

	var smooth_weight := 1.0 if snap or not _chase_camera_initialized else 1.0 - exp(-CAMERA_FOLLOW_RATE * delta)
	if not _chase_camera_initialized or snap:
		_chase_camera.global_position = desired_position
	else:
		_chase_camera.global_position = _chase_camera.global_position.lerp(desired_position, smooth_weight)
	var look_direction := _chase_look_target - _chase_camera.global_position
	if look_direction.length_squared() > 0.001:
		var desired_basis := Basis.looking_at(look_direction.normalized(), Vector3.UP)
		if not _chase_camera_initialized or snap:
			_chase_camera.global_basis = desired_basis
		else:
			var current_rotation := _chase_camera.global_basis.get_rotation_quaternion()
			var desired_rotation := desired_basis.get_rotation_quaternion()
			_chase_camera.global_basis = Basis(current_rotation.slerp(desired_rotation, smooth_weight))
	_chase_camera_initialized = true


func _apply_camera_view() -> void:
	for index in range(_camera_views.size()):
		_camera_views[index].current = index == _camera_view_index
	if _camera_view_index == 1:
		_update_chase_camera(0.016, not _chase_camera_initialized)
	# The procedural cab shell is solid, so hide it only for the clear cab viewpoint.
	_cab_body.visible = _camera_view_index != 0


func _is_aligned_for_loading(stretcher: StretcherController, local_position: Vector3) -> bool:
	var yaw_difference := wrapf(stretcher.global_rotation.y - global_rotation.y, -PI, PI)
	var yaw_error := minf(absf(yaw_difference), absf(PI - absf(yaw_difference)))
	return (
		absf(local_position.x) <= LOAD_ALIGNMENT_X
		and absf(local_position.y) <= 0.2
		and absf(local_position.z - LOAD_STAGING_Z) <= LOAD_ALIGNMENT_Z
		and yaw_error <= LOAD_ALIGNMENT_ANGLE
	)
