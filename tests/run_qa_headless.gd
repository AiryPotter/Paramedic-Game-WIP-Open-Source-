extends SceneTree

## Runs the QA suite on a computer without opening a window. Not used by the game.
## Example: godot --headless --fixed-fps 60 --path . --script res://tests/run_qa_headless.gd
##
## The test suite needs an iPad-sized viewport for touch-layout checks; fixed-fps keeps
## camera-transition and timing assertions deterministic.

const QA_VIEW_SIZE := Vector2i(1366, 1024)


func _initialize() -> void:
	var test_viewport := SubViewport.new()
	test_viewport.size = QA_VIEW_SIZE
	test_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(test_viewport)
	await process_frame

	var runner_scene := load("res://tests/qa_runner.tscn") as PackedScene
	var qa_runner := runner_scene.instantiate()
	qa_runner.connect("suite_completed", _on_suite_completed)
	test_viewport.add_child(qa_runner)


func _on_suite_completed(_passed_count: int, _failed_count: int) -> void:
	quit()
