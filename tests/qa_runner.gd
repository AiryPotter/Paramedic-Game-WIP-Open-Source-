extends Node3D

## Device-runnable smoke tests for the current training prototype.
## Open res://tests/qa_runner.tscn and run it from Xogot.

const MAIN_SCENE_PATH := "res://scenes/main/main.tscn"
const MAX_TRANSITION_FRAMES := 90
const TOUCH_ID_FOR_TEST := 71

var _main: Node3D
var _player: CharacterBody3D
var _stretcher: RigidBody3D
var _patient: RigidBody3D
var _bag: RigidBody3D
var _kole: RigidBody3D
var _ambulance: Node3D
var _interactor: Node
var _mobile_controls: Control
var _camera: Camera3D
var _results: Array[String] = []
var _passes: int = 0
var _failures: int = 0
var _running: bool = false
var _summary_label: Label
var _results_label: Label
var _run_button: Button


func _ready() -> void:
	_build_report_ui()
	await get_tree().process_frame
	await _run_suite()


func _build_report_ui() -> void:
	var canvas := CanvasLayer.new()
	canvas.name = "QAReportLayer"
	canvas.layer = 100
	add_child(canvas)

	var blocker := ColorRect.new()
	blocker.name = "InputBlocker"
	blocker.color = Color(0.025, 0.045, 0.06, 0.52)
	blocker.mouse_filter = Control.MOUSE_FILTER_STOP
	blocker.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	canvas.add_child(blocker)

	var panel := PanelContainer.new()
	panel.name = "ReportPanel"
	panel.anchor_left = 0.04
	panel.anchor_top = 0.04
	panel.anchor_right = 0.96
	panel.anchor_bottom = 0.96
	panel.offset_left = 0.0
	panel.offset_top = 0.0
	panel.offset_right = 0.0
	panel.offset_bottom = 0.0
	blocker.add_child(panel)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	panel.add_child(column)

	var title := Label.new()
	title.text = "PARAMEDIC SIMULATOR — QA RUNNER"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 22)
	column.add_child(title)

	_summary_label = Label.new()
	_summary_label.text = "Preparing tests…"
	_summary_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_summary_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_summary_label)

	var results_scroll := ScrollContainer.new()
	results_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	results_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(results_scroll)

	_results_label = Label.new()
	_results_label.text = ""
	_results_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_results_label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_results_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_results_label.custom_minimum_size = Vector2(0.0, 260.0)
	results_scroll.add_child(_results_label)

	_run_button = Button.new()
	_run_button.text = "RUN AGAIN"
	_run_button.custom_minimum_size = Vector2(0.0, 56.0)
	_run_button.pressed.connect(_on_run_again_pressed)
	column.add_child(_run_button)


func _run_suite() -> void:
	if _running:
		return
	_running = true
	_run_button.disabled = true
	_results.clear()
	_passes = 0
	_failures = 0
	_summary_label.text = "Loading the main scene and running checks…"
	_results_label.text = ""

	if is_instance_valid(_main):
		_main.queue_free()
		_main = null
		await get_tree().process_frame

	var packed_scene := load(MAIN_SCENE_PATH) as PackedScene
	if packed_scene == null:
		_record("Main scene can be loaded", false, MAIN_SCENE_PATH + " did not load.")
		await _finish_suite()
		return

	_main = packed_scene.instantiate() as Node3D
	if _main == null:
		_record("Main scene root", false, "Expected a Node3D main-scene root.")
		await _finish_suite()
		return
	add_child(_main)
	await get_tree().process_frame
	await get_tree().physics_frame

	_resolve_main_nodes()
	var required_nodes_ok := (
		is_instance_valid(_player)
		and is_instance_valid(_stretcher)
		and is_instance_valid(_patient)
		and is_instance_valid(_bag)
		and is_instance_valid(_kole)
		and is_instance_valid(_ambulance)
		and is_instance_valid(_interactor)
		and is_instance_valid(_mobile_controls)
		and is_instance_valid(_camera)
	)
	_record(
		"Main-scene setup",
		required_nodes_ok,
		"Player, camera, interactor, controls, stretcher, patient, ambulance, bags, and KOLE are present."
	)
	if not required_nodes_ok:
		await _finish_suite()
		return

	_mobile_controls.set_process_input(false)
	var missing := Services.missing_autoloads()
	_record(
		"Required autoloads are registered (GameState, ScreenFade, AudioManager, Session)",
		missing.is_empty(),
		"Missing in Project Settings → Autoload: %s" % ", ".join(missing) if not missing.is_empty() else ""
	)
	await _test_equipment_starts_on_shelves()
	_test_camera_and_world()
	_test_joystick_layout_controls()
	_test_stretcher_collision_structure()
	await _test_patient_ray_target()
	_test_touch_id_reuse()
	await _test_kole_impacts()
	await _test_stretcher_patient_and_pad()
	await _test_bumps_with_caster_locks()
	await _test_push_button()
	await _test_ambulance_loading()
	await _test_ambulance_rear_entry()
	await _test_ambulance_driving()
	await _test_cargo_security()
	await _test_shelf_stow_and_take()
	_test_ambulance_details()
	await _test_avatar_and_third_person()
	await _test_car_and_truck_driving()
	_test_town_map()
	_test_street_details()
	await _test_speeding_and_collision_logged()
	_test_debrief_scoring()
	await _test_polish_settings_sound_tips()
	_test_merged_meshes()
	await _test_instructor_view()
	await _test_siren_and_traffic()
	# The hospital interior is its own scene: unload the training lot first (keep last).
	_main.queue_free()
	_main = null
	await get_tree().process_frame
	await _test_stretcher_impact_logged()
	await _test_hospital_handover()

	_results.append("MANUAL: Real multitouch, app-switch recovery, visual feel, and Xogot-level black-screen behavior still need an iPad check.")
	await _finish_suite()


func _resolve_main_nodes() -> void:
	_player = _main.get_node_or_null("Player") as CharacterBody3D
	_stretcher = _main.get_node_or_null("Stretcher") as RigidBody3D
	_patient = _main.get_node_or_null("TrainingPatient") as RigidBody3D
	_bag = _main.find_child("PrimaryBag", true, false) as RigidBody3D  # may be on an ambulance shelf
	_kole = _main.find_child("KOLEDefibrillator", true, false) as RigidBody3D
	_ambulance = _main.get_node_or_null("Ambulance") as Node3D
	if is_instance_valid(_player):
		_interactor = _player.get_node_or_null("Interactor")
		_camera = _player.get_node_or_null("Camera3D") as Camera3D
	_mobile_controls = _main.get_node_or_null("MobileControlsLayer/MobileControls") as Control


func _test_camera_and_world() -> void:
	var environment_node := _main.get_node_or_null("WorldEnvironment") as WorldEnvironment
	_record(
		"Active camera and environment",
		_camera.current and environment_node != null and environment_node.environment != null,
		"Checks engine setup; it cannot detect an Xogot host-rendering failure."
	)


func _test_joystick_layout_controls() -> void:
	var layout_editor := _mobile_controls.get_node_or_null("PauseMenu/ControlLayoutEditor") as Control
	var move_center: Vector2 = _mobile_controls.call("_joystick_center")
	var look_center: Vector2 = _mobile_controls.call("_look_joystick_center")
	var expected_move_center := GameState.move_joystick_position * _mobile_controls.size
	var expected_look_center := GameState.look_joystick_position * _mobile_controls.size
	_record(
		"Touch sticks use saved adjustable positions",
		move_center.is_equal_approx(expected_move_center)
			and look_center.is_equal_approx(expected_look_center)
			and move_center.x < _mobile_controls.size.x * 0.5
			and look_center.x > _mobile_controls.size.x * 0.5,
		"The move stick remains left and the look stick right."
	)
	_record(
		"Settings include the touch-layout editor",
		layout_editor != null and layout_editor.has_method("begin_edit") and not layout_editor.visible,
		""
	)
	if layout_editor == null or not layout_editor.has_method("begin_edit"):
		_record("Touch editor has visible save and resume actions", false, "Editor or its begin_edit method is missing.")
		return

	layout_editor.call("begin_edit", true)
	var save_button := layout_editor.get_node_or_null("Actions/SaveActions/SaveButton") as Button
	var save_resume_button := layout_editor.get_node_or_null("Actions/SaveActions/SaveResumeButton") as Button
	var save_and_resume_available := (
		layout_editor.visible
		and is_instance_valid(save_button)
		and save_button.visible
		and is_instance_valid(save_resume_button)
		and save_resume_button.visible
	)
	layout_editor.call("begin_edit", false)
	var main_menu_save_available := (
		layout_editor.visible
		and is_instance_valid(save_button)
		and save_button.visible
		and is_instance_valid(save_resume_button)
		and not save_resume_button.visible
	)
	layout_editor.visible = false
	_record(
		"Touch editor has visible save and resume actions",
		save_and_resume_available and main_menu_save_available,
		"Pause settings expose SAVE & RESUME; the main menu retains SAVE."
	)


func _test_stretcher_collision_structure() -> void:
	_record(
		"Interaction reaches match approved values",
		is_equal_approx(float(_interactor.get("stretcher_interaction_distance")), 5.5)
			and is_equal_approx(float(_interactor.get("bag_interaction_distance")), 2.8),
		"Stretcher 5.5 m; equipment/patient 2.8 m."
	)
	var collision_shapes: Array[CollisionShape3D] = []
	_collect_collision_shapes(_stretcher, collision_shapes)
	var direct_parents_valid := not collision_shapes.is_empty()
	for shape in collision_shapes:
		if not (shape.get_parent() is CollisionObject3D):
			direct_parents_valid = false
	_record(
		"Stretcher collision shapes are direct children of collision bodies",
		direct_parents_valid,
		"Found %d collision shapes." % collision_shapes.size()
	)

	var ray_from := _stretcher.to_global(Vector3(0.0, 1.15, 0.0))
	var ray_to := _stretcher.to_global(Vector3(0.0, 0.5, 0.0))
	var query := PhysicsRayQueryParameters3D.create(
		ray_from, ray_to, _stretcher.collision_layer, [_player.get_rid()]
	)
	var hit := _stretcher.get_world_3d().direct_space_state.intersect_ray(query)
	_record(
		"Deck collider blocks a ray through its center",
		hit.get("collider") == _stretcher,
		"A ray through the deck must hit the stretcher body."
	)


func _collect_collision_shapes(node: Node, output: Array[CollisionShape3D]) -> void:
	for child in node.get_children():
		if child is CollisionShape3D:
			output.append(child as CollisionShape3D)
		_collect_collision_shapes(child, output)


func _test_patient_ray_target() -> void:
	var saved_player_transform := _player.global_transform
	var saved_camera_transform := _camera.global_transform
	_player.velocity = Vector3.ZERO
	_player.call("set_movement_input", Vector2.ZERO)
	_player.call("set_look_movement_input", Vector2.ZERO)
	_player.global_position = _patient.global_position + Vector3(0.0, 0.0, 1.8)
	_camera.look_at(_patient.global_position + Vector3(0.0, 0.3, 0.0), Vector3.UP)
	await get_tree().physics_frame
	_interactor.call("_refresh_aim_target")
	var aimed_patient: Node = _interactor.call("_get_aimed_patient") as Node
	_record(
		"Patient Area3D aim resolves to patient",
		aimed_patient == _patient,
		"The ray can hit the interaction area and find its grouped parent."
	)
	await get_tree().process_frame
	var aimed_distance := float(_interactor.get("_aimed_distance"))
	var action_distance := float(_interactor.get("bag_interaction_distance"))
	var expected_action := "APPROACH PATIENT" if aimed_distance > action_distance else "ASSESS PATIENT"
	var interaction_button := _mobile_controls.get_node_or_null("InteractionButton") as Button
	_record(
		"Patient target updates mobile action label",
		aimed_patient == _patient
			and str(_interactor.call("get_action_label")) == expected_action
			and interaction_button != null
			and interaction_button.text == expected_action,
		"Action: %s." % expected_action
	)
	_patient.call("assess_patient")
	await get_tree().process_frame
	_record(
		"Assessment prompts the user to lower the stretcher",
		interaction_button != null
			and str(_interactor.call("get_action_label")) == "LOWER STRETCHER"
			and interaction_button.text == "LOWER STRETCHER",
		"Patient pickup and toss are intentionally unavailable."
	)
	_patient.set("assessment_started", false)
	_player.global_transform = saved_player_transform
	_camera.global_transform = saved_camera_transform
	_player.velocity = Vector3.ZERO
	await get_tree().physics_frame


func _test_touch_id_reuse() -> void:
	# The joystick can be moved in settings, so ask the UI where it is.
	var joystick_center: Vector2 = _mobile_controls.call("_joystick_center")
	var first_touch := InputEventScreenTouch.new()
	first_touch.index = TOUCH_ID_FOR_TEST
	first_touch.pressed = true
	first_touch.position = joystick_center + Vector2(0.0, -36.0)
	_mobile_controls.call("_handle_touch", first_touch)

	var reuse_touch := InputEventScreenTouch.new()
	reuse_touch.index = TOUCH_ID_FOR_TEST
	reuse_touch.pressed = true
	reuse_touch.position = joystick_center + Vector2(36.0, 0.0)
	_mobile_controls.call("_handle_touch", reuse_touch)

	var reused_id := int(_mobile_controls.get("joystick_touch_id")) == TOUCH_ID_FOR_TEST
	var movement: Vector2 = _player.get("movement_input")
	_record(
		"Reused touch ID updates joystick",
		reused_id and movement.x > 0.1 and absf(movement.y) < 0.1,
		"Synthetic touch events exercise the UI handler, not the physical iPad digitizer."
	)

	var second_finger := InputEventScreenTouch.new()
	second_finger.index = TOUCH_ID_FOR_TEST + 1
	second_finger.pressed = true
	second_finger.position = joystick_center + Vector2(-30.0, 0.0)
	_mobile_controls.call("_handle_touch", second_finger)
	_record(
		"Second touch does not steal joystick",
		int(_mobile_controls.get("joystick_touch_id")) == TOUCH_ID_FOR_TEST,
		"The original joystick finger remains assigned."
	)

	_mobile_controls.call("_release_touch", TOUCH_ID_FOR_TEST + 1)
	_mobile_controls.call("_release_touch", TOUCH_ID_FOR_TEST)
	var released_movement: Vector2 = _player.get("movement_input")
	_record(
		"Joystick release clears movement",
		int(_mobile_controls.get("joystick_touch_id")) == -1 and released_movement == Vector2.ZERO,
		""
	)

	_mobile_controls.call("_handle_touch", first_touch)
	_mobile_controls.notification(NOTIFICATION_APPLICATION_PAUSED)
	var paused_movement: Vector2 = _player.get("movement_input")
	_record(
		"Application-pause notification clears touch state",
		int(_mobile_controls.get("joystick_touch_id")) == -1 and paused_movement == Vector2.ZERO,
		"This exercises the handler directly; actual app switching remains a device check."
	)


func _test_kole_impacts() -> void:
	var cracked_screen := _kole.get_node_or_null("CrackedScreen") as Node3D
	if cracked_screen == null:
		_record("KOLE impact test setup", false, "CrackedScreen node was not found.")
		return

	_kole.freeze = false
	_kole.sleeping = false
	_kole.set("screen_cracked", false)
	_kole.set("_previous_velocity", Vector3.ZERO)
	cracked_screen.visible = false
	_kole.linear_velocity = Vector3.ZERO
	_kole.angular_velocity = Vector3.ZERO
	_kole.global_position = Vector3(2.0, 0.45, 2.7)
	await _wait_physics_frames(45)
	_record(
		"KOLE soft floor drop stays intact",
		not bool(_kole.get("screen_cracked")),
		""
	)

	_kole.global_position = Vector3(2.0, 2.0, 2.7)
	_kole.linear_velocity = Vector3.ZERO
	_kole.angular_velocity = Vector3.ZERO
	_kole.set("_previous_velocity", Vector3.ZERO)
	var hard_drop_cracked := await _wait_for_property_bool(
		_kole, "screen_cracked", true, MAX_TRANSITION_FRAMES
	)
	_record(
		"KOLE hard floor impact cracks on contact",
		hard_drop_cracked and cracked_screen.visible,
		""
	)

	_kole.set("screen_cracked", false)
	_kole.set("_previous_velocity", Vector3.ZERO)
	cracked_screen.visible = false
	_kole.freeze = false
	_kole.sleeping = false
	_kole.linear_velocity = Vector3.ZERO
	_kole.angular_velocity = Vector3.ZERO
	_kole.global_position = _stretcher.to_global(Vector3(0.0, 2.0, 0.0))
	var secured_on_pad := await _wait_for_property_bool(
		_kole, "is_stuck", true, MAX_TRANSITION_FRAMES
	)
	_record(
		"KOLE pad landing is cushioned and secures it",
		secured_on_pad and not bool(_kole.get("screen_cracked")),
		""
	)


func _test_stretcher_patient_and_pad() -> void:
	_stretcher.linear_velocity = Vector3.ZERO
	_stretcher.angular_velocity = Vector3.ZERO
	var grabbed := bool(_stretcher.call("grab", _player))
	_record("Stretcher grab succeeds", grabbed, "")
	if not grabbed:
		return
	_interactor.set("grabbed_stretcher", _stretcher)

	var entry_started := bool(_player.get("_camera_transitioning"))
	var yaw_before_transition_look := float(_player.get("_stretcher_camera_yaw"))
	_player.call("apply_look", Vector2(0.2, 0.1))
	_record(
		"LOOK is ignored during camera entry tween",
		entry_started and is_equal_approx(float(_player.get("_stretcher_camera_yaw")), yaw_before_transition_look),
		""
	)
	var entry_finished := await _wait_for_property_bool(
		_player, "_camera_transitioning", false, MAX_TRANSITION_FRAMES
	)
	_player.call("apply_look", Vector2(0.2, 0.0))
	_record(
		"Camera entry completes and orbit responds",
		entry_finished and not is_equal_approx(float(_player.get("_stretcher_camera_yaw")), yaw_before_transition_look),
		""
	)

	var operator_offset: Vector3 = _stretcher.get("operator_offset")
	var operator_forward: Vector3 = _stretcher.get("operator_forward_local")
	var player_forward_local := _stretcher.global_basis.inverse() * (-_player.global_basis.z)
	_record(
		"Operator facing aligns to selected handle",
		player_forward_local.is_equal_approx(operator_forward)
			and operator_forward.is_equal_approx(Vector3(-operator_offset.x, 0.0, -operator_offset.z).normalized()),
		""
	)

	_player.call("set_movement_input", Vector2(1.0, 0.0))
	await _wait_physics_frames(2)
	var swing_rate := _stretcher.angular_velocity.y
	var sideways_speed := _stretcher.linear_velocity.x
	_record(
		"Free end swings and slides from end operation",
		swing_rate > 0.01 and sideways_speed > 0.05,
		"Yaw %.3f rad/s; sideways speed %.2f m/s." % [swing_rate, sideways_speed]
	)
	_player.call("set_movement_input", Vector2.ZERO)
	_stretcher.linear_velocity = Vector3.ZERO
	_stretcher.angular_velocity = Vector3.ZERO

	await get_tree().process_frame
	var height_button := _mobile_controls.get_node_or_null("StretcherHeightButton") as Button
	_record(
		"LOWER control appears with correct action label",
		height_button != null
			and height_button.visible
			and not height_button.disabled
			and height_button.text == "LOWER",
		""
	)

	var original_bag_mask := _bag.collision_mask
	_bag.freeze = true
	_bag.linear_velocity = Vector3.ZERO
	_bag.angular_velocity = Vector3.ZERO
	_bag.global_position = _stretcher.to_global(Vector3(0.0, 1.3, 0.0))
	await _wait_physics_frames(8)
	_record(
		"Pad sensor does not catch equipment above the deck",
		not bool(_bag.get("is_stuck")),
		"The pad should secure equipment only on physical contact."
	)
	var bag_center_y := (
		float(_stretcher.call("get_pad_top_local_y"))
		+ float(_bag.get("pad_resting_height")) * 0.5
		+ float(_bag.get("pad_resting_offset_y"))
	)
	_bag.global_position = _stretcher.to_global(Vector3(0.8, bag_center_y, -0.5))
	await _wait_physics_frames(8)
	var bag_stuck: bool = bool(_bag.get("is_stuck")) and _bag.get("stuck_to") == _stretcher
	var bag_local_position := _stretcher.to_local(_bag.global_position)
	_record(
		"Pad sensor secures an overhanging bag",
		bag_stuck and bag_local_position.x > 0.5,
		"Uses a real physics overlap near the pad edge."
	)
	var bag_y_before_lower := bag_local_position.y
	var side_rail := _stretcher.get_node("SideRailLeft") as Node3D
	var crossbar := _stretcher.get_node("CrossbarFront") as Node3D
	var side_rail_frame_position := side_rail.position
	var crossbar_frame_position := crossbar.position

	_patient.global_position = _stretcher.to_global(Vector3(1.2, 0.0, 0.0))
	var patient_requires_assessment := str(_patient.call("get_transfer_hint", _stretcher)) == "ASSESS PATIENT"
	_patient.call("assess_patient")
	var patient_requires_lowering := str(_patient.call("get_transfer_hint", _stretcher)) == "LOWER STRETCHER"
	_record(
		"Transfer is gated by assessment and lowered deck",
		patient_requires_assessment and patient_requires_lowering,
		"The placeholder assessment contains no clinical data."
	)

	_stretcher.linear_velocity = Vector3(0.5, 0.0, 0.0)
	var height_blocked_while_moving := not bool(_stretcher.call("can_change_height"))
	_stretcher.linear_velocity = Vector3.ZERO
	_stretcher.angular_velocity = Vector3.ZERO
	_record(
		"Height transition is blocked while moving",
		height_blocked_while_moving,
		""
	)
	if height_button != null and not height_button.disabled:
		height_button.emit_signal("pressed")
	else:
		_interactor.call("request_height_toggle")
	await get_tree().physics_frame
	var lowered := await _wait_for_method_bool(
		_stretcher, "is_lowered_for_loading", true, MAX_TRANSITION_FRAMES
	)
	await get_tree().process_frame
	height_button = _mobile_controls.get_node_or_null("StretcherHeightButton") as Button
	_record(
		"Height action label changes to RAISE",
		height_button != null and height_button.visible and height_button.text == "RAISE",
		""
	)
	var pad_top := float(_stretcher.call("get_pad_top_local_y"))
	_record(
		"LOWER completes and pad height follows",
		lowered and absf(pad_top - 0.6) < 0.02,
		"Expected deck/pad top near 0.60 m."
	)
	_record(
		"Stretcher frame remains locked while deck lowers",
		(side_rail.position - side_rail_frame_position).length() < 0.001
			and (crossbar.position - crossbar_frame_position).length() < 0.001,
		"Only the deck assembly should move during height adjustment."
	)
	_record(
		"Lowered stretcher is locked until raised",
		lowered
			and bool(_stretcher.get("freeze"))
			and not bool(_stretcher.call("can_push_from_operator", _player)),
		""
	)

	if bag_stuck:
		var bag_y_lowered := _stretcher.to_local(_bag.global_position).y
		_record(
			"Secured bag follows deck lowering",
			absf(bag_y_lowered - (bag_y_before_lower - 0.22)) < 0.03,
			""
		)
	else:
		_record("Secured bag follows deck lowering", false, "Skipped because the pad did not secure the bag.")

	_patient.global_rotation = _stretcher.global_rotation
	_patient.global_position = _stretcher.to_global(Vector3(3.9, 0.0, 0.0))
	var side_clearance_hint := str(_patient.call("get_transfer_hint", _stretcher))
	_record(
		"TRANSFER permits 3.9 m side clearance",
		lowered and side_clearance_hint == "TRANSFER PATIENT",
		side_clearance_hint
	)
	_patient.global_position = _stretcher.to_global(Vector3(4.1, 0.0, 0.0))
	var side_unaligned_hint := str(_patient.call("get_transfer_hint", _stretcher))
	_record(
		"TRANSFER prompts to line up beyond 4.0 m sideways",
		lowered and side_unaligned_hint == "LINE UP STRETCHER",
		side_unaligned_hint
	)
	_patient.global_position = _stretcher.to_global(Vector3(0.0, 0.0, 0.9))
	var length_clearance_hint := str(_patient.call("get_transfer_hint", _stretcher))
	_record(
		"TRANSFER permits 0.9 m length clearance",
		lowered and length_clearance_hint == "TRANSFER PATIENT",
		length_clearance_hint
	)
	_patient.global_position = _stretcher.to_global(Vector3(0.0, 0.0, 1.1))
	var length_unaligned_hint := str(_patient.call("get_transfer_hint", _stretcher))
	_record(
		"TRANSFER prompts to line up beyond 1.0 m lengthwise",
		lowered and length_unaligned_hint == "LINE UP STRETCHER",
		length_unaligned_hint
	)
	_patient.global_position = _stretcher.to_global(Vector3(1.0, 0.0, 0.0))
	var aligned_hint := str(_patient.call("get_transfer_hint", _stretcher))
	_record(
		"Aligned lowered stretcher permits TRANSFER",
		lowered and aligned_hint == "TRANSFER PATIENT",
		aligned_hint
	)
	_record(
		"Patient is not a pickup or toss item",
		not (_patient is HoldableObject) and not _patient.is_in_group("pickupable"),
		"Patient movement uses the controlled TRANSFER interaction."
	)
	var stretcher_mass_before_transfer := _stretcher.mass
	_stretcher.call("release", _player)
	_interactor.set("grabbed_stretcher", null)
	await _wait_for_property_bool(_player, "_camera_transitioning", false, MAX_TRANSITION_FRAMES)
	_player.global_position = _patient.global_position + Vector3(0.0, 0.0, 1.8)
	_player.velocity = Vector3.ZERO
	_camera.look_at(_patient.global_position + Vector3(0.0, 0.3, 0.0), Vector3.UP)
	await get_tree().physics_frame
	_interactor.call("_refresh_aim_target")
	var aimed_transfer_patient: bool = _interactor.call("_get_aimed_patient") == _patient
	var transfer_action := str(_interactor.call("get_action_label"))
	var interaction_button := _mobile_controls.get_node_or_null("InteractionButton") as Button
	_record(
		"Aimed patient offers TRANSFER",
		aimed_transfer_patient and transfer_action == "TRANSFER PATIENT",
		transfer_action
	)
	if interaction_button != null:
		interaction_button.emit_signal("pressed")
	else:
		_interactor.call("request_interaction")
	var transfer_started := await _wait_for_property_bool(
		_patient, "is_loading_to_stretcher", true, MAX_TRANSITION_FRAMES
	)
	var transfer_finished := false
	if transfer_started:
		transfer_finished = await _wait_for_property_bool(
			_patient, "is_loading_to_stretcher", false, MAX_TRANSITION_FRAMES
		)
	await get_tree().process_frame
	var deck := _stretcher.get_node_or_null("DeckAssembly") as Node3D
	var patient_transferred := (
		transfer_started
		and transfer_finished
		and bool(_patient.get("is_loaded"))
		and deck != null
		and _patient.get_parent() == deck
	)
	_record(
		"TRANSFER animates mannequin onto deck",
		patient_transferred,
		"The mannequin moves only after the stretcher is lowered, stopped, and aligned."
	)
	_record(
		"Transferred patient mass is included in stretcher",
		is_equal_approx(_stretcher.mass, stretcher_mass_before_transfer + _patient.mass),
		""
	)
	var toss_button := _mobile_controls.get_node_or_null("TossButton") as Button
	_record(
		"TOSS stays hidden for mannequin transfer",
		toss_button != null and not toss_button.visible,
		"TOSS remains available for equipment only."
	)
	var status_label := _mobile_controls.get_node_or_null("StatusPanel/StatusText") as Label
	_record(
		"Mobile status reports secured mannequin",
		status_label != null and status_label.text.to_upper().contains("MANNEQUIN SECURED"),
		""
	)
	var patient_y_before_raise := _patient.global_position.y
	var hold_point := _player.get_node_or_null("Camera3D/HoldPoint") as Node3D
	var regrab_for_raise := bool(_stretcher.call("grab", _player))
	if regrab_for_raise:
		_interactor.set("grabbed_stretcher", _stretcher)
	await _wait_for_property_bool(_player, "_camera_transitioning", false, MAX_TRANSITION_FRAMES)

	await get_tree().process_frame
	height_button = _mobile_controls.get_node_or_null("StretcherHeightButton") as Button
	if height_button != null and not height_button.disabled:
		height_button.emit_signal("pressed")
	else:
		_interactor.call("request_height_toggle")
	await get_tree().physics_frame
	# is_lowered_for_loading() is already false while RAISE is still animating, so wait
	# for is_lowered itself, then let the last physics step move the patient.
	var raised := await _wait_for_property_bool(
		_stretcher, "is_lowered", false, MAX_TRANSITION_FRAMES
	)
	await _wait_physics_frames(2)
	var patient_y_after_raise := _patient.global_position.y
	_record(
		"RAISE carries transferred patient",
		raised
			and patient_transferred
			and regrab_for_raise
			and absf((patient_y_after_raise - patient_y_before_raise) - 0.22) < 0.04,
		""
	)
	if bag_stuck:
		var bag_y_raised := _stretcher.to_local(_bag.global_position).y
		_record(
			"Secured bag follows deck raising",
			absf(bag_y_raised - bag_y_before_lower) < 0.03,
			""
		)

	if hold_point != null:
		_bag.call("pick_up", hold_point.global_transform)
		_bag.call("release", hold_point.global_transform, Vector3.ZERO)
		_record(
			"Picking up secured bag restores collision mask",
			not bool(_bag.get("is_stuck")) and _bag.collision_mask == original_bag_mask,
			""
		)
	else:
		_record("Picking up secured bag restores collision mask", false, "HoldPoint was not found.")

	_stretcher.call("release", _player)
	_interactor.set("grabbed_stretcher", null)
	var exit_started := bool(_player.get("_camera_transitioning"))
	var saved_walk_pose := bool(_player.get("_walk_camera_saved"))
	var regrabbed := bool(_stretcher.call("grab", _player))
	if regrabbed:
		_interactor.set("grabbed_stretcher", _stretcher)
	var walk_pose_preserved := bool(_player.get("_walk_camera_saved"))
	var regrab_transition_finished := await _wait_for_property_bool(
		_player, "_camera_transitioning", false, MAX_TRANSITION_FRAMES
	)
	_record(
		"Quick camera re-grab preserves walk pose",
		exit_started and saved_walk_pose and regrabbed and walk_pose_preserved and regrab_transition_finished,
		""
	)
	_stretcher.call("release", _player)
	_interactor.set("grabbed_stretcher", null)
	await _wait_for_property_bool(_player, "_camera_transitioning", false, MAX_TRANSITION_FRAMES)


func _test_ambulance_loading() -> void:
	_stretcher.linear_velocity = Vector3.ZERO
	_stretcher.angular_velocity = Vector3.ZERO
	var load_position := _ambulance.to_global(Vector3(0.0, 0.0, 3.4))
	_stretcher.global_transform = Transform3D(_ambulance.global_basis, load_position)
	await _wait_physics_frames(2)
	_stretcher.linear_velocity = Vector3.ZERO
	_stretcher.angular_velocity = Vector3.ZERO
	_interactor.set("grabbed_stretcher", _stretcher)
	var doors: Array = _ambulance.call("get_rear_doors")
	doors[0].call("close_and_latch", true)
	var closed_hint := str(_ambulance.call("get_loading_hint", _stretcher))
	doors[0].call("latch_open", true)
	_record(
		"LOAD needs both rear doors latched open",
		closed_hint == "LATCH BOTH REAR DOORS OPEN FIRST",
		closed_hint
	)
	var load_action := str(_interactor.call("get_action_label"))
	_record("Aligned raised stretcher offers LOAD", load_action == "LOAD STRETCHER", load_action)
	var interaction_button := _mobile_controls.get_node_or_null("InteractionButton") as Button
	if interaction_button != null:
		interaction_button.emit_signal("pressed")
	else:
		_interactor.call("request_interaction")
	var loaded := await _wait_for_property_bool(
		_stretcher, "is_loaded_in_ambulance", true, MAX_TRANSITION_FRAMES
	)
	await get_tree().process_frame
	_record(
		"LOAD animates stretcher into ambulance",
		loaded and _stretcher.get_parent() == _ambulance,
		""
	)
	var status_label := _mobile_controls.get_node_or_null("StatusPanel/StatusText") as Label
	_record(
		"Loaded stretcher prompts to drive the ambulance",
		status_label != null and status_label.text.contains("DRIVE AMBULANCE"),
		""
	)


## Rear entry: closed doors block the player; opening them exposes a walkable ramp and bay.
func _test_ambulance_rear_entry() -> void:
	var ambulance := _ambulance as AmbulanceController
	var saved_player_transform := _player.global_transform
	var saved_camera_transform := _camera.global_transform
	var saved_grabbed_stretcher: Variant = _interactor.get("grabbed_stretcher")
	var saved_held_object: Variant = _interactor.get("held_object")
	var doors: Array = ambulance.call("get_rear_doors")
	# The load test leaves a synthetic stretcher reference; the walking test is unencumbered.
	_interactor.set("grabbed_stretcher", null)
	_interactor.set("held_object", null)

	# Start just behind the ramp, facing into the ambulance.
	_player.set("movement_input", Vector2.ZERO)
	_player.velocity = Vector3.ZERO
	_player.global_position = ambulance.to_global(Vector3(0.0, 0.0, 4.7))
	_player.global_position.y = 0.0
	_player.rotation.y = ambulance.global_rotation.y
	_camera.rotation = Vector3.ZERO
	await _wait_physics_frames(3)
	var doors_initially_open: bool = true
	for door in doors:
		doors_initially_open = doors_initially_open and bool(door.call("is_latched_open"))
	var jump_start_y: float = _player.global_position.y
	_player.call("request_jump")
	_player.call("set_movement_input", Vector2(0.0, -1.0))
	await _wait_physics_frames(12)
	var jump_height: float = _player.global_position.y - jump_start_y
	_record(
		"Jump clears the raised cargo-floor step",
		jump_height >= 0.35,
		"Jump reached %.2f m; expected at least the 0.35 m floor rise." % jump_height
	)
	await _wait_physics_frames(63)
	_player.call("set_movement_input", Vector2.ZERO)
	await _wait_physics_frames(3)
	var direct_entry_z: float = ambulance.to_local(_player.global_position).z
	var direct_entry: bool = ambulance.is_player_in_cargo_bay() and direct_entry_z < 1.9
	_record(
		"Jump into the parked ambulance without moving it or cycling its doors",
		doors_initially_open and direct_entry,
		"Doors initially open=%s; bay sensor=%s; local z=%.2f." % [doors_initially_open, ambulance.is_player_in_cargo_bay(), direct_entry_z]
	)
	_player.call("set_movement_input", Vector2(0.0, 1.0))
	await _wait_physics_frames(75)
	_player.call("set_movement_input", Vector2.ZERO)
	await _wait_physics_frames(3)
	_player.velocity = Vector3.ZERO
	_player.global_position = ambulance.to_global(Vector3(0.0, 0.0, 4.7))
	_player.global_position.y = 0.0
	for door in doors:
		door.call("close_and_latch", true)
	await _wait_physics_frames(3)
	_player.call("set_movement_input", Vector2(0.0, -1.0))
	await _wait_physics_frames(75)
	_player.call("set_movement_input", Vector2.ZERO)
	await _wait_physics_frames(2)
	var closed_door_local_z: float = ambulance.to_local(_player.global_position).z
	_record(
		"Closed rear doors physically block walk-in",
		closed_door_local_z > 2.5,
		"Player stopped at local z %.2f; the door panel must block the opening." % closed_door_local_z
	)

	for door in doors:
		door.call("latch_open", true)
	_player.global_position = ambulance.to_global(Vector3(0.0, 0.0, 4.7))
	_player.global_position.y = 0.0
	_player.velocity = Vector3.ZERO
	await _wait_physics_frames(3)
	_player.call("set_movement_input", Vector2(0.0, -1.0))
	await _wait_physics_frames(75)
	_player.call("set_movement_input", Vector2.ZERO)
	await _wait_physics_frames(3)
	var inside_local_z: float = ambulance.to_local(_player.global_position).z
	var entered_from_rear := ambulance.is_player_in_cargo_bay() and inside_local_z < 1.9
	_record(
		"Open rear doors and collision-supported ramp allow walk-in",
		entered_from_rear,
		"Cargo-bay sensor=%s; ambulance-local z=%.2f." % [ambulance.is_player_in_cargo_bay(), inside_local_z]
	)
	_record(
		"Player cannot start driving from inside the cargo bay",
		not ambulance.can_start_driving(),
		"The player must leave through the rear and enter at the driver's side."
	)

	# Face the rear doors and make sure the interaction offers a warning, not CLOSE.
	_player.rotation.y = ambulance.global_rotation.y + PI
	_camera.rotation = Vector3.ZERO
	await _wait_physics_frames(3)
	var rear_door_hint: String = str(_interactor.call("get_action_label"))
	_interactor.call("_try_pick_up_object")
	await _wait_physics_frames(2)
	var doors_still_open: bool = true
	for door in doors:
		doors_still_open = doors_still_open and bool(door.call("is_latched_open"))
	_record(
		"Rear doors cannot close on a player inside",
		rear_door_hint == "EXIT AMBULANCE FIRST" and doors_still_open,
		"Hint='%s'; doors remain latched open=%s." % [rear_door_hint, doors_still_open]
	)

	_player.rotation.y = ambulance.global_rotation.y
	_player.call("set_movement_input", Vector2(0.0, 1.0))
	await _wait_physics_frames(75)
	_player.call("set_movement_input", Vector2.ZERO)
	await _wait_physics_frames(3)
	var outside_local_z: float = ambulance.to_local(_player.global_position).z
	_record(
		"Rear ramp supports walking back out",
		not ambulance.is_player_in_cargo_bay() and outside_local_z > 2.2,
		"Cargo-bay sensor=%s; ambulance-local z=%.2f." % [ambulance.is_player_in_cargo_bay(), outside_local_z]
	)

	# Restore the pre-test state so the rest of the QA suite remains independent.
	_player.call("set_movement_input", Vector2.ZERO)
	_player.velocity = Vector3.ZERO
	_player.global_transform = saved_player_transform
	_camera.global_transform = saved_camera_transform
	_interactor.set("grabbed_stretcher", saved_grabbed_stretcher)
	_interactor.set("held_object", saved_held_object)
	for door in doors:
		door.call("latch_open", true)
	await _wait_physics_frames(3)


## Bug BUG-2026-11-28-001 (ACCELERATE gave no motion on iPad): the full path from a finger
## on the joystick, through the player, to the ambulance's wheels, the chase camera and
## the cargo. Uses synthetic touches on the real UI handler.
func _test_ambulance_driving() -> void:
	var ambulance := _ambulance as VehicleBody3D
	for door in ambulance.call("get_rear_doors"):
		door.call("close_and_latch", true)
	# Stand outside the driver's door, facing the cab, and aim at it.
	var door_spot := ambulance.to_global(Vector3(-3.0, 0.0, -3.4))
	door_spot.y = 0.05
	_player.global_position = door_spot
	_player.velocity = Vector3.ZERO
	_player.rotation = Vector3(0.0, ambulance.global_rotation.y - PI * 0.5, 0.0)
	_camera.rotation = Vector3.ZERO
	await _wait_physics_frames(3)
	await get_tree().process_frame
	var drive_label := str(_interactor.call("get_action_label"))
	_record("Aiming at the ambulance offers DRIVE", drive_label == "DRIVE AMBULANCE", drive_label)

	var interaction_button := _mobile_controls.get_node_or_null("InteractionButton") as Button
	interaction_button.emit_signal("pressed")
	await _wait_physics_frames(2)
	await get_tree().process_frame
	var chase_camera := ambulance.get_node("DriveCamera") as Camera3D
	_record(
		"DRIVE puts the player in the driver's seat",
		bool(_player.call("is_driving")) and chase_camera.current and _player.collision_layer == 0,
		"Chase camera active; the player no longer collides."
	)

	var cargo_offset := ambulance.global_transform.affine_inverse() * _stretcher.global_position
	var start_position := ambulance.global_position
	var start_yaw := ambulance.global_rotation.y
	var heading := -ambulance.global_basis.z

	# A finger on the joystick, pushed fully up: accelerate.
	var joystick_center: Vector2 = _mobile_controls.call("_joystick_center")
	var finger := InputEventScreenTouch.new()
	finger.index = TOUCH_ID_FOR_TEST
	finger.pressed = true
	finger.position = joystick_center
	_mobile_controls.call("_handle_touch", finger)
	_drag_joystick(joystick_center + Vector2(0.0, -80.0))
	await _wait_physics_frames(120)
	var travelled := (ambulance.global_position - start_position).dot(heading)
	var speed_kmh := float(ambulance.call("get_speed_kmh"))
	_record(
		"Joystick up drives the ambulance forward",
		travelled > 3.0 and speed_kmh > 10.0,
		"%.1f m in 2 s, %.0f km/h." % [travelled, speed_kmh]
	)
	var status_label := _mobile_controls.get_node_or_null("StatusPanel/StatusText") as Label
	await get_tree().process_frame
	_record(
		"Driving status shows the real speed",
		status_label != null and status_label.text.contains("DRIVING · %d km/h" % roundi(absf(float(ambulance.call("get_speed_kmh"))))),
		status_label.text.get_slice("\n", 1) if status_label != null else ""
	)
	var cargo_drift := (ambulance.global_transform.affine_inverse() * _stretcher.global_position).distance_to(cargo_offset)
	_record(
		"Loaded stretcher and mannequin ride with the ambulance",
		cargo_drift < 0.02 and _stretcher.get_parent() == ambulance and _patient.get_parent() == _stretcher.get_node("DeckAssembly"),
		"Cargo moved %.3f m relative to the ambulance." % cargo_drift
	)
	var chase_distance := chase_camera.global_position.distance_to(ambulance.global_position)
	_record("Chase camera follows the ambulance", chase_distance < 16.0, "%.1f m away." % chase_distance)

	# Joystick up and right: steer right while moving.
	_drag_joystick(joystick_center + Vector2(60.0, -50.0))
	await _wait_physics_frames(60)
	var yaw_change := wrapf(ambulance.global_rotation.y - start_yaw, -PI, PI)
	_record("Joystick right steers right", yaw_change < -0.05, "Yaw change %.2f rad." % yaw_change)

	# Joystick back: brake to a stop, then reverse after a short hold.
	_drag_joystick(joystick_center + Vector2(0.0, 80.0))
	var stopped := await _wait_for_method_bool(ambulance, "is_stopped", true, 360)
	_record("Joystick back brakes to a stop", stopped, "")
	await _wait_physics_frames(90)
	var reverse_speed := float(ambulance.call("forward_speed"))
	_record("Holding back after stopping reverses", reverse_speed < -0.5, "%.1f m/s." % reverse_speed)

	# Let go: the ambulance stops, then EXIT is offered.
	_mobile_controls.call("_release_touch", TOUCH_ID_FOR_TEST)
	await get_tree().process_frame
	var released_input: Vector2 = _player.get("movement_input")
	var at_rest := await _wait_for_method_bool(ambulance, "can_stop_driving", true, 360)
	await get_tree().process_frame
	var exit_label := str(_interactor.call("get_action_label"))
	_record(
		"Releasing the joystick stops driving input; EXIT offered once stopped",
		released_input == Vector2.ZERO and at_rest and exit_label == "EXIT AMBULANCE",
		exit_label
	)
	var view_button := _mobile_controls.get_node_or_null("ViewButton") as Button
	var seen_views: Array[String] = [str(ambulance.call("get_camera_view_label"))]
	var cab_hides_glass := false
	for _press in range(3):
		view_button.emit_signal("pressed")
		await get_tree().process_frame
		seen_views.append(str(ambulance.call("get_camera_view_label")))
		if seen_views[-1] == "CAB":
			cab_hides_glass = (chase_camera.cull_mask & DrivableVehicle.CAB_GLASS_LAYER) == 0
	_record(
		"VIEW cycles CHASE, CAB and OVERHEAD (cab sees through the glass)",
		view_button.visible and seen_views == ["CHASE", "CAB", "OVERHEAD", "CHASE"] and cab_hides_glass,
		" → ".join(seen_views)
	)
	interaction_button.emit_signal("pressed")
	var yaw_before_exit := ambulance.global_rotation.y
	await _wait_physics_frames(5)  # the exit tick, then two ticks before collisions return
	var exit_transform: Transform3D = ambulance.call("get_driver_exit_transform")
	_record(
		"EXIT puts the player beside the driver's door",
		not bool(_player.call("is_driving")) and _camera.current and _player.collision_layer != 0
		and _player.global_position.distance_to(exit_transform.origin) < 0.5,
		""
	)
	var exit_jolt := absf(wrapf(ambulance.global_rotation.y - yaw_before_exit, -PI, PI))
	_record(
		"Getting out does not jolt the ambulance",
		exit_jolt < 0.01,
		"Turned %.3f rad while the player got out." % exit_jolt
	)

	# Back in and drive into the hospital bay: the mission completes.
	var drive_world := _main.get_node("DriveWorld")
	var bay_center: Vector3 = drive_world.call("get_hospital_bay_center")
	var east := Basis(Vector3.UP, -PI * 0.5)  # cab (-Z) pointing east (+X)
	ambulance.global_transform = Transform3D(east, bay_center - east * Vector3(0.0, 0.0, -1.15))
	ambulance.linear_velocity = Vector3.ZERO
	ambulance.angular_velocity = Vector3.ZERO
	await _wait_physics_frames(30)
	var arrived := bool(ambulance.get("arrived_at_hospital"))
	await _wait_physics_frames(20)
	var transition_requests := int(_main.get_node("DriveWorld").get("hospital_transition_requests"))
	_record(
		"Hospital arrival asks for the hospital scene exactly once",
		transition_requests == 1,
		"%d request(s); inside the QA runner the scene does not change." % transition_requests
	)
	await get_tree().process_frame
	_record(
		"Stopping in the hospital bay completes the mission",
		arrived and status_label != null and status_label.text.contains("Mission complete"),
		""
	)


## Milestone 16: the three equipment items begin on the ambulance shelves. The older
## tests then need them back where they used to start, loose in the lot.
func _test_equipment_starts_on_shelves() -> void:
	await get_tree().process_frame
	var stowed: Array = _ambulance.call("get_stowed_items")
	_record(
		"Equipment starts stowed on the ambulance shelves",
		stowed.size() == 3 and _bag.get("is_stowed") == true and _kole.get_parent() == _ambulance,
		"%d items on the shelves." % stowed.size()
	)
	var start_spots := {"PrimaryBag": Vector3(-1.0, 0.23, 2.7), "SecondaryBag": Vector3(1.0, 0.19, 2.7), "KOLEDefibrillator": Vector3(0.0, 0.16, 2.7)}
	for item in stowed:
		_ambulance.call("take_item", item)
		item.global_transform = Transform3D(Basis(), start_spots.get(str(item.name), Vector3(0.0, 0.3, 3.0)))
		item.freeze = false
		item.sleeping = false
	await _wait_physics_frames(10)


## Rear doors: the state cycle, and the stretcher falling out when the ambulance moves
## with a door not closed and latched; then RETRY puts it all back.
func _test_cargo_security() -> void:
	var ambulance := _ambulance as VehicleBody3D
	var doors: Array = ambulance.call("get_rear_doors")
	var left: Node3D = doors[0]
	var labels: Array[String] = [str(left.call("get_action_label"))]
	left.call("operate")
	labels.append(str(left.call("get_action_label")))
	left.call("operate")
	await _wait_physics_frames(45)
	labels.append(str(left.call("get_action_label")))
	left.call("operate")
	await _wait_physics_frames(45)
	labels.append(str(left.call("get_action_label")))
	_record(
		"Rear door cycles OPEN → LATCH OPEN → CLOSE",
		labels == ["OPEN LEFT DOOR", "LATCH LEFT DOOR OPEN", "CLOSE LEFT DOOR", "OPEN LEFT DOOR"]
		and bool(left.call("is_secured_for_transport")),
		" → ".join(labels)
	)

	# Leave the left door swinging, then drive off.
	left.call("unlatch_and_swing")
	ambulance.set("arrived_at_hospital", false)
	ambulance.call("start_driving", _player)
	_player.call("enter_driving_mode", ambulance)
	await _wait_physics_frames(2)
	ambulance.call("set_drive_input", Vector2(0.0, -1.0))
	var fell := false
	for _frame in range(120):
		await get_tree().process_frame
		ambulance.call("set_drive_input", Vector2(0.0, -1.0))
		if get_tree().paused:
			fell = true
			break
	var notice := _mobile_controls.get_node_or_null("NoticePanel") as Control
	var fall_events := GameState.get_event_log().filter(func(entry: Dictionary) -> bool: return entry["event"] == "cargo_fell_out")
	_record(
		"Moving with a rear door unlatched drops the stretcher at once",
		fell and notice != null and notice.visible and fall_events.size() == 1
		and _stretcher.position.distance_to((ambulance.get_node("CargoPose") as Node3D).position) > 2.0,
		"Logged %d time(s); the game paused with a RETRY notice." % fall_events.size()
	)
	var retry_button := _mobile_controls.get_node_or_null("NoticePanel").find_child("NoticeButton", true, false) as Button
	retry_button.emit_signal("pressed")
	await _wait_physics_frames(3)
	var back_in_place := _stretcher.position.distance_to((ambulance.get_node("CargoPose") as Node3D).position) < 0.01
	_record(
		"RETRY puts the stretcher and mannequin back; the player stands at the rear doors",
		not get_tree().paused and back_in_place and _patient.get_parent() == _stretcher.get_node("DeckAssembly")
		and not bool(_player.call("is_driving")) and not notice.visible,
		""
	)
	for door in doors:
		door.call("latch_open", true)


## STOW and TAKE from behind the ambulance.
func _test_shelf_stow_and_take() -> void:
	var ambulance := _ambulance as VehicleBody3D
	var standing := ambulance.to_global(Vector3(1.0, 0.0, 3.4))
	standing.y = 0.05
	_player.global_position = standing
	_player.velocity = Vector3.ZERO
	_player.rotation = Vector3(0.0, ambulance.global_rotation.y, 0.0)
	_camera.rotation = Vector3.ZERO
	_bag.freeze = false
	_bag.call("unstick_from_surface")
	_interactor.set("held_object", _bag)
	_bag.call("pick_up", (_player.get_node("Camera3D/HoldPoint") as Node3D).global_transform)
	await _wait_physics_frames(3)
	await get_tree().process_frame
	var stow_label := str(_interactor.call("get_action_label"))
	_interactor.call("request_interaction")
	await _wait_physics_frames(3)
	var stowed: bool = bool(_bag.get("is_stowed")) and _bag.get_parent() == ambulance
	await get_tree().process_frame
	var take_label := str(_interactor.call("get_action_label"))
	_interactor.call("request_interaction")
	await _wait_physics_frames(3)
	var taken: bool = not bool(_bag.get("is_stowed")) and _interactor.get("held_object") == _bag
	_record(
		"STOW and TAKE on the ambulance shelves",
		stow_label == "STOW RED BAG" and stowed and take_label.begins_with("TAKE ") and taken,
		"%s → %s" % [stow_label, take_label]
	)
	_interactor.call("request_interaction")  # drop it again
	await _wait_physics_frames(3)


func _test_ambulance_details() -> void:
	var outer_tires := 0
	for wheel_name in ["WheelLeftRear", "WheelRightRear"]:
		if _ambulance.get_node_or_null("%s/TireOuter" % wheel_name) != null:
			outer_tires += 1
	var badge := _ambulance.get_node_or_null("Body/MordBadge") as Label3D
	var roof := _ambulance.get_node_or_null("Body/CargoRoof") as MeshInstance3D
	var width := (roof.mesh as BoxMesh).size.x if roof != null else 0.0
	_record(
		"Ambulance has dual rear tires, the MORD badge and the wider body",
		outer_tires == 2 and badge != null and badge.text == "MORD" and width > 2.8,
		"%d outer rear tires; body %.2f m wide." % [outer_tires, width]
	)


## Milestone 16: the hospital interior plays the handover, shows the MIST panel with
## placeholders (no approved content yet), and CONTINUE completes the handover.
func _test_hospital_handover() -> void:
	var packed := load("res://scenes/hospital/hospital_interior.tscn") as PackedScene
	var hospital := packed.instantiate() as Node3D
	add_child(hospital)
	var reached := false
	for _frame in range(420):
		await get_tree().process_frame
		if str(hospital.get("stage")) == "handover":
			reached = true
			break
	var mist_panel := hospital.get("mist_panel") as Control
	var placeholders := 0
	for label in mist_panel.find_children("*", "Label", true, false):
		if (label as Label).text == "Awaiting approved scenario content.":
			placeholders += 1
	_record(
		"Hospital handover: stretcher in, mannequin to bed, MIST panel with placeholders",
		reached and mist_panel.visible and placeholders == 4,
		"%d of 4 MIST rows show the placeholder." % placeholders
	)
	var continue_button := mist_panel.find_child("ContinueButton", true, false) as Button
	continue_button.emit_signal("pressed")
	await get_tree().process_frame
	var end_panel := hospital.get("end_panel") as Control
	var handed_over := GameState.get_event_log().any(func(entry: Dictionary) -> bool: return entry["event"] == "handover_completed")
	_record(
		"CONTINUE completes the handover; RESTART and MAIN MENU offered",
		end_panel.visible and handed_over
		and end_panel.find_child("RestartButton", true, false) != null
		and end_panel.find_child("MenuButton", true, false) != null,
		""
	)
	var debrief_text := ""
	for label in end_panel.find_children("*", "Label", true, false):
		debrief_text += (label as Label).text + "\n"
	_record(
		"Debrief screen: score, categories, not-scored clinical parts, timeline",
		debrief_text.contains("Score:") and debrief_text.contains("Stretcher handling")
		and debrief_text.contains("Patient assessment — not scored") and debrief_text.contains("TIMELINE")
		and debrief_text.contains("Handover to hospital staff"),
		""
	)
	hospital.queue_free()
	await get_tree().process_frame


## Milestone 16: the paramedic avatar. First person never draws it in the player's own
## camera; VIEW switches to third person; interaction and carrying still work there.
func _test_avatar_and_third_person() -> void:
	var avatar := _player.get_node_or_null("Avatar") as Node3D
	var first_person_hides := (_camera.cull_mask & ParamedicAvatar.AVATAR_LAYER) == 0
	var parts_on_layer := 0
	if avatar != null:
		for part in avatar.get_children():
			if part is MeshInstance3D and (part as MeshInstance3D).layers == ParamedicAvatar.AVATAR_LAYER:
				parts_on_layer += 1
	_record(
		"Paramedic avatar built; first person hides it from the player's own camera",
		avatar != null and parts_on_layer >= 3 and parts_on_layer == avatar.get_child_count()
		and avatar.visible and first_person_hides,
		"%d merged avatar meshes, all on the avatar layer." % parts_on_layer
	)

	# Somewhere open in the lot, facing north (-Z).
	_player.global_position = Vector3(-6.0, 0.05, 6.0)
	_player.rotation = Vector3.ZERO
	_player.velocity = Vector3.ZERO
	var view_button := _mobile_controls.get_node_or_null("ViewButton") as Button
	await get_tree().process_frame
	view_button.emit_signal("pressed")
	await _wait_for_property_bool(_player, "_camera_transitioning", false, MAX_TRANSITION_FRAMES)
	await get_tree().process_frame
	_record(
		"VIEW switches walking to third person: camera behind, avatar shown",
		bool(_player.get("third_person")) and _camera.position.z > 2.5
		and (_camera.cull_mask & ParamedicAvatar.AVATAR_LAYER) != 0 and view_button.text == "VIEW: 3RD",
		view_button.text
	)

	# Put the teal bag 1.8 m in front, and tilt the third-person camera to aim at it.
	var bag := _main.find_child("SecondaryBag", true, false) as RigidBody3D
	bag.freeze = true
	# Over-the-shoulder camera: the aim line runs 0.55 m right of the avatar.
	bag.global_transform = Transform3D(Basis(), _player.global_position + Vector3(0.55, 0.19, -1.8))
	var best_pitch := -0.3
	var best_miss := INF
	for step in range(80):
		var pitch := -0.1 - step * 0.01
		var camera_local := Vector3(0.55, 1.6, 0.0) + Basis(Vector3.RIGHT, pitch) * Vector3(0.0, 0.0, 3.6)
		var camera_world := _player.to_global(camera_local)
		var direction := (_player.global_basis * Basis(Vector3.RIGHT, pitch)) * Vector3(0.0, 0.0, -1.0)
		var to_bag := bag.global_position - camera_world
		var miss := (to_bag - direction * to_bag.dot(direction)).length()
		if miss < best_miss:
			best_miss = miss
			best_pitch = pitch
	_player.call("set_third_person_pitch", best_pitch)
	bag.freeze = false
	await _wait_physics_frames(3)
	_interactor.call("request_interaction")
	await _wait_physics_frames(3)
	var held: bool = _interactor.get("held_object") == bag
	var carried_distance := bag.global_position.distance_to(_player.global_position + Vector3(0.0, 1.1, 0.0))
	_record(
		"Third person: aim and pick up the teal bag; it is carried in front of the avatar",
		held and carried_distance < 1.2,
		"Carried %.2f m from the chest." % carried_distance
	)
	_interactor.call("request_interaction")  # drop it
	await _wait_physics_frames(3)
	view_button.emit_signal("pressed")
	await _wait_for_property_bool(_player, "_camera_transitioning", false, MAX_TRANSITION_FRAMES)
	await get_tree().process_frame


## Milestone 18: text size, captions and tips settings; generated sounds; tips flow.
func _test_polish_settings_sound_tips() -> void:
	var saved_text := GameState.text_size_index
	var saved_tips := GameState.show_tips
	var saved_captions := GameState.captions_enabled
	GameState.text_size_index = 2
	GameState.captions_enabled = true
	GameState.save_settings()
	GameState.text_size_index = 0
	GameState.call("_load_settings")
	var scale := get_tree().root.content_scale_factor
	_record(
		"Text size setting is saved, reloaded and applied to the whole UI",
		GameState.text_size_index == 2 and is_equal_approx(scale, 1.3),
		"Scale %.2f." % scale
	)
	var expected_sounds := ["click", "latch", "crack", "thud", "engine", "siren"]
	var made := 0
	for sound_name in expected_sounds:
		var audio := Services.get_autoload("AudioManager")
		var stream: AudioStreamWAV = (audio.get("streams") as Dictionary).get(sound_name) as AudioStreamWAV if audio != null else null
		if stream != null and stream.data.size() > 1000:
			made += 1
	_record("All sounds are generated in code (no audio files)", made == expected_sounds.size(), "%d of %d." % [made, expected_sounds.size()])
	Services.play_sound("latch", "[door latch]")
	await get_tree().process_frame
	var caption := _mobile_controls.get_node_or_null("CaptionLabel") as Label
	_record(
		"Sound captions show when the setting is on",
		caption != null and caption.visible and caption.text == "[door latch]",
		""
	)

	# Tips: first tip, then it advances when the player walks; SKIP hides them.
	_mobile_controls.call("show_tips_from_start")
	await get_tree().process_frame
	var tips := _mobile_controls.get_node_or_null("TutorialTips") as Control
	var first_tip := str((tips.find_child("TipText", true, false) as Label).text) if tips != null else ""
	_player.global_position += Vector3(3.0, 0.0, 0.0)
	await get_tree().process_frame
	await get_tree().process_frame
	var second_tip := str((tips.find_child("TipText", true, false) as Label).text) if tips != null else ""
	(tips.find_child("SkipTipsButton", true, false) as Button).emit_signal("pressed")
	_record(
		"Tips: first tip, advances when you walk, SKIP hides them",
		first_tip.begins_with("TIP 1/") and second_tip.begins_with("TIP 2/") and not tips.visible and not GameState.show_tips,
		""
	)
	GameState.text_size_index = saved_text
	GameState.show_tips = saved_tips
	GameState.captions_enabled = saved_captions
	GameState.save_settings()


## Milestone 18 performance: code-built models are merged into a few meshes each.
func _test_merged_meshes() -> void:
	var report: Array[String] = []
	var all_small := true
	for path in ["TrainingCar", "PickupTruck", "BystanderNorthWest", "Player/Avatar"]:
		var node := _main.get_node_or_null(path)
		var meshes := 0
		if node != null:
			for child in node.get_children():
				if child is MeshInstance3D:
					meshes += 1
		report.append("%s %d" % [path.get_file(), meshes])
		all_small = all_small and node != null and meshes > 0 and meshes <= 10  # one per material (the avatar has 9)
	_record("Code-built models merged into one mesh per material", all_small, ", ".join(report))


## Milestone 19: the instructor's picture-in-picture spectator.
func _test_instructor_view() -> void:
	var saved_setting := GameState.instructor_view
	GameState.record_event("qa_actor_check")
	var last_event: Dictionary = GameState.get_event_log()[-1]
	_record("Events record who acted", last_event.get("actor", "") == "student", "")

	GameState.instructor_view = true
	GameState.apply_settings()
	await get_tree().process_frame
	await get_tree().process_frame
	var view := _mobile_controls.get_node_or_null("InstructorView")
	if view == null:
		_record("Instructor view opens from the setting", false, "")
		return
	var pawn: Node3D = view.get("pawn")
	var picture: SubViewport = view.get("picture")
	var picture_camera: Camera3D = view.get("picture_camera")
	_record(
		"Session lists the student and, with the view on, the instructor",
		Services.session_has_role("student") and Services.session_has_role("spectator"),
		""
	)
	_record(
		"Instructor view shares the game world; the student's camera is unchanged",
		picture.world_3d == _main.get_viewport().world_3d and picture_camera.current
		and _main.get_viewport().get_camera_3d() == _camera,
		""
	)
	_record(
		"Spectator is invisible and has no collisions (nothing can hit or find it)",
		pawn.get_child_count() == 0 and pawn.get_groups().is_empty(),
		""
	)

	var pads: Dictionary = view.get("_pads")
	pawn.set("mode", 0)
	var start := pawn.global_position
	pads["FWD"].call("press")
	await _wait_frames(40)
	pads["FWD"].call("release")
	var flown := pawn.global_position.distance_to(start)
	_record("FWD pad flies the spectator", flown > 1.0, "%.1f m." % flown)

	pads["MODE"].call("press")
	pads["MODE"].call("release")
	await _wait_frames(3)
	var follow_label := str(pawn.call("get_mode_label"))
	var to_student := pawn.global_position.distance_to(_player.global_position)
	pads["FWD"].call("press")
	await _wait_frames(2)
	pads["FWD"].call("release")
	_record(
		"Follow mode orbits the student; moving drops back to FREE",
		follow_label == "FOLLOW STUDENT" and to_student < 12.0 and str(pawn.call("get_mode_label")) == "FREE",
		"%.1f m from the student." % to_student
	)

	pawn.global_position = Vector3(500.0, 200.0, 500.0)
	await _wait_frames(2)
	var inside := pawn.global_position.x <= 140.0 and pawn.global_position.y <= 60.0 and pawn.global_position.z <= 40.0
	_record("Spectator stays inside the world", inside, "")

	GameState.set_paused(true)
	var paused_start := pawn.global_position
	pads["FWD"].call("press")
	await _wait_frames(30)
	pads["FWD"].call("release")
	var moved_while_paused := pawn.global_position.distance_to(paused_start) > 0.5
	GameState.set_paused(false)
	_record("Spectator keeps working while the game is paused", moved_while_paused, "")

	var touch := InputEventScreenTouch.new()
	touch.index = TOUCH_ID_FOR_TEST + 5
	touch.pressed = true
	touch.position = (view as Control).get_global_rect().get_center()
	_mobile_controls.call("_handle_touch", touch)
	var stolen := int(_mobile_controls.get("joystick_touch_id")) == touch.index
	_mobile_controls.call("_release_touch", touch.index)
	_record("Touches on the instructor view never reach the student's joystick", not stolen, "")

	GameState.instructor_view = false
	GameState.apply_settings()
	await _wait_frames(2)
	_record(
		"Switching the setting off removes the view and the spectator",
		_mobile_controls.get_node_or_null("InstructorView") == null and not Services.session_has_role("spectator"),
		""
	)
	GameState.instructor_view = saved_setting
	GameState.save_settings()


## Milestone 20: siren and lights; traffic that loops, stops, and pulls over.
func _test_siren_and_traffic() -> void:
	var ambulance := _ambulance as VehicleBody3D
	for door in ambulance.call("get_rear_doors"):
		door.call("close_and_latch", true)  # the stretcher is loaded: keep it secured
	ambulance.call("start_driving", _player)
	_player.call("enter_driving_mode", ambulance)
	await _wait_frames(2)
	var siren_button := _mobile_controls.get_node_or_null("SirenButton") as Button
	var shown := siren_button != null and siren_button.visible
	siren_button.emit_signal("pressed")
	await _wait_frames(1)
	var glow_a: Vector2 = ambulance.call("get_light_glow")
	await _wait_frames(16)
	var glow_b: Vector2 = ambulance.call("get_light_glow")
	_record(
		"SIREN: button while driving the ambulance; lights flash; siren sound plays",
		shown and bool(ambulance.get("siren_on")) and glow_a != glow_b
		and maxf(glow_a.x, glow_a.y) > 3.0 and Services.is_siren_playing(),
		"%s → %s" % [str(glow_a), str(glow_b)]
	)
	siren_button.emit_signal("pressed")  # off again for the traffic checks below

	var traffic := _main.get_node_or_null("DriveWorld/Traffic")
	var cars: Array = traffic.get_children() if traffic != null else []
	var starts: Array[Vector3] = []
	for car in cars:
		starts.append((car as Node3D).global_position)
	await _wait_physics_frames(90)
	var all_moved := cars.size() == 4
	var in_town := true
	for index in range(cars.size()):
		var car := cars[index] as Node3D
		all_moved = all_moved and car.global_position.distance_to(starts[index]) > 2.0
		in_town = in_town and absf(car.global_position.x) <= 40.0 and absf(car.global_position.z) <= 32.0
	_record("Four traffic cars loop the town streets", all_moved and in_town, "")

	# Pull over: the ambulance close behind a car, siren on.
	var car_a := cars[0] as Node3D
	var behind := car_a.global_position + car_a.global_basis.z * 14.0
	ambulance.global_transform = Transform3D(car_a.global_basis, Vector3(behind.x, 0.05, behind.z))
	ambulance.linear_velocity = Vector3.ZERO
	ambulance.angular_velocity = Vector3.ZERO
	ambulance.call("toggle_siren")
	var pulled := false
	for _frame in range(240):
		await get_tree().physics_frame
		if int(car_a.get("state")) == TrafficCar.State.PULLED_OVER and float(car_a.get("speed")) < 0.1 and float(car_a.get("lane_offset")) > 2.4:
			pulled = true
			break
	_record("A car pulls over to the kerb for the siren", pulled, "")
	ambulance.call("toggle_siren")
	var resumed := false
	for _frame in range(240):
		await get_tree().physics_frame
		if int(car_a.get("state")) == TrafficCar.State.DRIVING and float(car_a.get("speed")) > 1.0:
			resumed = true
			break
	_record("With the siren off it carries on", resumed, "")

	# Stop for something in front: the ambulance parked in a car's lane, ahead of it.
	var car_b := cars[2] as Node3D
	car_b.set("distance_along", 30.0)  # mid-way along South Street: a long straight
	await _wait_physics_frames(2)
	var ahead := car_b.global_position - car_b.global_basis.z * 9.0
	ambulance.global_transform = Transform3D(car_b.global_basis, Vector3(ahead.x, 0.05, ahead.z))
	ambulance.linear_velocity = Vector3.ZERO
	var stopped := false
	for _frame in range(240):
		await get_tree().physics_frame
		if bool(car_b.get("stopped_for_obstacle")) and float(car_b.get("speed")) < 0.1:
			stopped = true
			break
	var gap := car_b.global_position.distance_to(ambulance.global_position)
	_record("A car stops for what is in front instead of hitting it", stopped and gap > 3.0, "%.1f m away." % gap)

	var timeline: Array = Debrief.build(GameState.get_event_log(), null)["timeline"]
	var siren_in_timeline := timeline.any(func(line: String) -> bool: return line.contains("Siren and lights on"))
	var pull_in_timeline := timeline.any(func(line: String) -> bool: return line.contains("pulled over"))
	_record("Debrief timeline shows siren use and cars pulling over", siren_in_timeline and pull_in_timeline, "")

	# Out of the way again.
	ambulance.global_transform = Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(80.0, 0.05, -96.0))
	ambulance.linear_velocity = Vector3.ZERO
	await _wait_physics_frames(3)
	if ambulance.call("stop_driving"):
		_player.call("exit_driving_mode", ambulance.call("get_driver_exit_transform"))
	await _wait_physics_frames(3)


func _wait_frames(count: int) -> void:
	for _index in range(count):
		await get_tree().process_frame


## Milestone 17: the scoring rules, on made-up event logs (no physics needed).
func _test_debrief_scoring() -> void:
	var clean: Array = [
		{"event": "scenario_started", "time_seconds": 0.0},
		{"event": "patient_assessed", "time_seconds": 30.0},
		{"event": "stretcher_loaded_into_ambulance", "time_seconds": 200.0},
		{"event": "ambulance_arrived_at_hospital", "time_seconds": 300.0},
		{"event": "handover_completed", "time_seconds": 330.0},
	]
	var clean_result := Debrief.build(clean, null)
	var not_scored := 0
	for category in clean_result["categories"]:
		if not category["scored"]:
			not_scored += 1
	_record(
		"Debrief: a clean run scores full marks; clinical parts are not scored",
		clean_result["total"] == clean_result["max_total"] and clean_result["max_total"] == 100
		and not_scored == 4 and (clean_result["to_improve"] as Array).is_empty(),
		"%d / %d" % [clean_result["total"], clean_result["max_total"]]
	)
	var messy: Array = clean.duplicate()
	for event_name in ["kole_screen_cracked", "stretcher_hard_impact", "stretcher_hard_impact", "cargo_fell_out", "vehicle_collision", "speeding_in_town"]:
		messy.append({"event": event_name, "time_seconds": 100.0})
	messy.append({"event": "handover_completed", "time_seconds": 18.0 * 60.0})
	var messy_result := Debrief.build(messy, null)
	var scores := {}
	for category in messy_result["categories"]:
		scores[category["name"]] = category["score"]
	var expected := {"Equipment care": 10, "Stretcher handling": 12, "Loading and security": 5, "Driving": 12, "Time": 10}
	var matches := true
	for name in expected:
		matches = matches and int(scores.get(name, -1)) == int(expected[name])
	_record(
		"Debrief: mistakes lose the right points, each with a reason",
		matches and messy_result["total"] == 49 and (messy_result["to_improve"] as Array).size() == 6,
		"%d / 100; %s" % [messy_result["total"], str(scores)]
	)


## Milestone 17: speeding in town and a collision are logged for the debrief.
func _test_speeding_and_collision_logged() -> void:
	var car := _main.get_node("TrainingCar") as VehicleBody3D
	var before_speeding := _count_events("speeding_in_town")
	car.global_transform = Transform3D(Basis(), Vector3(-36.0, 0.05, 24.0))  # West Street, facing north
	car.linear_velocity = Vector3.ZERO
	car.call("start_driving", _player)
	_player.call("enter_driving_mode", car)
	for _frame in range(420):
		car.call("set_drive_input", Vector2(0.0, -1.0))
		await get_tree().physics_frame
		if _count_events("speeding_in_town") > before_speeding:
			break
	car.call("set_drive_input", Vector2(0.0, 1.0))
	await _wait_for_method_bool(car, "is_stopped", true, 300)
	car.call("set_drive_input", Vector2.ZERO)
	_record(
		"Over 30 km/h in town is logged for the debrief",
		_count_events("speeding_in_town") > before_speeding,
		""
	)
	# A crash is a big speed loss in one tick: feed the detector directly.
	var before_crash := _count_events("vehicle_collision")
	car.call("_check_collision", 12.0, 1.0 / 60.0)
	car.call("_check_collision", 0.5, 1.0 / 60.0)
	_record("A collision while driving is logged", _count_events("vehicle_collision") == before_crash + 1, "")
	# Get out cleanly so later tests start on foot: stop the car outright first.
	car.call("set_drive_input", Vector2.ZERO)
	car.linear_velocity = Vector3.ZERO
	car.angular_velocity = Vector3.ZERO
	await _wait_physics_frames(3)
	if car.call("stop_driving"):
		_player.call("exit_driving_mode", car.call("get_driver_exit_transform"))
	await _wait_physics_frames(3)
	if bool(_player.call("is_driving")):
		_record("Got out of the car after the speeding test", false, "Still driving; later camera checks would be wrong.")
	# Park it back in the lot, out of the traffic lanes (traffic would wait behind it).
	car.global_transform = Transform3D(Basis(), Vector3(3.0, 0.05, -4.0))
	car.linear_velocity = Vector3.ZERO
	car.angular_velocity = Vector3.ZERO


## Milestone 17: a stretcher rolled into a wall logs a hard impact (real physics, in a
## small test world); a PUSH-style speed-up does not.
func _test_stretcher_impact_logged() -> void:
	var world := Node3D.new()
	add_child(world)
	var ground := StaticBody3D.new()
	world.add_child(ground)
	var ground_shape := CollisionShape3D.new()
	var ground_box := BoxShape3D.new()
	ground_box.size = Vector3(20.0, 0.2, 20.0)
	ground_shape.shape = ground_box
	ground_shape.position = Vector3(0.0, -0.1, 0.0)
	ground.add_child(ground_shape)
	var wall := StaticBody3D.new()
	world.add_child(wall)
	var wall_shape := CollisionShape3D.new()
	var wall_box := BoxShape3D.new()
	wall_box.size = Vector3(6.0, 2.0, 0.3)
	wall_shape.shape = wall_box
	wall_shape.position = Vector3(0.0, 1.0, -2.0)  # close: rolling resistance slows it fast
	wall.add_child(wall_shape)
	var stretcher := (load("res://scenes/stretcher/stretcher.tscn") as PackedScene).instantiate() as RigidBody3D
	world.add_child(stretcher)
	await _wait_physics_frames(20)
	var before := _count_events("stretcher_hard_impact")
	stretcher.linear_velocity = Vector3(0.0, 0.0, -3.0)  # speeding up: must not count
	await _wait_physics_frames(3)
	var after_push := _count_events("stretcher_hard_impact")
	for _frame in range(120):
		await get_tree().physics_frame
		if _count_events("stretcher_hard_impact") > before:
			break
	_record(
		"A stretcher rolled into a wall logs one hard impact (a push does not)",
		after_push == before and _count_events("stretcher_hard_impact") == before + 1,
		""
	)
	world.queue_free()
	await get_tree().process_frame


func _count_events(event_name: String) -> int:
	return GameState.get_event_log().filter(func(entry: Dictionary) -> bool: return entry["event"] == event_name).size()


## The parked car and truck use the same vehicle code as the ambulance.
func _test_car_and_truck_driving() -> void:
	var interaction_button := _mobile_controls.get_node_or_null("InteractionButton") as Button
	var joystick_center: Vector2 = _mobile_controls.call("_joystick_center")
	for entry in [["TrainingCar", "CAR"], ["PickupTruck", "TRUCK"]]:
		var vehicle := _main.get_node_or_null(entry[0]) as VehicleBody3D
		var label_name: String = entry[1]
		if vehicle == null:
			_record("%s can be driven" % label_name, false, "%s not found" % entry[0])
			continue
		var exit_local: Vector3 = vehicle.get("driver_exit_local")
		var door_spot := vehicle.to_global(Vector3(exit_local.x - 0.6, 0.0, exit_local.z))
		door_spot.y = 0.05
		_player.global_position = door_spot
		_player.velocity = Vector3.ZERO
		_player.rotation = Vector3(0.0, vehicle.global_rotation.y - PI * 0.5, 0.0)
		_camera.rotation = Vector3(-0.15, 0.0, 0.0)
		await _wait_physics_frames(3)
		await get_tree().process_frame
		var drive_label := str(_interactor.call("get_action_label"))
		interaction_button.emit_signal("pressed")
		await _wait_physics_frames(2)
		await get_tree().process_frame
		var start_position := vehicle.global_position
		var heading := -vehicle.global_basis.z
		var finger := InputEventScreenTouch.new()
		finger.index = TOUCH_ID_FOR_TEST
		finger.pressed = true
		finger.position = joystick_center
		_mobile_controls.call("_handle_touch", finger)
		_drag_joystick(joystick_center + Vector2(0.0, -80.0))
		await _wait_physics_frames(90)
		var travelled := (vehicle.global_position - start_position).dot(heading)
		_drag_joystick(joystick_center + Vector2(0.0, 80.0))
		await _wait_for_method_bool(vehicle, "is_stopped", true, 240)
		_mobile_controls.call("_release_touch", TOUCH_ID_FOR_TEST)
		await _wait_for_method_bool(vehicle, "can_stop_driving", true, 240)
		await get_tree().process_frame
		var exit_label := str(_interactor.call("get_action_label"))
		interaction_button.emit_signal("pressed")
		await _wait_physics_frames(3)
		_record(
			"%s can be driven" % label_name,
			drive_label == "DRIVE %s" % label_name and travelled > 1.5
			and exit_label == "EXIT %s" % label_name and not bool(_player.call("is_driving")),
			"%s; %.1f m in 1.5 s; %s." % [drive_label, travelled, exit_label]
		)


## The town around the lot (built in code by DriveWorld) is there and solid.
func _test_town_map() -> void:
	var town := _main.get_node_or_null("DriveWorld/Town")
	var roads := 0
	var junctions := 0
	var shops := 0
	if town != null:
		for child in town.get_children():
			if child.name.begins_with("Road_"):
				roads += 1
			elif child.name.begins_with("Junction_"):
				junctions += 1
			elif child.name.ends_with("Shop"):
				shops += 1
	var ground_hit := _main.get_world_3d().direct_space_state.intersect_ray(
		PhysicsRayQueryParameters3D.create(Vector3(-36.0, 5.0, 0.0), Vector3(-36.0, -1.0, 0.0))
	)
	_record(
		"Town map: street loop, junctions and shops on solid ground",
		town != null and roads >= 10 and junctions >= 8 and shops == 4 and not ground_hit.is_empty(),
		"%d road tiles, %d junctions, %d shops." % [roads, junctions, shops]
	)


## Milestone 16b street props are present, distance-limited, and use no real lights.
func _test_street_details() -> void:
	var drive_world := _main.get_node_or_null("DriveWorld")
	var sidewalk_body := _main.get_node_or_null("DriveWorld/RoadsideSidewalks/SidewalkCollision") as StaticBody3D
	var street_lights := get_tree().get_nodes_in_group("road_street_light")
	var traffic_signals := get_tree().get_nodes_in_group("road_traffic_signal")
	var road_signs := get_tree().get_nodes_in_group("road_sign")
	var bins := get_tree().get_nodes_in_group("street_bin")
	var roadside_buildings := get_tree().get_nodes_in_group("roadside_building")
	var sidewalk_shapes := 0
	if is_instance_valid(sidewalk_body):
		for child in sidewalk_body.get_children():
			if child is CollisionShape3D:
				sidewalk_shapes += 1

	var lamp_ranges_valid := not street_lights.is_empty()
	for light in street_lights:
		for visual in light.get_children():
			if visual is GeometryInstance3D and visual.visibility_range_end <= 0.0:
				lamp_ranges_valid = false

	var streetlight_root := _main.get_node_or_null("DriveWorld/StreetLights")
	var actual_lights: Array[Node] = []
	if streetlight_root != null:
		actual_lights = streetlight_root.find_children("*", "Light3D", true, false)
	var lamp_head: MeshInstance3D
	if not street_lights.is_empty():
		lamp_head = street_lights[0].get_child(2) as MeshInstance3D
	var lamp_material: StandardMaterial3D
	if is_instance_valid(lamp_head):
		lamp_material = lamp_head.material_override as StandardMaterial3D
	var lamp_emits: bool = is_instance_valid(lamp_material) and lamp_material.emission_enabled
	_record(
		"Hospital route has low-cost street details",
		drive_world != null and street_lights.size() >= 8 and traffic_signals.size() >= 2
			and road_signs.size() >= 4 and bins.size() >= 5 and roadside_buildings.size() >= 2
			and sidewalk_shapes >= 6 and lamp_ranges_valid and lamp_emits and actual_lights.is_empty(),
		"%d lamps, %d traffic signals, %d signs, %d bins, %d buildings, %d sidewalk sections; %d real lights."
		% [street_lights.size(), traffic_signals.size(), road_signs.size(), bins.size(), roadside_buildings.size(), sidewalk_shapes, actual_lights.size()]
	)


func _drag_joystick(touch_position: Vector2) -> void:
	var drag := InputEventScreenDrag.new()
	drag.index = TOUCH_ID_FOR_TEST
	drag.position = touch_position
	_mobile_controls.call("_handle_drag", drag)


func _test_bumps_with_caster_locks() -> void:
	for front_locked in [false, true]:
		for rear_locked in [false, true]:
			_set_lock_state(front_locked, rear_locked)
			_stretcher.linear_velocity = Vector3.ZERO
			_stretcher.angular_velocity = Vector3.ZERO
			var contact := _stretcher.global_position + Vector3(0.0, 0.0, -0.8)
			_stretcher.call(
				"apply_character_bump",
				Vector3(0.0, 0.0, -4.0),
				Vector3(0.0, 0.0, 1.0),
				contact
			)
			await _wait_physics_frames(2)
			var forward_speed := _stretcher.linear_velocity.dot(Vector3(0.0, 0.0, -1.0))
			_record(
				"Longitudinal bump moves stretcher (front %s, rear %s)" % [front_locked, rear_locked],
				forward_speed > 0.05,
				"Forward speed %.2f m/s." % forward_speed
			)
			await _wait_physics_frames(20)

	_set_lock_state(true, false)
	_stretcher.linear_velocity = Vector3.ZERO
	_stretcher.angular_velocity = Vector3.ZERO
	var side_contact := _stretcher.global_position + Vector3(0.0, 0.0, 0.8)
	_stretcher.call(
		"apply_character_bump",
		Vector3(4.0, 0.0, 0.0),
		Vector3(-1.0, 0.0, 0.0),
		side_contact
	)
	await _wait_physics_frames(2)
	_record(
		"Side bump can swing free end with one axle locked",
		absf(_stretcher.angular_velocity.y) > 0.001,
		"Yaw rate %.3f rad/s." % _stretcher.angular_velocity.y
	)
	_stretcher.linear_velocity = Vector3.ZERO
	_stretcher.angular_velocity = Vector3.ZERO
	_set_lock_state(false, false)
	await _wait_physics_frames(20)


func _test_push_button() -> void:
	_stretcher.linear_velocity = Vector3.ZERO
	_stretcher.angular_velocity = Vector3.ZERO
	_set_lock_state(false, false)
	var grabbed := bool(_stretcher.call("grab", _player))
	if grabbed:
		_interactor.set("grabbed_stretcher", _stretcher)
	# process_frame fires before the UI's _process(), so wait one more frame for the
	# button to refresh.
	await get_tree().process_frame
	await get_tree().process_frame
	var push_button := _mobile_controls.get_node_or_null("PushButton") as Button
	var button_ready := (
		grabbed
		and push_button != null
		and push_button.visible
		and not push_button.disabled
		and push_button.text == "PUSH"
	)
	_record("PUSH button is available when aligned", button_ready, "")
	if button_ready:
		push_button.emit_signal("pressed")
		await _wait_physics_frames(2)
		var released := not bool(_interactor.call("is_stretcher_grabbed"))
		var speed := Vector2(_stretcher.linear_velocity.x, _stretcher.linear_velocity.z).length()
		_record(
			"PUSH releases and moves stretcher",
			released and speed > 0.2,
			"Horizontal speed %.2f m/s." % speed
		)
	else:
		if grabbed:
			_stretcher.call("release", _player)
			await get_tree().physics_frame


func _set_lock_state(front_locked: bool, rear_locked: bool) -> void:
	if bool(_stretcher.get("front_casters_locked")) != front_locked:
		_stretcher.call("toggle_front_caster_lock")
	if bool(_stretcher.get("rear_casters_locked")) != rear_locked:
		_stretcher.call("toggle_rear_caster_lock")


func _wait_physics_frames(frame_count: int) -> void:
	for _frame_index in range(frame_count):
		await get_tree().physics_frame


func _wait_for_method_bool(
	target: Object,
	method_name: String,
	expected: bool,
	max_frames: int
) -> bool:
	for _frame_index in range(max_frames):
		await get_tree().physics_frame
		if bool(target.call(method_name)) == expected:
			return true
	return false


func _wait_for_property_bool(
	target: Object,
	property_name: String,
	expected: bool,
	max_frames: int
) -> bool:
	for _frame_index in range(max_frames):
		await get_tree().process_frame
		if bool(target.get(property_name)) == expected:
			return true
	return false


func _record(test_name: String, passed: bool, details: String) -> void:
	var state := "PASS" if passed else "FAIL"
	var line := "%s: %s" % [state, test_name]
	if not details.is_empty():
		line += " — " + details
	_results.append(line)
	if passed:
		_passes += 1
	else:
		_failures += 1
	print("[QA] " + line)
	_refresh_report()


func _refresh_report() -> void:
	if not is_instance_valid(_results_label):
		return
	_results_label.text = "\n".join(_results)
	_summary_label.text = "Running…  %d passed, %d failed" % [_passes, _failures]


func _finish_suite() -> void:
	if is_instance_valid(_main):
		_main.queue_free()
		_main = null
	await get_tree().process_frame
	_running = false
	_run_button.disabled = false
	_refresh_report()
	_summary_label.text = "Finished: %d passed, %d failed" % [_passes, _failures]
	_save_report()


func _save_report() -> void:
	var report := "Paramedic Simulator QA Runner\n"
	report += "Result: %d passed, %d failed\n\n" % [_passes, _failures]
	report += "\n".join(_results)
	var file := FileAccess.open("user://qa_runner_latest.txt", FileAccess.WRITE)
	if file == null:
		_summary_label.text += " (Could not save user://qa_runner_latest.txt)"
		return
	file.store_string(report)


func _on_run_again_pressed() -> void:
	if not _running:
		await _run_suite()
