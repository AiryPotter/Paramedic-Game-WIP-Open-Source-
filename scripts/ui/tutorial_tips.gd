extends PanelContainer
class_name TutorialTips

## Milestone 18: first-time tips, one at a time, under the status panel.
##
##   - Each tip advances when the student actually does it: walks, looks around, or when
##     an event is recorded (equipment taken, mannequin assessed, and so on).
##   - SKIP TIPS hides them and turns the "Tips" setting off; finishing them does too.
##     Turning the setting back on (main menu or pause settings) shows them next time.
## Created by ui/mobile_controls.gd when GameState.show_tips is on.

## [tip text, how it is completed]. "walk" and "look" are checked every frame; anything
## else is the name of an event in the GameState log.
const STEPS := [
	["Push the LEFT stick to walk.", "walk"],
	["Drag on the RIGHT side of the screen to look around.", "look"],
	["The equipment is on the ambulance shelves: aim at them through the open rear doors and tap TAKE.", "equipment_taken"],
	["Find the mannequin on the ground and tap ASSESS PATIENT.", "patient_assessed"],
	["Grab the stretcher, LOWER it beside the mannequin, line it up, then tap TRANSFER.", "patient_secured_to_stretcher"],
	["RAISE the stretcher, wheel it to the ambulance's rear, and tap LOAD STRETCHER.", "stretcher_loaded_into_ambulance"],
	["CLOSE and latch both rear doors, then aim at the cab and tap DRIVE AMBULANCE.", "vehicle_driving_started"],
	["Follow the road north to the hospital and stop in the yellow bay.", "ambulance_arrived_at_hospital"],
]

var step: int = 0
var tip_label: Label

var _player: Node3D
var _start_position: Vector3
var _start_yaw: float = 0.0


func setup(player: Node3D) -> void:
	_player = player
	name = "TutorialTips"
	anchor_left = 0.5
	anchor_right = 0.5
	offset_left = -320.0
	offset_right = 320.0
	offset_top = 206.0
	offset_bottom = 286.0
	mouse_filter = Control.MOUSE_FILTER_STOP
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.06, 0.2, 0.12, 0.9)
	style.border_color = Color(0.6, 0.95, 0.7, 0.9)
	style.set_border_width_all(1)
	style.set_corner_radius_all(10)
	style.content_margin_left = 14.0
	style.content_margin_right = 10.0
	style.content_margin_top = 6.0
	style.content_margin_bottom = 6.0
	add_theme_stylebox_override("panel", style)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	add_child(row)
	tip_label = Label.new()
	tip_label.name = "TipText"
	tip_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tip_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tip_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	tip_label.add_theme_font_size_override("font_size", 15)
	row.add_child(tip_label)
	var skip := Button.new()
	skip.name = "SkipTipsButton"
	skip.text = "SKIP TIPS"
	skip.focus_mode = Control.FOCUS_NONE
	skip.custom_minimum_size = Vector2(110.0, 48.0)
	skip.pressed.connect(skip_tips)
	row.add_child(skip)
	GameState.event_recorded.connect(_on_event_recorded)
	start()


## Shows the first tip (also used by QA to restart the tips).
func start() -> void:
	step = 0
	visible = true
	_remember_player()
	_show_step()


func skip_tips() -> void:
	visible = false
	if GameState.show_tips:
		GameState.toggle_tips()


func _exit_tree() -> void:
	if GameState.event_recorded.is_connected(_on_event_recorded):
		GameState.event_recorded.disconnect(_on_event_recorded)


func _process(_delta: float) -> void:
	if not visible or not is_instance_valid(_player) or step >= STEPS.size():
		return
	match STEPS[step][1]:
		"walk":
			if _player.global_position.distance_to(_start_position) > 2.0:
				_advance()
		"look":
			if absf(wrapf(_player.global_rotation.y - _start_yaw, -PI, PI)) > 0.6:
				_advance()


func _on_event_recorded(event: Dictionary) -> void:
	if visible and step < STEPS.size() and event.get("event", "") == STEPS[step][1]:
		_advance()


func _advance() -> void:
	step += 1
	_remember_player()
	if step >= STEPS.size():
		skip_tips()  # all done: hide, and don't show them again
		return
	_show_step()


func _show_step() -> void:
	tip_label.text = "TIP %d/%d: %s" % [step + 1, STEPS.size(), STEPS[step][0]]


func _remember_player() -> void:
	if is_instance_valid(_player):
		_start_position = _player.global_position
		_start_yaw = _player.global_rotation.y
