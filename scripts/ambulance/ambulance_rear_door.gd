extends Node3D
class_name AmbulanceRearDoor

## One of the ambulance's two rear doors. This node is the hinge; the door panel and an
## aim area are its children. Each door is always in one of three states:
##   CLOSED_LATCHED - shut for transport (the only safe state for driving with cargo).
##   OPEN_LATCHED   - swung along the side, about 10° proud so the panel stays visible from behind.
##   SWINGING       - open but unlatched: it swings, damped, and the ambulance's motion
##                    pushes it about.
## Aim at the door and tap INTERACT to move to the next state:
##   CLOSED_LATCHED → (OPEN DOOR) → SWINGING → (LATCH DOOR OPEN) → OPEN_LATCHED
##   → (CLOSE DOOR) → CLOSED_LATCHED
## The ambulance checks is_secured_for_transport(); see AmbulanceController.
## Door panels have collision on layer 3, which the player can collide with but the
## stretcher cannot. Their aim area is on layer 2, like the mannequin's, for interaction.

enum DoorState { CLOSED_LATCHED, OPEN_LATCHED, SWINGING }

@export var is_left_door: bool = true
@export var door_label: String = "LEFT DOOR"

const OPEN_LATCHED_ANGLE: float = deg_to_rad(260.0)   ## about 10° proud of the side, visible from behind
const SWING_REST_ANGLE: float = deg_to_rad(120.0)     ## where a free door settles
const SWING_MIN_ANGLE: float = deg_to_rad(8.0)
const SWING_STIFFNESS: float = 3.0                     ## pull toward the rest angle
const SWING_DAMPING: float = 1.6
const MOTION_PUSH: float = 0.35                        ## how much vehicle motion swings it
const MOVE_TIME: float = 0.6                           ## s to close or latch open

var state: DoorState = DoorState.OPEN_LATCHED
var open_angle: float = OPEN_LATCHED_ANGLE              ## 0 = closed; outward is positive

var _swing_speed: float = 0.0                           ## rad/s while SWINGING
var _move_tween: Tween


func _ready() -> void:
	_apply_angle()


# ======================================================================================
# State
# ======================================================================================

func is_secured_for_transport() -> bool:
	return state == DoorState.CLOSED_LATCHED and not is_moving()


func is_latched_open() -> bool:
	return state == DoorState.OPEN_LATCHED and not is_moving()


func is_moving() -> bool:
	return is_instance_valid(_move_tween) and _move_tween.is_running()


## What INTERACT would do next, for the action button.
func get_action_label() -> String:
	match state:
		DoorState.CLOSED_LATCHED:
			return "OPEN %s" % door_label
		DoorState.SWINGING:
			return "LATCH %s OPEN" % door_label
		_:
			return "CLOSE %s" % door_label


## INTERACT: move to the next state. Ignored while the door is still moving.
func operate() -> void:
	if is_moving():
		return
	var action := get_action_label()
	match state:
		DoorState.CLOSED_LATCHED:
			unlatch_and_swing()
		DoorState.SWINGING:
			latch_open()
		_:
			close_and_latch()
	GameState.record_event("rear_door_operated", {"door": door_label, "action": action})
	Services.play_sound("latch", "[door latch]")


func unlatch_and_swing() -> void:
	_stop_move()
	state = DoorState.SWINGING
	_swing_speed = 2.6  # a push outward as it is opened


func latch_open(instant: bool = false) -> void:
	_move_to(OPEN_LATCHED_ANGLE, DoorState.OPEN_LATCHED, instant)


func close_and_latch(instant: bool = false) -> void:
	_move_to(0.0, DoorState.CLOSED_LATCHED, instant)


# ======================================================================================
# Motion
# ======================================================================================

## Called by the ambulance every physics tick with its acceleration along its own length
## (m/s², forward positive) and its turn rate (rad/s), so a free door swings readably.
func apply_vehicle_motion(forward_acceleration: float, turn_rate: float, delta: float) -> void:
	if state != DoorState.SWINGING or is_moving():
		return
	# Braking (negative forward acceleration) flings a free door open; speeding up shuts it.
	var push := -forward_acceleration * MOTION_PUSH
	push += (turn_rate if is_left_door else -turn_rate) * MOTION_PUSH * 2.0
	_swing_speed += (push - SWING_STIFFNESS * (open_angle - SWING_REST_ANGLE) - SWING_DAMPING * _swing_speed) * delta
	open_angle += _swing_speed * delta
	if open_angle < SWING_MIN_ANGLE or open_angle > OPEN_LATCHED_ANGLE:
		open_angle = clampf(open_angle, SWING_MIN_ANGLE, OPEN_LATCHED_ANGLE)
		_swing_speed *= -0.4  # bounce off the frame or the side, losing energy
	_apply_angle()


func _move_to(target_angle: float, final_state: DoorState, instant: bool) -> void:
	_stop_move()
	_swing_speed = 0.0
	if instant:
		open_angle = target_angle
		state = final_state
		_apply_angle()
		return
	_move_tween = create_tween()
	_move_tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_move_tween.tween_method(_set_open_angle, open_angle, target_angle, MOVE_TIME)
	_move_tween.finished.connect(func() -> void: state = final_state)


func _set_open_angle(angle: float) -> void:
	open_angle = angle
	_apply_angle()


func _stop_move() -> void:
	if is_moving():
		_move_tween.kill()


## The left door's panel runs along +X from its hinge and the right door's along -X, so
## opening outward turns them in opposite directions.
func _apply_angle() -> void:
	rotation.y = -open_angle if is_left_door else open_angle
