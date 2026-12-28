class_name ExploreController
extends Node

signal topic_opened(topic: Dictionary)
signal video_loading(topic: Dictionary)
signal video_ready(topic: Dictionary, ogv_path: String)
signal video_fallback_to_scenes(topic: Dictionary)
signal scene_presented(scene: Dictionary, index: int, total: int)
signal quiz_presented(question: Dictionary, index: int, total: int)
signal quiz_feedback(text: String, is_correct: bool)
signal topic_completed(topic_id: String, correct_count: int, total_questions: int, coins_earned: int)

const TOPICS_PATH := "res://assets/content/proximos-temas.json"

var tts_transport: Callable
var skip_audio_wait_for_tests: bool = false
var video_downloader: Callable
var disable_video_fetch_for_tests: bool = false

var _store: ProgressStore
var _topics: Array[Dictionary] = []
var _current_topic: Dictionary = {}
var _scenes: Array[Dictionary] = []
var _quiz: Array[Dictionary] = []
var _scene_idx: int = 0
var _quiz_idx: int = 0
var _quiz_correct: int = 0
var _in_quiz: bool = false
var _epoch: int = 0


func setup(store: ProgressStore) -> void:
	_store = store


func load_topics() -> bool:
	_topics.clear()
	if not FileAccess.file_exists(TOPICS_PATH):
		return false
	var file := FileAccess.open(TOPICS_PATH, FileAccess.READ)
	if file == null:
		return false
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	file.close()
	if not (parsed is Array):
		return false
	for item in (parsed as Array):
		if item is Dictionary:
			_topics.append((item as Dictionary).duplicate(true))
	return _topics.size() >= 1


func get_topics() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for t in _topics:
		out.append(t.duplicate(true))
	return out


func get_current_topic() -> Dictionary:
	return _current_topic.duplicate(true)


func is_in_quiz() -> bool:
	return _in_quiz


func get_scene_index() -> int:
	return _scene_idx


func get_scene_count() -> int:
	return _scenes.size()


func start_topic(topic_id: String) -> bool:
	var target := topic_id.strip_edges()
	var found: Dictionary = {}
	for t in _topics:
		if str(t.get("id", "")) == target:
			found = t
			break
	if found.is_empty():
		return false

	_current_topic = found.duplicate(true)
	_scenes.clear()
	_quiz.clear()

	var lesson: Variant = _current_topic.get("lesson", {})
	if lesson is Dictionary:
		var lesson_dict := lesson as Dictionary
		var raw_scenes: Variant = lesson_dict.get("scenes", [])
		if raw_scenes is Array:
			for s in (raw_scenes as Array):
				if s is Dictionary:
					_scenes.append((s as Dictionary).duplicate(true))
		var raw_quiz: Variant = lesson_dict.get("quiz", [])
		if raw_quiz is Array:
			for q in (raw_quiz as Array):
				if q is Dictionary:
					_quiz.append((q as Dictionary).duplicate(true))

	_scene_idx = 0
	_quiz_idx = 0
	_quiz_correct = 0
	_in_quiz = false
	_epoch += 1

	topic_opened.emit(_current_topic.duplicate(true))
	var vid := str(found.get("video_id", "")).strip_edges()
	if not disable_video_fetch_for_tests and not vid.is_empty():
		var cache_path := "user://videos/%s.ogv" % vid
		if _is_valid_ogv_file(cache_path):
			video_ready.emit(_current_topic.duplicate(true), cache_path)
			return true
		video_loading.emit(_current_topic.duplicate(true))
		_fetch_video_async(vid, cache_path, _epoch)
		return true

	if _scenes.is_empty():
		_start_quiz()
	else:
		_present_scene(0)
	return true


func finish_video_to_quiz() -> void:
	_start_quiz()


func fallback_to_scenes_now() -> void:
	_epoch += 1
	_present_scene(0)


func _is_valid_ogv_file(path: String) -> bool:
	if not FileAccess.file_exists(path):
		return false
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return false
	var flen := f.get_length()
	var ok := false
	if flen >= 1024:
		var hdr := f.get_buffer(4)
		ok = hdr.size() == 4 and hdr.get_string_from_ascii() == "OggS"
	f.close()
	return ok


func _fetch_video_async(vid: String, cache_path: String, my_epoch: int) -> void:
	var res: Variant = {}
	if video_downloader.is_valid():
		res = await video_downloader.call(vid, cache_path)
	elif has_node("/root/ApiClient"):
		res = await ApiClient.download_video_ogv(vid, cache_path, 8.0)

	if my_epoch != _epoch or not is_inside_tree():
		return

	if res is Dictionary and bool((res as Dictionary).get("ok", false)):
		video_ready.emit(_current_topic.duplicate(true), str((res as Dictionary).get("path", cache_path)))
	else:
		video_fallback_to_scenes.emit(_current_topic.duplicate(true))
		_present_scene(0)


func start_custom_lesson(lesson_dict: Dictionary, title: String = "Repaso de errores", topic_id: String = "__explain__") -> bool:
	var clean_id := topic_id.strip_edges()
	if clean_id.is_empty():
		clean_id = "__explain__"
	var clean_title := title.strip_edges()
	if clean_title.is_empty():
		clean_title = "Repaso de errores"

	var raw_scenes: Variant = lesson_dict.get("scenes", [])
	var parsed_scenes: Array[Dictionary] = []
	if raw_scenes is Array:
		for s in (raw_scenes as Array):
			if s is Dictionary:
				parsed_scenes.append((s as Dictionary).duplicate(true))
	if parsed_scenes.is_empty():
		return false

	var parsed_quiz: Array[Dictionary] = []
	var raw_quiz: Variant = lesson_dict.get("quiz", [])
	if raw_quiz is Array:
		for q in (raw_quiz as Array):
			if q is Dictionary:
				parsed_quiz.append((q as Dictionary).duplicate(true))

	_current_topic = {
		"id": clean_id,
		"materia": clean_title,
		"em": "🎬",
		"unidad": str(lesson_dict.get("summary", clean_title)),
		"lesson": lesson_dict.duplicate(true),
	}
	_scenes = parsed_scenes
	_quiz = parsed_quiz
	_scene_idx = 0
	_in_quiz = false
	_quiz_idx = 0
	_quiz_correct = 0
	_epoch += 1

	topic_opened.emit(_current_topic.duplicate(true))
	_present_scene(0)
	return true


func next_scene() -> void:
	if _current_topic.is_empty() or _in_quiz:
		return
	if _scene_idx + 1 < _scenes.size():
		_scene_idx += 1
		_present_scene(_scene_idx)
	else:
		_start_quiz()


func prev_scene() -> void:
	if _current_topic.is_empty() or _in_quiz:
		return
	if _scene_idx > 0:
		_scene_idx -= 1
		_present_scene(_scene_idx)


func repeat_scene() -> void:
	if _current_topic.is_empty() or _in_quiz:
		return
	if _scene_idx >= 0 and _scene_idx < _scenes.size():
		_present_scene(_scene_idx)


func stop_playback() -> void:
	_epoch += 1
	if has_node("/root/AudioManager") and AudioManager.is_speaking():
		AudioManager.stop_voice()


func _present_scene(idx: int) -> void:
	if idx < 0 or idx >= _scenes.size():
		return
	_epoch += 1
	var my_epoch := _epoch
	var scene := _scenes[idx]
	scene_presented.emit(scene.duplicate(true), idx, _scenes.size())

	if skip_audio_wait_for_tests:
		return

	if idx + 1 < _scenes.size() and has_node("/root/ApiClient"):
		var next_narration := str(_scenes[idx + 1].get("narration", "")).strip_edges()
		if not next_narration.is_empty():
			ApiClient.prefetch_tts(next_narration)

	var narration := str(scene.get("narration", "")).strip_edges()
	if not narration.is_empty():
		_speak_narration(narration, my_epoch)


func _speak_narration(text: String, expected_epoch: int) -> void:
	var tts_res: Variant = {}
	if tts_transport.is_valid():
		tts_res = await tts_transport.call(text)
	elif has_node("/root/ApiClient"):
		tts_res = await ApiClient.fetch_tts_mp3(text)

	if expected_epoch != _epoch:
		return
	if tts_res is Dictionary and bool(tts_res.get("ok", false)):
		var bytes: PackedByteArray = tts_res.get("bytes", PackedByteArray())
		if bytes.size() > 64 and has_node("/root/AudioManager"):
			AudioManager.play_mp3_bytes(bytes, "tts:explore")


func _start_quiz() -> void:
	_epoch += 1
	_in_quiz = true
	_quiz_idx = 0
	_quiz_correct = 0
	if _quiz.is_empty():
		_complete_topic()
		return
	_present_quiz(0)


func _present_quiz(idx: int) -> void:
	if idx < 0 or idx >= _quiz.size():
		return
	quiz_presented.emit(_quiz[idx].duplicate(true), idx, _quiz.size())


func submit_quiz_answer(choice: String) -> bool:
	if not _in_quiz or _quiz_idx < 0 or _quiz_idx >= _quiz.size():
		return false
	var question := _quiz[_quiz_idx]
	var expected := _normalize_text(str(question.get("a", "")))
	var actual := _normalize_text(choice)
	var is_correct := not expected.is_empty() and expected == actual

	if is_correct:
		_quiz_correct += 1
		if has_node("/root/AudioManager"):
			AudioManager.play_sfx_wav("star_chime")
			AudioManager.play_local_fx("acerto_1")
		quiz_feedback.emit("¡Muy bien! 🌟", true)
	else:
		if has_node("/root/AudioManager"):
			AudioManager.play_sfx_wav("meow_soft")
			AudioManager.play_local_fx("animar_2")
		quiz_feedback.emit("¡Casi! Era: %s" % str(question.get("a", "")), false)

	_quiz_idx += 1
	if _quiz_idx < _quiz.size():
		_present_quiz(_quiz_idx)
	else:
		_complete_topic()
	return is_correct


func _complete_topic() -> void:
	_in_quiz = false
	var topic_id := str(_current_topic.get("id", ""))
	var is_explain := topic_id == "__explain__"
	var already_done := (not is_explain) and _store != null and _store.is_intro_done(topic_id)
	var coins_earned := 10 if is_explain else (5 if already_done else 10)
	if _store != null:
		_store.add_rewards(1, coins_earned)
		if not is_explain:
			_store.mark_intro_done(topic_id)
	topic_completed.emit(topic_id, _quiz_correct, _quiz.size(), coins_earned)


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
