extends RefCounted
class_name Services

## Safe access to the optional autoloads: ScreenFade (Milestone 16), AudioManager
## (Milestone 18) and Session (Milestone 19).
##
## Why: on the iPad, project.godot was once restored from an older copy and lost an
## autoload entry (claude_handoff/2026-11-29.md). Scripts that name an autoload directly
## then fail to load at all. Going through Services instead, a missing autoload only means
## "no sound" or "no fade", and the QA check "Required autoloads are registered" names
## what is missing. GameState stays a direct name: the game cannot run without it.
##
## Required in project.godot → [autoload], in this order:
##   GameState, ScreenFade, AudioManager, Session

const REQUIRED_AUTOLOADS: Array[String] = ["GameState", "ScreenFade", "AudioManager", "Session"]


static func get_autoload(autoload_name: String) -> Node:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:
		return null
	return tree.root.get_node_or_null(autoload_name)


## Names of required autoloads that are not running (empty when all is well).
static func missing_autoloads() -> Array[String]:
	var missing: Array[String] = []
	for autoload_name in REQUIRED_AUTOLOADS:
		if get_autoload(autoload_name) == null:
			missing.append(autoload_name)
	return missing


# --- Sound (AudioManager) ---------------------------------------------------------------

static func play_sound(sound_name: String, caption: String = "") -> void:
	var audio := get_autoload("AudioManager")
	if audio != null:
		audio.call("play", sound_name, caption)


static func set_engine_sound(running: bool, speed_share: float = 0.0) -> void:
	var audio := get_autoload("AudioManager")
	if audio != null:
		audio.call("set_engine", running, speed_share)


static func set_siren_sound(on: bool) -> void:
	var audio := get_autoload("AudioManager")
	if audio != null:
		audio.call("set_siren", on)


static func is_siren_playing() -> bool:
	var audio := get_autoload("AudioManager")
	return audio != null and bool(audio.call("is_siren_playing"))


# --- Participants (Session) -------------------------------------------------------------

static func join_session(participant_id: String, role: String, display_name: String) -> void:
	var session := get_autoload("Session")
	if session != null:
		session.call("join", participant_id, role, display_name)


static func leave_session(participant_id: String) -> void:
	var session := get_autoload("Session")
	if session != null:
		session.call("leave", participant_id)


static func session_has_role(role: String) -> bool:
	var session := get_autoload("Session")
	return session != null and bool(session.call("has_role", role))


# --- Scene fades (ScreenFade) -----------------------------------------------------------

## Fades to black into a scene; without ScreenFade it just changes scene.
static func fade_to_scene(scene_path: String) -> void:
	var fade := get_autoload("ScreenFade")
	if fade != null:
		fade.call("transition_to", scene_path)
		return
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null:
		tree.paused = false
		tree.change_scene_to_file(scene_path)
