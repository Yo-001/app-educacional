class_name SttBridge
extends Node

signal listening_started
signal listening_stopped
signal partial_result(text: String)
signal final_result(text: String)
signal stt_error(reason: String)

const ANDROID_SINGLETONS := ["GodotSpeechToText", "AndroidSpeechToText", "SpeechToText"]

var _listening: bool = false
var _echo_blocked: bool = false
var _cooldown_until_ms: int = 0
var _android_stt: Object = null


func _ready() -> void:
	if OS.get_name() == "Android":
		for singleton_name in ANDROID_SINGLETONS:
			if Engine.has_singleton(singleton_name):
				_android_stt = Engine.get_singleton(singleton_name)
				_connect_android_signals()
				break


func _connect_android_signals() -> void:
	if _android_stt == null:
		return
	for sig in ["final_result", "speech_result", "on_speech_result", "result"]:
		if _android_stt.has_signal(sig):
			_android_stt.connect(sig, _on_android_final_result)
			break
	for sig in ["partial_result", "on_partial_result"]:
		if _android_stt.has_signal(sig):
			_android_stt.connect(sig, _on_android_partial_result)
			break
	for sig in ["stt_error", "error", "on_error"]:
		if _android_stt.has_signal(sig):
			_android_stt.connect(sig, _on_android_error)
			break
	for sig in ["listening_stopped", "on_listening_stopped"]:
		if _android_stt.has_signal(sig):
			_android_stt.connect(sig, _on_android_stopped)
			break


func _on_android_partial_result(text: Variant) -> void:
	if is_echo_blocked():
		return
	var cleaned := str(text).strip_edges()
	if not cleaned.is_empty():
		partial_result.emit(cleaned)


func _on_android_final_result(text: Variant) -> void:
	var blocked := is_echo_blocked()
	stop_listening()
	if blocked:
		return
	var cleaned := str(text).strip_edges()
	if not cleaned.is_empty():
		final_result.emit(cleaned)


func _on_android_error(reason: Variant) -> void:
	stop_listening()
	stt_error.emit(str(reason))


func _on_android_stopped() -> void:
	if _listening:
		_listening = false
		listening_stopped.emit()


func set_echo_blocked(blocked: bool, cooldown_ms: int = 400) -> void:
	if blocked:
		_echo_blocked = true
		stop_listening()
	else:
		_echo_blocked = false
		_cooldown_until_ms = Time.get_ticks_msec() + maxi(cooldown_ms, 0)


func is_echo_blocked() -> bool:
	if _echo_blocked:
		return true
	if Time.get_ticks_msec() < _cooldown_until_ms:
		return true
	if has_node("/root/AudioManager") and AudioManager.is_voice_busy():
		return true
	return false


func start_listening(lang: String = "es-ES") -> bool:
	if is_echo_blocked():
		return false
	_listening = true
	if _android_stt != null:
		if _android_stt.has_method("start_listening"):
			_android_stt.call("start_listening", lang)
		elif _android_stt.has_method("startListening"):
			_android_stt.call("startListening", lang)
		elif _android_stt.has_method("listen"):
			_android_stt.call("listen", lang)
		elif _android_stt.has_method("start"):
			_android_stt.call("start")
	listening_started.emit()
	return true


func stop_listening() -> void:
	if not _listening:
		return
	if _android_stt != null:
		if _android_stt.has_method("stop_listening"):
			_android_stt.call("stop_listening")
		elif _android_stt.has_method("stopListening"):
			_android_stt.call("stopListening")
		elif _android_stt.has_method("stop"):
			_android_stt.call("stop")
	_listening = false
	listening_stopped.emit()


func is_listening() -> bool:
	return _listening


func has_native_android_stt() -> bool:
	return _android_stt != null


func submit_text_input(text: String) -> void:
	if _listening:
		stop_listening()
	final_result.emit(text.strip_edges())


func simulate_voice_result(text: String) -> void:
	var blocked := is_echo_blocked()
	if _listening:
		stop_listening()
	if blocked:
		return
	final_result.emit(text.strip_edges())


func simulate_error(reason: String) -> void:
	if _listening:
		stop_listening()
	stt_error.emit(reason)
