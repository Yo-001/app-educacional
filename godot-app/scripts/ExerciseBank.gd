class_name ExerciseBank
extends RefCounted

const LIBRO_PATH := "res://assets/content/ejercicios-libro.json"
const REVISOES_PATH := "res://assets/content/revisoes-provas.json"

const SUBJECT_META: Array[Dictionary] = [
	{"id": "ingles", "em": "🟦", "name": "Inglés"},
	{"id": "mat", "em": "➕", "name": "Matemáticas"},
	{"id": "cast", "em": "🟥", "name": "Castellano"},
	{"id": "gal", "em": "🟨", "name": "Gallego"},
	{"id": "nat", "em": "🌿", "name": "Naturales"},
	{"id": "soc", "em": "🗺️", "name": "Sociales"},
]

var _items: Array[Dictionary] = []
var _revisao_blocks: Array[Dictionary] = []
var _exam_seq: int = 0


func _read_json_file(path: String) -> Variant:
	if not FileAccess.file_exists(path):
		return null
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return null
	var text := file.get_as_text()
	file.close()
	return JSON.parse_string(text)


func _normalize_opts(raw_opts: Variant, tipo: String, answer: String) -> Array[String]:
	var out: Array[String] = []
	if raw_opts is Array:
		for item in raw_opts:
			var s := str(item).strip_edges()
			if not s.is_empty() and not out.has(s):
				out.append(s)
	if tipo == "vf" and out.size() < 2:
		var low_a := _normalize_text(answer)
		if low_a == "verdadeiro" or low_a == "falso":
			out = ["Verdadeiro", "Falso"]
		elif low_a == "true" or low_a == "false":
			out = ["True", "False"]
		else:
			out = ["Verdadero", "Falso"]
	return out


func _normalize_words(raw_words: Variant) -> Array[String]:
	var out: Array[String] = []
	if raw_words is Array:
		for item in (raw_words as Array):
			var s := str(item).strip_edges()
			if not s.is_empty():
				out.append(s)
	return out


func _normalize_pares(raw_pares: Variant) -> Array:
	var out: Array = []
	if raw_pares is Array:
		for pair in (raw_pares as Array):
			if pair is Array and (pair as Array).size() >= 2:
				var left := str((pair as Array)[0]).strip_edges()
				var right := str((pair as Array)[1]).strip_edges()
				if not left.is_empty() and not right.is_empty():
					out.append([left, right])
	return out


func _build_item(raw: Dictionary, id: String, source: String, subject: String, allow_generic_text: bool = false) -> Dictionary:
	var q := str(raw.get("q", "")).strip_edges()
	var a := str(raw.get("a", "")).strip_edges()
	var tipo := str(raw.get("tipo", "")).strip_edges().to_lower()
	var dif := int(raw.get("dif", 1))
	if q.is_empty() or a.is_empty():
		return {}

	var opts := _normalize_opts(raw.get("opts", []), tipo, a)
	var words := _normalize_words(raw.get("words", raw.get("pasos", [])))
	var pares := _normalize_pares(raw.get("pares", []))
	var instrucao := str(raw.get("instrucao", "")).strip_edges()

	var playable := (
		opts.size() >= 2
		or tipo == "vf"
		or tipo == "escri"
		or (tipo == "ordenar" and words.size() >= 2)
		or (tipo == "parejas" and pares.size() >= 2)
		or tipo == "papel"
		or (allow_generic_text and tipo.is_empty())
	)
	if not playable:
		return {}

	if tipo.is_empty():
		tipo = "mc" if opts.size() >= 2 else "escri"

	var built := {
		"id": id,
		"source": source,
		"subject": subject,
		"q": q,
		"a": a,
		"opts": opts,
		"tipo": tipo,
		"dif": dif,
	}
	if not words.is_empty():
		built["words"] = words
	if not pares.is_empty():
		built["pares"] = pares
	if not instrucao.is_empty():
		built["instrucao"] = instrucao
	return built


func load_all() -> bool:
	_items.clear()
	_revisao_blocks.clear()

	var libro_data: Variant = _read_json_file(LIBRO_PATH)
	if libro_data is Dictionary:
		var libro_dict: Dictionary = libro_data
		for subject_key in libro_dict.keys():
			var subject := str(subject_key).strip_edges()
			var arr: Variant = libro_dict[subject_key]
			if not (arr is Array):
				continue
			var list: Array = arr
			for i in range(list.size()):
				if not (list[i] is Dictionary):
					continue
				var item := _build_item(list[i] as Dictionary, "libro:%s:%d" % [subject, i], "libro", subject)
				if not item.is_empty():
					_items.append(item)

	var rev_data: Variant = _read_json_file(REVISOES_PATH)
	if rev_data is Array:
		var rev_list: Array = rev_data
		for block in rev_list:
			if not (block is Dictionary):
				continue
			var block_dict: Dictionary = block
			var rev_id := str(block_dict.get("id", block_dict.get("materia", "rev"))).strip_edges()
			var exs: Variant = block_dict.get("exercicios", [])
			if not (exs is Array):
				continue
			var ex_list: Array = exs
			var playable_cnt := 0
			for i in range(ex_list.size()):
				if not (ex_list[i] is Dictionary):
					continue
				var item := _build_item(ex_list[i] as Dictionary, "revisao:%s:%d" % [rev_id, i], "revisao", rev_id)
				if not item.is_empty():
					_items.append(item)
					playable_cnt += 1
			_revisao_blocks.append({
				"id": rev_id,
				"materia": str(block_dict.get("materia", rev_id)),
				"data": str(block_dict.get("data", "")),
				"em": str(block_dict.get("em", "📚")),
				"playable_count": playable_cnt,
				"total_count": ex_list.size(),
			})

	return not _items.is_empty()


func add_exam_exercises(items: Array, subject: String = "exam") -> int:
	var subj := subject.strip_edges()
	if subj.is_empty():
		subj = "exam"
	var added := 0
	for raw in items:
		if not (raw is Dictionary):
			continue
		_exam_seq += 1
		var item := _build_item(raw as Dictionary, "exam:%s:%d" % [subj, _exam_seq], "exam", subj, true)
		if not item.is_empty():
			_items.append(item)
			added += 1
	return added


func get_counts() -> Dictionary:
	var libro_count := 0
	var revisao_count := 0
	var exam_count := 0
	for item in _items:
		match str(item.get("source", "")):
			"libro":
				libro_count += 1
			"revisao":
				revisao_count += 1
			"exam":
				exam_count += 1
	return {
		"libro": libro_count,
		"revisao": revisao_count,
		"exam": exam_count,
		"total": _items.size(),
	}


func get_all_items() -> Array[Dictionary]:
	return _items.duplicate(true)


func get_subject_catalog() -> Array[Dictionary]:
	var counts: Dictionary = {}
	for item in _items:
		if str(item.get("source", "")) == "libro":
			var subj := str(item.get("subject", ""))
			counts[subj] = int(counts.get(subj, 0)) + 1
	var out: Array[Dictionary] = []
	for meta in SUBJECT_META:
		var entry := meta.duplicate(true)
		var sid := str(entry.get("id", ""))
		entry["count"] = int(counts.get(sid, 0))
		out.append(entry)
	return out


func get_revisao_blocks() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for block in _revisao_blocks:
		out.append(block.duplicate(true))
	return out


func build_srs_queue(store: ProgressStore, count: int = 8, now_unix: int = -1, mix_sources: bool = true) -> Array[Dictionary]:
	return _build_filtered_srs_queue(_items, store, count, now_unix, mix_sources)


func build_subject_queue(subject: String, store: ProgressStore, count: int = 8, now_unix: int = -1) -> Array[Dictionary]:
	var target := subject.strip_edges()
	var pool: Array[Dictionary] = []
	for item in _items:
		if str(item.get("source", "")) != "libro":
			continue
		if target == "all" or str(item.get("subject", "")) == target:
			pool.append(item)
	return _build_filtered_srs_queue(pool, store, count, now_unix, false)


func build_revisao_queue(rev_id: String, store: ProgressStore, count: int = 10, now_unix: int = -1) -> Array[Dictionary]:
	var target := rev_id.strip_edges()
	var pool: Array[Dictionary] = []
	for item in _items:
		if str(item.get("source", "")) == "revisao" and str(item.get("subject", "")) == target:
			pool.append(item)
	return _build_filtered_srs_queue(pool, store, count, now_unix, false)


func build_exam_plan_queue(plan: Dictionary, store: ProgressStore, count: int = 10) -> Array[Dictionary]:
	var raw_exs: Variant = plan.get("exercises", [])
	if not (raw_exs is Array):
		return []
	var plan_id := str(plan.get("id", plan.get("subject", "plan"))).strip_edges()
	if plan_id.is_empty():
		plan_id = "plan"
	var subj := str(plan.get("subject", "exam")).strip_edges()
	if subj.is_empty():
		subj = "exam"
	var pool: Array[Dictionary] = []
	var ex_list: Array = raw_exs
	for i in range(ex_list.size()):
		if not (ex_list[i] is Dictionary):
			continue
		var item := _build_item(ex_list[i] as Dictionary, "plan:%s:%d" % [plan_id, i], "exam", subj, true)
		if not item.is_empty():
			pool.append(item)
	return _build_filtered_srs_queue(pool, store, count, -1, false)


func _build_filtered_srs_queue(pool: Array[Dictionary], store: ProgressStore, count: int, now_unix: int, mix_sources: bool) -> Array[Dictionary]:
	if count <= 0 or pool.is_empty():
		return []
	var now := int(Time.get_unix_time_from_system()) if now_unix < 0 else now_unix

	var wrong_list: Array[Dictionary] = []
	var due_list: Array[Dictionary] = []
	var unseen_exam: Array[Dictionary] = []
	var unseen_libro: Array[Dictionary] = []
	var unseen_revisao: Array[Dictionary] = []
	var unseen_all: Array[Dictionary] = []
	var future_list: Array[Dictionary] = []

	for item in pool:
		var ex_id := str(item.get("id", ""))
		var entry: Dictionary = store.get_srs_entry(ex_id) if store != null else {}
		if entry.is_empty():
			unseen_all.append(item)
			match str(item.get("source", "")):
				"exam":
					unseen_exam.append(item)
				"revisao":
					unseen_revisao.append(item)
				_:
					unseen_libro.append(item)
			continue

		var last_res := str(entry.get("last_result", ""))
		if last_res == "wrong":
			wrong_list.append({"item": item, "wrong_count": int(entry.get("wrong_count", 1))})
		else:
			var next_due := int(entry.get("next_due_unix", 0))
			if next_due <= now:
				due_list.append({"item": item, "next_due_unix": next_due})
			else:
				future_list.append({"item": item, "next_due_unix": next_due})

	wrong_list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a["wrong_count"]) > int(b["wrong_count"])
	)
	due_list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a["next_due_unix"]) < int(b["next_due_unix"])
	)
	future_list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a["next_due_unix"]) < int(b["next_due_unix"])
	)

	var queue: Array[Dictionary] = []
	for w in wrong_list:
		if queue.size() >= count:
			return queue
		queue.append(w["item"])

	for d in due_list:
		if queue.size() >= count:
			return queue
		queue.append(d["item"])

	if mix_sources:
		var buckets: Array[Array] = [unseen_exam, unseen_libro, unseen_revisao]
		var idxs := [0, 0, 0]
		while queue.size() < count:
			var progressed := false
			for b_i in range(buckets.size()):
				var bucket: Array = buckets[b_i]
				var pos: int = idxs[b_i]
				if pos < bucket.size():
					queue.append(bucket[pos])
					idxs[b_i] = pos + 1
					progressed = true
					if queue.size() >= count:
						break
			if not progressed:
				break
	else:
		for u in unseen_all:
			if queue.size() >= count:
				return queue
			queue.append(u)

	for f in future_list:
		if queue.size() >= count:
			return queue
		queue.append(f["item"])

	return queue


func get_two_card_options(ex: Dictionary) -> Array[String]:
	var answer := str(ex.get("a", "")).strip_edges()
	var norm_a := _normalize_text(answer)
	var distractor := ""

	var raw_opts: Variant = ex.get("opts", [])
	if raw_opts is Array:
		for candidate in raw_opts:
			var c_str := str(candidate).strip_edges()
			if not c_str.is_empty() and _normalize_text(c_str) != norm_a:
				distractor = c_str
				break

	if distractor.is_empty():
		var subj := str(ex.get("subject", ""))
		for item in _items:
			if str(item.get("subject", "")) != subj:
				continue
			var cand := str(item.get("a", "")).strip_edges()
			if not cand.is_empty() and cand.length() <= 48 and _normalize_text(cand) != norm_a:
				distractor = cand
				break

	if distractor.is_empty() and answer.is_valid_int():
		var n := answer.to_int()
		distractor = str(n + 1 if n >= 0 else n - 1)

	if distractor.is_empty():
		distractor = "No es correcto" if norm_a == "otra respuesta" else "Otra respuesta"

	var swap := (absi(str(ex.get("id", answer)).hash()) % 2) == 1
	if swap:
		return [distractor, answer]
	return [answer, distractor]


func get_choice_options(ex: Dictionary, max_opts: int = 4) -> Array[String]:
	var cap := maxi(2, max_opts)
	var answer := str(ex.get("a", "")).strip_edges()
	var norm_a := _normalize_text(answer)
	var out: Array[String] = []
	var seen_norm: Array[String] = []

	var raw_opts: Variant = ex.get("opts", [])
	if raw_opts is Array:
		for candidate in (raw_opts as Array):
			var c_str := str(candidate).strip_edges()
			var c_norm := _normalize_text(c_str)
			if not c_str.is_empty() and not seen_norm.has(c_norm):
				out.append(c_str)
				seen_norm.append(c_norm)
				if out.size() >= cap:
					break

	if not answer.is_empty() and not seen_norm.has(norm_a):
		if out.size() >= cap:
			out[out.size() - 1] = answer
		else:
			out.append(answer)
			seen_norm.append(norm_a)

	if out.size() < 2:
		var two := get_two_card_options(ex)
		for cand in two:
			var cn := _normalize_text(cand)
			if not cand.is_empty() and not seen_norm.has(cn):
				out.append(cand)
				seen_norm.append(cn)
			if out.size() >= 2:
				break

	if out.size() > 1:
		var rng := RandomNumberGenerator.new()
		rng.seed = absi(str(ex.get("id", answer)).hash()) + 17
		for i in range(out.size() - 1, 0, -1):
			var j := rng.randi_range(0, i)
			var tmp := out[i]
			out[i] = out[j]
			out[j] = tmp
	return out


func fill_with_generated(items: Array[Dictionary], subject: String, target_count: int, dif: int = 1) -> Array[Dictionary]:
	var out: Array[Dictionary] = items.duplicate(true)
	if out.size() >= target_count:
		return out
	var needed := target_count - out.size()
	var generated := ExerciseGenerators.generate_for_subject(subject, needed, dif)
	for g in generated:
		if out.size() >= target_count:
			break
		out.append(g)
	return out


func build_daily_exam_plan_queue(store: ProgressStore, max_daily: int = 8) -> Dictionary:
	var plans: Array = store.get_exam_plans() if store != null else []
	var done_today: int = store.get_exam_daily_done_today() if store != null else 0
	if plans.is_empty():
		return {
			"items": [] as Array[Dictionary],
			"target": max_daily,
			"done_today": done_today,
			"closest_title": "",
			"closest_date": "",
		}

	var today := Time.get_date_string_from_system()
	var ranked: Array[Dictionary] = []
	for i in range(plans.size()):
		if not (plans[i] is Dictionary):
			continue
		var p := plans[i] as Dictionary
		var d := str(p.get("date", "")).strip_edges()
		var is_upcoming := (not d.is_empty()) and d >= today
		ranked.append({"plan": p, "date": d, "upcoming": is_upcoming, "idx": i})

	ranked.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var a_up := bool(a["upcoming"])
		var b_up := bool(b["upcoming"])
		if a_up != b_up:
			return a_up
		var a_d := str(a["date"])
		var b_d := str(b["date"])
		if a_up and b_up:
			if a_d != b_d:
				return a_d < b_d
		elif not a_d.is_empty() and not b_d.is_empty() and a_d != b_d:
			return a_d > b_d
		elif a_d.is_empty() != b_d.is_empty():
			return not a_d.is_empty()
		return int(a["idx"]) < int(b["idx"])
	)

	var closest_plan: Dictionary = ranked[0]["plan"] if not ranked.is_empty() else {}
	var closest_title := str(closest_plan.get("title", closest_plan.get("subject", "Examen")))
	var closest_date := str(closest_plan.get("date", ""))

	var items: Array[Dictionary] = []
	var seen_ids: Dictionary = {}
	for entry in ranked:
		if items.size() >= max_daily:
			break
		var p := entry["plan"] as Dictionary
		var sub_q := build_exam_plan_queue(p, store, max_daily - items.size())
		for ex in sub_q:
			var eid := str(ex.get("id", ""))
			if not seen_ids.has(eid):
				seen_ids[eid] = true
				items.append(ex)
			if items.size() >= max_daily:
				break

	return {
		"items": items,
		"target": max_daily,
		"done_today": done_today,
		"closest_title": closest_title,
		"closest_date": closest_date,
	}


func check_answer(ex: Dictionary, given: String) -> bool:
	var expected := _normalize_text(str(ex.get("a", "")))
	var actual := _normalize_text(given)
	if expected.is_empty() or actual.is_empty():
		return false
	if expected == actual:
		return true
	if str(ex.get("tipo", "")).to_lower() == "ordenar":
		var norm_exp := _collapse_spaces(expected.replace("→", " "))
		var norm_act := _collapse_spaces(actual.replace("→", " "))
		if not norm_exp.is_empty() and norm_exp == norm_act:
			return true
	return false


func _collapse_spaces(raw: String) -> String:
	var parts := raw.split(" ", false)
	return " ".join(parts)


func _normalize_text(raw: String) -> String:
	var s := raw.strip_edges().to_lower()
	while s.ends_with(".") or s.ends_with("?") or s.ends_with("!"):
		s = s.substr(0, s.length() - 1).strip_edges()
	var replacements := {
		"á": "a", "à": "a", "ä": "a", "â": "a",
		"é": "e", "è": "e", "ë": "e", "ê": "e",
		"í": "i", "ì": "i", "ï": "i", "î": "i",
		"ó": "o", "ò": "o", "ö": "o", "ô": "o",
		"ú": "u", "ù": "u", "ü": "u", "û": "u",
		"ñ": "n", "ç": "c",
	}
	for k in replacements.keys():
		s = s.replace(k, replacements[k])
	return s
