extends Node

const DEFAULT_BASE_URL := "https://estudo-exames-gpk7iv2l7a-ew.a.run.app"
const MAX_TTS_CACHE := 40

var base_url: String = DEFAULT_BASE_URL
var _tts_cache: Dictionary = {}
var _tts_inflight: Dictionary = {}


class _InflightTts extends RefCounted:
	signal completed(res: Dictionary)


func _make_http(timeout_s: float = 15.0) -> HTTPRequest:
	var http := HTTPRequest.new()
	http.timeout = timeout_s
	add_child(http)
	return http


func check_health() -> Dictionary:
	var t0 := Time.get_ticks_msec()
	var http := _make_http(10.0)
	var url := base_url.rstrip("/") + "/health"
	var err := http.request(url, PackedStringArray(), HTTPClient.METHOD_GET)
	if err != OK:
		http.queue_free()
		return {
			"ok": false,
			"status": 0,
			"data": {},
			"error": "request_error_%d" % err,
			"elapsed_ms": Time.get_ticks_msec() - t0,
		}

	var res: Array = await http.request_completed
	http.queue_free()

	var result: int = res[0]
	var status: int = res[1]
	var body: PackedByteArray = res[3]
	var elapsed_ms := Time.get_ticks_msec() - t0

	if result != HTTPRequest.RESULT_SUCCESS:
		return {
			"ok": false,
			"status": status,
			"data": {},
			"error": "http_result_%d" % result,
			"elapsed_ms": elapsed_ms,
		}

	var parsed: Variant = JSON.parse_string(body.get_string_from_utf8())
	var data: Dictionary = parsed if parsed is Dictionary else {}
	var ok := status == 200 and bool(data.get("ok", false))
	var error_msg := "" if ok else str(data.get("error", "status_%d" % status))
	return {
		"ok": ok,
		"status": status,
		"data": data,
		"error": error_msg,
		"elapsed_ms": elapsed_ms,
	}


func send_chat(text: String, opts: Dictionary = {}) -> Dictionary:
	var t0 := Time.get_ticks_msec()
	var image_str := str(opts.get("image", ""))
	var has_image := opts.has("image") and not image_str.is_empty()
	var http := _make_http(45.0 if has_image else 25.0)
	var url := base_url.rstrip("/") + "/chat"
	var payload := {
		"text": text,
		"name": str(opts.get("name", "Maitê")),
		"context": str(opts.get("context", "")).substr(0, 200),
		"mode": str(opts.get("mode", "")),
		"messages": opts.get("messages", []),
	}
	if has_image:
		payload["image"] = image_str
	if opts.has("exercise") and opts["exercise"] is Dictionary and not (opts["exercise"] as Dictionary).is_empty():
		payload["exercise"] = opts["exercise"]
	var headers := PackedStringArray(["Content-Type: application/json"])
	var err := http.request(url, headers, HTTPClient.METHOD_POST, JSON.stringify(payload))
	if err != OK:
		http.queue_free()
		return {
			"ok": false,
			"status": 0,
			"text": "",
			"error": "request_error_%d" % err,
			"elapsed_ms": Time.get_ticks_msec() - t0,
		}

	var res: Array = await http.request_completed
	http.queue_free()

	var result: int = res[0]
	var status: int = res[1]
	var body: PackedByteArray = res[3]
	var elapsed_ms := Time.get_ticks_msec() - t0

	if result != HTTPRequest.RESULT_SUCCESS:
		return {
			"ok": false,
			"status": status,
			"text": "",
			"error": "http_result_%d" % result,
			"elapsed_ms": elapsed_ms,
		}

	var parsed: Variant = JSON.parse_string(body.get_string_from_utf8())
	var data: Dictionary = parsed if parsed is Dictionary else {}
	var reply_text := str(data.get("text", ""))
	var ok := status == 200 and not reply_text.is_empty()
	var error_msg := "" if ok else str(data.get("error", "status_%d" % status))
	return {
		"ok": ok,
		"status": status,
		"text": reply_text,
		"error": error_msg,
		"elapsed_ms": elapsed_ms,
	}


func warm_tts() -> void:
	prefetch_tts("Hola")


func prefetch_tts(text: String) -> void:
	var key := text.strip_edges()
	if key.is_empty() or _tts_cache.has(key) or _tts_inflight.has(key):
		return
	fetch_tts_mp3(key)


func fetch_tts_mp3(text: String) -> Dictionary:
	var t0 := Time.get_ticks_msec()
	var key := text.strip_edges()
	if key.is_empty():
		return {
			"ok": false,
			"status": 0,
			"bytes": PackedByteArray(),
			"cached": false,
			"error": "empty_text",
			"elapsed_ms": 0,
		}

	if _tts_cache.has(key):
		var cached_bytes: PackedByteArray = _tts_cache[key]
		return {
			"ok": true,
			"status": 200,
			"bytes": cached_bytes,
			"cached": true,
			"error": "",
			"elapsed_ms": Time.get_ticks_msec() - t0,
		}

	if _tts_inflight.has(key):
		var existing: _InflightTts = _tts_inflight[key]
		var shared_res: Dictionary = await existing.completed
		var copy_res := shared_res.duplicate()
		copy_res["elapsed_ms"] = Time.get_ticks_msec() - t0
		return copy_res

	var inflight := _InflightTts.new()
	_tts_inflight[key] = inflight

	var http := _make_http(25.0)
	var url := base_url.rstrip("/") + "/tts?text=" + key.uri_encode()
	var err := http.request(url, PackedStringArray(), HTTPClient.METHOD_GET)
	if err != OK:
		http.queue_free()
		var err_res := {
			"ok": false,
			"status": 0,
			"bytes": PackedByteArray(),
			"cached": false,
			"error": "request_error_%d" % err,
			"elapsed_ms": Time.get_ticks_msec() - t0,
		}
		_tts_inflight.erase(key)
		inflight.completed.emit(err_res)
		return err_res

	var res: Array = await http.request_completed
	http.queue_free()

	var result: int = res[0]
	var status: int = res[1]
	var body: PackedByteArray = res[3]
	var elapsed_ms := Time.get_ticks_msec() - t0

	if result != HTTPRequest.RESULT_SUCCESS:
		var fail_res := {
			"ok": false,
			"status": status,
			"bytes": PackedByteArray(),
			"cached": false,
			"error": "http_result_%d" % result,
			"elapsed_ms": elapsed_ms,
		}
		_tts_inflight.erase(key)
		inflight.completed.emit(fail_res)
		return fail_res

	if status != 200 or body.size() <= 256:
		var invalid_res := {
			"ok": false,
			"status": status,
			"bytes": PackedByteArray(),
			"cached": false,
			"error": "invalid_tts_response_status_%d_bytes_%d" % [status, body.size()],
			"elapsed_ms": elapsed_ms,
		}
		_tts_inflight.erase(key)
		inflight.completed.emit(invalid_res)
		return invalid_res

	if _tts_cache.size() >= MAX_TTS_CACHE:
		var oldest_key: Variant = _tts_cache.keys()[0]
		_tts_cache.erase(oldest_key)
	_tts_cache[key] = body

	var ok_res := {
		"ok": true,
		"status": status,
		"bytes": body,
		"cached": false,
		"error": "",
		"elapsed_ms": elapsed_ms,
	}
	_tts_inflight.erase(key)
	inflight.completed.emit(ok_res)
	return ok_res


func _post_json(endpoint: String, payload: Dictionary, timeout_s: float = 45.0) -> Dictionary:
	var t0 := Time.get_ticks_msec()
	var http := _make_http(timeout_s)
	var url := base_url.rstrip("/") + endpoint
	var headers := PackedStringArray(["Content-Type: application/json"])
	var err := http.request(url, headers, HTTPClient.METHOD_POST, JSON.stringify(payload))
	if err != OK:
		http.queue_free()
		return {
			"ok": false,
			"status": 0,
			"data": {},
			"error": "request_error_%d" % err,
			"elapsed_ms": Time.get_ticks_msec() - t0,
		}

	var res: Array = await http.request_completed
	http.queue_free()

	var result: int = res[0]
	var status: int = res[1]
	var body: PackedByteArray = res[3]
	var elapsed_ms := Time.get_ticks_msec() - t0

	if result != HTTPRequest.RESULT_SUCCESS:
		return {
			"ok": false,
			"status": status,
			"data": {},
			"error": "http_result_%d" % result,
			"elapsed_ms": elapsed_ms,
		}

	var parsed: Variant = JSON.parse_string(body.get_string_from_utf8())
	var data: Dictionary = parsed if parsed is Dictionary else {}
	return {
		"ok": status == 200,
		"status": status,
		"data": data,
		"error": "" if status == 200 else str(data.get("error", "status_%d" % status)),
		"elapsed_ms": elapsed_ms,
	}


func send_ocr(images_data_urls: Array) -> Dictionary:
	var res: Dictionary = await _post_json("/ocr", {"images": images_data_urls}, 45.0)
	var data: Dictionary = res.get("data", {})
	var ocr_text := str(data.get("text", ""))
	var ok := bool(res.get("ok", false)) and not ocr_text.is_empty()
	var err_msg := str(res.get("error", ""))
	if not ok and err_msg.is_empty():
		err_msg = str(data.get("error", "empty_ocr_text"))
	return {
		"ok": ok,
		"status": int(res.get("status", 0)),
		"text": ocr_text,
		"error": "" if ok else err_msg,
		"elapsed_ms": int(res.get("elapsed_ms", 0)),
	}


func download_video_ogv(video_id: String, dest_path: String, timeout_s: float = 12.0) -> Dictionary:
	var clean_id := video_id.strip_edges()
	if clean_id.is_empty():
		return {"ok": false, "status": 0, "path": dest_path, "error": "empty_video_id"}

	var dir_abs := ProjectSettings.globalize_path(dest_path.get_base_dir())
	DirAccess.make_dir_recursive_absolute(dir_abs)

	var part_path := dest_path + ".part"
	var part_abs := ProjectSettings.globalize_path(part_path)
	if FileAccess.file_exists(part_path):
		DirAccess.remove_absolute(part_abs)

	var http := _make_http(timeout_s)
	http.download_file = part_path
	var url := base_url.rstrip("/") + "/video/" + clean_id.uri_encode() + ".ogv"
	var err := http.request(url, PackedStringArray(), HTTPClient.METHOD_GET)
	if err != OK:
		http.queue_free()
		if FileAccess.file_exists(part_path):
			DirAccess.remove_absolute(part_abs)
		return {"ok": false, "status": 0, "path": dest_path, "error": "request_error_%d" % err}

	var res: Array = await http.request_completed
	http.queue_free()

	var result: int = res[0]
	var status: int = res[1]
	if result != HTTPRequest.RESULT_SUCCESS or status != 200:
		if FileAccess.file_exists(part_path):
			DirAccess.remove_absolute(part_abs)
		return {
			"ok": false,
			"status": status,
			"path": dest_path,
			"error": "http_result_%d_status_%d" % [result, status],
		}

	var f := FileAccess.open(part_path, FileAccess.READ)
	var valid_ogv := false
	if f != null:
		var flen := f.get_length()
		if flen >= 1024:
			var hdr := f.get_buffer(4)
			valid_ogv = hdr.size() == 4 and hdr.get_string_from_ascii() == "OggS"
		f.close()

	if not valid_ogv:
		if FileAccess.file_exists(part_path):
			DirAccess.remove_absolute(part_abs)
		return {"ok": false, "status": status, "path": dest_path, "error": "invalid_ogv"}

	var dest_abs := ProjectSettings.globalize_path(dest_path)
	if FileAccess.file_exists(dest_path):
		DirAccess.remove_absolute(dest_abs)
	var ren_err := DirAccess.rename_absolute(part_abs, dest_abs)
	if ren_err != OK:
		if FileAccess.file_exists(part_path):
			DirAccess.remove_absolute(part_abs)
		return {"ok": false, "status": status, "path": dest_path, "error": "rename_error_%d" % ren_err}

	_enforce_video_cache_quota("user://videos", 6)
	return {"ok": true, "status": status, "path": dest_path, "error": ""}


func _enforce_video_cache_quota(cache_dir: String, max_files: int) -> void:
	var dir := DirAccess.open(cache_dir)
	if dir == null:
		return
	var entries: Array[Dictionary] = []
	dir.list_dir_begin()
	var fname := dir.get_next()
	while not fname.is_empty():
		if not dir.current_is_dir() and fname.to_lower().ends_with(".ogv"):
			var fpath := cache_dir.rstrip("/") + "/" + fname
			entries.append({
				"path": fpath,
				"mtime": FileAccess.get_modified_time(fpath),
			})
		fname = dir.get_next()
	dir.list_dir_end()

	if entries.size() <= max_files:
		return
	entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a.get("mtime", 0)) < int(b.get("mtime", 0))
	)
	while entries.size() > max_files:
		var oldest: Dictionary = entries.pop_front()
		DirAccess.remove_absolute(ProjectSettings.globalize_path(str(oldest.get("path", ""))))


func send_exam(text: String, topics: String = "", subject: String = "") -> Dictionary:
	var res: Dictionary = await _post_json("/exam", {
		"text": text,
		"topics": topics,
		"subject": subject,
	}, 45.0)
	var data: Dictionary = res.get("data", {})
	var raw_items: Variant = data.get("ejercicios", [])
	var items: Array = raw_items if raw_items is Array else []
	var ok := bool(res.get("ok", false)) and not items.is_empty()
	var err_msg := str(res.get("error", ""))
	if not ok and err_msg.is_empty():
		err_msg = str(data.get("error", "empty_exam_items"))
	return {
		"ok": ok,
		"status": int(res.get("status", 0)),
		"ejercicios": items,
		"error": "" if ok else err_msg,
		"elapsed_ms": int(res.get("elapsed_ms", 0)),
	}


func send_stt(wav_bytes: PackedByteArray, lang: String = "es-ES") -> Dictionary:
	if wav_bytes.size() < 44:
		return {
			"ok": false,
			"status": 0,
			"text": "",
			"error": "empty_audio",
			"elapsed_ms": 0,
		}
	var b64 := Marshalls.raw_to_base64(wav_bytes)
	var res: Dictionary = await _post_json("/stt", {"audio": b64, "format": "wav", "lang": lang}, 25.0)
	var raw_data: Variant = res.get("data", {})
	var data: Dictionary = raw_data if raw_data is Dictionary else {}
	var ok := bool(res.get("ok", false)) and data.has("text")
	return {
		"ok": ok,
		"status": int(res.get("status", 0)),
		"text": str(data.get("text", "")),
		"error": "" if ok else str(res.get("error", "stt_failed")),
		"elapsed_ms": int(res.get("elapsed_ms", 0)),
	}


func sync_pull(code: String) -> Dictionary:
	return await _post_json("/sync/pull", {"code": code}, 20.0)


func sync_push(code: String, state: Dictionary, base_updated_at: int = 0, force: bool = false) -> Dictionary:
	return await _post_json("/sync/push", {
		"code": code,
		"device": "child",
		"state": state,
		"baseUpdatedAt": base_updated_at,
		"force": force,
	}, 20.0)


func send_explain(child_name: String, errors: Array) -> Dictionary:
	var res: Dictionary = await _post_json("/explain", {
		"name": child_name,
		"errors": errors.slice(0, 6),
	}, 35.0)
	var raw_data: Variant = res.get("data", {})
	var data: Dictionary = raw_data if raw_data is Dictionary else {}
	var raw_lesson: Variant = data.get("lesson", null)
	var status: int = int(res.get("status", 0))
	var ok := status == 200 and (raw_lesson is Dictionary)
	var lesson_dict: Dictionary = (raw_lesson as Dictionary) if (raw_lesson is Dictionary) else {}
	var err_msg := "" if ok else str(res.get("error", ""))
	if not ok and err_msg.is_empty():
		err_msg = str(data.get("error", "invalid_explain_lesson"))
	return {
		"ok": ok,
		"status": status,
		"lesson": lesson_dict,
		"error": err_msg,
	}


func sync_plans(code: String, exam_plans: Array) -> Dictionary:
	return await _post_json("/sync/plans", {
		"code": code,
		"examPlans": exam_plans,
	}, 20.0)


func image_file_to_data_url(path: String, max_dim: int = 1280) -> String:
	var clean_path := path.strip_edges()
	if clean_path.is_empty():
		return ""
	var img := Image.load_from_file(clean_path)
	if img == null or img.is_empty():
		if not FileAccess.file_exists(clean_path):
			return ""
		var raw_bytes := FileAccess.get_file_as_bytes(clean_path)
		if raw_bytes.is_empty():
			return ""
		img = Image.new()
		var ext := clean_path.get_extension().to_lower()
		var err := ERR_FILE_UNRECOGNIZED
		if ext == "png":
			err = img.load_png_from_buffer(raw_bytes)
		elif ext == "jpg" or ext == "jpeg":
			err = img.load_jpg_from_buffer(raw_bytes)
		elif ext == "webp":
			err = img.load_webp_from_buffer(raw_bytes)
		else:
			err = img.load_png_from_buffer(raw_bytes)
			if err != OK:
				err = img.load_jpg_from_buffer(raw_bytes)
			if err != OK:
				err = img.load_webp_from_buffer(raw_bytes)
		if err != OK or img.is_empty():
			return ""

	var w := img.get_width()
	var h := img.get_height()
	if max_dim > 0 and (w > max_dim or h > max_dim):
		var scale := float(max_dim) / float(maxi(w, h))
		var new_w := maxi(1, int(round(float(w) * scale)))
		var new_h := maxi(1, int(round(float(h) * scale)))
		img.resize(new_w, new_h, Image.INTERPOLATE_BILINEAR)

	var jpg_buf := img.save_jpg_to_buffer(0.82)
	if jpg_buf.is_empty():
		return ""
	return "data:image/jpeg;base64," + Marshalls.raw_to_base64(jpg_buf)
