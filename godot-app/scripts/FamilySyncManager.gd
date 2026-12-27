class_name FamilySyncManager
extends Node

signal sync_completed(ok: bool, message: String)

const SYNC_ALPHABET := "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
const PARENT_WEB_BASE := "https://leonardocorrea-dev.github.io/app-educacional/?familia="

var pull_transport: Callable
var push_transport: Callable

var _store: ProgressStore
var _bank: ExerciseBank
var _rng := RandomNumberGenerator.new()


func _init() -> void:
	_rng.randomize()


func setup(store: ProgressStore, bank: ExerciseBank) -> void:
	_store = store
	_bank = bank


func normalize_code(raw: String) -> String:
	var upper := raw.strip_edges().to_upper()
	var alnum := ""
	for i in range(upper.length()):
		var ch := upper[i]
		var code_pt := ch.unicode_at(0)
		var is_alpha := code_pt >= 65 and code_pt <= 90
		var is_digit := code_pt >= 48 and code_pt <= 57
		if is_alpha or is_digit:
			alnum += ch
	if alnum.length() < 8 or alnum.length() > 20:
		return ""
	if alnum.length() == 11 and alnum.begins_with("FAM"):
		return "FAM-%s-%s" % [alnum.substr(3, 4), alnum.substr(7, 4)]
	return alnum


func generate_code() -> String:
	var part1 := ""
	var part2 := ""
	var n := SYNC_ALPHABET.length()
	for _i in range(4):
		part1 += SYNC_ALPHABET[_rng.randi_range(0, n - 1)]
	for _i in range(4):
		part2 += SYNC_ALPHABET[_rng.randi_range(0, n - 1)]
	return "FAM-%s-%s" % [part1, part2]


func get_parent_web_url(code: String) -> String:
	var norm := normalize_code(code)
	if norm.is_empty():
		return ""
	return PARENT_WEB_BASE + norm.uri_encode()


func build_remote_state() -> Dictionary:
	if _store == null:
		return {
			"v": 1,
			"name": "Maitê",
			"coins": 0,
			"totalEarned": 0,
			"totalSpent": 0,
			"exDone": 0,
			"exRight": 0,
			"owned": [],
			"worn": {},
			"board": [],
			"sessionLog": [],
			"examSrs": {},
			"simonBest": 0,
			"curDif": 1,
			"difStreak": 0,
			"subjectStats": {},
			"examDailyDone": {},
		}
	return {
		"v": 1,
		"name": _store.get_child_name(),
		"coins": _store.get_coins(),
		"totalEarned": _store.get_total_earned(),
		"totalSpent": _store.get_total_spent(),
		"exDone": _store.get_ex_done(),
		"exRight": _store.get_ex_right(),
		"owned": _store.get_owned_items(),
		"worn": _store.get_worn_items(),
		"board": _store.get_sticker_board(),
		"sessionLog": _store.get_session_log(),
		"examSrs": _store.srs.duplicate(true),
		"simonBest": _store.get_simon_best(),
		"curDif": _store.get_cur_dif(),
		"difStreak": _store.dif_streak,
		"subjectStats": _store.get_subject_stats(),
		"examDailyDone": _store.exam_daily_done.duplicate(true),
	}


func apply_remote_pull(data: Dictionary) -> int:
	var raw_state: Variant = data.get("state", {})
	var rem_state: Dictionary = raw_state if raw_state is Dictionary else {}
	var rem_updated := maxi(0, int(data.get("updatedAt", 0)))

	if _store != null:
		if rem_state.has("coins"):
			_store.coins = maxi(_store.get_coins(), maxi(0, int(rem_state.get("coins", 0))))
		if rem_state.has("totalEarned"):
			_store.total_earned = maxi(_store.get_total_earned(), maxi(0, int(rem_state.get("totalEarned", 0))))
		if rem_state.has("totalSpent"):
			_store.total_spent = maxi(_store.get_total_spent(), maxi(0, int(rem_state.get("totalSpent", 0))))
		if rem_state.has("name"):
			var rem_name := str(rem_state.get("name", "")).strip_edges()
			if not rem_name.is_empty() and (_store.get_child_name() == "Maitê" or rem_updated > _store.get_last_sync_updated_at()):
				_store.child_name = rem_name
		if rem_state.has("exDone"):
			_store.ex_done = maxi(_store.get_ex_done(), maxi(0, int(rem_state.get("exDone", 0))))
		if rem_state.has("exRight"):
			_store.ex_right = maxi(_store.get_ex_right(), maxi(0, int(rem_state.get("exRight", 0))))
		if rem_state.has("simonBest"):
			_store.simon_best = maxi(_store.get_simon_best(), maxi(0, int(rem_state.get("simonBest", 0))))
		if rem_state.has("curDif") and (rem_updated > _store.get_last_sync_updated_at() or _store.get_ex_done() == 0):
			_store.cur_dif = clampi(int(rem_state.get("curDif", 1)), 1, 3)
		if rem_state.has("difStreak") and (rem_updated > _store.get_last_sync_updated_at() or _store.get_ex_done() == 0):
			_store.dif_streak = int(rem_state.get("difStreak", 0))
		var rem_stats: Variant = rem_state.get("subjectStats", null)
		if rem_stats is Dictionary:
			var st_dict := rem_stats as Dictionary
			for subj_k in st_dict.keys():
				var sk := str(subj_k).strip_edges()
				if sk.is_empty() or not (st_dict[subj_k] is Dictionary):
					continue
				var rem_entry := st_dict[subj_k] as Dictionary
				var loc_entry: Dictionary = _store.subject_stats[sk] if (_store.subject_stats.has(sk) and _store.subject_stats[sk] is Dictionary) else {"done": 0, "right": 0}
				_store.subject_stats[sk] = {
					"done": maxi(int(loc_entry.get("done", 0)), maxi(0, int(rem_entry.get("done", 0)))),
					"right": maxi(int(loc_entry.get("right", 0)), maxi(0, int(rem_entry.get("right", 0)))),
				}
		var rem_daily: Variant = rem_state.get("examDailyDone", null)
		if rem_daily is Dictionary:
			var d_dict := rem_daily as Dictionary
			for day_k in d_dict.keys():
				var dk := str(day_k).strip_edges()
				if not dk.is_empty():
					_store.exam_daily_done[dk] = maxi(int(_store.exam_daily_done.get(dk, 0)), maxi(0, int(d_dict[day_k])))
		var rem_log: Variant = rem_state.get("sessionLog", null)
		if rem_log is Array and _store.get_session_log().is_empty():
			_store.session_log = (rem_log as Array).duplicate(true)
		var rem_srs: Variant = rem_state.get("examSrs", null)
		if rem_srs is Dictionary:
			var r_dict := rem_srs as Dictionary
			for k in r_dict.keys():
				if not _store.srs.has(k) and r_dict[k] is Dictionary:
					_store.srs[k] = (r_dict[k] as Dictionary).duplicate(true)
		var rem_owned: Variant = rem_state.get("owned", null)
		if rem_owned is Array:
			for raw_item in (rem_owned as Array):
				var item_id := str(raw_item).strip_edges()
				if not item_id.is_empty() and not _store.owned_items.has(item_id):
					_store.owned_items.append(item_id)
		var rem_worn: Variant = rem_state.get("worn", null)
		if rem_worn is Dictionary and _store.worn_items.is_empty():
			var w_dict := rem_worn as Dictionary
			for slot_key in w_dict.keys():
				var s_slot := str(slot_key).strip_edges()
				var s_val := str(w_dict[slot_key]).strip_edges()
				if not s_slot.is_empty() and not s_val.is_empty():
					_store.worn_items[s_slot] = s_val
		var rem_board: Variant = rem_state.get("board", null)
		if rem_board is Array and (_store.sticker_board.is_empty() or rem_updated > _store.get_last_sync_updated_at()):
			_store.sticker_board = _store._sanitize_board(rem_board)
		if rem_updated > _store.get_last_sync_updated_at():
			_store.last_sync_updated_at = rem_updated
		var raw_plans: Variant = data.get("examPlans", null)
		if raw_plans is Array:
			_store.set_exam_plans(raw_plans as Array)
		else:
			_store.save_progress()

	return _inject_exam_plans(data.get("examPlans", []))


func _inject_exam_plans(raw_plans: Variant) -> int:
	if _bank == null or not (raw_plans is Array):
		return 0

	var seen_exam_keys: Dictionary = {}
	for existing in _bank.get_all_items():
		if str(existing.get("source", "")) == "exam":
			var key := "%s|%s" % [str(existing.get("subject", "")), str(existing.get("q", ""))]
			seen_exam_keys[key] = true

	var total_added := 0
	for plan in (raw_plans as Array):
		if not (plan is Dictionary):
			continue
		var plan_dict := plan as Dictionary
		var subj := str(plan_dict.get("subject", "")).strip_edges().to_lower()
		if subj.is_empty():
			subj = "exam"
		var exs: Variant = plan_dict.get("exercises", [])
		if not (exs is Array):
			continue
		var to_add: Array = []
		for raw_ex in (exs as Array):
			if not (raw_ex is Dictionary):
				continue
			var ex_dict := raw_ex as Dictionary
			var q := str(ex_dict.get("q", "")).strip_edges()
			if q.is_empty():
				continue
			var dedup_key := "%s|%s" % [subj, q]
			if seen_exam_keys.has(dedup_key):
				continue
			seen_exam_keys[dedup_key] = true
			to_add.append(ex_dict)
		if not to_add.is_empty():
			total_added += _bank.add_exam_exercises(to_add, subj)
	return total_added


func _call_pull(norm_code: String) -> Dictionary:
	if pull_transport.is_valid():
		var res: Variant = await pull_transport.call(norm_code)
		return res if res is Dictionary else {"ok": false, "status": 0, "data": {}, "error": "invalid_transport"}
	var api := get_node_or_null("/root/ApiClient")
	if api != null:
		return await api.sync_pull(norm_code)
	return {"ok": false, "status": 0, "data": {}, "error": "no_api_client"}


func _call_push(norm_code: String, state: Dictionary, base_updated_at: int, force: bool) -> Dictionary:
	if push_transport.is_valid():
		var res: Variant = await push_transport.call(norm_code, state, base_updated_at, force)
		return res if res is Dictionary else {"ok": false, "status": 0, "data": {}, "error": "invalid_transport"}
	var api := get_node_or_null("/root/ApiClient")
	if api != null:
		return await api.sync_push(norm_code, state, base_updated_at, force)
	return {"ok": false, "status": 0, "data": {}, "error": "no_api_client"}


func sync_now(code: String) -> Dictionary:
	var norm := normalize_code(code)
	if norm.is_empty():
		var bad_res := {
			"ok": false,
			"code": "",
			"injected": 0,
			"updated_at": 0,
			"pulled": false,
			"pushed": false,
			"error": "invalid_code",
		}
		sync_completed.emit(false, "Código inválido (usa FAM-XXXX-XXXX)")
		return bad_res

	if _store != null and _store.get_family_code() != norm:
		_store.set_family_code(norm)

	var injected := 0
	var pulled := false
	var pull_res: Dictionary = await _call_pull(norm)
	var pull_status := int(pull_res.get("status", 0))
	if bool(pull_res.get("ok", false)):
		pulled = true
		var pull_data: Variant = pull_res.get("data", {})
		if pull_data is Dictionary:
			injected += apply_remote_pull(pull_data as Dictionary)
	elif pull_status != 404:
		var pull_err := str(pull_res.get("error", "pull_failed"))
		var fail_pull := {
			"ok": false,
			"code": norm,
			"injected": 0,
			"updated_at": 0,
			"pulled": false,
			"pushed": false,
			"error": pull_err,
		}
		sync_completed.emit(false, "Error al sincronizar: %s" % pull_err)
		return fail_pull

	var base_upd := _store.get_last_sync_updated_at() if _store != null else 0
	var push_state := build_remote_state()
	var push_res: Dictionary = await _call_push(norm, push_state, base_upd, false)

	if int(push_res.get("status", 0)) == 409:
		var conflict_data: Variant = push_res.get("data", {})
		if conflict_data is Dictionary:
			injected += apply_remote_pull(conflict_data as Dictionary)
		var retry_base := _store.get_last_sync_updated_at() if _store != null else 0
		var retry_state := build_remote_state()
		push_res = await _call_push(norm, retry_state, retry_base, true)

	if bool(push_res.get("ok", false)):
		var push_data: Variant = push_res.get("data", {})
		var new_upd := int((push_data as Dictionary).get("updatedAt", 0)) if push_data is Dictionary else 0
		if _store != null and new_upd > 0:
			_store.set_last_sync_updated_at(new_upd)
		var msg := "Sincronizado (%s)" % norm
		if injected > 0:
			msg += " · +%d ejercicios" % injected
		sync_completed.emit(true, msg)
		return {
			"ok": true,
			"code": norm,
			"injected": injected,
			"updated_at": new_upd,
			"pulled": pulled,
			"pushed": true,
			"error": "",
		}

	var push_err := str(push_res.get("error", "push_failed"))
	sync_completed.emit(false, "Error al subir: %s" % push_err)
	return {
		"ok": false,
		"code": norm,
		"injected": injected,
		"updated_at": 0,
		"pulled": pulled,
		"pushed": false,
		"error": push_err,
	}
