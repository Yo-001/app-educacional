class_name SttBridge
extends Node

signal listening_started
signal listening_stopped
signal partial_result(text: String)
signal final_result(text: String)
signal stt_error(reason: String)
signal voice_level_changed(level: float, speech_active: bool)
signal transcribing_started
signal empty_speech_detected
signal permission_pending

const ANDROID_SINGLETONS := ["GodotSpeechToText", "AndroidSpeechToText", "SpeechToText"]
const MIC_BUS_NAME := "Mic"
const TARGET_SAMPLE_RATE := 16000
const PRE_SPEECH_MAX_SAMPLES := 5600
const SPEECH_RMS_MIN := 0.018
const SPEECH_START_HOLD_SEC := 0.12
const SILENCE_END_SEC := 1.35
const MIN_SPEECH_SEC := 0.30
const MAX_UTTERANCE_SEC := 18.0

var stt_transport: Callable

var _listening: bool = false
var _echo_blocked: bool = false
var _cooldown_until_ms: int = 0
var _android_stt: Object = null
var _current_lang: String = "es-ES"
var _pending_permission_lang: String = ""
var _stt_epoch: int = 0
var _transcribing: bool = false
var _noise_floor: float = 0.006
var _speech_detected: bool = false
var _speech_run_sec: float = 0.0
var _silence_run_sec: float = 0.0
var _utterance_sec: float = 0.0
var _resample_accum: float = 0.0
var _pre_speech_pcm: PackedByteArray = PackedByteArray()
var _captured_pcm: PackedByteArray = PackedByteArray()
var _capture: AudioEffectCapture = null
var _mic_player: AudioStreamPlayer = null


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


func _process(_delta: float) -> void:
	if not _listening or _android_stt != null or _capture == null:
		return
	if is_echo_blocked() or _transcribing:
		_stop_mic_hardware()
		return
	var avail := _capture.get_frames_available()
	if avail > 0:
		_ingest_stereo_frames(_capture.get_buffer(avail), AudioServer.get_mix_rate())


static func encode_wav_pcm16(pcm16_bytes: PackedByteArray, sample_rate: int = 16000) -> PackedByteArray:
	var data_len := pcm16_bytes.size()
	var header := PackedByteArray()
	header.resize(44)
	header[0] = 0x52
	header[1] = 0x49
	header[2] = 0x46
	header[3] = 0x46
	header.encode_u32(4, 36 + data_len)
	header[8] = 0x57
	header[9] = 0x41
	header[10] = 0x56
	header[11] = 0x45
	header[12] = 0x66
	header[13] = 0x6D
	header[14] = 0x74
	header[15] = 0x20
	header.encode_u32(16, 16)
	header.encode_u16(20, 1)
	header.encode_u16(22, 1)
	header.encode_u32(24, sample_rate)
	header.encode_u32(28, sample_rate * 2)
	header.encode_u16(32, 2)
	header.encode_u16(34, 16)
	header[36] = 0x64
	header[37] = 0x61
	header[38] = 0x74
	header[39] = 0x61
	header.encode_u32(40, data_len)
	header.append_array(pcm16_bytes)
	return header


func has_mic_permission() -> bool:
	if OS.get_name() == "Android":
		return OS.get_granted_permissions().has("android.permission.RECORD_AUDIO")
	return true


func _on_android_permission_result(permission: String, granted: bool) -> void:
	if permission != "android.permission.RECORD_AUDIO" and _pending_permission_lang.is_empty():
		return
	var lang := _pending_permission_lang if not _pending_permission_lang.is_empty() else "es-ES"
	_pending_permission_lang = ""
	if granted:
		start_listening(lang)
	else:
		stt_error.emit("permission-denied")


func _ensure_mic_capture() -> void:
	if DisplayServer.get_name() == "headless":
		return
	if _capture != null and _mic_player != null:
		return
	var bus_idx := AudioServer.get_bus_index(MIC_BUS_NAME)
	if bus_idx == -1:
		bus_idx = AudioServer.get_bus_count()
		AudioServer.add_bus(bus_idx)
		AudioServer.set_bus_name(bus_idx, MIC_BUS_NAME)
	AudioServer.set_bus_mute(bus_idx, true)

	if _capture == null:
		for i in range(AudioServer.get_bus_effect_count(bus_idx)):
			var eff := AudioServer.get_bus_effect(bus_idx, i)
			if eff is AudioEffectCapture:
				_capture = eff as AudioEffectCapture
				break
		if _capture == null:
			_capture = AudioEffectCapture.new()
			_capture.buffer_length = 0.5
			AudioServer.add_bus_effect(bus_idx, _capture)

	if _mic_player == null:
		_mic_player = AudioStreamPlayer.new()
		_mic_player.name = "MicCapturePlayer"
		_mic_player.stream = AudioStreamMicrophone.new()
		_mic_player.bus = MIC_BUS_NAME
		add_child(_mic_player)


func _stop_mic_hardware() -> void:
	if _mic_player != null and _mic_player.playing:
		_mic_player.stop()
	if _capture != null:
		_capture.clear_buffer()


func _reset_vad_state() -> void:
	_noise_floor = 0.006
	_speech_detected = false
	_speech_run_sec = 0.0
	_silence_run_sec = 0.0
	_utterance_sec = 0.0
	_resample_accum = 0.0
	_pre_speech_pcm.clear()
	_captured_pcm.clear()


func cancel_all() -> void:
	_stt_epoch += 1
	_transcribing = false
	_pending_permission_lang = ""
	_reset_vad_state()
	_stop_mic_hardware()
	if _listening:
		_listening = false
		listening_stopped.emit()


func set_echo_blocked(blocked: bool, cooldown_ms: int = 400) -> void:
	if blocked:
		_echo_blocked = true
		stop_listening()
		_stop_mic_hardware()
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
	if is_echo_blocked() or _transcribing:
		return false
	if OS.get_name() == "Android" and _android_stt == null and not has_mic_permission():
		var tree := get_tree()
		if tree != null and tree.has_signal("on_request_permissions_result"):
			if not tree.is_connected("on_request_permissions_result", _on_android_permission_result):
				tree.connect("on_request_permissions_result", _on_android_permission_result)
		_pending_permission_lang = lang
		var sync_ok := OS.request_permissions()
		if not sync_ok:
			permission_pending.emit()
			return false
		_pending_permission_lang = ""
	if _listening:
		return true
	_current_lang = lang
	_reset_vad_state()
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
	else:
		_ensure_mic_capture()
		if _capture != null:
			_capture.clear_buffer()
		if _mic_player != null and not _mic_player.playing:
			_mic_player.play()
	listening_started.emit()
	return true


func stop_listening() -> void:
	if _android_stt != null and _listening:
		if _android_stt.has_method("stop_listening"):
			_android_stt.call("stop_listening")
		elif _android_stt.has_method("stopListening"):
			_android_stt.call("stopListening")
		elif _android_stt.has_method("stop"):
			_android_stt.call("stop")
	_stop_mic_hardware()
	_reset_vad_state()
	if _listening:
		_listening = false
		listening_stopped.emit()


func is_listening() -> bool:
	return _listening


func has_native_android_stt() -> bool:
	return _android_stt != null


func can_use_voice_mic() -> bool:
	return _android_stt != null or OS.get_name() == "Android" or DisplayServer.get_name() != "headless"


func is_transcribing() -> bool:
	return _transcribing


func feed_pcm_frames_for_test(frames: PackedVector2Array, sample_rate: float = 16000.0) -> void:
	if not _listening or frames.is_empty():
		return
	_ingest_stereo_frames(frames, sample_rate)


func _ingest_stereo_frames(frames: PackedVector2Array, sample_rate: float) -> void:
	if frames.is_empty():
		return
	var step := maxf(sample_rate / float(TARGET_SAMPLE_RATE), 1.0)
	var chunk_pcm := PackedByteArray()
	var sum_sq := 0.0
	for f in frames:
		var mono := (f.x + f.y) * 0.5
		sum_sq += mono * mono
		if _resample_accum <= 0.0:
			var s16 := clampi(int(round(clampf(mono, -1.0, 1.0) * 32767.0)), -32768, 32767)
			var idx := chunk_pcm.size()
			chunk_pcm.resize(idx + 2)
			chunk_pcm.encode_s16(idx, s16)
			_resample_accum += step
		_resample_accum -= 1.0

	var rms := sqrt(sum_sq / float(frames.size()))
	var block_sec := float(frames.size()) / maxf(sample_rate, 1.0)
	if not _speech_detected and rms < maxf(SPEECH_RMS_MIN, _noise_floor * 2.0):
		_noise_floor = lerpf(_noise_floor, rms, 0.08)

	var thresh := maxf(SPEECH_RMS_MIN, _noise_floor * 2.6)
	if not _speech_detected:
		_pre_speech_pcm.append_array(chunk_pcm)
		var max_pre_bytes := PRE_SPEECH_MAX_SAMPLES * 2
		if _pre_speech_pcm.size() > max_pre_bytes:
			_pre_speech_pcm = _pre_speech_pcm.slice(_pre_speech_pcm.size() - max_pre_bytes)
		if rms >= thresh:
			_speech_run_sec += block_sec
			if _speech_run_sec >= SPEECH_START_HOLD_SEC:
				_speech_detected = true
				_captured_pcm = _pre_speech_pcm.duplicate()
				_pre_speech_pcm.clear()
				_silence_run_sec = 0.0
				_utterance_sec = _speech_run_sec
		else:
			_speech_run_sec = 0.0
		voice_level_changed.emit(clampf(rms * 8.0, 0.0, 1.0), _speech_detected)
		return

	_captured_pcm.append_array(chunk_pcm)
	_utterance_sec += block_sec
	if rms >= thresh:
		_silence_run_sec = 0.0
		_speech_run_sec += block_sec
	else:
		_silence_run_sec += block_sec

	voice_level_changed.emit(clampf(rms * 8.0, 0.0, 1.0), true)
	if (_silence_run_sec >= SILENCE_END_SEC and _speech_run_sec >= MIN_SPEECH_SEC) or _utterance_sec >= MAX_UTTERANCE_SEC:
		_finalize_captured_utterance()
		return


func _finalize_captured_utterance() -> void:
	var pcm := _captured_pcm.duplicate()
	_reset_vad_state()
	stop_listening()
	if pcm.size() < int(TARGET_SAMPLE_RATE * MIN_SPEECH_SEC) * 2:
		empty_speech_detected.emit()
		return

	var wav := SttBridge.encode_wav_pcm16(pcm, TARGET_SAMPLE_RATE)
	_transcribing = true
	var my_epoch := _stt_epoch
	transcribing_started.emit()

	var res: Variant = {"ok": false, "error": "stt_unavailable"}
	if stt_transport.is_valid():
		res = await stt_transport.call(wav, _current_lang)
	elif has_node("/root/ApiClient"):
		res = await ApiClient.send_stt(wav, _current_lang)

	if my_epoch != _stt_epoch or not is_inside_tree():
		return
	_transcribing = false

	if res is Dictionary and bool(res.get("ok", false)):
		var txt := str(res.get("text", "")).strip_edges()
		if not txt.is_empty():
			final_result.emit(txt)
		else:
			empty_speech_detected.emit()
	else:
		var err := str(res.get("error", "stt_failed")) if res is Dictionary else "stt_failed"
		stt_error.emit(err)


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
