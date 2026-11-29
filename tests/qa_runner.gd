extends Node3D

## Device-runnable smoke tests for the current training prototype.
## Open res://tests/qa_runner.tscn and run it from Xogot.

const MAIN_SCENE_PATH := "res://scenes/main/main.tscn"
const MAX_TRANSITION_FRAMES := 90
const TOUCH_ID_FOR_TEST := 71

signal suite_completed(passed_count: int, failed_count: int)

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
	_test_ambulance_scene_setup()
	_test_town_driving_map()
	await _test_vehicle_enter_exit_and_cameras()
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
	await _test_loaded_cargo_and_hospital_arrival()

	_results.append("MANUAL: Real multitouch, app-switch recovery, visual feel, and Xogot-level black-screen behavior still need an iPad check.")
	await _finish_suite()


func _resolve_main_nodes() -> void:
	_player = _main.get_node_or_null("Player") as CharacterBody3D
	_stretcher = _main.get_node_or_null("Stretcher") as RigidBody3D
	_patient = _main.get_node_or_null("TrainingPatient") as RigidBody3D
	_bag = _main.get_node_or_null("PrimaryBag") as RigidBody3D
	if not is_instance_valid(_bag):
		_bag = _main.get_node_or_null("Ambulance/PrimaryBag") as RigidBody3D
	_kole = _main.get_node_or_null("KOLEDefibrillator") as RigidBody3D
	if not is_instance_valid(_kole):
		_kole = _main.get_node_or_null("Ambulance/KOLEDefibrillator") as RigidBody3D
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


func _test_ambulance_scene_setup() -> void:
	var left_door := _ambulance.get_node_or_null("RearDoorLeftHinge/DoorPanel") as MeshInstance3D
	var right_door := _ambulance.get_node_or_null("RearDoorRightHinge/DoorPanel") as MeshInstance3D
	var left_hinge := _ambulance.get_node_or_null("RearDoorLeftHinge") as Node3D
	var right_hinge := _ambulance.get_node_or_null("RearDoorRightHinge") as Node3D
	_record(
		"Ambulance starts with rear doors open",
		is_instance_valid(left_door)
			and is_instance_valid(right_door)
			and is_instance_valid(left_hinge)
			and is_instance_valid(right_hinge)
			and absf(left_hinge.rotation.y) > 1.0
			and absf(right_hinge.rotation.y) > 1.0,
		"Both door leaves are present and swung clear of the loading opening."
	)
	var player_local := _ambulance.to_local(_player.global_position)
	var bay_point := _ambulance.to_global(Vector3(0.0, 1.2, 2.3))
	var view_to_bay := (bay_point - _camera.global_position).normalized()
	var rear_bay_faces_spawn := (
		player_local.z > 0.0 and (-_camera.global_basis.z).dot(view_to_bay) > 0.7
	)
	_record(
		"Rear loading bay faces the starting view",
		rear_bay_faces_spawn,
		"The ambulance is placed behind the player, with the open rear facing the spawn."
	)
	var cargo_roof := _ambulance.get_node_or_null("CargoRoof") as MeshInstance3D
	var car_body := _main.get_node_or_null("TrainingCar/LowerBody") as MeshInstance3D
	var pickup_body := _main.get_node_or_null("PickupTruck/LowerBody") as MeshInstance3D
	var ambulance_is_larger := false
	if is_instance_valid(cargo_roof) and is_instance_valid(car_body) and is_instance_valid(pickup_body):
		var ambulance_box := cargo_roof.mesh as BoxMesh
		var car_box := car_body.mesh as BoxMesh
		var pickup_box := pickup_body.mesh as BoxMesh
		var ambulance_length := _ambulance.to_global(Vector3(0.0, 0.0, -4.75)).distance_to(
			_ambulance.to_global(Vector3(0.0, 0.0, 3.6))
		)
		ambulance_is_larger = (
			ambulance_box != null
			and car_box != null
			and pickup_box != null
			and ambulance_box.size.x > maxf(car_box.size.x, pickup_box.size.x)
			and ambulance_length > maxf(car_box.size.z, pickup_box.size.z)
		)
	_record(
		"Ambulance is larger than the car and pickup",
		ambulance_is_larger,
		"Checks the cargo body's width and the full vehicle length."
	)
	var secondary_bag := _ambulance.get_node_or_null("SecondaryBag") as RigidBody3D
	var equipment_positions := [
		_ambulance.to_local(_bag.global_position),
		_ambulance.to_local(secondary_bag.global_position) if is_instance_valid(secondary_bag) else Vector3.ZERO,
		_ambulance.to_local(_kole.global_position),
	]
	var equipment_on_side_shelf := is_instance_valid(secondary_bag)
	for local_position in equipment_positions:
		equipment_on_side_shelf = equipment_on_side_shelf and local_position.x > 1.5 and absf(local_position.z) <= 2.3
	_record(
		"Bags and defibrillator spawn at the side locker",
		equipment_on_side_shelf,
		"All three pickup items are staged beside the ambulance's open equipment rack."
	)


func _test_town_driving_map() -> void:
	var generated := _main.get_node_or_null("TownDrivingMap/GeneratedTown") as Node3D
	var road_names := ["NorthStreet", "SouthStreet", "WestStreet", "EastStreet", "YardConnector", "EastCrossStreet"]
	var roads_present := generated != null
	if generated != null:
		for road_name in road_names:
			if generated.get_node_or_null(road_name) == null:
				roads_present = false
	var shop: StaticBody3D = null
	if generated != null:
		shop = generated.get_node_or_null("NorthWestShop") as StaticBody3D
	_record(
		"Town map builds streets, intersections, and solid buildings",
		roads_present and shop != null and shop.get_node_or_null("BuildingCollision") is CollisionShape3D,
		"A paved loop connects the yard to a small town street grid."
	)


func _test_vehicle_enter_exit_and_cameras() -> void:
	var entry_marker := _ambulance.get_node_or_null("DriverEntryMarker") as Marker3D
	var saved_vehicle_transform := _ambulance.global_transform
	var saved_player_transform := _player.global_transform
	var saved_player_visible := _player.visible
	if entry_marker == null:
		_record("Ambulance has a driver entry point", false, "DriverEntryMarker is missing.")
		return
	_player.global_transform = entry_marker.global_transform
	var can_enter := bool(_ambulance.call("can_enter", _player))
	var entered := bool(_ambulance.call("enter_vehicle", _player))
	await get_tree().process_frame
	await _wait_physics_frames(3)
	var driver_camera := _ambulance.get_node_or_null("DriverCamera") as Camera3D
	var chase_camera := _ambulance.get_node_or_null("ChaseCamera") as Camera3D
	var windshield := _ambulance.get_node_or_null("Windshield") as MeshInstance3D
	var windshield_material: StandardMaterial3D
	if windshield != null:
		windshield_material = windshield.material_override as StandardMaterial3D
	_record(
		"Ambulance has an enterable driver seat",
		can_enter and entered and bool(_player.call("is_in_vehicle")) and not _player.visible,
		"The player is hidden, controls are handed to the vehicle, and the cab camera is available."
	)
	_record(
		"Ambulance remains grounded after entering",
		entered and absf(_ambulance.global_position.y) <= 0.02,
		"Checks that the vehicle collider supports the chassis instead of letting it fall through the yard."
	)
	_record(
		"Vehicle enters with its chase camera active",
		entered and chase_camera != null and chase_camera.current and driver_camera != null and not driver_camera.current,
		"The default camera is attached to and follows the ambulance, not the parked player."
	)
	_record(
		"Cab view exposes a transparent windshield",
		entered
			and windshield != null
			and windshield.visible
			and windshield_material != null
			and int(windshield_material.transparency) == 1,
		"The windshield remains translucent when the driver camera is selected."
	)
	var accelerator_button := _mobile_controls.get_node_or_null("AcceleratorButton") as Button
	var reverse_button := _mobile_controls.get_node_or_null("ReverseButton") as Button
	_mobile_controls.call("_on_accelerator_pressed")
	var accelerator_input_works := (
		bool(_mobile_controls.get("_accelerator_cruise_enabled"))
		and is_equal_approx(float(_ambulance.get("_pedal_input")), 0.45)
	)
	var cruise_start := _ambulance.global_position
	_player.call("set_movement_input", Vector2(0.4, 0.0))
	await _wait_physics_frames(18)
	var cruise_moves_vehicle := _ambulance.global_position.distance_to(cruise_start) > 0.03
	_player.call("set_movement_input", Vector2.ZERO)
	_mobile_controls.call("_on_reverse_down")
	var reverse_input_works := is_equal_approx(float(_ambulance.get("_pedal_input")), -1.0)
	_mobile_controls.call("_on_reverse_up")
	var cruise_cancels_after_braking := (
		not bool(_mobile_controls.get("_accelerator_cruise_enabled"))
		and is_zero_approx(float(_ambulance.get("_pedal_input")))
	)
	_mobile_controls.call("_on_accelerator_pressed")
	var cruise_reengages := is_equal_approx(float(_ambulance.get("_pedal_input")), 0.45)
	_mobile_controls.call("_on_accelerator_pressed")
	var cruise_toggles_off := (
		not bool(_mobile_controls.get("_accelerator_cruise_enabled"))
		and is_zero_approx(float(_ambulance.get("_pedal_input")))
	)
	_record(
		"Tap-to-cruise controls move and steer the ambulance",
		entered
			and accelerator_button != null
			and reverse_button != null
			and accelerator_input_works
			and cruise_moves_vehicle
			and cruise_cancels_after_braking
			and cruise_reengages
			and cruise_toggles_off
			and reverse_input_works,
		"Tap ACCELERATE for steady drive, steer with MOVE, and hold BRAKE / REVERSE to cancel cruise and stop/back up."
	)
	var camera_labels: Array[String] = []
	if entered:
		_ambulance.call("cycle_camera_view")
		camera_labels.append(str(_ambulance.call("get_camera_view_label")))
		_ambulance.call("cycle_camera_view")
		camera_labels.append(str(_ambulance.call("get_camera_view_label")))
		_ambulance.call("cycle_camera_view")
		camera_labels.append(str(_ambulance.call("get_camera_view_label")))
	_record(
		"Vehicle cycles through cab, chase, and overhead cameras",
		entered
			and int(_ambulance.call("get_camera_view_count")) == 3
			and camera_labels == ["OVERHEAD", "CAB", "CHASE"]
			and driver_camera != null,
		str(camera_labels)
	)

	var initial_position := _ambulance.global_position
	var initial_camera_position := chase_camera.global_position if chase_camera != null else Vector3.ZERO
	var initial_forward := -_ambulance.global_basis.z
	var initial_wheel_spin := float(_ambulance.get_node("FrontLeftWheelPivot/FrontLeftWheelSpin").rotation.x)
	if entered:
		_player.call("set_movement_input", Vector2(0.0, -1.0))
		await _wait_physics_frames(14)
	var displacement := _ambulance.global_position - initial_position
	var moved_forward := entered and initial_forward.dot(displacement) > 0.03
	var camera_followed_vehicle := chase_camera != null and chase_camera.global_position.distance_to(initial_camera_position) > 0.02
	var drive_debug: Dictionary = _ambulance.call("get_drive_debug_state")
	var reported_actual_velocity: Vector3 = drive_debug.get("actual_world_velocity", Vector3.ZERO)
	var actual_speed_matches_displacement := (
		entered
		and float(_ambulance.call("get_drive_speed_kph")) > 0.0
		and is_equal_approx(
			float(_ambulance.call("get_drive_speed_kph")),
			reported_actual_velocity.length() * 3.6
		)
	)
	var yaw_before_look := _ambulance.global_rotation.y
	_ambulance.call("apply_camera_look", Vector2(0.2, -0.1))
	var look_does_not_steer := absf(wrapf(_ambulance.global_rotation.y - yaw_before_look, -PI, PI)) < 0.001
	var yaw_before_steering := _ambulance.global_rotation.y
	if entered:
		_player.call("set_movement_input", Vector2(1.0, -1.0))
		await _wait_physics_frames(14)
	var steering_changed := entered and absf(wrapf(_ambulance.global_rotation.y - yaw_before_steering, -PI, PI)) > 0.01
	var front_left_pivot := _ambulance.get_node("FrontLeftWheelPivot") as Node3D
	var front_right_pivot := _ambulance.get_node("FrontRightWheelPivot") as Node3D
	var rear_left_pivot := _ambulance.get_node("RearLeftWheelPivot") as Node3D
	var rear_right_pivot := _ambulance.get_node("RearRightWheelPivot") as Node3D
	var spin_paths := [
		"FrontLeftWheelPivot/FrontLeftWheelSpin",
		"FrontRightWheelPivot/FrontRightWheelSpin",
		"RearLeftWheelPivot/RearLeftWheelSpin",
		"RearRightWheelPivot/RearRightWheelSpin",
	]
	var all_tires_rolling := true
	for spin_path in spin_paths:
		var spin_node := _ambulance.get_node(spin_path) as Node3D
		all_tires_rolling = all_tires_rolling and absf(spin_node.rotation.x - initial_wheel_spin) > 0.01
	var front_only_steers := (
		front_left_pivot != null
		and front_right_pivot != null
		and rear_left_pivot != null
		and rear_right_pivot != null
		and absf(front_left_pivot.rotation.y) > 0.1
		and is_equal_approx(front_left_pivot.rotation.y, front_right_pivot.rotation.y)
		and is_zero_approx(rear_left_pivot.rotation.y)
		and is_zero_approx(rear_right_pivot.rotation.y)
	)
	var actual_velocity_before_braking: Vector3 = _ambulance.get("_actual_world_velocity")
	var speed_before_braking := Vector2(actual_velocity_before_braking.x, actual_velocity_before_braking.z).length()
	_player.call("set_movement_input", Vector2(0.0, 1.0))
	await _wait_physics_frames(5)
	var actual_velocity_after_braking: Vector3 = _ambulance.get("_actual_world_velocity")
	var speed_after_braking := Vector2(actual_velocity_after_braking.x, actual_velocity_after_braking.z).length()
	var braking_slows_vehicle := entered and speed_after_braking < speed_before_braking
	var reverse_origin := _ambulance.global_position
	var reverse_forward := -_ambulance.global_basis.z
	_ambulance.set("_current_speed", 0.0)
	_player.call("set_movement_input", Vector2(0.0, 1.0))
	await _wait_physics_frames(14)
	var reverse_displacement := _ambulance.global_position - reverse_origin
	var moved_backward := entered and reverse_forward.dot(reverse_displacement) < -0.03
	_player.call("set_movement_input", Vector2.ZERO)
	_ambulance.set("_current_speed", 0.0)
	_ambulance.set("velocity", Vector3.ZERO)
	_ambulance.global_transform = saved_vehicle_transform
	var exited := entered and bool(_ambulance.call("exit_vehicle", _player))
	_player.global_transform = saved_player_transform
	_player.visible = saved_player_visible
	_record("Ambulance accelerates forward and steers", moved_forward and steering_changed, "The physics body and root position must move, not only the camera.")
	_record("Chase camera follows the moving ambulance", camera_followed_vehicle, "The camera is smoothed toward a world-space target derived from the vehicle body.")
	_record("Camera look does not steer the vehicle", look_does_not_steer, "Camera yaw is independent of vehicle heading.")
	_record("HUD speed uses actual body movement", actual_speed_matches_displacement, "The displayed speed is measured from the ambulance root's world displacement.")
	_record("Ambulance brakes before reversing", braking_slows_vehicle, "Opposite throttle first reduces forward body velocity.")
	_record("Ambulance reverses", moved_backward, "Reverse input moves opposite the current forward axis.")
	_record("Front-wheel drive animates four rolling tires", all_tires_rolling, "All four tire meshes roll with vehicle travel.")
	_record("Front wheels steer; rear wheels stay straight", front_only_steers, "Only the front pair receives a steering angle.")
	_record(
		"Driver can exit and on-foot camera is restored",
		exited and not bool(_player.call("is_in_vehicle")) and _camera.current,
		"The vehicle returns to a parked state with player collision and controls restored."
	)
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

	var pause_menu := _mobile_controls.get_node_or_null("PauseMenu") as Control
	if pause_menu == null:
		_record("Pause menu blocks gameplay touch input", false, "PauseMenu is missing.")
		return
	var was_visible := pause_menu.visible
	pause_menu.visible = true
	var pause_blocks_gameplay_input := bool(_mobile_controls.call("_gameplay_input_is_blocked"))
	pause_menu.visible = was_visible
	_record(
		"Pause menu blocks gameplay touch input",
		pause_blocks_gameplay_input,
		"Pause-menu button touches cannot become joystick or look input."
	)
	var pause_button := _mobile_controls.get_node_or_null("PauseButton") as Button
	_record(
		"Pause button remains available in a paused tree",
		is_instance_valid(pause_button)
			and pause_button.process_mode == Node.PROCESS_MODE_ALWAYS,
		"The pause UI has a recovery route even if the tree is paused unexpectedly."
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
	var viewport_size := _mobile_controls.size
	var joystick_center := Vector2(92.0, viewport_size.y - 92.0)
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
	var bag_stuck := bool(_bag.get("is_stuck")) and _bag.get("stuck_to") == _stretcher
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
	var aimed_transfer_patient := _interactor.call("_get_aimed_patient") == _patient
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
	var raised := await _wait_for_method_bool(
		_stretcher, "is_lowered_for_loading", false, MAX_TRANSITION_FRAMES
	)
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
	var staging_position := _ambulance.to_global(Vector3(0.8, 0.0, 3.4))
	_stretcher.global_transform = Transform3D(_ambulance.global_basis, staging_position)
	await _wait_physics_frames(2)
	_stretcher.linear_velocity = Vector3.ZERO
	_stretcher.angular_velocity = Vector3.ZERO
	_interactor.set("grabbed_stretcher", _stretcher)
	var setup_action := str(_interactor.call("get_action_label"))
	var setup_hint := str(_ambulance.call("get_loading_hint", _stretcher))
	_interactor.call("request_interaction")
	await _wait_physics_frames(2)
	_record(
		"Misaligned bay interaction keeps stretcher held",
		setup_action == "CHECK LOAD SETUP"
			and setup_hint.contains("ALIGN")
			and bool(_interactor.call("is_stretcher_grabbed")),
		"A failed loading check no longer releases the stretcher."
	)

	var load_position := _ambulance.to_global(Vector3(0.0, 0.0, 3.4))
	_stretcher.global_transform = Transform3D(_ambulance.global_basis, load_position)
	await _wait_physics_frames(2)
	_stretcher.linear_velocity = Vector3.ZERO
	_stretcher.angular_velocity = Vector3.ZERO
	_interactor.set("grabbed_stretcher", _stretcher)
	_bag.freeze = true
	_bag.linear_velocity = Vector3.ZERO
	_bag.angular_velocity = Vector3.ZERO
	var bag_pad_y := float(_stretcher.call("get_pad_top_local_y")) + float(_bag.get("pad_resting_height")) * 0.5 + float(_bag.get("pad_resting_offset_y"))
	_bag.global_position = _stretcher.to_global(Vector3(0.0, bag_pad_y, 0.0))
	await _wait_physics_frames(8)
	var secured_bag_before_load := bool(_bag.get("is_stuck")) and _bag.get("stuck_to") == _stretcher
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
	var patient_deck := _stretcher.get_node_or_null("DeckAssembly") as Node3D
	_record(
		"Patient remains secured on stretcher in ambulance",
		loaded
			and patient_deck != null
			and _patient.get_parent() == patient_deck
			and _ambulance.get_node_or_null("Stretcher") == _stretcher,
		"The whole loaded patient-and-stretcher assembly stays together in the cargo bay."
	)
	_record(
		"Stuck equipment becomes stretcher cargo",
		secured_bag_before_load and _stretcher.is_ancestor_of(_bag) and bool(_bag.get("is_stuck")),
		"A secured bag is reparented with the loaded stretcher."
	)
	var status_label := _mobile_controls.get_node_or_null("StatusPanel/StatusText") as Label
	_record(
		"Status guides player to hospital after load",
		status_label != null and status_label.text.to_lower().contains("drive the ambulance to the hospital bay"),
		""
	)


func _test_loaded_cargo_and_hospital_arrival() -> void:
	var town_map := _main.get_node_or_null("TownDrivingMap")
	var route_mesh := town_map.get_node_or_null("GeneratedTown/HospitalApproach") if town_map != null else null
	_record("Hospital approach is built into the town route", route_mesh != null, "A paved approach continues from the eastern street.")

	var relative_stretcher := _ambulance.global_transform.affine_inverse() * _stretcher.global_transform
	var relative_bag := _stretcher.global_transform.affine_inverse() * _bag.global_transform
	var entry_marker := _ambulance.get_node_or_null("DriverEntryMarker") as Marker3D
	var start_position := _ambulance.global_position
	var entered := false
	if entry_marker != null:
		_player.global_transform = entry_marker.global_transform
		entered = bool(_ambulance.call("enter_vehicle", _player))
	if entered:
		_player.call("set_movement_input", Vector2(0.0, -1.0))
		await _wait_physics_frames(60)
		_player.call("set_movement_input", Vector2.ZERO)
	var vehicle_moved := entered and _ambulance.global_position.distance_to(start_position) > 0.1
	var expected_stretcher := _ambulance.global_transform * relative_stretcher
	var expected_bag := _stretcher.global_transform * relative_bag
	var stretcher_drift := _stretcher.global_position.distance_to(expected_stretcher.origin)
	var bag_drift := _bag.global_position.distance_to(expected_bag.origin)
	_record("Loaded ambulance moves under joystick control", vehicle_moved, "")
	_record(
		"Loaded stretcher rides with ambulance",
		entered and stretcher_drift < 0.1,
		"Measured stretcher drift: %.3f m." % stretcher_drift
	)
	_record(
		"Secured bag rides with loaded stretcher",
		entered and bag_drift < 0.1,
		"Measured bag drift: %.3f m." % bag_drift
	)

	# Stop cleanly before exiting; isolate the one-tick collision restoration.
	_ambulance.set("_current_speed", 0.0)
	_ambulance.set("velocity", Vector3.ZERO)
	_ambulance.set("_actual_world_velocity", Vector3.ZERO)
	_player.call("set_movement_input", Vector2.ZERO)
	await get_tree().physics_frame
	var yaw_before_exit := _ambulance.global_rotation.y
	var exited := entered and bool(_ambulance.call("exit_vehicle", _player))
	await _wait_physics_frames(2)
	var exit_yaw_change := absf(wrapf(_ambulance.global_rotation.y - yaw_before_exit, -PI, PI))
	_record(
		"Exiting loaded ambulance does not jolt the vehicle",
		exited and exit_yaw_change < 0.01,
		"Yaw change: %.4f rad." % exit_yaw_change
	)

	var scenario := load("res://resources/scenarios/training_sandbox.tres") as ScenarioDefinition
	GameState.start_scenario(scenario)
	var completed_events: Array[String] = [
		"patient_assessed",
		"patient_secured_to_stretcher",
		"stretcher_raised",
		"stretcher_loaded_into_ambulance",
	]
	for event_name in completed_events:
		GameState.record_event(event_name)
	if town_map != null:
		_ambulance.global_position = town_map.call("get_hospital_bay_center")
	_ambulance.set("velocity", Vector3.ZERO)
	_ambulance.set("_actual_world_velocity", Vector3.ZERO)
	_ambulance.set("_current_speed", 0.0)
	await _wait_physics_frames(2)
	var arrival_recorded := bool(_ambulance.get("arrived_at_hospital"))
	_record(
		"Stopped with loaded stretcher in hospital bay completes mission",
		arrival_recorded and GameState.get_current_objective() == "Mission complete.",
		"The final objective advances only after the ambulance is in the bay and stopped."
	)
	_record(
		"Arrival status confirms hospital handoff point",
		str(_interactor.call("get_status_text")).contains("Hospital arrival complete"),
		""
	)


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
	suite_completed.emit(_passes, _failures)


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
