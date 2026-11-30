extends Control
class_name InstructorView

## Milestone 19: the instructor's picture-in-picture view on the student's iPad.
##
##   - A SubViewport that shares the game world draws it a second time from the
##     SpectatorPawn (invisible, no collisions). Its camera lives inside the SubViewport,
##     so the student's own camera is untouched.
##   - Instructor controls sit on the view itself: drag in the picture to look; pads for
##     MODE (free / follow student / stretcher / ambulance), FWD, BACK, UP, DOWN, FAST.
##     Every touch is tracked by its finger, so they never interfere with the student's
##     joysticks; the student's controls ignore touches over this view (group
##     "touch_blocker").
##   - Runs while the game is paused. Placed top left and sized so it never covers the
##     student's left joystick, at any text size.
##   - Costs a second render: kept small, without anti-aliasing.
## Created by ui/mobile_controls.gd when the INSTRUCTOR VIEW setting is on. Joins the
## Session as the "instructor" spectator. See documentation/ARCHITECTURE.md.

const TOP: float = 170.0
const LEFT: float = 16.0
const MAX_PICTURE_WIDTH: float = 440.0
const PAD_ROW_HEIGHT: float = 56.0
const LOOK_SENSITIVITY: float = 0.006

var pawn: SpectatorPawn
var picture: SubViewport
var picture_camera: Camera3D
var mode_label: Label

var _container: SubViewportContainer
var _pads: Dictionary = {}                   ## name → HoldPad
var _look_touch: int = -1


## world_root: the training scene (the spectator lives there); game_viewport: the
## student's view, whose world the picture shares.
func setup(world_root: Node, game_viewport: Viewport, start_position: Vector3) -> void:
	name = "InstructorView"
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group("touch_blocker")
	mouse_filter = Control.MOUSE_FILTER_STOP

	pawn = SpectatorPawn.new()
	pawn.name = "InstructorSpectator"
	world_root.add_child(pawn)
	pawn.global_position = start_position

	_container = SubViewportContainer.new()
	_container.stretch = true
	_container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_container)
	picture = SubViewport.new()
	picture.world_3d = game_viewport.world_3d    # same world, drawn a second time
	picture.msaa_3d = Viewport.MSAA_DISABLED      # cheaper on the iPad
	picture.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_container.add_child(picture)
	picture_camera = Camera3D.new()
	picture_camera.fov = 70.0
	picture_camera.far = 320.0
	picture.add_child(picture_camera)
	picture_camera.make_current()

	var frame := Panel.new()
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.draw_center = false
	style.border_color = Color(1.0, 0.85, 0.3, 0.95)
	style.set_border_width_all(3)
	frame.add_theme_stylebox_override("panel", style)
	frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_container.add_child(frame)

	mode_label = Label.new()
	mode_label.position = Vector2(10.0, 6.0)
	mode_label.add_theme_font_size_override("font_size", 14)
	mode_label.add_theme_color_override("font_color", Color(1.0, 0.9, 0.5))
	mode_label.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	mode_label.add_theme_constant_override("outline_size", 5)
	add_child(mode_label)

	for pad_name in ["MODE", "FWD", "BACK", "UP", "DOWN", "FAST"]:
		var pad := HoldPad.new()
		pad.name = "Pad" + pad_name
		pad.text = pad_name
		add_child(pad)
		_pads[pad_name] = pad
	(_pads["MODE"] as HoldPad).tapped.connect(pawn.cycle_mode)
	(_pads["FAST"] as HoldPad).tapped.connect(func() -> void: pawn.fast = not pawn.fast)
	Services.join_session("instructor", "spectator", "Instructor")
	_layout()


func _exit_tree() -> void:
	Services.leave_session("instructor")
	if is_instance_valid(pawn):
		pawn.queue_free()


## Picture size: as wide as allowed, but never down over the student's left joystick.
func _layout() -> void:
	var screen := get_viewport_rect().size
	var joystick_top := GameState.move_joystick_position.y * screen.y - 78.0
	var available_height := maxf(joystick_top - TOP - PAD_ROW_HEIGHT - 8.0, 120.0)
	var width := minf(MAX_PICTURE_WIDTH, available_height * 4.0 / 3.0)
	var height := width * 3.0 / 4.0
	position = Vector2(LEFT, TOP)
	size = Vector2(width, height + PAD_ROW_HEIGHT + 4.0)
	_container.position = Vector2.ZERO
	_container.size = Vector2(width, height)
	var pad_width := width / _pads.size()
	var index := 0
	for pad_name in _pads:
		var pad: HoldPad = _pads[pad_name]
		pad.position = Vector2(index * pad_width, height + 4.0)
		pad.size = Vector2(pad_width - 4.0, PAD_ROW_HEIGHT)
		index += 1


func _process(_delta: float) -> void:
	_layout()
	if not is_instance_valid(pawn):
		return
	var forward := float((_pads["FWD"] as HoldPad).held) - float((_pads["BACK"] as HoldPad).held)
	pawn.move_input = Vector2(0.0, forward)
	pawn.rise_input = float((_pads["UP"] as HoldPad).held) - float((_pads["DOWN"] as HoldPad).held)
	picture_camera.global_transform = pawn.get_camera_transform()
	mode_label.text = "INSTRUCTOR · %s%s" % [pawn.get_mode_label(), " · FAST" if pawn.fast else ""]
	(_pads["FAST"] as HoldPad).lit = pawn.fast


## Drag in the picture to look (one finger, tracked by its touch index).
func _gui_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		if touch.pressed and _container.get_rect().has_point(touch.position):
			_look_touch = touch.index
		elif not touch.pressed and touch.index == _look_touch:
			_look_touch = -1
		accept_event()
	elif event is InputEventScreenDrag and (event as InputEventScreenDrag).index == _look_touch:
		pawn.apply_look((event as InputEventScreenDrag).relative * LOOK_SENSITIVITY)
		accept_event()
	elif event is InputEventMouseMotion and event.device != InputEvent.DEVICE_ID_EMULATION 			and ((event as InputEventMouseMotion).button_mask & MOUSE_BUTTON_MASK_LEFT) != 0:
		# Real mouse only (computer); touches also arrive as copied mouse events, ignored.
		pawn.apply_look((event as InputEventMouseMotion).relative * LOOK_SENSITIVITY)
		accept_event()


## A touch pad that is "held" while a finger is on it (tracked by touch index, so it
## works alongside other fingers), and emits tapped when pressed.
class HoldPad extends Panel:
	signal tapped
	var text: String = ""
	var held: bool = false
	var lit: bool = false
	var _touch: int = -1

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP
		var style := StyleBoxFlat.new()
		style.bg_color = Color(0.12, 0.12, 0.08, 0.92)
		style.border_color = Color(1.0, 0.85, 0.3, 0.9)
		style.set_border_width_all(2)
		style.set_corner_radius_all(8)
		add_theme_stylebox_override("panel", style)
		var label := Label.new()
		label.text = text
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		label.add_theme_font_size_override("font_size", 13)
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(label)

	func _process(_delta: float) -> void:
		modulate = Color(1.3, 1.2, 0.8) if held or lit else Color(1, 1, 1)

	func press() -> void:
		held = true
		tapped.emit()

	func release() -> void:
		held = false
		_touch = -1

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventScreenTouch:
			var touch := event as InputEventScreenTouch
			if touch.pressed:
				_touch = touch.index
				press()
			elif touch.index == _touch:
				release()
			accept_event()
		elif event is InputEventMouseButton and event.device != InputEvent.DEVICE_ID_EMULATION 				and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
			# Real mouse only; on the iPad each touch also arrives as a copied mouse click.
			if (event as InputEventMouseButton).pressed:
				press()
			else:
				release()
			accept_event()
