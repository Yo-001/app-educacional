class_name ProgressStore
extends RefCounted

const SRS_INTERVAL_DAYS := [1, 3, 7, 21]
const MAX_SESSION_LOG := 30

var save_path: String = "user://progress.json"
var coins: int = 0
var stars: int = 0
var srs: Dictionary = {}
var family_code: String = ""
var last_sync_updated_at: int = 0
var ex_done: int = 0
var ex_right: int = 0
var session_log: Array = []
var exam_plans: Array = []
var owned_items: Array[String] = []
var worn_items: Dictionary = {}
var intro_done: Dictionary = {}
var simon_best: int = 0
var colored_album: Array[String] = []


func _init(p_save_path: String = "user://progress.json") -> void:
	save_path = p_save_path


func _cap_session_log(raw_log: Variant) -> Array:
	var out: Array = []
	if raw_log is Array:
		for item in (raw_log as Array):
			if item is Dictionary:
				out.append((item as Dictionary).duplicate(true))
	if out.size() > MAX_SESSION_LOG:
		out = out.slice(out.size() - MAX_SESSION_LOG, out.size())
	return out


func _clone_exam_plans(raw_plans: Variant) -> Array:
	var out: Array = []
	if raw_plans is Array:
		for item in (raw_plans as Array):
			if item is Dictionary:
				out.append((item as Dictionary).duplicate(true))
	return out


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
	family_code = str(data.get("family_code", "")).strip_edges()
	last_sync_updated_at = maxi(0, int(data.get("last_sync_updated_at", 0)))
	ex_done = maxi(0, int(data.get("ex_done", 0)))
	ex_right = maxi(0, int(data.get("ex_right", 0)))
	session_log = _cap_session_log(data.get("session_log", []))
	exam_plans = _clone_exam_plans(data.get("exam_plans", []))
	owned_items.clear()
	var raw_owned: Variant = data.get("owned_items", [])
	if raw_owned is Array:
		for item in (raw_owned as Array):
			var s := str(item).strip_edges()
			if not s.is_empty() and not owned_items.has(s):
				owned_items.append(s)
	worn_items = {}
	var raw_worn: Variant = data.get("worn_items", {})
	if raw_worn is Dictionary:
		for k in (raw_worn as Dictionary).keys():
			var sk := str(k).strip_edges()
			var sv := str((raw_worn as Dictionary)[k]).strip_edges()
			if not sk.is_empty() and not sv.is_empty():
				worn_items[sk] = sv
	intro_done = {}
	var raw_intro: Variant = data.get("intro_done", {})
	if raw_intro is Dictionary:
		for k in (raw_intro as Dictionary).keys():
			var sk := str(k).strip_edges()
			if not sk.is_empty() and bool((raw_intro as Dictionary)[k]):
				intro_done[sk] = true
	simon_best = maxi(0, int(data.get("simon_best", 0)))
	colored_album.clear()
	var raw_album: Variant = data.get("colored_album", [])
	if raw_album is Array:
		for item in (raw_album as Array):
			var s := str(item).strip_edges()
			if not s.is_empty() and not colored_album.has(s):
				colored_album.append(s)
	return true


func save_progress() -> bool:
	var file := FileAccess.open(save_path, FileAccess.WRITE)
	if file == null:
		return false
	session_log = _cap_session_log(session_log)
	var payload := {
		"coins": coins,
		"stars": stars,
		"srs": srs,
		"family_code": family_code,
		"last_sync_updated_at": last_sync_updated_at,
		"ex_done": ex_done,
		"ex_right": ex_right,
		"session_log": session_log,
		"exam_plans": exam_plans,
		"owned_items": owned_items,
		"worn_items": worn_items,
		"intro_done": intro_done,
		"simon_best": simon_best,
		"colored_album": colored_album,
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

	ex_done += 1
	if correct:
		ex_right += 1

	srs[ex_id] = entry
	save_progress()
	return entry.duplicate()


func get_coins() -> int:
	return coins


func get_stars() -> int:
	return stars


func get_family_code() -> String:
	return family_code


func set_family_code(code: String) -> void:
	family_code = code.strip_edges()
	save_progress()


func get_last_sync_updated_at() -> int:
	return last_sync_updated_at


func set_last_sync_updated_at(ts: int) -> void:
	last_sync_updated_at = maxi(0, ts)
	save_progress()


func get_ex_done() -> int:
	return ex_done


func set_ex_done(value: int) -> void:
	ex_done = maxi(0, value)
	save_progress()


func get_ex_right() -> int:
	return ex_right


func set_ex_right(value: int) -> void:
	ex_right = maxi(0, value)
	save_progress()


func get_session_log() -> Array:
	return _cap_session_log(session_log)


func set_session_log(entries: Array) -> void:
	session_log = _cap_session_log(entries)
	save_progress()


func append_session_log(entry: Dictionary) -> void:
	var updated := _cap_session_log(session_log)
	updated.append(entry.duplicate(true))
	session_log = _cap_session_log(updated)
	save_progress()


func get_exam_plans() -> Array:
	return _clone_exam_plans(exam_plans)


func set_exam_plans(plans: Array) -> void:
	exam_plans = _clone_exam_plans(plans)
	save_progress()


func get_srs_entry(ex_id: String) -> Dictionary:
	if srs.has(ex_id) and srs[ex_id] is Dictionary:
		return (srs[ex_id] as Dictionary).duplicate()
	return {}


func get_owned_items() -> Array[String]:
	var out: Array[String] = []
	for item_id in owned_items:
		out.append(item_id)
	return out


func has_owned_item(item_id: String) -> bool:
	return owned_items.has(item_id)


func add_owned_item(item_id: String) -> void:
	var clean := item_id.strip_edges()
	if clean.is_empty():
		return
	if not owned_items.has(clean):
		owned_items.append(clean)
	save_progress()


func buy_item(item_id: String, price: int) -> bool:
	var clean := item_id.strip_edges()
	if clean.is_empty() or price < 0 or coins < price or has_owned_item(clean):
		return false
	coins -= price
	owned_items.append(clean)
	save_progress()
	return true


func get_worn_items() -> Dictionary:
	return worn_items.duplicate(true)


func set_worn_item(slot: String, item_id: String) -> void:
	var clean_slot := slot.strip_edges()
	if clean_slot.is_empty():
		return
	var clean_id := item_id.strip_edges()
	if clean_id.is_empty():
		worn_items.erase(clean_slot)
	else:
		worn_items[clean_slot] = clean_id
	save_progress()


func get_worn_item(slot: String) -> String:
	return str(worn_items.get(slot, ""))


func is_intro_done(topic_id: String) -> bool:
	return bool(intro_done.get(topic_id, false))


func mark_intro_done(topic_id: String) -> void:
	var clean := topic_id.strip_edges()
	if clean.is_empty():
		return
	intro_done[clean] = true
	save_progress()


func get_intro_done() -> Dictionary:
	return intro_done.duplicate(true)


func get_simon_best() -> int:
	return simon_best


func update_simon_best(score: int) -> bool:
	if score > simon_best:
		simon_best = score
		save_progress()
		return true
	return false


func get_colored_album() -> Array[String]:
	var out: Array[String] = []
	for art_id in colored_album:
		out.append(art_id)
	return out


func has_colored_art(art_id: String) -> bool:
	return colored_album.has(art_id.strip_edges())


func mark_colored_done(art_id: String) -> void:
	var clean := art_id.strip_edges()
	if not clean.is_empty() and not colored_album.has(clean):
		colored_album.append(clean)
		save_progress()
