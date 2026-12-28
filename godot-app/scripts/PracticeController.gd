class_name PracticeController
extends Node

signal exercise_presented(ex: Dictionary, opt1_label: String, opt1_value: String, opt2_label: String, opt2_value: String, index: int, total: int)
signal feedback_updated(text: String, is_correct: bool)
signal hint_received(text: String, step: int)
signal photo_reply_received(text: String, action: String)
signal rewards_earned(stars_delta: int, coins_delta: int)
signal session_completed(correct_count: int, total_count: int)

var chat_transport: Callable
var tts_transport: Callable
var ocr_transport: Callable
var exam_transport: Callable
var skip_audio_wait_for_tests: bool = false

var _bank: ExerciseBank
var _store: ProgressStore
var _queue: Array[Dictionary] = []
var _index: int = 0
var _correct_count: int = 0
var _hint_step: int = 0
var _active: bool = false
var _session_label: String = "Práctica"
var _is_blitz: bool = false
var _is_daily_exam_plan: bool = false
var _session_errors: Array = []


func setup(bank: ExerciseBank, store: ProgressStore) -> void:
	_bank = bank
	_store = store


func is_active() -> bool:
	return _active


func get_session_label() -> String:
	return _session_label


func is_blitz_mode() -> bool:
	return _is_blitz


func get_current_exercise() -> Dictionary:
	if _active and _index >= 0 and _index < _queue.size():
		return _queue[_index]
	return {}


func start_session(count: int = 6) -> bool:
	_session_errors.clear()
	if _bank == null:
		return false
	var items := _bank.build_srs_queue(_store, count)
	return start_custom_queue(items, "Práctica", false)


func start_subject_session(subject: String, count: int = 8, label: String = "", is_blitz: bool = false) -> bool:
	if _bank == null:
		return false
	var items := _bank.build_subject_queue(subject, _store, count)
	if items.size() < count:
		var dif := _store.get_cur_dif() if _store != null else 1
		items = _bank.fill_with_generated(items, subject, count, dif)
	return start_custom_queue(items, label, is_blitz)


func start_revisao_session(rev_id: String, count: int = 10, label: String = "") -> bool:
	if _bank == null:
		return false
	var items := _bank.build_revisao_queue(rev_id, _store, count)
	return start_custom_queue(items, label, false)


func start_daily_exam_session(queue: Array[Dictionary], label: String) -> bool:
	var ok := start_custom_queue(queue, label, false)
	if ok:
		_is_daily_exam_plan = true
	return ok


func start_custom_queue(items: Array[Dictionary], label: String = "Práctica", is_blitz: bool = false) -> bool:
	_session_errors.clear()
	_is_daily_exam_plan = false
	if items.is_empty():
		_queue = []
		_active = false
		return false
	_queue = items.duplicate(true)
	_index = 0
	_correct_count = 0
	_hint_step = 0
	var clean_label := label.strip_edges()
	_session_label = clean_label if not clean_label.is_empty() else "Práctica"
	_is_blitz = is_blitz
	_active = true
	_present_current()
	return true


func _present_current() -> void:
	if not _active or _index < 0 or _index >= _queue.size():
		return
	var ex := _queue[_index]
	_hint_step = 0
	var opts := _bank.get_two_card_options(ex)
	var opt1 := opts[0]
	var opt2 := opts[1]
	exercise_presented.emit(ex, "✨ %s" % opt1, opt1, "🌟 %s" % opt2, opt2, _index, _queue.size())


func submit_answer(given: String) -> bool:
	if not _active or _index < 0 or _index >= _queue.size() or _bank == null:
		return false
	var ex := _queue[_index]
	var ex_id := str(ex.get("id", ""))
	var is_correct := _bank.check_answer(ex, given)

	if _store != null:
		_store.record_result(ex_id, is_correct)
		var subj := str(ex.get("subject", "")).strip_edges()
		if not subj.is_empty():
			_store.record_subject_answer(subj, is_correct)
		_store.update_adaptive_difficulty(is_correct)
		if _is_daily_exam_plan:
			_store.increment_exam_daily_done()
		if is_correct:
			_store.add_rewards(1, 10)

	if is_correct:
		_correct_count += 1
		if has_node("/root/AudioManager"):
			AudioManager.play_sfx_wav("star_chime")
			AudioManager.play_local_fx("acerto_1")
		rewards_earned.emit(1, 10)
		feedback_updated.emit("¡Muy bien! 🌟 +10 monedas", true)
	else:
		if _session_errors.size() < 6:
			_session_errors.append({
				"subj": str(ex.get("subject", "")),
				"subjNm": _session_label,
				"tema": str(ex.get("subject", "")),
				"q": str(ex.get("q", "")),
				"expected": str(ex.get("a", "")),
				"given": given,
			})
			if _store != null:
				_store.set_pending_video_errors(_session_errors)
		if has_node("/root/AudioManager"):
			AudioManager.play_sfx_wav("meow_soft")
			AudioManager.play_local_fx("animar_2")
		feedback_updated.emit("¡Casi! La respuesta era: %s" % str(ex.get("a", "")), false)

	_index += 1
	if _index < _queue.size():
		_present_current()
	else:
		_active = false
		if not _session_errors.is_empty() and _store != null:
			_store.set_pending_video_errors(_session_errors)
		session_completed.emit(_correct_count, _queue.size())
	return is_correct


func get_last_session_errors() -> Array:
	return _session_errors.duplicate(true)


func _local_hint_fallback(step: int) -> String:
	match step:
		1:
			return "Pista 1: Lee despacio el enunciado y busca la palabra clave."
		2:
			return "Pista 2: Compara las dos tarjetas y descarta primero la que menos encaja."
		_:
			return "Pista 3: Confía en tu primera idea y elige la tarjeta con calma."


func request_hint() -> String:
	if not _active or _index < 0 or _index >= _queue.size():
		return ""
	var ex := _queue[_index]
	_hint_step = mini(_hint_step + 1, 3)

	var opts := {
		"name": "Maitê",
		"mode": "hint",
		"context": "Pista paso %d para Maitê" % _hint_step,
		"exercise": {
			"q": str(ex.get("q", "")),
			"tipo": str(ex.get("tipo", "")),
			"tema": str(ex.get("subject", "")),
			"opts": ex.get("opts", []),
			"hintStep": _hint_step,
		},
		"messages": [],
	}

	var res: Variant = {}
	if chat_transport.is_valid():
		res = await chat_transport.call("Dame una pista", opts)
	elif has_node("/root/ApiClient"):
		res = await ApiClient.send_chat("Dame una pista", opts)

	var hint_text := ""
	if res is Dictionary and bool(res.get("ok", false)):
		hint_text = str(res.get("text", "")).strip_edges()
	if hint_text.is_empty():
		hint_text = _local_hint_fallback(_hint_step)

	hint_received.emit(hint_text, _hint_step)
	await _speak_if_needed(hint_text, "tts:hint")
	return hint_text


func submit_photo(path: String, action: String = "homework") -> Dictionary:
	var data_url := path if path.begins_with("data:image/") else ""
	if data_url.is_empty() and has_node("/root/ApiClient"):
		data_url = ApiClient.image_file_to_data_url(path)
	if data_url.is_empty():
		return {"ok": false, "text": "", "added": 0, "error": "invalid_image"}

	if action == "exam":
		var ocr_res: Variant = {}
		if ocr_transport.is_valid():
			ocr_res = await ocr_transport.call([data_url])
		elif has_node("/root/ApiClient"):
			ocr_res = await ApiClient.send_ocr([data_url])

		if not (ocr_res is Dictionary) or not bool(ocr_res.get("ok", false)):
			var ocr_err := str(ocr_res.get("error", "ocr_failed")) if ocr_res is Dictionary else "ocr_failed"
			return {"ok": false, "text": "", "added": 0, "error": ocr_err}

		var ocr_text := str(ocr_res.get("text", "")).strip_edges()
		if ocr_text.is_empty():
			return {"ok": false, "text": "", "added": 0, "error": "empty_ocr_text"}

		var exam_res: Variant = {}
		if exam_transport.is_valid():
			exam_res = await exam_transport.call(ocr_text, "", "")
		elif has_node("/root/ApiClient"):
			exam_res = await ApiClient.send_exam(ocr_text, "", "")

		if not (exam_res is Dictionary) or not bool(exam_res.get("ok", false)):
			var exam_err := str(exam_res.get("error", "exam_failed")) if exam_res is Dictionary else "exam_failed"
			return {"ok": false, "text": ocr_text, "added": 0, "error": exam_err}

		var raw_items: Variant = exam_res.get("ejercicios", [])
		var items: Array = raw_items if raw_items is Array else []
		var added := _bank.add_exam_exercises(items, "exam") if _bank != null else 0
		var msg := "¡Listo! Creé %d ejercicios nuevos desde tu foto." % added
		photo_reply_received.emit(msg, "exam")
		return {"ok": true, "text": ocr_text, "added": added, "error": ""}

	# Default: "homework"
	var hw_opts := {
		"name": "Maitê",
		"mode": "homework",
		"image": data_url,
		"context": "Deber de casa de Maitê",
		"messages": [],
	}
	var hw_res: Variant = {}
	if chat_transport.is_valid():
		hw_res = await chat_transport.call("Ayúdame con este deber de la foto paso a paso.", hw_opts)
	elif has_node("/root/ApiClient"):
		hw_res = await ApiClient.send_chat("Ayúdame con este deber de la foto paso a paso.", hw_opts)

	if not (hw_res is Dictionary) or not bool(hw_res.get("ok", false)):
		var hw_err := str(hw_res.get("error", "homework_failed")) if hw_res is Dictionary else "homework_failed"
		return {"ok": false, "text": "", "added": 0, "error": hw_err}

	var reply := str(hw_res.get("text", "")).strip_edges()
	photo_reply_received.emit(reply, "homework")
	await _speak_if_needed(reply, "tts:homework")
	return {"ok": true, "text": reply, "added": 0, "error": ""}


func _speak_if_needed(text: String, label: String) -> void:
	if skip_audio_wait_for_tests or text.is_empty():
		return
	var tts_res: Variant = {}
	if tts_transport.is_valid():
		tts_res = await tts_transport.call(text)
	elif has_node("/root/ApiClient"):
		tts_res = await ApiClient.fetch_tts_mp3(text)
	if tts_res is Dictionary and bool(tts_res.get("ok", false)):
		var bytes: PackedByteArray = tts_res.get("bytes", PackedByteArray())
		if bytes.size() > 64 and has_node("/root/AudioManager"):
			AudioManager.play_mp3_bytes(bytes, label)
