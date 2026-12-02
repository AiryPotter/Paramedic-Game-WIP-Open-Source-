extends Control

## All touch input and on-screen buttons. Gameplay scripts never read touches directly.
##
##   - Left half: movement joystick        -> PlayerController.set_movement_input()
##     (while driving, the player passes it on to the ambulance: up drives, back brakes)
##   - Right half: LOOK pad (drag to look)  -> PlayerController.apply_look()
##   - Buttons                              -> PickupInteractor.request_*() and toggles
##   - PAUSE opens the pause menu (scenes/ui/pause_menu.tscn).
##   - show_notice() puts up a centered message with one button that works while the game
##     is paused (used when the stretcher falls out of the ambulance).
##   - Every frame, button text, visibility and enabled state are refreshed from the
##     PickupInteractor, so the UI always shows what an action would do right now.
##   - Where the two pads are drawn, and look sensitivity, come from the player's saved
##     settings in the GameState autoload (changed in the main menu's control editor).
## Each finger is tracked by its touch index, so moving and looking work together.
## See documentation/ARCHITECTURE.md.

@export var player_path: NodePath
@export var interactor_path: NodePath
@export_range(0.0005, 0.02, 0.0005) var look_sensitivity: float = 0.003  ## overwritten by GameState

const JOYSTICK_RADIUS: float = 68.0     ## px; full stick deflection
const PAUSE_MENU_SCENE: PackedScene = preload("res://scenes/ui/pause_menu.tscn")

# Button colors: [background, border]
const COLORS_INTERACT := [Color(0.05, 0.23, 0.31, 0.94), Color(0.78, 0.88, 0.94, 0.9)]
const COLORS_TOSS := [Color(0.48, 0.25, 0.06, 0.96), Color(1.0, 0.78, 0.42, 0.95)]
const COLORS_PUSH := [Color(0.08, 0.34, 0.32, 0.96), Color(0.65, 0.9, 0.83, 0.95)]
const COLORS_HEIGHT := [Color(0.28, 0.22, 0.08, 0.96), Color(1.0, 0.84, 0.48, 0.95)]
const COLORS_LOCK := [Color(0.18, 0.22, 0.24, 0.96), Color(0.78, 0.86, 0.88, 0.95)]
const COLORS_VIEW := [Color(0.16, 0.2, 0.32, 0.96), Color(0.7, 0.78, 0.98, 0.95)]

var player: PlayerController
var interactor: PickupInteractor
var interaction_button: Button
var status_panel: PanelContainer
var status_label: Label
var toss_button: Button
var push_button: Button
var height_button: Button
var jump_button: Button
var view_button: Button                  ## while driving: CHASE / CAB / OVERHEAD
var siren_button: Button                 ## while driving the ambulance (Milestone 20)
var tips: TutorialTips                   ## first-time tips (setting), or null
var instructor_view: InstructorView      ## Milestone 19 picture-in-picture (setting), or null
var caption_label: Label                 ## sound captions (setting), under the status panel
var _caption_time_left: float = 0.0
var notice_panel: PanelContainer         ## blocking message with one button, or hidden
var _notice_label: Label
var _notice_button: Button
var _notice_action: Callable
var front_lock_button: Button
var rear_lock_button: Button
var pause_button: Button
var pause_menu: Control
var joystick_touch_id: int = -1          ## finger on the joystick, or -1
var look_touch_id: int = -1              ## finger on the LOOK pad, or -1
var joystick_offset: Vector2 = Vector2.ZERO
var look_offset: Vector2 = Vector2.ZERO
var _last_stretcher_grabbed: bool = false
var _last_driving: bool = false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	player = get_node(player_path) as PlayerController
	interactor = get_node(interactor_path) as PickupInteractor
	look_sensitivity = GameState.look_sensitivity
	GameState.settings_changed.connect(_on_settings_changed)
	_build_buttons()
	_build_status_panel()
	_build_pause_button()
	pause_menu = PAUSE_MENU_SCENE.instantiate() as Control
	add_child(pause_menu)
	_build_notice_panel()
	_build_caption_label()
	var audio := Services.get_autoload("AudioManager")
	if audio != null:
		audio.connect("caption_requested", show_caption)
	if GameState.show_tips:
		show_tips_from_start()
	_sync_instructor_view()
	var ambulance := get_tree().get_first_node_in_group("ambulance")
	if ambulance != null and ambulance.has_signal("cargo_incident"):
		ambulance.connect("cargo_incident", _on_cargo_incident.bind(ambulance))
	_last_stretcher_grabbed = interactor.is_stretcher_grabbed()
	resized.connect(_reset_touch_state)
	queue_redraw()


## Refreshes every button from the interactor's current state.
func _process(delta: float) -> void:
	_keep_tips_clear_of_instructor_view()
	if _caption_time_left > 0.0:
		_caption_time_left -= delta
		caption_label.visible = _caption_time_left > 0.0
	var action_label := interactor.get_action_label()
	if interaction_button.text != action_label:
		interaction_button.text = action_label
	var current_status := interactor.get_status_text()
	var objective := GameState.get_current_objective()
	if not objective.is_empty():
		current_status = "OBJECTIVE: %s\n%s" % [objective, current_status]
	if status_label.text != current_status:
		status_label.text = current_status
	toss_button.visible = interactor.has_held_object()

	var stretcher_grabbed := interactor.is_stretcher_grabbed()
	if stretcher_grabbed != _last_stretcher_grabbed:
		_last_stretcher_grabbed = stretcher_grabbed
		_reset_touch_state()  # a held stick must not carry over between modes
	var driving := interactor.is_driving()
	if driving != _last_driving:
		_last_driving = driving
		_reset_touch_state()
	view_button.visible = interactor.can_change_view()
	view_button.text = interactor.get_view_label()
	siren_button.visible = interactor.can_use_siren()
	siren_button.text = interactor.get_siren_label()
	jump_button.visible = not stretcher_grabbed and not driving
	front_lock_button.visible = stretcher_grabbed
	rear_lock_button.visible = stretcher_grabbed
	front_lock_button.text = interactor.get_front_lock_label()
	rear_lock_button.text = interactor.get_rear_lock_label()
	push_button.visible = stretcher_grabbed
	push_button.text = interactor.get_push_label()
	push_button.disabled = not interactor.can_push_stretcher()
	height_button.visible = stretcher_grabbed
	height_button.text = interactor.get_stretcher_height_label()
	height_button.disabled = not interactor.can_change_stretcher_height()

	if look_touch_id != -1 and interactor.look_control_moves():
		player.set_look_movement_input(look_offset / JOYSTICK_RADIUS)
	else:
		player.set_look_movement_input(Vector2.ZERO)
	queue_redraw()


## iPad apps can lose touches when switching apps or rotating; start clean.
func _notification(what: int) -> void:
	if (
		what == NOTIFICATION_WM_WINDOW_FOCUS_OUT
		or what == NOTIFICATION_WM_WINDOW_FOCUS_IN
		or what == NOTIFICATION_APPLICATION_PAUSED
		or what == NOTIFICATION_APPLICATION_RESUMED
	):
		_reset_touch_state()


func _exit_tree() -> void:
	_reset_touch_state()
	var audio := Services.get_autoload("AudioManager")
	if audio != null and audio.is_connected("caption_requested", show_caption):
		audio.disconnect("caption_requested", show_caption)
	if GameState.settings_changed.is_connected(_on_settings_changed):
		GameState.settings_changed.disconnect(_on_settings_changed)


func _on_settings_changed() -> void:
	look_sensitivity = GameState.look_sensitivity
	_sync_instructor_view()
	queue_redraw()


# ======================================================================================
# Touch handling
# ======================================================================================

func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		_handle_touch(event)
	elif event is InputEventScreenDrag:
		_handle_drag(event)


func _handle_touch(event: InputEventScreenTouch) -> void:
	if event.canceled or not event.pressed:
		_release_touch(event.index)
		return
	# Touch indexes are reused: a new press with a stored index means the old touch ended
	# without us hearing about it.
	if event.index == joystick_touch_id or event.index == look_touch_id:
		_release_touch(event.index)
	if _touch_hits_control(event.position):
		return  # buttons handle their own taps

	if event.position.x < size.x * 0.5:
		if joystick_touch_id == -1:  # a second finger cannot steal the joystick
			joystick_touch_id = event.index
			_update_joystick(event.position)
	elif event.position.x >= size.x * 0.5 and look_touch_id == -1:
		look_touch_id = event.index
		look_offset = Vector2.ZERO
		player.set_look_movement_input(Vector2.ZERO)
		queue_redraw()


func _touch_hits_control(touch_position: Vector2) -> bool:
	if status_panel.get_global_rect().has_point(touch_position):
		return true
	if notice_panel.visible and notice_panel.get_global_rect().has_point(touch_position):
		return true
	if tips != null and tips.visible and tips.get_global_rect().has_point(touch_position):
		return true
	for blocker in get_tree().get_nodes_in_group("touch_blocker"):
		var area := blocker as Control
		if area != null and area.is_visible_in_tree() and area.get_global_rect().has_point(touch_position):
			return true  # e.g. the instructor view: its touches are the instructor's
	for button in [interaction_button, toss_button, front_lock_button, rear_lock_button, push_button, height_button, jump_button, view_button, siren_button]:
		if button.visible and button.get_global_rect().has_point(touch_position):
			return true
	return pause_button.get_global_rect().has_point(touch_position)


func _release_touch(touch_id: int) -> void:
	if touch_id == joystick_touch_id:
		joystick_touch_id = -1
		joystick_offset = Vector2.ZERO
		player.set_movement_input(Vector2.ZERO)
		queue_redraw()
	elif touch_id == look_touch_id:
		look_touch_id = -1
		look_offset = Vector2.ZERO
		player.set_look_movement_input(Vector2.ZERO)
		queue_redraw()


func _reset_touch_state() -> void:
	joystick_touch_id = -1
	look_touch_id = -1
	joystick_offset = Vector2.ZERO
	look_offset = Vector2.ZERO
	if is_instance_valid(player):
		player.set_movement_input(Vector2.ZERO)
		player.set_look_movement_input(Vector2.ZERO)
	queue_redraw()


func _handle_drag(event: InputEventScreenDrag) -> void:
	if event.index == joystick_touch_id:
		_update_joystick(event.position)
	elif event.index == look_touch_id:
		look_offset = (look_offset + event.relative).limit_length(JOYSTICK_RADIUS)
		if interactor.look_control_moves():
			player.set_look_movement_input(look_offset / JOYSTICK_RADIUS)
		else:
			player.set_look_movement_input(Vector2.ZERO)
			player.apply_look(event.relative * look_sensitivity)
		queue_redraw()


func _update_joystick(touch_position: Vector2) -> void:
	joystick_offset = (touch_position - _joystick_center()).limit_length(JOYSTICK_RADIUS)
	player.set_movement_input(joystick_offset / JOYSTICK_RADIUS)
	queue_redraw()


## Pad centers are saved as a share of the screen size, so they fit any iPad.
func _joystick_center() -> Vector2:
	return GameState.move_joystick_position * size


func _look_joystick_center() -> Vector2:
	return GameState.look_joystick_position * size


# ======================================================================================
# Buttons (all anchored to the bottom center of the screen)
# ======================================================================================

func _build_buttons() -> void:
	interaction_button = _make_button(
		"InteractionButton", "INTERACT",
		"Assess the mannequin, then lower and line up the stretcher before tapping TRANSFER.",
		200.0, -145.0, 18, 12, COLORS_INTERACT, true, interactor.request_interaction
	)
	_build_jump_button()
	var pressed_style := interaction_button.get_theme_stylebox("normal").duplicate() as StyleBoxFlat
	pressed_style.bg_color = Color(0.12, 0.42, 0.52, 1.0)
	interaction_button.add_theme_stylebox_override("pressed", pressed_style)

	toss_button = _make_button(
		"TossButton", "TOSS", "Toss held equipment. Transfer the mannequin with INTERACT after lining up the lowered stretcher.",
		184.0, -222.0, 18, 12, COLORS_TOSS, false, interactor.request_toss
	)
	# Lock buttons share space with TOSS; they show only while operating the stretcher.
	front_lock_button = _make_button(
		"FrontLockButton", "FRONT: FREE", "",
		220.0, -294.0, 16, 10, COLORS_LOCK, false, interactor.toggle_front_caster_lock
	)
	rear_lock_button = _make_button(
		"RearLockButton", "REAR: FREE", "",
		220.0, -222.0, 16, 10, COLORS_LOCK, false, interactor.toggle_rear_caster_lock
	)
	push_button = _make_button(
		"PushButton", "PUSH", "Release and push the stretcher along the direction you face.",
		220.0, -366.0, 16, 10, COLORS_PUSH, false, interactor.request_push
	)
	height_button = _make_button(
		"StretcherHeightButton", "LOWER", "Lower the stretcher for patient loading, or raise it for transport.",
		220.0, -438.0, 16, 10, COLORS_HEIGHT, false, interactor.request_height_toggle
	)
	_build_view_button()


func _build_jump_button() -> void:
	jump_button = Button.new()
	jump_button.name = "JumpButton"
	jump_button.text = "JUMP"
	jump_button.tooltip_text = "Jump over the ambulance cargo-floor step."
	jump_button.focus_mode = Control.FOCUS_NONE
	jump_button.mouse_filter = Control.MOUSE_FILTER_STOP
	jump_button.anchor_left = 1.0
	jump_button.anchor_right = 1.0
	jump_button.anchor_top = 1.0
	jump_button.anchor_bottom = 1.0
	jump_button.offset_left = -176.0
	jump_button.offset_right = -24.0
	jump_button.offset_top = -145.0
	jump_button.offset_bottom = -81.0
	jump_button.add_theme_font_size_override("font_size", 18)
	var style := StyleBoxFlat.new()
	style.bg_color = COLORS_PUSH[0]
	style.border_color = COLORS_PUSH[1]
	style.set_border_width_all(2)
	style.set_corner_radius_all(12)
	jump_button.add_theme_stylebox_override("normal", style)
	jump_button.button_down.connect(player.request_jump)
	jump_button.pressed.connect(func() -> void: Services.play_sound("click"))
	add_child(jump_button)


## A 64 px tall button centered horizontally, top_offset px above the screen's bottom.
## colors is [background, border]. (Tooltips only show on iPad with a trackpad or pencil.)
func _make_button(
	button_name: String,
	label: String,
	tooltip: String,
	width: float,
	top_offset: float,
	font_size: int,
	corner_radius: int,
	colors: Array,
	starts_visible: bool,
	on_pressed: Callable
) -> Button:
	var button := Button.new()
	button.name = button_name
	button.text = label
	button.tooltip_text = tooltip
	button.visible = starts_visible
	button.focus_mode = Control.FOCUS_NONE
	button.mouse_filter = Control.MOUSE_FILTER_STOP
	button.anchor_left = 0.5
	button.anchor_right = 0.5
	button.anchor_top = 1.0
	button.anchor_bottom = 1.0
	button.offset_left = -width * 0.5
	button.offset_right = width * 0.5
	button.offset_top = top_offset
	button.offset_bottom = top_offset + 64.0
	button.add_theme_font_size_override("font_size", font_size)
	button.add_theme_color_override("font_color", Color(1.0, 1.0, 1.0, 1.0))
	var style := StyleBoxFlat.new()
	style.bg_color = colors[0]
	style.set_corner_radius_all(corner_radius)
	style.set_border_width_all(2)
	style.border_color = colors[1]
	button.add_theme_stylebox_override("normal", style)
	button.pressed.connect(on_pressed)
	button.pressed.connect(func() -> void: Services.play_sound("click"))
	add_child(button)
	return button


func _build_status_panel() -> void:
	status_panel = PanelContainer.new()
	status_panel.name = "StatusPanel"
	status_panel.anchor_left = 0.0
	status_panel.anchor_right = 1.0
	status_panel.anchor_top = 0.0
	status_panel.anchor_bottom = 0.0
	status_panel.offset_left = 16.0
	status_panel.offset_right = -16.0
	status_panel.offset_top = 16.0
	status_panel.offset_bottom = 158.0  # room for the OBJECTIVE line
	status_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = Color(0.04, 0.14, 0.19, 0.92)
	panel_style.set_corner_radius_all(12)
	panel_style.set_border_width_all(1)
	panel_style.border_color = Color(0.55, 0.72, 0.78, 0.9)
	panel_style.content_margin_left = 14.0
	panel_style.content_margin_right = 14.0
	panel_style.content_margin_top = 8.0
	panel_style.content_margin_bottom = 8.0
	status_panel.add_theme_stylebox_override("panel", panel_style)

	status_label = Label.new()
	status_label.name = "StatusText"
	status_label.text = interactor.get_status_text()
	status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status_label.add_theme_font_size_override("font_size", 14)
	status_label.add_theme_color_override("font_color", Color(0.93, 0.96, 0.98, 1.0))
	status_panel.add_child(status_label)
	add_child(status_panel)


## VIEW sits under PAUSE: walking, first / third person; driving, chase / cab / overhead.
func _build_view_button() -> void:
	view_button = Button.new()
	view_button.name = "ViewButton"
	view_button.text = "VIEW: 1ST"
	view_button.tooltip_text = "Switch the camera view."
	view_button.focus_mode = Control.FOCUS_NONE
	view_button.mouse_filter = Control.MOUSE_FILTER_STOP
	view_button.anchor_left = 1.0
	view_button.anchor_right = 1.0
	view_button.offset_left = -176.0
	view_button.offset_right = -24.0
	view_button.offset_top = 230.0
	view_button.offset_bottom = 284.0
	view_button.add_theme_font_size_override("font_size", 16)
	var style := StyleBoxFlat.new()
	style.bg_color = COLORS_VIEW[0]
	style.border_color = COLORS_VIEW[1]
	style.set_border_width_all(2)
	style.set_corner_radius_all(10)
	view_button.add_theme_stylebox_override("normal", style)
	view_button.pressed.connect(interactor.cycle_vehicle_view)
	add_child(view_button)
	# SIREN sits under VIEW, only while driving the ambulance.
	siren_button = view_button.duplicate(0) as Button  # look only: not VIEW's tap action
	siren_button.name = "SirenButton"
	siren_button.text = "SIREN: OFF"
	siren_button.tooltip_text = "Siren and emergency lights."
	siren_button.offset_top = 292.0
	siren_button.offset_bottom = 346.0
	var siren_style := StyleBoxFlat.new()
	siren_style.bg_color = Color(0.4, 0.06, 0.08, 0.96)
	siren_style.border_color = Color(0.6, 0.75, 1.0, 0.95)
	siren_style.set_border_width_all(2)
	siren_style.set_corner_radius_all(10)
	siren_button.add_theme_stylebox_override("normal", siren_style)
	siren_button.pressed.connect(interactor.toggle_siren)
	siren_button.visible = false
	add_child(siren_button)


## PAUSE sits at the top right, just under the status panel.
func _build_pause_button() -> void:
	pause_button = Button.new()
	pause_button.name = "PauseButton"
	pause_button.text = "PAUSE"
	pause_button.tooltip_text = "Pause the training session."
	pause_button.focus_mode = Control.FOCUS_NONE
	pause_button.mouse_filter = Control.MOUSE_FILTER_STOP
	pause_button.anchor_left = 1.0
	pause_button.anchor_right = 1.0
	pause_button.anchor_top = 0.0
	pause_button.anchor_bottom = 0.0
	pause_button.offset_left = -112.0
	pause_button.offset_right = -24.0
	pause_button.offset_top = 166.0
	pause_button.offset_bottom = 220.0
	pause_button.add_theme_font_size_override("font_size", 16)
	pause_button.pressed.connect(_on_pause_pressed)
	add_child(pause_button)


# ======================================================================================
# Blocking notice (works while paused)
# ======================================================================================

func _build_notice_panel() -> void:
	notice_panel = PanelContainer.new()
	notice_panel.name = "NoticePanel"
	notice_panel.process_mode = Node.PROCESS_MODE_ALWAYS
	notice_panel.visible = false
	notice_panel.anchor_left = 0.5
	notice_panel.anchor_right = 0.5
	notice_panel.anchor_top = 0.5
	notice_panel.anchor_bottom = 0.5
	notice_panel.offset_left = -300.0
	notice_panel.offset_right = 300.0
	notice_panel.offset_top = -130.0
	notice_panel.offset_bottom = 130.0
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.2, 0.06, 0.05, 0.96)
	style.border_color = Color(1.0, 0.62, 0.5, 0.95)
	style.set_border_width_all(2)
	style.set_corner_radius_all(14)
	style.content_margin_left = 24.0
	style.content_margin_right = 24.0
	style.content_margin_top = 18.0
	style.content_margin_bottom = 18.0
	notice_panel.add_theme_stylebox_override("panel", style)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 16)
	notice_panel.add_child(column)
	_notice_label = Label.new()
	_notice_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_notice_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_notice_label.add_theme_font_size_override("font_size", 18)
	column.add_child(_notice_label)
	_notice_button = Button.new()
	_notice_button.name = "NoticeButton"
	_notice_button.custom_minimum_size = Vector2(0.0, 64.0)
	_notice_button.focus_mode = Control.FOCUS_NONE
	_notice_button.add_theme_font_size_override("font_size", 18)
	_notice_button.pressed.connect(_on_notice_button_pressed)
	column.add_child(_notice_button)
	add_child(notice_panel)


## Milestone 19: the instructor's picture-in-picture view follows the setting, at once.
func _sync_instructor_view() -> void:
	if GameState.instructor_view and instructor_view == null:
		instructor_view = InstructorView.new()
		add_child(instructor_view)
		instructor_view.setup(owner if owner != null else get_tree().current_scene, get_viewport(), player.global_position + Vector3(0.0, 6.0, 9.0))
	elif not GameState.instructor_view and instructor_view != null:
		instructor_view.queue_free()
		instructor_view = null


## Tips sit centered under the status panel, but slide right of the instructor's
## picture-in-picture when it is open.
func _keep_tips_clear_of_instructor_view() -> void:
	if tips == null:
		return
	var shift := 0.0
	if instructor_view != null:
		var view_right := instructor_view.get_rect().end.x + 12.0
		var tips_left := size.x * 0.5 - 320.0
		shift = maxf(view_right - tips_left, 0.0)
	tips.offset_left = -320.0 + shift
	tips.offset_right = 320.0 + shift


## Creates the tips panel if needed and shows the first tip.
func show_tips_from_start() -> void:
	if tips == null:
		tips = TutorialTips.new()
		add_child(tips)
		tips.setup(player)
	else:
		tips.start()


func _build_caption_label() -> void:
	caption_label = Label.new()
	caption_label.name = "CaptionLabel"
	caption_label.visible = false
	caption_label.anchor_left = 0.25
	caption_label.anchor_right = 0.75
	caption_label.offset_top = 166.0
	caption_label.offset_bottom = 200.0
	caption_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	caption_label.add_theme_font_size_override("font_size", 18)
	caption_label.add_theme_color_override("font_color", Color(1.0, 0.95, 0.7))
	caption_label.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0))
	caption_label.add_theme_constant_override("outline_size", 6)
	caption_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(caption_label)


## A sound caption for 2.5 s (only sent when the Sound captions setting is on).
func show_caption(text: String) -> void:
	caption_label.text = text
	caption_label.visible = true
	_caption_time_left = 2.5


func show_notice(text: String, button_text: String, action: Callable) -> void:
	_notice_label.text = text
	_notice_button.text = button_text
	_notice_action = action
	notice_panel.visible = true
	_reset_touch_state()


func _on_notice_button_pressed() -> void:
	notice_panel.visible = false
	if _notice_action.is_valid():
		_notice_action.call()


func _on_cargo_incident(message: String, ambulance: Node) -> void:
	show_notice("STRETCHER FELL OUT

" + message, "RETRY FROM THE AMBULANCE", Callable(ambulance, "retry_after_cargo_fall"))


func _on_pause_pressed() -> void:
	if is_instance_valid(pause_menu):
		pause_menu.call("open")


# ======================================================================================
# Drawing: crosshair, joystick and LOOK pad
# ======================================================================================

func _draw() -> void:
	var screen_center := size * 0.5
	var crosshair := Color(1, 1, 1, 0.8)
	draw_line(screen_center + Vector2(-8, 0), screen_center + Vector2(-3, 0), crosshair, 2.0)
	draw_line(screen_center + Vector2(3, 0), screen_center + Vector2(8, 0), crosshair, 2.0)
	draw_line(screen_center + Vector2(0, -8), screen_center + Vector2(0, -3), crosshair, 2.0)
	draw_line(screen_center + Vector2(0, 3), screen_center + Vector2(0, 8), crosshair, 2.0)

	_draw_pad(_joystick_center(), joystick_offset)
	var look_center := _look_joystick_center()
	_draw_pad(look_center, look_offset)
	draw_string(
		ThemeDB.fallback_font,
		look_center + Vector2(0, -JOYSTICK_RADIUS - 12),
		"MOVE" if interactor.look_control_moves() else "LOOK",
		HORIZONTAL_ALIGNMENT_CENTER,
		-1,
		15,
		Color(0.9, 0.94, 1.0, 0.9)
	)


func _draw_pad(center: Vector2, thumb_offset: Vector2) -> void:
	draw_circle(center, JOYSTICK_RADIUS, Color(0.08, 0.10, 0.13, 0.48))
	draw_arc(center, JOYSTICK_RADIUS, 0.0, TAU, 48, Color(0.85, 0.9, 0.95, 0.75), 3.0)
	draw_circle(center + thumb_offset, 25.0, Color(0.76, 0.84, 0.91, 0.88))
