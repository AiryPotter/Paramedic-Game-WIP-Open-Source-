@tool
extends VehicleBody3D
class_name DrivableVehicle

## Any vehicle the player can get into and drive: the ambulance, the parked car and the
## pickup truck. Godot's VehicleBody3D with VehicleWheel3D children (real suspension; the
## front pair steers, the rear pair drives).
##
##   - Get in: PickupInteractor calls start_driving() when the player aims at the vehicle
##     and taps DRIVE <NAME>. PlayerController then passes the movement joystick to
##     set_drive_input() every physics tick.
##   - Joystick up: accelerate. Pull back while moving: brake. Keep it back once stopped:
##     reverse. Sideways: steer, less at speed so tall vehicles stay stable.
##   - VIEW cycles the camera: CHASE (behind), CAB (driver's eye), OVERHEAD. The LOOK pad
##     orbits the chase camera, turns the head in the cab, and turns the overhead view.
##   - Get out: stop_driving() once nearly stopped. Nobody driving: the parking brake holds.
##   - Every vehicle's front is its local -Z. Godot's engine force pushes along +Z, so
##     forward driving uses a negative engine_force.
## Subclasses: AmbulanceController (adds stretcher loading), TrainingVehicleProp (car and
## truck, built from code). See documentation/ARCHITECTURE.md, section 8.

enum CameraView { CHASE, CAB, OVERHEAD }
const CAMERA_VIEW_NAMES: Array[String] = ["CHASE", "CAB", "OVERHEAD"]

@export var display_name: String = "VEHICLE"      ## shown as DRIVE <display_name>

@export_group("Driving")
@export var engine_force_max: float = 5500.0     ## at full joystick
@export var reverse_force_max: float = 4500.0
@export var brake_max: float = 90.0              ## hard braking
@export var parking_brake: float = 60.0          ## holds it still when nobody drives
@export var top_speed: float = 16.7              ## m/s (60 km/h); no more engine force above
@export var reverse_top_speed: float = 4.0       ## m/s (about 15 km/h)
@export var steer_angle_low_speed: float = 0.55  ## rad, front wheels, when slow
@export var steer_angle_high_speed: float = 0.14 ## rad, at top speed
@export var steer_rate: float = 1.6              ## rad/s the front wheels turn
@export var reverse_delay: float = 0.35          ## s holding back after stopping before reversing

@export_group("Driver and cameras (local positions; front is -Z)")
@export var driver_seat_local: Vector3 = Vector3(-0.6, 1.3, -3.7)
@export var driver_exit_local: Vector3 = Vector3(-2.5, 0.05, -3.4)   ## outside the driver's door
@export var driver_eye_local: Vector3 = Vector3(-0.6, 2.0, -3.8)     ## CAB camera
@export var center_local: Vector3 = Vector3(0.0, 0.0, -1.15)         ## middle of the vehicle
@export var chase_distance: float = 10.5          ## m behind
@export var chase_height: float = 4.2             ## m above the ground
@export var overhead_height: float = 26.0         ## m above the ground

const STOPPED_SPEED: float = 0.5                 ## m/s; below this counts as stopped
const EXIT_SPEED: float = 0.8                    ## m/s; may get out below this
const INPUT_DEADZONE: float = 0.05
const COAST_BRAKE_SHARE: float = 0.05            ## stick centered: gentle engine braking
const COLLISION_SPEED_LOSS: float = 2.0          ## m/s lost in one tick = a collision (braking loses ~0.15)
const COLLISION_COOLDOWN: float = 1.5            ## s; one crash is logged once
const CHASE_LOOK_AHEAD: float = 3.0              ## m in front of the center, looked at
const CHASE_FOLLOW_RATE: float = 5.0             ## higher = stiffer follow
const CHASE_PITCH_MIN: float = -0.3              ## rad, orbit limits for the LOOK pad
const CHASE_PITCH_MAX: float = 0.6
## Render layer 11 holds vehicle glass. Windows are opaque (cheap on the iPad), so the CAB
## camera skips this layer to see out; every other camera still draws them.
const CAB_GLASS_LAYER: int = 1 << 10
const CAB_YAW_LIMIT: float = 1.6                 ## rad the driver can turn their head
const CAB_PITCH_MIN: float = -0.6
const CAB_PITCH_MAX: float = 0.5

var driver: Node3D                               ## the player while driving, else null
var drive_camera: Camera3D                       ## child "DriveCamera", made if missing
var camera_view: CameraView = CameraView.CHASE

var _drive_input: Vector2 = Vector2.ZERO
var _reversing: bool = false
var _reverse_hold: float = 0.0
var _look_yaw: float = 0.0                       ## LOOK-pad offset for the current view
var _look_pitch: float = 0.0
var _chase_initialized: bool = false
var _collision_previous_speed: float = 0.0
var _collision_cooldown: float = 0.0


func _ready() -> void:
	add_to_group("drivable_vehicle")
	if Engine.is_editor_hint():
		return
	brake = parking_brake
	drive_camera = get_node_or_null("DriveCamera") as Camera3D
	if drive_camera == null:
		drive_camera = Camera3D.new()
		drive_camera.name = "DriveCamera"
		drive_camera.fov = 70.0
		drive_camera.far = 320.0
		add_child(drive_camera)
	drive_camera.top_level = true


# ======================================================================================
# Getting in and out (called by PickupInteractor)
# ======================================================================================

func is_being_driven() -> bool:
	return is_instance_valid(driver)


## Subclasses may add reasons (the ambulance refuses while the stretcher is loading).
func can_start_driving() -> bool:
	return not is_being_driven()


## Hands the vehicle to the player. Returns false if it cannot be driven right now.
func start_driving(player: Node3D) -> bool:
	if not can_start_driving():
		return false
	driver = player
	sleeping = false  # a parked body may be asleep; engine force alone won't wake it
	_drive_input = Vector2.ZERO
	_reversing = false
	_reverse_hold = 0.0
	camera_view = CameraView.CHASE
	_apply_camera_view_layers()
	_reset_look()
	_update_drive_camera(0.0)
	drive_camera.make_current()
	_on_driving_started()
	GameState.record_event("vehicle_driving_started", {"vehicle": display_name})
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
	drive_camera.clear_current(false)
	Services.set_engine_sound(false)
	_on_driving_stopped()
	GameState.record_event("vehicle_driving_stopped", {"vehicle": display_name})
	return true


## Hooks for subclasses (the ambulance stows and lowers its ramp).
func _on_driving_started() -> void:
	pass


func _on_driving_stopped() -> void:
	pass


## One line for the status panel while driving: where to go or what to do.
func get_drive_hint() -> String:
	return "Free drive. Follow the roads around town; the mission needs the ambulance."


func get_driver_seat_position() -> Vector3:
	return to_global(driver_seat_local)


## Ground point outside the driver's door, facing the same way as the vehicle.
func get_driver_exit_transform() -> Transform3D:
	var exit_basis := Basis(Vector3.UP, global_rotation.y)
	var exit_position := to_global(driver_exit_local)
	exit_position.y = global_position.y + driver_exit_local.y
	return Transform3D(exit_basis, exit_position)


## Middle of the vehicle on the ground.
func get_center_position() -> Vector3:
	return to_global(center_local)


# ======================================================================================
# Driving
# ======================================================================================

## Joystick from the player: x = steer (right positive), y = up negative (like walking).
func set_drive_input(input_vector: Vector2) -> void:
	var limited := input_vector.limit_length(1.0)
	_drive_input = Vector2.ZERO if limited.length() < INPUT_DEADZONE else limited


## Signed speed along the vehicle's heading, m/s. Positive = front first.
func forward_speed() -> float:
	return -(global_basis.inverse() * linear_velocity).z


func get_speed_kmh() -> float:
	return forward_speed() * 3.6


func is_stopped() -> bool:
	return absf(forward_speed()) < STOPPED_SPEED


func is_reversing() -> bool:
	return _reversing


func _physics_process(delta: float) -> void:
	if Engine.is_editor_hint():
		return
	if not is_being_driven():
		engine_force = 0.0
		brake = parking_brake
		steering = move_toward(steering, 0.0, steer_rate * delta)
		return

	var speed := forward_speed()
	_check_collision(speed, delta)
	var throttle := -_drive_input.y   # joystick up = positive
	var steer_input := -_drive_input.x  # joystick right turns right (negative steering)

	# Less steering at speed keeps a tall vehicle stable.
	var speed_share := clampf(absf(speed) / top_speed, 0.0, 1.0)
	var steer_limit := lerpf(steer_angle_low_speed, steer_angle_high_speed, speed_share)
	steering = move_toward(steering, steer_input * steer_limit, steer_rate * delta)

	# Leaving reverse: as soon as the stick is no longer pulled back.
	if _reversing and throttle >= -INPUT_DEADZONE:
		_reversing = false

	if _reversing:
		brake = 0.0
		# Engine force acts along the wheels' +Z; these vehicles' fronts are -Z.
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
		brake = brake_max * COAST_BRAKE_SHARE if absf(speed) > STOPPED_SPEED else parking_brake * 0.5


## Debrief (Milestone 17): logs a collision while driving.
func _check_collision(speed: float, delta: float) -> void:
	_collision_cooldown = maxf(_collision_cooldown - delta, 0.0)
	var speed_lost := absf(_collision_previous_speed) - absf(speed)
	if speed_lost > COLLISION_SPEED_LOSS and _collision_cooldown <= 0.0:
		_collision_cooldown = COLLISION_COOLDOWN
		Services.play_sound("thud", "[crash]")
		GameState.record_event("vehicle_collision", {
			"vehicle": display_name,
			"speed_kmh": roundi(absf(_collision_previous_speed) * 3.6),
		})
	_collision_previous_speed = speed


# ======================================================================================
# Cameras: CHASE, CAB, OVERHEAD
# ======================================================================================

func _process(delta: float) -> void:
	if not Engine.is_editor_hint() and is_being_driven():
		_update_drive_camera(delta)
		Services.set_engine_sound(true, forward_speed() / top_speed)


func cycle_camera_view() -> void:
	camera_view = ((camera_view + 1) % CAMERA_VIEW_NAMES.size()) as CameraView
	_apply_camera_view_layers()
	_reset_look()
	_chase_initialized = false
	_update_drive_camera(0.0)


func get_camera_view_label() -> String:
	return CAMERA_VIEW_NAMES[camera_view]


## LOOK-pad drags: orbit (CHASE), turn the head (CAB), or turn the map (OVERHEAD).
func apply_camera_look(look_delta: Vector2) -> void:
	_look_yaw = wrapf(_look_yaw - look_delta.x, -PI, PI)
	match camera_view:
		CameraView.CHASE:
			_look_pitch = clampf(_look_pitch + look_delta.y, CHASE_PITCH_MIN, CHASE_PITCH_MAX)
		CameraView.CAB:
			_look_yaw = clampf(_look_yaw, -CAB_YAW_LIMIT, CAB_YAW_LIMIT)
			_look_pitch = clampf(_look_pitch - look_delta.y, CAB_PITCH_MIN, CAB_PITCH_MAX)


func _apply_camera_view_layers() -> void:
	var all_layers := (1 << 20) - 1
	drive_camera.cull_mask = all_layers & ~CAB_GLASS_LAYER if camera_view == CameraView.CAB else all_layers


func _reset_look() -> void:
	_look_yaw = 0.0
	_look_pitch = 0.0


func _update_drive_camera(delta: float) -> void:
	match camera_view:
		CameraView.CHASE:
			_update_chase_camera(delta)
		CameraView.CAB:
			# Fixed to the cab, so it moves exactly with the body (bumps included).
			var head := Basis(Vector3.UP, _look_yaw) * Basis(Vector3.RIGHT, _look_pitch)
			drive_camera.global_transform = Transform3D(global_basis * head, to_global(driver_eye_local))
		CameraView.OVERHEAD:
			var heading := global_rotation.y + _look_yaw
			var center := get_center_position()
			var back := Basis(Vector3.UP, heading) * Vector3(0.0, 0.0, 1.0)
			drive_camera.global_position = center + back * overhead_height * 0.35 + Vector3.UP * overhead_height
			drive_camera.look_at(center - back * 4.0, Vector3.UP)


## Follows the heading only (no roll or pitch), smoothed, from behind.
func _update_chase_camera(delta: float) -> void:
	var heading := global_rotation.y + _look_yaw
	var center := get_center_position()
	var back := Basis(Vector3.UP, heading) * Vector3(0.0, 0.0, 1.0)  # rear is +Z
	var target_position := center + back * chase_distance * cos(_look_pitch)
	target_position.y = global_position.y + chase_height + chase_distance * sin(_look_pitch)
	var look_target := center - back * CHASE_LOOK_AHEAD + Vector3(0.0, 1.4, 0.0)
	if not _chase_initialized or delta <= 0.0:
		drive_camera.global_position = target_position
		_chase_initialized = true
	else:
		var follow := 1.0 - exp(-CHASE_FOLLOW_RATE * delta)
		drive_camera.global_position = drive_camera.global_position.lerp(target_position, follow)
	drive_camera.look_at(look_target, Vector3.UP)
