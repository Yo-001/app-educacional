class_name ProgressStore
extends RefCounted

const SRS_INTERVAL_DAYS := [1, 3, 7, 21]
const MAX_SESSION_LOG := 30

var save_path: String = "user://progress.json"
var coins: int = 0
var total_earned: int = 0
var total_spent: int = 0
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
var sticker_board: Array = []
var intro_done: Dictionary = {}
var simon_best: int = 0
var colored_album: Array[String] = []
var child_name: String = "Maitê"
var parent_pin: String = ""
var pending_video_errors: Array = []
var cur_dif: int = 1
var dif_streak: int = 0
var subject_stats: Dictionary = {}
var exam_daily_done: Dictionary = {}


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


func _sanitize_board(raw_board: Variant) -> Array:
	var out: Array = []
	if raw_board is Array:
		for item in (raw_board as Array):
			if item is Dictionary:
				var d := item as Dictionary
				var sid := str(d.get("id", "")).strip_edges()
				if not sid.is_empty():
					out.append({
						"id": sid,
						"x": clampf(float(d.get("x", 15.0)), 0.0, 94.0),
						"y": clampf(float(d.get("y", 20.0)), 0.0, 90.0),
					})
	return out


func _sanitize_pin(raw_pin: String) -> String:
	var clean := raw_pin.strip_edges()
	if clean.length() != 4:
		return ""
	for i in range(4):
		var cp := clean.unicode_at(i)
		if cp < 48 or cp > 57:
			return ""
	return clean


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
	total_earned = maxi(0, int(data.get("total_earned", 0)))
	total_spent = maxi(0, int(data.get("total_spent", 0)))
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
	var loaded_name := str(data.get("child_name", "Maitê")).strip_edges()
	child_name = loaded_name if not loaded_name.is_empty() else "Maitê"
	parent_pin = _sanitize_pin(str(data.get("parent_pin", "")))
	sticker_board = _sanitize_board(data.get("sticker_board", []))
	pending_video_errors.clear()
	var raw_pve: Variant = data.get("pending_video_errors", [])
	if raw_pve is Array:
		for item in (raw_pve as Array):
			if item is Dictionary and pending_video_errors.size() < 6:
				pending_video_errors.append((item as Dictionary).duplicate(true))
	cur_dif = clampi(int(data.get("cur_dif", 1)), 1, 3)
	dif_streak = int(data.get("dif_streak", 0))
	subject_stats = {}
	var raw_stats: Variant = data.get("subject_stats", {})
	if raw_stats is Dictionary:
		for k in (raw_stats as Dictionary).keys():
			var sk := str(k).strip_edges()
			var sv: Variant = (raw_stats as Dictionary)[k]
			if not sk.is_empty() and sv is Dictionary:
				var d := sv as Dictionary
				subject_stats[sk] = {
					"done": maxi(0, int(d.get("done", 0))),
					"right": maxi(0, int(d.get("right", 0))),
				}
	exam_daily_done = {}
	var raw_daily: Variant = data.get("exam_daily_done", {})
	if raw_daily is Dictionary:
		for k in (raw_daily as Dictionary).keys():
			var sk := str(k).strip_edges()
			if not sk.is_empty():
				exam_daily_done[sk] = maxi(0, int((raw_daily as Dictionary)[k]))
	return true


func save_progress() -> bool:
	var file := FileAccess.open(save_path, FileAccess.WRITE)
	if file == null:
		return false
	session_log = _cap_session_log(session_log)
	var payload := {
		"coins": coins,
		"total_earned": total_earned,
		"total_spent": total_spent,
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
		"sticker_board": sticker_board,
		"intro_done": intro_done,
		"simon_best": simon_best,
		"colored_album": colored_album,
		"child_name": child_name,
		"parent_pin": parent_pin,
		"pending_video_errors": pending_video_errors,
		"cur_dif": cur_dif,
		"dif_streak": dif_streak,
		"subject_stats": subject_stats,
		"exam_daily_done": exam_daily_done,
	}
	file.store_string(JSON.stringify(payload))
	file.close()
	return true


func add_rewards(stars_delta: int, coins_delta: int) -> void:
	stars = maxi(0, stars + stars_delta)
	coins = maxi(0, coins + coins_delta)
	if coins_delta > 0:
		total_earned += coins_delta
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
	total_spent += price
	owned_items.append(clean)
	save_progress()
	return true


func get_total_earned() -> int:
	return total_earned


func get_total_spent() -> int:
	return total_spent


func get_sticker_board() -> Array:
	return _sanitize_board(sticker_board)


func set_sticker_board(entries: Array) -> void:
	sticker_board = _sanitize_board(entries)
	save_progress()


func add_board_sticker(item_id: String, x_pct: float = -1.0, y_pct: float = -1.0) -> void:
	var clean := item_id.strip_edges()
	if clean.is_empty():
		return
	var idx := sticker_board.size()
	var px := x_pct if x_pct >= 0.0 else float((idx * 19 + 10) % 78)
	var py := y_pct if y_pct >= 0.0 else float(((idx / 4) * 24 + 14) % 72)
	sticker_board.append({
		"id": clean,
		"x": clampf(px, 0.0, 94.0),
		"y": clampf(py, 0.0, 90.0),
	})
	save_progress()


func remove_board_sticker(index: int) -> void:
	if index >= 0 and index < sticker_board.size():
		sticker_board.remove_at(index)
		save_progress()


func clear_sticker_board() -> void:
	sticker_board.clear()
	save_progress()


func get_parent_pin() -> String:
	return parent_pin


func has_parent_pin() -> bool:
	return parent_pin.length() == 4


func set_parent_pin(pin: String) -> bool:
	var raw := pin.strip_edges()
	if raw.is_empty():
		parent_pin = ""
		save_progress()
		return true
	var sanitized := _sanitize_pin(raw)
	if sanitized.is_empty():
		return false
	parent_pin = sanitized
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


func get_child_name() -> String:
	return child_name


func set_child_name(nm: String) -> void:
	var clean := nm.strip_edges()
	child_name = clean if not clean.is_empty() else "Maitê"
	save_progress()


func get_pending_video_errors() -> Array:
	var out: Array = []
	for item in pending_video_errors:
		if item is Dictionary:
			out.append((item as Dictionary).duplicate(true))
	return out


func set_pending_video_errors(errs: Array) -> void:
	pending_video_errors.clear()
	for item in errs:
		if item is Dictionary and pending_video_errors.size() < 6:
			pending_video_errors.append((item as Dictionary).duplicate(true))
	save_progress()


func clear_pending_video_errors() -> void:
	pending_video_errors.clear()
	save_progress()


func get_cur_dif() -> int:
	return cur_dif


func update_adaptive_difficulty(correct: bool) -> int:
	if correct:
		dif_streak = 1 if dif_streak < 0 else (dif_streak + 1)
		if dif_streak >= 3:
			if cur_dif < 3:
				cur_dif += 1
			dif_streak = 0
	else:
		dif_streak = -1 if dif_streak > 0 else (dif_streak - 1)
		if dif_streak <= -2:
			if cur_dif > 1:
				cur_dif -= 1
			dif_streak = 0
	save_progress()
	return cur_dif


func record_subject_answer(subject: String, correct: bool) -> void:
	var clean := subject.strip_edges()
	if clean.is_empty():
		return
	var entry: Dictionary = subject_stats[clean].duplicate() if (subject_stats.has(clean) and subject_stats[clean] is Dictionary) else {"done": 0, "right": 0}
	entry["done"] = int(entry.get("done", 0)) + 1
	if correct:
		entry["right"] = int(entry.get("right", 0)) + 1
	subject_stats[clean] = entry
	save_progress()


func get_subject_stats() -> Dictionary:
	return subject_stats.duplicate(true)


func get_exam_daily_done_today(day_key: String = "") -> int:
	var key := day_key.strip_edges()
	if key.is_empty():
		key = Time.get_date_string_from_system()
	return maxi(0, int(exam_daily_done.get(key, 0)))


func increment_exam_daily_done(day_key: String = "") -> void:
	var key := day_key.strip_edges()
	if key.is_empty():
		key = Time.get_date_string_from_system()
	exam_daily_done[key] = get_exam_daily_done_today(key) + 1
	save_progress()
