extends Node

## Session autoload (Milestone 19 framework, from claude_suggestions/
## 2026-11-28-spectator-and-player-two-design.md): who is taking part in this session.
##
##   - Today: the student, plus the instructor while the instructor view is on.
##   - Later: a second device or Player Two joins here; the rest of the game asks the
##     Session instead of assuming there is only one person.
##   - Each participant is a small Dictionary: {"id", "role", "display_name"}.
##     Roles: "student", "spectator", later "player_two".

signal participant_joined(participant: Dictionary)
signal participant_left(participant_id: String)

var _participants: Dictionary = {}           ## id → participant


func _ready() -> void:
	join("student", "student", "Student")


func join(participant_id: String, role: String, display_name: String) -> Dictionary:
	var participant := {"id": participant_id, "role": role, "display_name": display_name}
	_participants[participant_id] = participant
	participant_joined.emit(participant)
	return participant


func leave(participant_id: String) -> void:
	if _participants.erase(participant_id):
		participant_left.emit(participant_id)


func get_participants() -> Array:
	return _participants.values()


func has_role(role: String) -> bool:
	for participant in _participants.values():
		if participant["role"] == role:
			return true
	return false
