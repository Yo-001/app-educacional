extends Node

signal voice_started(label: String)
signal voice_finished(label: String)

const VOICE_BUS_NAME := "Voice"
const MASTER_BUS_NAME := "Master"
const SMOOTH_TAU_S := 0.08
const MOUTH_HOLD_MS := 80
const GATE_DB := -52.0
const CEIL_DB := -12.0

var _voice_player: AudioStreamPlayer
var _sfx_player: AudioStreamPlayer
var _current_label: String = ""
var _spectrum_instance: AudioEffectSpectrumAnalyzerInstance
var _smoothed_amplitude: float = 0.0
var _mouth_level: int = 0
var _mouth_level_since_ms: int = 0


func _ready() -> void:
	_setup_voice_bus()

	_voice_player = AudioStreamPlayer.new()
	_voice_player.bus = VOICE_BUS_NAME
	add_child(_voice_player)
	_voice_player.finished.connect(_on_voice_finished)

	_sfx_player = AudioStreamPlayer.new()
	_sfx_player.bus = MASTER_BUS_NAME
	add_child(_sfx_player)


func _setup_voice_bus() -> void:
	var bus_idx := AudioServer.get_bus_index(VOICE_BUS_NAME)
	if bus_idx == -1:
		AudioServer.add_bus()
		bus_idx = AudioServer.bus_count - 1
		AudioServer.set_bus_name(bus_idx, VOICE_BUS_NAME)
	AudioServer.set_bus_send(bus_idx, MASTER_BUS_NAME)

	var fx_idx := -1
	for i in range(AudioServer.get_bus_effect_count(bus_idx)):
		if AudioServer.get_bus_effect(bus_idx, i) is AudioEffectSpectrumAnalyzer:
			fx_idx = i
			break

	if fx_idx == -1:
		var analyzer := AudioEffectSpectrumAnalyzer.new()
		analyzer.fft_size = AudioEffectSpectrumAnalyzer.FFT_SIZE_512
		AudioServer.add_bus_effect(bus_idx, analyzer)
		fx_idx = AudioServer.get_bus_effect_count(bus_idx) - 1

	var inst: Variant = AudioServer.get_bus_effect_instance(bus_idx, fx_idx)
	if inst is AudioEffectSpectrumAnalyzerInstance:
		_spectrum_instance = inst


func _process(delta: float) -> void:
	var target := 0.0
	if is_speaking() and _spectrum_instance != null:
		var mag: Vector2 = _spectrum_instance.get_magnitude_for_frequency_range(200.0, 3200.0)
		if not is_nan(mag.x) and not is_inf(mag.x) and not is_nan(mag.y) and not is_inf(mag.y):
			var raw_lin := maxf(0.0, (mag.x + mag.y) * 0.5)
			if raw_lin > 0.0001:
				var db := linear_to_db(raw_lin)
				if not is_nan(db) and not is_inf(db) and db > GATE_DB:
					target = clampf((db - GATE_DB) / (CEIL_DB - GATE_DB), 0.0, 1.0)

	var alpha := clampf(1.0 - exp(-maxf(delta, 0.001) / SMOOTH_TAU_S), 0.0, 1.0)
	_smoothed_amplitude = clampf(lerpf(_smoothed_amplitude, target, alpha), 0.0, 1.0)
	if is_nan(_smoothed_amplitude) or is_inf(_smoothed_amplitude):
		_smoothed_amplitude = 0.0

	_update_mouth_level()


func _update_mouth_level() -> void:
	var amp := get_voice_amplitude()
	var desired := 0
	if is_speaking() or amp >= 0.05:
		if amp >= 0.55:
			desired = 3
		elif amp >= 0.25:
			desired = 2
		elif amp >= 0.06:
			desired = 1

	var now := Time.get_ticks_msec()
	if desired != _mouth_level and now - _mouth_level_since_ms >= MOUTH_HOLD_MS:
		_mouth_level = desired
		_mouth_level_since_ms = now


func _on_voice_finished() -> void:
	var finished_label := _current_label
	_current_label = ""
	voice_finished.emit(finished_label)


func play_local_fx(fx_name: String) -> bool:
	var path := "res://assets/audio/fx/%s.mp3" % fx_name
	if not FileAccess.file_exists(path):
		push_warning("AudioManager: FX not found: %s" % path)
		return false
	var bytes := FileAccess.get_file_as_bytes(path)
	return play_mp3_bytes(bytes, "fx:" + fx_name)


func play_bridge_fx(fx_name: String) -> bool:
	var path := "res://assets/audio/fx/%s.mp3" % fx_name
	if not FileAccess.file_exists(path):
		push_warning("AudioManager: Bridge FX not found: %s" % path)
		return false
	var bytes := FileAccess.get_file_as_bytes(path)
	return play_mp3_bytes(bytes, "bridge:" + fx_name)


func play_sfx_wav(sfx_name: String) -> bool:
	if _sfx_player == null:
		return false
	var path := "res://assets/audio/sfx/%s.wav" % sfx_name
	var stream: AudioStream = null
	if ResourceLoader.exists(path):
		var loaded := load(path)
		if loaded is AudioStream:
			stream = loaded
	if stream == null and FileAccess.file_exists(path):
		stream = AudioStreamWAV.load_from_file(path)
	if stream == null:
		push_warning("AudioManager: WAV SFX not found: %s" % path)
		return false
	_sfx_player.stop()
	_sfx_player.stream = stream
	_sfx_player.play()
	return true


func play_sfx_wav_if_quiet(sfx_name: String) -> bool:
	if is_voice_busy():
		return false
	return play_sfx_wav(sfx_name)


func play_mp3_bytes(bytes: PackedByteArray, label: String = "tts") -> bool:
	if bytes.size() <= 64 or _voice_player == null:
		return false

	var stream: AudioStreamMP3 = AudioStreamMP3.load_from_buffer(bytes)
	if stream == null:
		stream = AudioStreamMP3.new()
		stream.data = bytes

	if stream == null:
		return false

	_voice_player.stop()
	_voice_player.stream = stream
	_current_label = label
	_voice_player.play()
	voice_started.emit(label)
	return true


func stop_voice() -> void:
	if _voice_player != null and _voice_player.playing:
		_voice_player.stop()
	_current_label = ""
	_smoothed_amplitude = 0.0
	_mouth_level = 0
	_mouth_level_since_ms = Time.get_ticks_msec()


func is_speaking() -> bool:
	return _voice_player != null and _voice_player.playing


func is_voice_busy() -> bool:
	return _voice_player != null and _voice_player.playing


func is_bridge_playing() -> bool:
	return is_voice_busy() and _current_label.begins_with("bridge:")


func get_current_length() -> float:
	if _voice_player != null and _voice_player.stream != null:
		return _voice_player.stream.get_length()
	return 0.0


func get_voice_amplitude() -> float:
	if is_nan(_smoothed_amplitude) or is_inf(_smoothed_amplitude):
		return 0.0
	return clampf(_smoothed_amplitude, 0.0, 1.0)


func get_mouth_level() -> int:
	_update_mouth_level()
	return clampi(_mouth_level, 0, 3)
