extends VehicleBody3D
class_name AmbulanceController

## The ambulance: rear LOAD of the stretcher, and joystick driving with real wheels.
##
## LOADING (ChatGPT's 2026-11-28 loading fix, merged by Claude Code)
##   - LOAD is offered as soon as the stretcher's body touches LoadZone (the box behind
##     the rear ramp) and it points at the rear within 20 degrees, either way round.
##   - It must also be raised, stopped, and carrying the secured mannequin.
##     get_loading_hint() explains whatever is still missing.
##   - The stretcher then animates to CargoPose and rides along, frozen with collisions off.
##
## DRIVING
##   - Godot's VehicleBody3D: four VehicleWheel3D children with real suspension; the front
##     pair steers, the rear pair drives. The visible body sits 0.3 m up, under "Body".
##   - The player gets in with INTERACT (DRIVE AMBULANCE) and out with EXIT AMBULANCE once
##     stopped. While driving, PlayerController passes the movement joystick to
##     set_drive_input() every physics tick: the same joystick as walking, no extra buttons.
##   - Joystick up: accelerate. Pull back while moving: brake. Keep it back once stopped:
##     reverse. Sideways: steer, less at speed so the heavy body stays stable.
##   - Nobody driving: the parking brake holds it.
##   - The cab is at local -Z, so "forward" for this ambulance is -Z.
##   - ChaseCamera follows behind (level, not rolling with the body); the LOOK pad orbits it.
## See documentation/ARCHITECTURE.md, sections 8 and 9.

# --- Driving tuning (editable in the Inspector) ----------------------------------------
@export var engine_force_max: float = 5500.0     ## at full joystick (about 6 s to 60 km/h)
@export var reverse_force_max: float = 4500.0
@export var brake_max: float = 90.0              ## hard braking
@export var parking_brake: float = 60.0          ## holds it still when nobody drives
@export var top_speed: float = 16.7              ## m/s (60 km/h); no more engine force above
@export var reverse_top_speed: float = 4.0       ## m/s (about 15 km/h)
@export var steer_angle_low_speed: float = 0.55  ## rad, front wheels, when slow
@export var steer_angle_high_speed: float = 0.14 ## rad, at top speed
@export var steer_rate: float = 1.6              ## rad/s the front wheels turn
@export var reverse_delay: float = 0.35          ## s holding back after stopping before reversing

const STOPPED_SPEED: float = 0.5                 ## m/s; below this counts as stopped
const EXIT_SPEED: float = 0.8                    ## m/s; may get out below this
const INPUT_DEADZONE: float = 0.05
const LOAD_ALIGNMENT_ANGLE: float = 0.35         ## rad; stretcher pointing at the rear
const DRIVER_SEAT_LOCAL: Vector3 = Vector3(-0.6, 1.3, -3.7)
const DRIVER_EXIT_LOCAL: Vector3 = Vector3(-2.5, 0.05, -3.4)   ## outside the driver's door
const CENTER_LOCAL: Vector3 = Vector3(0.0, 0.0, -1.15)          ## middle of the vehicle
const CHASE_DISTANCE: float = 10.5               ## m behind
const CHASE_HEIGHT: float = 4.2                  ## m above the ground
const CHASE_LOOK_AHEAD: float = 3.0              ## m in front of the center, looked at
const CHASE_FOLLOW_RATE: float = 5.0             ## higher = stiffer follow
const CHASE_PITCH_MIN: float = -0.3              ## rad, orbit limits for the LOOK pad
const CHASE_PITCH_MAX: float = 0.6

@onready var _cargo_pose: Marker3D = $CargoPose
@onready var _load_zone: Area3D = $LoadZone
@onready var _loading_ramp: Node3D = $Body/LoadingRamp
@onready var chase_camera: Camera3D = $ChaseCamera

var driver: Node3D                               ## the player while driving, else null
var arrived_at_hospital: bool = false            ## set by the drive world's hospital bay

var _is_loading: bool = false
var _loaded_stretcher: StretcherController
var _drive_input: Vector2 = Vector2.ZERO
var _reversing: bool = false
var _reverse_hold: float = 0.0
var _chase_yaw: float = 0.0                      ## LOOK-pad orbit around the ambulance
var _chase_pitch: float = 0.0
var _chase_initialized: bool = false


func _ready() -> void:
	brake = parking_brake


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
# Getting in and out (called by PickupInteractor)
# ======================================================================================

func is_being_driven() -> bool:
	return is_instance_valid(driver)


func can_start_driving() -> bool:
	return not is_being_driven() and not _is_loading


## Hands the ambulance to the player. Returns false if it cannot be driven right now.
func start_driving(player: Node3D) -> bool:
	if not can_start_driving():
		return false
	driver = player
	_drive_input = Vector2.ZERO
	_reversing = false
	_reverse_hold = 0.0
	_chase_yaw = 0.0
	_chase_pitch = 0.0
	_chase_initialized = false
	_loading_ramp.visible = false  # stowed for the road
	_update_chase_camera(0.0)
	chase_camera.make_current()
	GameState.record_event("ambulance_driving_started")
	return true


func can_stop_driving() -> bool:
	return is_being_driven() and absf(forward_speed()) <= EXIT_SPEED


## Only once (nearly) stopped. The parking brake goes on.
func stop_driving() -> bool:
	if not can_stop_driving():
		return false
	driver = null
	_drive_input = Vector2.ZERO
	engine_force = 0.0
	brake = parking_brake
	_loading_ramp.visible = true
	chase_camera.clear_current(false)
	GameState.record_event("ambulance_driving_stopped")
	return true


func get_driver_seat_position() -> Vector3:
	return to_global(DRIVER_SEAT_LOCAL)


## Ground point outside the driver's door, facing the same way as the ambulance.
func get_driver_exit_transform() -> Transform3D:
	var exit_basis := Basis(Vector3.UP, global_rotation.y)
	var exit_position := to_global(DRIVER_EXIT_LOCAL)
	exit_position.y = global_position.y + DRIVER_EXIT_LOCAL.y
	return Transform3D(exit_basis, exit_position)


## Middle of the vehicle on the ground, used for the hospital bay check.
func get_center_position() -> Vector3:
	return to_global(CENTER_LOCAL)


# ======================================================================================
# Driving
# ======================================================================================

## Joystick from the player: x = steer (right positive), y = up negative (like walking).
func set_drive_input(input_vector: Vector2) -> void:
	var limited := input_vector.limit_length(1.0)
	_drive_input = Vector2.ZERO if limited.length() < INPUT_DEADZONE else limited


## Signed speed along the ambulance's heading, m/s. Positive = cab first.
func forward_speed() -> float:
	return -(global_basis.inverse() * linear_velocity).z


func get_speed_kmh() -> float:
	return forward_speed() * 3.6


func is_stopped() -> bool:
	return absf(forward_speed()) < STOPPED_SPEED


func is_reversing() -> bool:
	return _reversing


func _physics_process(delta: float) -> void:
	if not is_being_driven():
		engine_force = 0.0
		brake = parking_brake
		steering = move_toward(steering, 0.0, steer_rate * delta)
		return

	var speed := forward_speed()
	var throttle := -_drive_input.y   # joystick up = positive
	var steer_input := -_drive_input.x  # joystick right turns right (negative steering)

	# Less steering at speed keeps a heavy, top-heavy vehicle stable.
	var speed_share := clampf(absf(speed) / top_speed, 0.0, 1.0)
	var steer_limit := lerpf(steer_angle_low_speed, steer_angle_high_speed, speed_share)
	steering = move_toward(steering, steer_input * steer_limit, steer_rate * delta)

	# Leaving reverse: as soon as the stick is no longer pulled back.
	if _reversing and throttle >= -INPUT_DEADZONE:
		_reversing = false

	if _reversing:
		brake = 0.0
		# Engine force acts along the wheels' +Z; this ambulance's front is -Z.
		engine_force = reverse_force_max * -throttle if -speed < reverse_top_speed else 0.0
	elif throttle < -INPUT_DEADZONE:
		engine_force = 0.0
		if speed > STOPPED_SPEED:
			_reverse_hold = 0.0
			brake = brake_max * -throttle
		else:
			brake = parking_brake  # hold still while waiting to reverse
			_reverse_hold += delta
			if _reverse_hold >= reverse_delay:
				_reversing = true
				_reverse_hold = 0.0
	elif throttle > INPUT_DEADZONE:
		_reverse_hold = 0.0
		if speed < -STOPPED_SPEED:
			engine_force = 0.0  # rolling backwards: brake first
			brake = brake_max * throttle
		else:
			brake = 0.0
			engine_force = -engine_force_max * throttle if speed < top_speed else 0.0
	else:
		# Stick centered: coast, with a little engine braking.
		_reverse_hold = 0.0
		engine_force = 0.0
		brake = 3.0 if absf(speed) > STOPPED_SPEED else parking_brake * 0.5


# ======================================================================================
# Chase camera
# ======================================================================================

func _process(delta: float) -> void:
	if is_being_driven():
		_update_chase_camera(delta)


## LOOK-pad drags orbit the chase camera around the ambulance.
func apply_camera_look(look_delta: Vector2) -> void:
	_chase_yaw = wrapf(_chase_yaw - look_delta.x, -PI, PI)
	_chase_pitch = clampf(_chase_pitch + look_delta.y, CHASE_PITCH_MIN, CHASE_PITCH_MAX)


## Follows the ambulance's heading only (no roll or pitch), smoothed, from behind.
func _update_chase_camera(delta: float) -> void:
	var heading := global_rotation.y + _chase_yaw
	var center := get_center_position()
	var back := Basis(Vector3.UP, heading) * Vector3(0.0, 0.0, 1.0)  # rear is +Z
	var target_position := center + back * CHASE_DISTANCE * cos(_chase_pitch)
	target_position.y = global_position.y + CHASE_HEIGHT + CHASE_DISTANCE * sin(_chase_pitch)
	var look_target := center - back * CHASE_LOOK_AHEAD + Vector3(0.0, 1.4, 0.0)
	if not _chase_initialized or delta <= 0.0:
		chase_camera.global_position = target_position
		_chase_initialized = true
	else:
		var follow := 1.0 - exp(-CHASE_FOLLOW_RATE * delta)
		chase_camera.global_position = chase_camera.global_position.lerp(target_position, follow)
	chase_camera.look_at(look_target, Vector3.UP)
