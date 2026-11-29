extends Node3D
class_name SpectatorPawn

## Milestone 19: the instructor's invisible, free-flying viewpoint.
##
##   - No mesh, no collision, in no gameplay group: nothing can hit it, aim at it or find
##     it, so it never blocks or distracts the student.
##   - Inputs are plain values (like the player's): move (x right, y up = forward),
##     look drag, rise/sink, fast. It runs while the game is paused, so the instructor
##     can look around a paused scene.
##   - Modes: FREE, or FOLLOW the student, the stretcher or the ambulance (orbiting it).
##     Moving in a follow mode drops back to FREE from where the camera is.
##   - It stays inside the world: x -60..140, z -160..40, 0.4 m to 60 m above the ground.
## The InstructorView reads its transform for the picture-in-picture camera.

enum Mode { FREE, FOLLOW_STUDENT, FOLLOW_STRETCHER, FOLLOW_AMBULANCE }
const MODE_NAMES: Array[String] = ["FREE", "FOLLOW STUDENT", "FOLLOW STRETCHER", "FOLLOW AMBULANCE"]

const SLOW_SPEED: float = 3.0        ## m/s, watching hands at the stretcher
const FAST_SPEED: float = 15.0       ## m/s, keeping up on the road
const RISE_SPEED: float = 3.0
const PITCH_LIMIT: float = 1.35
const FOLLOW_DISTANCE: float = 7.0
const FOLLOW_HEIGHT: float = 3.0
const WORLD_MIN := Vector3(-60.0, 0.4, -160.0)
const WORLD_MAX := Vector3(140.0, 60.0, 40.0)

var mode: Mode = Mode.FREE
var yaw: float = 0.0
var pitch: float = -0.35
var fast: bool = false
var move_input: Vector2 = Vector2.ZERO   ## x right, y up = forward
var rise_input: float = 0.0              ## +1 up, -1 down

var _follow_yaw: float = 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func get_mode_label() -> String:
	return MODE_NAMES[mode]


func cycle_mode() -> void:
	mode = ((mode + 1) % MODE_NAMES.size()) as Mode
	_follow_yaw = yaw


func apply_look(look_delta: Vector2) -> void:
	if mode == Mode.FREE:
		yaw = wrapf(yaw - look_delta.x, -PI, PI)
		pitch = clampf(pitch - look_delta.y, -PITCH_LIMIT, PITCH_LIMIT)
	else:
		_follow_yaw = wrapf(_follow_yaw - look_delta.x, -PI, PI)


func get_camera_transform() -> Transform3D:
	return Transform3D(Basis.from_euler(Vector3(pitch, yaw, 0.0)), global_position)


func _process(delta: float) -> void:
	# Real seconds, so it keeps moving while the game is paused.
	if move_input.length_squared() > 0.0 or absf(rise_input) > 0.0:
		mode = Mode.FREE
	match mode:
		Mode.FREE:
			_fly(delta)
		_:
			_follow(_follow_target())
	global_position = global_position.clamp(WORLD_MIN, WORLD_MAX)


func _fly(delta: float) -> void:
	var view := Basis.from_euler(Vector3(pitch, yaw, 0.0))
	var direction := view * Vector3(move_input.x, 0.0, -move_input.y)
	direction.y += rise_input
	global_position += direction.limit_length(1.0) * (FAST_SPEED if fast else SLOW_SPEED) * delta


func _follow(target: Node3D) -> void:
	if not is_instance_valid(target):
		mode = Mode.FREE
		return
	var center := target.global_position + Vector3(0.0, 1.0, 0.0)
	var back := Basis(Vector3.UP, _follow_yaw) * Vector3(0.0, 0.0, FOLLOW_DISTANCE)
	global_position = center + back + Vector3(0.0, FOLLOW_HEIGHT, 0.0)
	var to_target := center - global_position
	yaw = atan2(-to_target.x, -to_target.z)
	pitch = atan2(to_target.y, Vector2(to_target.x, to_target.z).length())


func _follow_target() -> Node3D:
	match mode:
		Mode.FOLLOW_STUDENT:
			return get_tree().get_first_node_in_group("student_player") as Node3D
		Mode.FOLLOW_STRETCHER:
			return get_tree().get_first_node_in_group("grabbable_stretcher") as Node3D
		Mode.FOLLOW_AMBULANCE:
			return get_tree().get_first_node_in_group("ambulance") as Node3D
	return null
