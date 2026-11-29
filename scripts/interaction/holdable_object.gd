extends RigidBody3D
class_name HoldableObject

## Any physical item the player can carry: bags, KOLE (and, as a base class, the patient).
##
## An item is always in exactly one of three states:
##   LOOSE  - a normal rigid body, falling and bouncing.
##   HELD   - frozen in the player's hands, with collisions off (pick_up / release).
##   STUCK  - frozen on the stretcher pad, following the stretcher (stick_to_surface).
##            Once the stretcher is loaded into the ambulance, stuck items become cargo:
##            children of the stretcher with collisions off (ride_as_cargo).
##   STOWED - on an ambulance shelf: a child of the ambulance, out of physics, so it rides
##            along exactly (stow_on_shelf / take_from_shelf; AmbulanceController decides
##            the slot).
## Frozen items are kinematic: they move only because this script moves them.
## See documentation/ARCHITECTURE.md.

## Name on the action button: TAKE RED BAG, STOW KOLE...
@export var display_name: String = "ITEM"
## Starts the scenario on an ambulance shelf (set in main.tscn).
@export var starts_stowed: bool = false
## Height of the item's collision box, so it can be set flat on the pad.
@export var pad_resting_height: float = 0.3
## Extra up/down adjustment on the pad, for items whose origin is not at their center.
@export var pad_resting_offset_y: float = 0.0

var is_held: bool = false
var is_stuck: bool = false
var stuck_to: RigidBody3D                 ## the stretcher while stuck, else null

var _saved_collision_layer: int           ## restored on release
var _saved_collision_mask: int
var _stuck_collision_mask: int            ## restored on unstick
var _stuck_local_transform: Transform3D   ## pose relative to the stretcher while stuck
var _riding_as_cargo: bool = false        ## in the ambulance: moved by its parent, not by code
var is_stowed: bool = false
var _home_parent: Node                    ## where the item lives when not stowed (the level)
var _stowed_collision_layer: int
var _stowed_collision_mask: int


# ======================================================================================
# Holding
# ======================================================================================

func pick_up(hold_transform: Transform3D) -> void:
	if is_held:
		return

	unstick_from_surface()  # must run before saving the mask, or the mask stays 0
	_saved_collision_layer = collision_layer
	_saved_collision_mask = collision_mask
	is_held = true
	freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
	freeze = true
	collision_layer = 0
	collision_mask = 0
	global_transform = hold_transform


## Called every physics tick by PickupInteractor while held.
func follow_hold_point(hold_transform: Transform3D) -> void:
	if is_held:
		global_transform = hold_transform


## Back to a loose rigid body, moving at inherited_velocity (a drop or a toss).
func release(hold_transform: Transform3D, inherited_velocity: Vector3) -> void:
	if not is_held:
		return

	global_transform = hold_transform
	collision_layer = _saved_collision_layer
	collision_mask = _saved_collision_mask
	is_held = false
	freeze = false
	sleeping = false
	linear_velocity = inherited_velocity
	angular_velocity = Vector3.ZERO


# ======================================================================================
# Sticking to the stretcher pad
# ======================================================================================

## Called by StretcherController when the item touches the pad. local_transform is where
## it should sit, relative to the stretcher. Collisions with the stretcher are turned off
## so the two never push each other; the item keeps its layer so it can still be aimed at.
func stick_to_surface(surface: RigidBody3D, local_transform: Transform3D) -> void:
	if is_held or is_stuck:
		return
	is_stuck = true
	stuck_to = surface
	_stuck_local_transform = local_transform
	_stuck_collision_mask = collision_mask
	collision_mask = 0
	add_collision_exception_with(surface)
	surface.add_collision_exception_with(self)
	freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
	freeze = true
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	_follow_stuck_surface()


func unstick_from_surface() -> void:
	if not is_stuck:
		return
	if is_instance_valid(stuck_to):
		remove_collision_exception_with(stuck_to)
		stuck_to.remove_collision_exception_with(self)
	stuck_to = null
	is_stuck = false
	collision_mask = _stuck_collision_mask
	if not is_held:
		freeze = false
		sleeping = false


# ======================================================================================
# Ambulance shelves (called by AmbulanceController)
# ======================================================================================

## Puts the item on a shelf: a child of the vehicle at local_transform, out of physics.
func stow_on_shelf(vehicle: Node3D, local_transform: Transform3D) -> void:
	if is_stowed or is_held:
		return
	unstick_from_surface()
	_home_parent = get_parent()
	_stowed_collision_layer = collision_layer
	_stowed_collision_mask = collision_mask
	is_stowed = true
	freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
	freeze = true
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	collision_layer = 0
	collision_mask = 0
	reparent(vehicle, false)
	transform = local_transform
	process_mode = Node.PROCESS_MODE_DISABLED


## Back into the level, still frozen, ready for pick_up() to take it in hand.
func take_from_shelf() -> void:
	if not is_stowed:
		return
	process_mode = Node.PROCESS_MODE_INHERIT
	var level := _home_parent if is_instance_valid(_home_parent) else get_tree().current_scene
	reparent(level, true)
	collision_layer = _stowed_collision_layer
	collision_mask = _stowed_collision_mask
	is_stowed = false


## Called when the stretcher is loaded into the ambulance. The item becomes a child of
## the stretcher so it moves exactly with the vehicle, and stops colliding so it can never
## push the ambulance from inside.
func ride_as_cargo(carrier: Node3D) -> void:
	if not is_stuck or _riding_as_cargo:
		return
	_riding_as_cargo = true
	set_deferred("collision_layer", 0)
	set_deferred("collision_mask", 0)
	reparent(carrier, true)


## Used by LOWER/RAISE to move stuck items with the deck.
func get_stuck_local_position_y() -> float:
	return _stuck_local_transform.origin.y


func set_stuck_local_position_y(value: float) -> void:
	if not is_stuck:
		return
	_stuck_local_transform.origin.y = value


func _physics_process(delta: float) -> void:
	if is_stuck and not _riding_as_cargo:
		_follow_stuck_surface(delta)


## Places the item on the stretcher. _physics_process runs before the physics step moves
## the stretcher, so the item aims for where the stretcher WILL be after this step;
## otherwise it would trail a few centimeters behind at speed.
func _follow_stuck_surface(delta: float = 0.0) -> void:
	if not is_instance_valid(stuck_to):
		unstick_from_surface()
		return

	var predicted_surface := stuck_to.global_transform
	predicted_surface.origin += stuck_to.linear_velocity * delta
	predicted_surface.basis = Basis(Vector3.UP, stuck_to.angular_velocity.y * delta) * predicted_surface.basis
	global_transform = predicted_surface * _stuck_local_transform
