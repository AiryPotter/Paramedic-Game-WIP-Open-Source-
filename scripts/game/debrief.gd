extends RefCounted
class_name Debrief

## Milestone 17: turns the session's event log into an explained score.
##
##   - Debrief.build(GameState.get_event_log(), GameState.active_scenario) returns a plain
##     Dictionary that the hospital's debrief screen shows; nothing is saved (maintainer
##     decision: session only, no student names).
##   - Only NON-CLINICAL parts are scored: equipment care, stretcher handling, loading and
##     security, driving, and time. Clinical categories (scene safety, assessment, backup,
##     handover accuracy) are listed as not scored until approved protocol content exists.
##   - Every point lost comes with a short reason.
##   - Weights come from the scenario's scoring_criteria when present (keys below), so they
##     can be tuned without code; otherwise the defaults here are used.

const DEFAULTS := {
	"category_max": 20,
	"kole_crack_penalty": 10,
	"stretcher_impact_penalty": 4,
	"cargo_fall_penalty": 15,
	"vehicle_collision_penalty": 5,
	"speeding_penalty": 3,
	"target_minutes": 12.0,
}

const NOT_SCORED_CATEGORIES := ["Scene safety", "Patient assessment", "Backup requests", "Handover accuracy"]
const NOT_SCORED_REASON := "Not scored yet: awaiting approved protocol content."

## Plain-language lines for the timeline. Events not listed are left out.
const TIMELINE_TEXT := {
	"scenario_started": "Call started",
	"equipment_taken": "Took %s from the ambulance",
	"patient_assessed": "Mannequin assessed",
	"stretcher_lowered": "Stretcher lowered",
	"patient_secured_to_stretcher": "Mannequin secured on the stretcher",
	"stretcher_raised": "Stretcher raised",
	"stretcher_hard_impact": "Stretcher hit something hard",
	"kole_screen_cracked": "KOLE screen cracked",
	"stretcher_loaded_into_ambulance": "Stretcher loaded into the ambulance",
	"cargo_fell_out": "Stretcher fell out: rear doors not secured",
	"cargo_retry": "Retried from the ambulance",
	"vehicle_collision": "Collision while driving",
	"speeding_in_town": "Over 30 km/h in town",
	"siren_on": "Siren and lights on",
	"siren_off": "Siren and lights off",
	"traffic_pulled_over": "A car pulled over for the siren",
	"ambulance_arrived_at_hospital": "Arrived in the hospital bay",
	"handover_completed": "Handover to hospital staff",
}


static func build(event_log: Array, scenario: ScenarioDefinition = null) -> Dictionary:
	var weights := DEFAULTS.duplicate()
	if scenario != null:
		for key in scenario.scoring_criteria:
			if weights.has(key):
				weights[key] = scenario.scoring_criteria[key]
	var counts := {}
	var end_time := 0.0
	for entry in event_log:
		var name: String = entry.get("event", "")
		counts[name] = int(counts.get(name, 0)) + 1
		end_time = maxf(end_time, float(entry.get("time_seconds", 0.0)))
	var top: int = int(weights["category_max"])

	var categories: Array = []
	categories.append(_category("Equipment care", top, [
		[int(counts.get("kole_screen_cracked", 0)), int(weights["kole_crack_penalty"]), "KOLE screen cracked (%d)"],
	], "No equipment damaged."))
	categories.append(_category("Stretcher handling", top, [
		[int(counts.get("stretcher_hard_impact", 0)), int(weights["stretcher_impact_penalty"]), "Hard stretcher impacts (%d)"],
	], "No hard stretcher impacts."))
	categories.append(_category("Loading and security", top, [
		[int(counts.get("cargo_fell_out", 0)), int(weights["cargo_fall_penalty"]), "Stretcher fell out: rear doors not closed and latched (%d)"],
	], "Doors closed and latched before moving."))
	categories.append(_category("Driving", top, [
		[int(counts.get("vehicle_collision", 0)), int(weights["vehicle_collision_penalty"]), "Collisions while driving (%d)"],
		[int(counts.get("speeding_in_town", 0)), int(weights["speeding_penalty"]), "Over 30 km/h in town (%d)"],
	], "Smooth, collision-free driving within the town limit."))
	categories.append(_timing_category(top, end_time, float(weights["target_minutes"]), counts.has("handover_completed")))

	var total := 0
	var max_total := 0
	var went_well: Array[String] = []
	var to_improve: Array[String] = []
	for category in categories:
		total += int(category["score"])
		max_total += int(category["max"])
		if int(category["score"]) == int(category["max"]):
			went_well.append("%s: %s" % [category["name"], category["reasons"][0]])
		else:
			for reason in category["reasons"]:
				to_improve.append("%s: %s" % [category["name"], reason])
	for name in NOT_SCORED_CATEGORIES:
		categories.append({"name": name, "score": 0, "max": 0, "scored": false, "reasons": [NOT_SCORED_REASON]})

	return {
		"total": total,
		"max_total": max_total,
		"categories": categories,
		"went_well": went_well,
		"to_improve": to_improve,
		"timeline": _timeline(event_log),
	}


## One category: starts full, loses penalty points per occurrence (never below zero).
static func _category(category_name: String, top: int, rules: Array, clean_reason: String) -> Dictionary:
	var score := top
	var reasons: Array[String] = []
	for rule in rules:
		var count: int = rule[0]
		if count > 0:
			var lost := mini(count * int(rule[1]), score)
			score -= lost
			reasons.append((rule[2] % count) + " — %d points" % -lost)
	if reasons.is_empty():
		reasons.append(clean_reason)
	return {"name": category_name, "score": score, "max": top, "scored": true, "reasons": reasons}


## Full marks within the target time, falling to zero at twice the target.
static func _timing_category(top: int, seconds: float, target_minutes: float, finished: bool) -> Dictionary:
	var minutes := seconds / 60.0
	var score := top
	if not finished:
		score = 0
	elif minutes > target_minutes:
		score = roundi(top * clampf(2.0 - minutes / target_minutes, 0.0, 1.0))
	var reason := "Call completed in %s (target %d min)." % [_clock(seconds), roundi(target_minutes)]
	if not finished:
		reason = "Call not finished yet (%s so far)." % _clock(seconds)
	return {"name": "Time", "score": score, "max": top, "scored": true, "reasons": [reason]}


static func _timeline(event_log: Array) -> Array[String]:
	var lines: Array[String] = []
	for entry in event_log:
		var name: String = entry.get("event", "")
		if not TIMELINE_TEXT.has(name):
			continue
		var text: String = TIMELINE_TEXT[name]
		if text.contains("%s"):
			text = text % str(entry.get("details", {}).get("item", "equipment"))
		lines.append("%s  %s" % [_clock(float(entry.get("time_seconds", 0.0))), text])
	return lines


static func _clock(seconds: float) -> String:
	var whole := roundi(seconds)
	return "%d:%02d" % [whole / 60, whole % 60]
