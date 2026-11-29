extends CanvasLayer

## ScreenFade autoload: a black layer over everything, used to fade between scenes
## (the hospital arrival, Milestone 16). It survives scene changes because it is an
## autoload, so it can fade out in one scene and back in in the next.
##   ScreenFade.transition_to("res://scenes/hospital/hospital_interior.tscn")

const FADE_TIME: float = 0.8

var _cover: ColorRect
var _busy: bool = false


func _ready() -> void:
	layer = 100
	process_mode = Node.PROCESS_MODE_ALWAYS
	_cover = ColorRect.new()
	_cover.color = Color(0.0, 0.0, 0.0, 0.0)
	_cover.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cover.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_cover)


func is_busy() -> bool:
	return _busy


## Fades to black, changes scene, then fades back in. Ignored while already fading.
func transition_to(scene_path: String) -> void:
	if _busy:
		return
	_busy = true
	_cover.mouse_filter = Control.MOUSE_FILTER_STOP  # no taps while the screen is black
	var fade_out := create_tween()
	fade_out.tween_property(_cover, "color:a", 1.0, FADE_TIME)
	await fade_out.finished
	get_tree().paused = false
	get_tree().change_scene_to_file(scene_path)
	await get_tree().process_frame
	await get_tree().process_frame
	var fade_in := create_tween()
	fade_in.tween_property(_cover, "color:a", 0.0, FADE_TIME)
	await fade_in.finished
	_cover.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_busy = false
