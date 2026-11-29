extends Node3D
class_name HospitalInterior

## Milestone 16: the hospital handover, reached by fading in from the ambulance bay.
##
##   1. A simple treatment bay: bed, curtain, monitor stand and a member of staff, built in
##      code (no clinical equipment detail).
##   2. The stretcher rolls in beside the bed and the mannequin is moved across to it
##      (non-graphic; the same neutral training mannequin as in the field).
##   3. The MIST handover panel: Mechanism / medical complaint, Injuries / illness, Signs,
##      Treatment. Each row comes from the scenario's handover_mist; until approved scenario
##      content exists, every row says so plainly. CONTINUE records "handover_completed".
##   4. Then the debrief (Milestone 17, scripts/game/debrief.gd): score with reasons,
##      what went well, what to improve, and the timeline; RESTART TRAINING or MAIN MENU.
## The stretcher and mannequin here are staged copies with their physics switched off.

const STRETCHER_SCENE: PackedScene = preload("res://scenes/stretcher/stretcher.tscn")
const PATIENT_SCENE: PackedScene = preload("res://scenes/patient/training_patient.tscn")
const BYSTANDER_SCENE: PackedScene = preload("res://scenes/props/bystander.tscn")
const PLACEHOLDER := "Awaiting approved scenario content."
const MIST_ROWS := [
	["M", "Mechanism / medical complaint"],
	["I", "Injuries / illness"],
	["S", "Signs"],
	["T", "Treatment"],
]
const ROLL_IN_TIME: float = 2.4
const MOVE_TO_BED_TIME: float = 1.6

signal handover_finished                     ## CONTINUE pressed on the MIST panel

var stage: String = "arriving"               ## arriving, moving_to_bed, handover, finished
var mist_panel: PanelContainer
var end_panel: PanelContainer

var _stretcher: Node3D
var _patient: Node3D
var _camera: Camera3D
var _bed_top: Vector3 = Vector3(1.2, 0.78, -1.0)


func _ready() -> void:
	_build_room()
	_build_bed_and_staff()
	_stage_stretcher_and_patient()
	_build_camera()
	_build_ui()
	GameState.record_event("handover_started")
	_play_handover()


# ======================================================================================
# The room
# ======================================================================================

func _build_room() -> void:
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color(0.12, 0.14, 0.16)
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.88, 0.9, 0.92)
	environment.ambient_light_energy = 0.7
	environment.tonemap_mode = Environment.TONE_MAPPER_ACES
	var world_environment := WorldEnvironment.new()
	world_environment.environment = environment
	add_child(world_environment)
	var light := DirectionalLight3D.new()
	light.rotation = Vector3(-1.1, 0.5, 0.0)
	light.light_energy = 0.9
	light.shadow_enabled = true
	add_child(light)

	var floor_material := SurfaceMaterials.plastic(Color(0.72, 0.76, 0.74))
	var wall_material := SurfaceMaterials.concrete(Color(0.86, 0.88, 0.86))
	_add_box(Vector3(10.0, 0.1, 9.0), Vector3(0.0, -0.05, 0.0), floor_material)
	_add_box(Vector3(10.0, 3.2, 0.2), Vector3(0.0, 1.6, -4.5), wall_material)
	_add_box(Vector3(0.2, 3.2, 9.0), Vector3(5.0, 1.6, 0.0), wall_material)
	_add_box(Vector3(0.2, 3.2, 9.0), Vector3(-5.0, 1.6, 0.0), wall_material)
	_add_box(Vector3(10.0, 0.1, 9.0), Vector3(0.0, 3.2, 0.0), SurfaceMaterials.concrete(Color(0.93, 0.94, 0.93)))
	# Ceiling light panels (glowing, no real lights).
	for x in [-2.0, 2.0]:
		_add_box(Vector3(1.6, 0.04, 0.8), Vector3(x, 3.1, -1.0), SurfaceMaterials.lamp(Color(0.95, 0.96, 1.0), 1.2))
	# A teal stripe along the walls, and a privacy curtain beside the bed.
	_add_box(Vector3(10.0, 0.25, 0.22), Vector3(0.0, 1.0, -4.45), SurfaceMaterials.paint(Color(0.1, 0.45, 0.48)))
	_add_box(Vector3(0.05, 2.2, 3.0), Vector3(3.2, 1.3, -1.5), SurfaceMaterials.fabric(Color(0.55, 0.72, 0.8)))


func _build_bed_and_staff() -> void:
	var metal := SurfaceMaterials.metal(Color(0.78, 0.8, 0.82))
	_add_box(Vector3(1.0, 0.12, 2.2), Vector3(_bed_top.x, 0.6, _bed_top.z), metal)
	_add_box(Vector3(0.95, 0.14, 2.1), Vector3(_bed_top.x, 0.71, _bed_top.z), SurfaceMaterials.fabric(Color(0.86, 0.9, 0.94)))
	for corner in [Vector2(-0.42, -0.95), Vector2(0.42, -0.95), Vector2(-0.42, 0.95), Vector2(0.42, 0.95)]:
		_add_box(Vector3(0.06, 0.6, 0.06), Vector3(_bed_top.x + corner.x, 0.3, _bed_top.z + corner.y), metal)
	# Monitor stand (screen is a plain glowing panel: no readings).
	_add_box(Vector3(0.06, 1.5, 0.06), Vector3(2.3, 0.75, -2.4), metal)
	_add_box(Vector3(0.5, 0.36, 0.06), Vector3(2.3, 1.55, -2.4), SurfaceMaterials.lamp(Color(0.08, 0.2, 0.24), 0.6))

	var nurse := BYSTANDER_SCENE.instantiate() as Node3D
	nurse.set("shirt_color", Color(0.18, 0.5, 0.5))
	nurse.set("pants_color", Color(0.18, 0.5, 0.5))
	nurse.position = Vector3(2.3, 0.0, -0.4)
	nurse.rotation.y = PI * 0.6
	add_child(nurse)


func _stage_stretcher_and_patient() -> void:
	_stretcher = STRETCHER_SCENE.instantiate() as Node3D
	_stretcher.process_mode = Node.PROCESS_MODE_DISABLED  # staged: no physics, no scripts
	add_child(_stretcher)
	_stretcher.remove_from_group("grabbable_stretcher")
	_stretcher.position = Vector3(-4.2, 0.0, -1.0)
	_stretcher.rotation.y = 0.0
	var patient_body := PATIENT_SCENE.instantiate() as RigidBody3D
	patient_body.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
	patient_body.freeze = true            # moved only by the handover animation
	patient_body.collision_layer = 0
	patient_body.collision_mask = 0
	_patient = patient_body
	_stretcher.get_node("DeckAssembly").add_child(_patient)
	_patient.remove_from_group("training_patient")
	_patient.position = TrainingPatient.TRANSFER_DECK_POSITION


func _build_camera() -> void:
	_camera = Camera3D.new()
	_camera.fov = 62.0
	add_child(_camera)
	_camera.position = Vector3(-1.5, 2.6, 4.2)
	_camera.look_at(Vector3(0.0, 0.7, -1.0))
	_camera.make_current()


# ======================================================================================
# The handover
# ======================================================================================

func _play_handover() -> void:
	var roll := create_tween()
	roll.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	roll.tween_property(_stretcher, "position", Vector3(-0.15, 0.0, -1.0), ROLL_IN_TIME)
	roll.parallel().tween_property(_camera, "position", Vector3(-0.6, 2.3, 3.4), ROLL_IN_TIME)
	await roll.finished
	stage = "moving_to_bed"
	_patient.reparent(self, true)
	var lift := create_tween()
	lift.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	var above := Vector3((_patient.global_position.x + _bed_top.x) * 0.5, _bed_top.y + 0.5, _bed_top.z)
	lift.tween_property(_patient, "global_position", above, MOVE_TO_BED_TIME * 0.5)
	lift.tween_property(_patient, "global_position", _bed_top, MOVE_TO_BED_TIME * 0.5)
	await lift.finished
	GameState.record_event("patient_moved_to_hospital_bed")
	stage = "handover"
	mist_panel.visible = true


func finish_handover() -> void:
	if stage != "handover":
		return
	stage = "finished"
	mist_panel.visible = false
	GameState.record_event("handover_completed")
	handover_finished.emit()
	_fill_debrief(Debrief.build(GameState.get_event_log(), GameState.active_scenario))
	end_panel.visible = true


## The MIST text for one letter: approved scenario content, or the placeholder.
func get_mist_text(letter: String) -> String:
	var scenario := GameState.active_scenario
	if scenario != null and scenario.handover_mist.has(letter):
		return str(scenario.handover_mist[letter])
	return PLACEHOLDER


# ======================================================================================
# UI
# ======================================================================================

func _build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	mist_panel = _make_panel(layer, "MistPanel", Vector2(640.0, 470.0))
	var column := mist_panel.get_child(0) as VBoxContainer
	_add_label(column, "HANDOVER TO HOSPITAL STAFF (MIST)", 24)
	for row in MIST_ROWS:
		_add_label(column, "%s — %s" % [row[0], row[1]], 18)
		_add_label(column, get_mist_text(row[0]), 16, Color(0.8, 0.88, 0.95))
	_add_label(column, "This training build contains no clinical content.", 14, Color(1.0, 0.82, 0.55))
	_add_button(column, "ContinueButton", "CONTINUE", finish_handover)
	mist_panel.visible = false

	end_panel = _make_panel(layer, "EndPanel", Vector2(760.0, 700.0))
	var end_column := end_panel.get_child(0) as VBoxContainer
	_add_label(end_column, "DEBRIEF", 26)
	var scroll := ScrollContainer.new()
	scroll.name = "DebriefScroll"
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	end_column.add_child(scroll)
	var content := VBoxContainer.new()
	content.name = "DebriefContent"
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation", 4)
	scroll.add_child(content)
	_add_button(end_column, "RestartButton", "RESTART TRAINING", GameState.restart_scenario)
	_add_button(end_column, "MenuButton", "MAIN MENU", GameState.return_to_menu)
	end_panel.visible = false


## Fills the debrief from Debrief.build(): nothing is saved (session only).
func _fill_debrief(debrief: Dictionary) -> void:
	var content := end_panel.find_child("DebriefContent", true, false) as VBoxContainer
	for child in content.get_children():
		child.queue_free()
	var heading := Color(0.62, 0.86, 1.0)
	var muted := Color(0.75, 0.8, 0.85)
	_add_label(content, "Score: %d / %d (non-clinical parts only)" % [debrief["total"], debrief["max_total"]], 22)
	for category in debrief["categories"]:
		if category["scored"]:
			_add_label(content, "%s — %d / %d" % [category["name"], category["score"], category["max"]], 17, heading)
		else:
			_add_label(content, "%s — not scored" % category["name"], 17, muted)
		for reason in category["reasons"]:
			_add_label(content, reason, 14, muted)
	_add_label(content, "WENT WELL", 18, Color(0.6, 0.95, 0.65))
	for line in debrief["went_well"]:
		_add_label(content, line, 14)
	if not (debrief["to_improve"] as Array).is_empty():
		_add_label(content, "TO IMPROVE", 18, Color(1.0, 0.75, 0.5))
		for line in debrief["to_improve"]:
			_add_label(content, line, 14)
	_add_label(content, "TIMELINE", 18, heading)
	for line in debrief["timeline"]:
		_add_label(content, line, 14, muted)


func _make_panel(layer: CanvasLayer, panel_name: String, panel_size: Vector2) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.name = panel_name
	panel.anchor_left = 0.5
	panel.anchor_right = 0.5
	panel.anchor_top = 0.5
	panel.anchor_bottom = 0.5
	panel.offset_left = -panel_size.x * 0.5
	panel.offset_right = panel_size.x * 0.5
	panel.offset_top = -panel_size.y * 0.5
	panel.offset_bottom = panel_size.y * 0.5
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.04, 0.14, 0.19, 0.95)
	style.border_color = Color(0.55, 0.72, 0.78, 0.95)
	style.set_border_width_all(2)
	style.set_corner_radius_all(14)
	style.content_margin_left = 26.0
	style.content_margin_right = 26.0
	style.content_margin_top = 20.0
	style.content_margin_bottom = 20.0
	panel.add_theme_stylebox_override("panel", style)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	panel.add_child(column)
	layer.add_child(panel)
	return panel


func _add_label(parent: Control, text: String, font_size: int, color: Color = Color(0.95, 0.97, 1.0)) -> void:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	parent.add_child(label)


func _add_button(parent: Control, button_name: String, text: String, action: Callable) -> void:
	var button := Button.new()
	button.name = button_name
	button.text = text
	button.custom_minimum_size = Vector2(0.0, 60.0)
	button.focus_mode = Control.FOCUS_NONE
	button.add_theme_font_size_override("font_size", 18)
	button.pressed.connect(action)
	parent.add_child(button)


func _add_box(box_size: Vector3, box_position: Vector3, material: Material) -> void:
	var instance := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = box_size
	instance.mesh = box
	instance.material_override = material
	instance.position = box_position
	add_child(instance)
