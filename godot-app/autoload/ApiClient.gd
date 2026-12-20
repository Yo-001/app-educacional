extends Node

const DEFAULT_BASE_URL := "https://estudo-exames-gpk7iv2l7a-ew.a.run.app"
const MAX_TTS_CACHE := 40

var base_url: String = DEFAULT_BASE_URL
var _tts_cache: Dictionary = {}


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
	var http := _make_http(25.0)
	var url := base_url.rstrip("/") + "/chat"
	var payload := {
		"text": text,
		"name": str(opts.get("name", "Maitê")),
		"context": str(opts.get("context", "")).substr(0, 200),
		"mode": str(opts.get("mode", "")),
		"messages": opts.get("messages", []),
	}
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

	var http := _make_http(25.0)
	var url := base_url.rstrip("/") + "/tts?text=" + key.uri_encode()
	var err := http.request(url, PackedStringArray(), HTTPClient.METHOD_GET)
	if err != OK:
		http.queue_free()
		return {
			"ok": false,
			"status": 0,
			"bytes": PackedByteArray(),
			"cached": false,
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
			"bytes": PackedByteArray(),
			"cached": false,
			"error": "http_result_%d" % result,
			"elapsed_ms": elapsed_ms,
		}

	if status != 200 or body.size() <= 256:
		return {
			"ok": false,
			"status": status,
			"bytes": PackedByteArray(),
			"cached": false,
			"error": "invalid_tts_response_status_%d_bytes_%d" % [status, body.size()],
			"elapsed_ms": elapsed_ms,
		}

	if _tts_cache.size() >= MAX_TTS_CACHE:
		var oldest_key: Variant = _tts_cache.keys()[0]
		_tts_cache.erase(oldest_key)
	_tts_cache[key] = body

	return {
		"ok": true,
		"status": status,
		"bytes": body,
		"cached": false,
		"error": "",
		"elapsed_ms": elapsed_ms,
	}
