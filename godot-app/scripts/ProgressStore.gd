class_name ProgressStore
extends RefCounted

const SRS_INTERVAL_DAYS := [1, 3, 7, 21]

var save_path: String = "user://progress.json"
var coins: int = 0
var stars: int = 0
var srs: Dictionary = {}


func _init(p_save_path: String = "user://progress.json") -> void:
	save_path = p_save_path


func load_progress() -> bool:
	if not FileAccess.file_exists(save_path):
		return false
	var file := FileAccess.open(save_path, FileAccess.READ)
	if file == null:
		return false
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	file.close()
	if not (parsed is Dictionary):
		return false
	var data: Dictionary = parsed
	coins = maxi(0, int(data.get("coins", 0)))
	stars = maxi(0, int(data.get("stars", 0)))
	var raw_srs: Variant = data.get("srs", {})
	srs = raw_srs.duplicate(true) if raw_srs is Dictionary else {}
	return true


func save_progress() -> bool:
	var file := FileAccess.open(save_path, FileAccess.WRITE)
	if file == null:
		return false
	var payload := {
		"coins": coins,
		"stars": stars,
		"srs": srs,
	}
	file.store_string(JSON.stringify(payload))
	file.close()
	return true


func add_rewards(stars_delta: int, coins_delta: int) -> void:
	stars = maxi(0, stars + stars_delta)
	coins = maxi(0, coins + coins_delta)
	save_progress()


func record_result(ex_id: String, correct: bool, now_unix: int = -1) -> Dictionary:
	var now := int(Time.get_unix_time_from_system()) if now_unix < 0 else now_unix
	var is_new := not srs.has(ex_id) or not (srs[ex_id] is Dictionary)
	var entry: Dictionary = (srs[ex_id] as Dictionary).duplicate() if not is_new else {
		"box": 0,
		"wrong_count": 0,
		"right_count": 0,
		"next_due_unix": now,
		"last_result": "",
	}

	if correct:
		var prev_box := int(entry.get("box", 0))
		var prev_last := str(entry.get("last_result", ""))
		var next_box := 0 if (is_new or prev_last == "wrong") else mini(prev_box + 1, SRS_INTERVAL_DAYS.size() - 1)
		entry["box"] = next_box
		entry["right_count"] = int(entry.get("right_count", 0)) + 1
		entry["next_due_unix"] = now + int(SRS_INTERVAL_DAYS[next_box]) * 86400
		entry["last_result"] = "right"
	else:
		entry["box"] = 0
		entry["wrong_count"] = int(entry.get("wrong_count", 0)) + 1
		entry["next_due_unix"] = now
		entry["last_result"] = "wrong"

	srs[ex_id] = entry
	save_progress()
	return entry.duplicate()


func get_coins() -> int:
	return coins


func get_stars() -> int:
	return stars


func get_srs_entry(ex_id: String) -> Dictionary:
	if srs.has(ex_id) and srs[ex_id] is Dictionary:
		return (srs[ex_id] as Dictionary).duplicate()
	return {}
