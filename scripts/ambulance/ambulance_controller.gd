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
## See documentation/ARCHITECTURE.md, section 8.

const LOAD_ALIGNMENT_ANGLE: float = 0.35         ## rad; stretcher pointing at the rear

@onready var _cargo_pose: Marker3D = $CargoPose
@onready var _load_zone: Area3D = $LoadZone
@onready var _loading_ramp: Node3D = $Body/LoadingRamp

var arrived_at_hospital: bool = false            ## set by the drive world's hospital bay

var _is_loading: bool = false
var _loaded_stretcher: StretcherController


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
# Driving: ambulance-specific parts (the rest is in DrivableVehicle)
# ======================================================================================

func can_start_driving() -> bool:
	return super.can_start_driving() and not _is_loading


func _on_driving_started() -> void:
	_loading_ramp.visible = false  # stowed for the road


func _on_driving_stopped() -> void:
	_loading_ramp.visible = true


func get_drive_hint() -> String:
	if arrived_at_hospital:
		return "Mission complete. Tap EXIT AMBULANCE."
	if not has_loaded_stretcher():
		return "The stretcher is not loaded yet. Drive back to the training lot."
	return "Follow the road north to the hospital bay and stop inside the yellow box."
