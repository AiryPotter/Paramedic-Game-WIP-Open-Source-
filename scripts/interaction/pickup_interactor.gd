extends Node
class_name PickupInteractor

## Queues touch-triggered pickup/release requests for the physics tick.

enum PendingRequest { NONE, INTERACT, TOSS, PUSH, HEIGHT_TOGGLE }

@export var bag_interaction_distance: float = 2.8
@export var stretcher_interaction_distance: float = 5.5
@export_range(0.5, 4.0, 0.1) var maximum_toss_speed: float = 2.8

var player: PlayerController
var player_camera: Camera3D
var hold_point: Node3D
var held_object: HoldableObject
var grabbed_stretcher: StretcherController
var _pending_request: PendingRequest = PendingRequest.NONE
var _aimed_collider: Object
var _aimed_distance: float = INF
var _training_patient: TrainingPatient
var _stretcher: StretcherController
var _ambulance: AmbulanceController


func _ready() -> void:
	player = get_parent() as PlayerController
	player_camera = player.get_node("Camera3D") as Camera3D
	hold_point = player_camera.get_node("HoldPoint") as Node3D
	_training_patient = get_tree().get_first_node_in_group("training_patient") as TrainingPatient
	_stretcher = get_tree().get_first_node_in_group("grabbable_stretcher") as StretcherController
	_ambulance = get_tree().get_first_node_in_group("ambulance") as AmbulanceController


func request_interaction() -> void:
	_pending_request = PendingRequest.INTERACT


func request_toss() -> void:
	if is_instance_valid(held_object):
		_pending_request = PendingRequest.TOSS


func request_push() -> void:
	if is_instance_valid(grabbed_stretcher):
		_pending_request = PendingRequest.PUSH


func can_change_stretcher_height() -> bool:
	return (
		is_instance_valid(grabbed_stretcher)
		and grabbed_stretcher.can_change_height()
	)


func get_stretcher_height_label() -> String:
	if is_instance_valid(grabbed_stretcher):
		return grabbed_stretcher.get_height_action_label()
	return "LOWER"


func request_height_toggle() -> void:
	if is_instance_valid(grabbed_stretcher) and can_change_stretcher_height():
		_pending_request = PendingRequest.HEIGHT_TOGGLE


func can_push_stretcher() -> bool:
	return (
		is_instance_valid(grabbed_stretcher)
		and grabbed_stretcher.can_push_from_operator(player)
	)


func get_push_label() -> String:
	if is_instance_valid(grabbed_stretcher) and grabbed_stretcher.is_lowered:
		return "RAISE TO MOVE"
	return "PUSH" if can_push_stretcher() else "FACE ALONG TO PUSH"


func has_held_object() -> bool:
	return is_instance_valid(held_object)


func is_stretcher_grabbed() -> bool:
	return is_instance_valid(grabbed_stretcher)


func look_control_moves() -> bool:
	# Keep the right-side pad available for camera orbit while operating the stretcher.
	return false


func get_front_lock_label() -> String:
	if is_instance_valid(grabbed_stretcher):
		return grabbed_stretcher.get_front_lock_label()
	return "FRONT: FREE"


func get_rear_lock_label() -> String:
	if is_instance_valid(grabbed_stretcher):
		return grabbed_stretcher.get_rear_lock_label()
	return "REAR: FREE"


func toggle_front_caster_lock() -> void:
	if is_instance_valid(grabbed_stretcher):
		grabbed_stretcher.toggle_front_caster_lock()


func toggle_rear_caster_lock() -> void:
	if is_instance_valid(grabbed_stretcher):
		grabbed_stretcher.toggle_rear_caster_lock()


func get_action_label() -> String:
	if is_instance_valid(_ambulance) and _ambulance.is_driver(player):
		return "EXIT AMBULANCE" if _ambulance.can_exit_vehicle(player) else "STOP TO EXIT"
	if is_instance_valid(held_object):
		return "DROP ITEM"
	if is_instance_valid(grabbed_stretcher):
		if _is_near_ambulance_loading_zone():
			var load_action := _ambulance.get_load_action_label(grabbed_stretcher)
			return load_action if not load_action.is_empty() else "CHECK LOAD SETUP"
		return "RELEASE STRETCHER"
	if is_instance_valid(_ambulance) and _ambulance.can_enter(player):
		return "ENTER AMBULANCE"
	var patient := _get_aimed_patient()
	if is_instance_valid(patient):
		if _aimed_distance > bag_interaction_distance:
			return "APPROACH PATIENT"
		if patient.is_loaded:
			return "PATIENT SECURED"
		if not patient.assessment_started:
			return "ASSESS PATIENT"
		return patient.get_transfer_hint(_stretcher)
	return "INTERACT"


func get_status_text() -> String:
	if is_instance_valid(_ambulance) and _ambulance.is_driver(player):
		return _ambulance.get_drive_status()
	if is_instance_valid(_ambulance) and _ambulance.arrived_at_hospital:
		return "Hospital arrival complete. Mission complete."
	if is_instance_valid(_training_patient) and _training_patient.is_loading_to_stretcher:
		return "Transferring the mannequin onto the stretcher..."
	if is_instance_valid(_stretcher) and _stretcher.is_being_loaded:
		return "Loading the stretcher into the ambulance..."
	if is_instance_valid(_stretcher) and _stretcher.is_loaded_in_ambulance:
		return "Stretcher secured. Drive the ambulance to the hospital bay."
	if is_instance_valid(grabbed_stretcher) and is_instance_valid(_ambulance):
		var loading_hint := _ambulance.get_loading_hint(grabbed_stretcher)
		if not loading_hint.is_empty():
			return "Ambulance loading: %s" % loading_hint
	if is_instance_valid(_training_patient) and _training_patient.is_loaded:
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


func _physics_process(_delta: float) -> void:
	_refresh_aim_target()
	if is_instance_valid(held_object):
		held_object.follow_hold_point(hold_point.global_transform)

	var request := _pending_request
	_pending_request = PendingRequest.NONE
	match request:
		PendingRequest.HEIGHT_TOGGLE:
			if is_instance_valid(grabbed_stretcher):
				grabbed_stretcher.toggle_height()
			return
		PendingRequest.PUSH:
			_push_stretcher()
			return
		PendingRequest.TOSS:
			if is_instance_valid(held_object):
				_toss_held_object()
			return
		PendingRequest.INTERACT:
			pass
		PendingRequest.NONE:
			return

	if is_instance_valid(held_object):
		_release_held_object()
	elif is_instance_valid(grabbed_stretcher):
		if _is_near_ambulance_loading_zone():
			_try_load_stretcher()
			return
		grabbed_stretcher.release(player)
		grabbed_stretcher = null
	elif is_instance_valid(_ambulance) and _ambulance.is_driver(player):
		_ambulance.exit_vehicle(player)
	elif is_instance_valid(_ambulance) and _ambulance.can_enter(player):
		_ambulance.enter_vehicle(player)
	else:
		_try_pick_up_object()


func _refresh_aim_target() -> void:
	_aimed_collider = null
	_aimed_distance = INF
	var origin := player_camera.global_position
	var forward := -player_camera.global_basis.z
	var query := PhysicsRayQueryParameters3D.create(
		origin,
		origin + forward * stretcher_interaction_distance,
		player.collision_mask | 2,
		[player.get_rid()]
	)
	query.collide_with_areas = true
	var hit := player.get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return
	_aimed_collider = hit.get("collider")
	_aimed_distance = origin.distance_to(hit.get("position"))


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
		if _aimed_distance > bag_interaction_distance:
			return
		if not patient.assessment_started:
			patient.assess_patient()
			return
		patient.transfer_to_stretcher(_stretcher)
		return

	var collider: Object = _aimed_collider
	if collider is HoldableObject:
		if _aimed_distance <= bag_interaction_distance:
			held_object = collider as HoldableObject
			if is_instance_valid(_ambulance) and _ambulance.is_ancestor_of(held_object):
				held_object.reparent(_ambulance.get_parent(), true)
			held_object.pick_up(hold_point.global_transform)
	elif collider is StretcherController:
		var stretcher := collider as StretcherController
		if _aimed_distance <= stretcher_interaction_distance and stretcher.grab(player):
			grabbed_stretcher = stretcher


func _is_near_ambulance_loading_zone() -> bool:
	return (
		is_instance_valid(grabbed_stretcher)
		and is_instance_valid(_ambulance)
		and _ambulance.is_near_loading_zone(grabbed_stretcher)
	)


func _try_load_stretcher() -> bool:
	if not is_instance_valid(grabbed_stretcher) or not is_instance_valid(_ambulance):
		return false
	if _ambulance.get_load_action_label(grabbed_stretcher).is_empty():
		return false
	var stretcher_to_load := grabbed_stretcher
	if not _ambulance.load_stretcher(stretcher_to_load):
		return false
	grabbed_stretcher = null
	return true


func _push_stretcher() -> void:
	if not is_instance_valid(grabbed_stretcher):
		grabbed_stretcher = null
		return
	if not can_push_stretcher():
		return

	var stretcher_to_push := grabbed_stretcher
	grabbed_stretcher = null
	stretcher_to_push.push_from_operator(player)


func _release_held_object() -> void:
	if not is_instance_valid(held_object):
		held_object = null
		return

	held_object.release(hold_point.global_transform, player.velocity * 0.25)
	held_object = null


func _toss_held_object() -> void:
	var forward := -player_camera.global_basis.z
	forward.y = 0.0
	forward = forward.normalized()
	var toss_velocity := (forward + Vector3.UP * 0.35).normalized() * maximum_toss_speed
	held_object.release(hold_point.global_transform, toss_velocity)
	held_object = null
