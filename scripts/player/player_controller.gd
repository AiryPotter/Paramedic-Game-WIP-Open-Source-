extends CharacterBody3D
class_name PlayerController

## The paramedic: walking, looking, and following the stretcher while operating it.
##
##   - The touch UI (ui/mobile_controls.gd) sends plain vectors: set_movement_input(),
##     set_look_movement_input() and apply_look(). This script never reads touches itself.
##   - Walking: first-person camera at head height, or (VIEW) third person behind the
##     paramedic avatar. The avatar (ParamedicAvatar) is on render layer 2, which the
##     first-person camera skips, so it never fills the player's own view.
##   - Operating the stretcher: the camera eases out to an orbit view behind the player,
##     the player stands at the stretcher's handle, and the joystick drives the stretcher.
##   - Driving a vehicle (ambulance, car or truck): the player sits in the cab (hidden,
##     collisions off), the joystick goes to DrivableVehicle.set_drive_input(), the
##     vehicle's camera is used, and the LOOK pad moves that camera.
## See documentation/ARCHITECTURE.md.

@export var move_speed: float = 4.0            ## m/s walking
@export var ground_acceleration: float = 18.0
@export var gravity: float = 18.0
@export var jump_velocity: float = 5.0  ## m/s; about 0.7 m of lift, enough for the ambulance floor
@export_range(-1.5, -0.2, 0.05) var minimum_look_pitch: float = -1.2
@export_range(0.2, 1.5, 0.05) var maximum_look_pitch: float = 1.2

const MOVEMENT_DEADZONE: float = 0.12          ## stick movement below this is ignored
const PLAYER_ONLY_COLLISION_LAYER: int = 1 << 2  ## layer 3: doors and ramp, not stretcher cargo
const STRETCHER_CAMERA_RADIUS: float = 4.5     ## m from the orbit target
const STRETCHER_CAMERA_TARGET_HEIGHT: float = 1.0
const STRETCHER_CAMERA_FOV: float = 78.0
const STRETCHER_CAMERA_DEFAULT_PITCH: float = -0.36
const STRETCHER_CAMERA_MIN_PITCH: float = -0.75
const STRETCHER_CAMERA_MAX_PITCH: float = -0.12
const CAMERA_TRANSITION_TIME: float = 0.65     ## s to ease between walking and stretcher views
const FIRST_PERSON_CAMERA_POSITION: Vector3 = Vector3(0.0, 1.55, 0.0)
const THIRD_PERSON_PIVOT: Vector3 = Vector3(0.0, 1.6, 0.0)   ## the camera orbits this point
const THIRD_PERSON_DISTANCE: float = 3.6
const THIRD_PERSON_SHOULDER: float = 0.55        ## over the right shoulder, so the crosshair is clear
const THIRD_PERSON_PITCH_MIN: float = -0.9
const THIRD_PERSON_PITCH_MAX: float = 0.35
const THIRD_PERSON_HOLD: Vector3 = Vector3(0.0, 1.1, -0.75)  ## held items, in front of the chest
const HEAD_HEIGHT: float = 1.55

@onready var player_camera: Camera3D = $Camera3D
@onready var avatar: Node3D = $Avatar

var movement_input: Vector2 = Vector2.ZERO       ## left joystick, after the dead zone
var look_movement_input: Vector2 = Vector2.ZERO  ## right pad when it acts as a stick (unused for now)
var _jump_requested: bool = false
var grabbed_stretcher: StretcherController       ## set while operating the stretcher
var driving_vehicle: DrivableVehicle             ## set while driving a vehicle

var _camera_tween: Tween
var _camera_transitioning: bool = false          ## look input is ignored while true
var _walk_camera_saved: bool = false
var _walk_camera_position: Vector3
var _walk_camera_rotation: Vector3
var _walk_camera_fov: float
var _stretcher_camera_yaw: float = 0.0
var _stretcher_camera_pitch: float = STRETCHER_CAMERA_DEFAULT_PITCH
var _stretcher_facing_yaw_offset: float = 0.0
var _walking_collision_layer: int = 1            ## restored when getting out of the ambulance
var _walking_collision_mask: int = 1
var _collision_restore_ticks: int = 0            ## see exit_driving_mode()
var third_person: bool = false                   ## walking view: false = first person
var _third_person_pitch: float = -0.3


func _ready() -> void:
	add_to_group("student_player")  # found by the instructor's spectator (Milestone 19)
	collision_mask |= PLAYER_ONLY_COLLISION_LAYER
	_walk_camera_position = player_camera.position
	_walk_camera_rotation = player_camera.rotation
	_walk_camera_fov = player_camera.fov
	_update_avatar_visibility()


# ======================================================================================
# Input from the touch UI
# ======================================================================================

func set_movement_input(input_vector: Vector2) -> void:
	movement_input = _apply_movement_deadzone(input_vector)


## A touch-safe one-shot jump request; the physics tick accepts it only while grounded.
func request_jump() -> void:
	if is_instance_valid(driving_vehicle) or is_instance_valid(grabbed_stretcher):
		return
	_jump_requested = true


func set_look_movement_input(input_vector: Vector2) -> void:
	look_movement_input = _apply_movement_deadzone(input_vector)


## Turns the view by a drag amount. Walking: turns the body and tilts the camera.
## Operating the stretcher: orbits the camera. Ignored during camera transitions.
func apply_look(look_delta: Vector2) -> void:
	if is_instance_valid(driving_vehicle):
		driving_vehicle.apply_camera_look(look_delta)
		return
	if _camera_transitioning:
		return
	if is_instance_valid(grabbed_stretcher):
		_stretcher_camera_yaw = wrapf(_stretcher_camera_yaw - look_delta.x, -PI, PI)
		_stretcher_camera_pitch = clampf(
			_stretcher_camera_pitch - look_delta.y,
			STRETCHER_CAMERA_MIN_PITCH,
			STRETCHER_CAMERA_MAX_PITCH
		)
		_update_stretcher_camera_orbit()
		return
	rotation.y -= look_delta.x
	if third_person:
		set_third_person_pitch(_third_person_pitch - look_delta.y)
		return
	player_camera.rotation.x = clampf(
		player_camera.rotation.x - look_delta.y,
		minimum_look_pitch,
		maximum_look_pitch
	)


## Dead zone that keeps analog speed: small pushes give slow movement, not full speed.
func _apply_movement_deadzone(input_vector: Vector2) -> Vector2:
	var limited_input := input_vector.limit_length(1.0)
	var input_strength := limited_input.length()
	if input_strength <= MOVEMENT_DEADZONE:
		return Vector2.ZERO
	var adjusted_strength := (input_strength - MOVEMENT_DEADZONE) / (1.0 - MOVEMENT_DEADZONE)
	return limited_input.normalized() * adjusted_strength


func _combined_movement_input() -> Vector2:
	return (movement_input + look_movement_input).limit_length(1.0)


# ======================================================================================
# Stretcher mode (called by StretcherController.grab() and release())
# ======================================================================================

func enter_stretcher_mode(stretcher: StretcherController, facing_yaw_offset: float = 0.0) -> void:
	# Remember the walking camera only once, so a quick re-grab does not save a
	# half-finished transition as the walking pose.
	if not _walk_camera_saved:
		_walk_camera_position = player_camera.position
		_walk_camera_rotation = player_camera.rotation
		_walk_camera_fov = player_camera.fov
		_walk_camera_saved = true
	grabbed_stretcher = stretcher
	_update_avatar_visibility()
	look_movement_input = Vector2.ZERO
	_stretcher_camera_yaw = 0.0
	_stretcher_camera_pitch = STRETCHER_CAMERA_DEFAULT_PITCH
	_stretcher_facing_yaw_offset = facing_yaw_offset
	rotation.y = stretcher.rotation.y + _stretcher_facing_yaw_offset
	_transition_camera(
		_stretcher_camera_local_position(),
		Vector3(_stretcher_camera_pitch, _stretcher_camera_yaw, 0.0),
		STRETCHER_CAMERA_FOV
	)


func exit_stretcher_mode() -> void:
	grabbed_stretcher = null
	movement_input = Vector2.ZERO
	look_movement_input = Vector2.ZERO
	_stretcher_facing_yaw_offset = 0.0
	_transition_camera(_walk_camera_position, _walk_camera_rotation, _walk_camera_fov)


# ======================================================================================
# Driving mode (called by PickupInteractor after DrivableVehicle.start_driving())
# ======================================================================================

func is_driving() -> bool:
	return is_instance_valid(driving_vehicle)


## Into the cab: hidden, no collisions (so the player can't push the ambulance from
## inside), and the ambulance's chase camera takes over.
func enter_driving_mode(vehicle: DrivableVehicle) -> void:
	driving_vehicle = vehicle
	movement_input = Vector2.ZERO
	look_movement_input = Vector2.ZERO
	velocity = Vector3.ZERO
	_walking_collision_layer = collision_layer
	_walking_collision_mask = collision_mask
	collision_layer = 0
	collision_mask = 0
	avatar.visible = false
	global_position = vehicle.get_driver_seat_position()


## Out beside the driver's door, facing the way the ambulance faces, back in first person.
func exit_driving_mode(exit_transform: Transform3D) -> void:
	if is_instance_valid(driving_vehicle):
		driving_vehicle.set_drive_input(Vector2.ZERO)
	driving_vehicle = null
	movement_input = Vector2.ZERO
	look_movement_input = Vector2.ZERO
	velocity = Vector3.ZERO
	global_transform = exit_transform
	# Collisions come back only after two physics ticks at the new spot. Godot passes a
	# moved body's position to the physics engine later than collision changes; switched
	# on too soon, the body is still in the cab for a step and shoves the vehicle away
	# (getting out by a button tap, as RETRY does, launched the ambulance).
	force_update_transform()
	_collision_restore_ticks = 2
	avatar.visible = true
	_snap_to_walking_camera()
	player_camera.make_current()


# ======================================================================================
# First and third person (VIEW while walking)
# ======================================================================================

## Switches the walking view. Ignored while operating the stretcher, driving, or while the
## camera is already moving.
func toggle_view() -> void:
	if is_instance_valid(grabbed_stretcher) or is_driving() or _camera_transitioning:
		return
	third_person = not third_person
	if third_person:
		_set_avatar_shown(true)  # before the camera pulls out
	var pose := _walking_camera_pose()
	_transition_camera(pose[0], pose[1], _walk_camera_fov)


func set_third_person_pitch(pitch: float) -> void:
	_third_person_pitch = clampf(pitch, THIRD_PERSON_PITCH_MIN, THIRD_PERSON_PITCH_MAX)
	if third_person and not _camera_transitioning and not is_instance_valid(grabbed_stretcher):
		_snap_to_walking_camera()


## [position, rotation] of the walking camera for the current view.
func _walking_camera_pose() -> Array:
	if not third_person:
		return [FIRST_PERSON_CAMERA_POSITION, Vector3.ZERO]
	var offset := Basis(Vector3.RIGHT, _third_person_pitch) * Vector3(0.0, 0.0, THIRD_PERSON_DISTANCE)
	var shoulder := Vector3(THIRD_PERSON_SHOULDER, 0.0, 0.0)
	return [THIRD_PERSON_PIVOT + shoulder + offset, Vector3(_third_person_pitch, 0.0, 0.0)]


func _snap_to_walking_camera() -> void:
	var pose := _walking_camera_pose()
	player_camera.position = pose[0]
	player_camera.rotation = pose[1]
	_update_avatar_visibility()


## The player's own camera draws the avatar in third person and the stretcher view, never
## in first person.
func _update_avatar_visibility() -> void:
	_set_avatar_shown(third_person or is_instance_valid(grabbed_stretcher))


func _set_avatar_shown(shown: bool) -> void:
	var all_layers := (1 << 20) - 1
	player_camera.cull_mask = all_layers if shown else all_layers & ~ParamedicAvatar.AVATAR_LAYER


## Where a held item goes: in front of the camera (first person) or in front of the
## avatar's chest (third person).
func get_hold_transform() -> Transform3D:
	if third_person and not is_instance_valid(grabbed_stretcher):
		return global_transform * Transform3D(Basis(), THIRD_PERSON_HOLD)
	return ($Camera3D/HoldPoint as Node3D).global_transform


func get_head_position() -> Vector3:
	return global_position + Vector3(0.0, HEAD_HEIGHT, 0.0)


# ======================================================================================
# Camera
# ======================================================================================

## Camera position on a sphere around a point above the player, from yaw and pitch.
func _stretcher_camera_local_position() -> Vector3:
	var elevation := -_stretcher_camera_pitch
	var horizontal_radius := STRETCHER_CAMERA_RADIUS * cos(elevation)
	return Vector3(
		sin(_stretcher_camera_yaw) * horizontal_radius,
		STRETCHER_CAMERA_TARGET_HEIGHT + STRETCHER_CAMERA_RADIUS * sin(elevation),
		cos(_stretcher_camera_yaw) * horizontal_radius
	)


func _update_stretcher_camera_orbit() -> void:
	player_camera.position = _stretcher_camera_local_position()
	player_camera.rotation = Vector3(_stretcher_camera_pitch, _stretcher_camera_yaw, 0.0)


## Eases position, rotation and field of view together. Rotation takes the shortest
## way round, so it never spins the long way past +/-180 degrees.
func _transition_camera(target_position: Vector3, target_rotation: Vector3, target_fov: float) -> void:
	if is_instance_valid(_camera_tween) and _camera_tween.is_running():
		_camera_tween.kill()
	var shortest_rotation := target_rotation
	shortest_rotation.y = player_camera.rotation.y + wrapf(
		target_rotation.y - player_camera.rotation.y,
		-PI,
		PI
	)
	_camera_transitioning = true
	_camera_tween = create_tween()
	_camera_tween.set_parallel(true)
	_camera_tween.set_trans(Tween.TRANS_SINE)
	_camera_tween.set_ease(Tween.EASE_IN_OUT)
	_camera_tween.tween_property(player_camera, "position", target_position, CAMERA_TRANSITION_TIME)
	_camera_tween.tween_property(player_camera, "rotation", shortest_rotation, CAMERA_TRANSITION_TIME)
	_camera_tween.tween_property(player_camera, "fov", target_fov, CAMERA_TRANSITION_TIME)
	_camera_tween.finished.connect(_on_camera_transition_finished)


func _on_camera_transition_finished() -> void:
	_camera_transitioning = false
	_update_avatar_visibility()
	if is_instance_valid(grabbed_stretcher):
		_update_stretcher_camera_orbit()
	else:
		_walk_camera_saved = false


# ======================================================================================
# Physics
# ======================================================================================

func _physics_process(delta: float) -> void:
	if _collision_restore_ticks > 0:
		_collision_restore_ticks -= 1
		if _collision_restore_ticks == 0:
			collision_layer = _walking_collision_layer
			collision_mask = _walking_collision_mask
	if is_instance_valid(driving_vehicle):
		# Ride in the cab and pass the joystick on. No move_and_slide: collisions are off.
		_jump_requested = false
		global_position = driving_vehicle.get_driver_seat_position()
		velocity = Vector3.ZERO
		driving_vehicle.set_drive_input(_combined_movement_input())
		return
	if is_instance_valid(grabbed_stretcher):
		_jump_requested = false
		_follow_stretcher(delta)
		return

	# Walking, relative to where the player faces.
	var current_movement := _combined_movement_input()
	var world_direction := global_basis * Vector3(current_movement.x, 0.0, current_movement.y)
	world_direction.y = 0.0
	var target_velocity := world_direction * move_speed
	velocity.x = move_toward(velocity.x, target_velocity.x, ground_acceleration * delta)
	velocity.z = move_toward(velocity.z, target_velocity.z, ground_acceleration * delta)

	var jump_now := _jump_requested and is_on_floor()
	_jump_requested = false
	if jump_now:
		velocity.y = jump_velocity
	elif not is_on_floor():
		velocity.y -= gravity * delta
	else:
		velocity.y = 0.0

	var impact_velocity := velocity
	move_and_slide()
	_apply_stretcher_bump_impulses(impact_velocity)


## While operating: stand at the handle, face along the stretcher, and pass the
## joystick to the stretcher.
func _follow_stretcher(delta: float) -> void:
	rotation.y = grabbed_stretcher.rotation.y + _stretcher_facing_yaw_offset
	var target_position := grabbed_stretcher.get_operator_position()
	var follow_velocity := (target_position - global_position) / maxf(delta, 0.001)
	velocity = Vector3(follow_velocity.x, 0.0, follow_velocity.z)
	grabbed_stretcher.set_operator_input(_combined_movement_input())
	move_and_slide()


## Walking into the stretcher bumps it, at the point of contact.
func _apply_stretcher_bump_impulses(impact_velocity: Vector3) -> void:
	for collision_index in range(get_slide_collision_count()):
		var collision := get_slide_collision(collision_index)
		var stretcher := collision.get_collider() as StretcherController
		if stretcher != null:
			stretcher.apply_character_bump(
				impact_velocity,
				collision.get_normal(),
				collision.get_position()
			)
