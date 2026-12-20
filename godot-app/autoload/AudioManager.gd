extends Node

signal voice_started(label: String)
signal voice_finished(label: String)

var _voice_player: AudioStreamPlayer
var _current_label: String = ""


func _ready() -> void:
	_voice_player = AudioStreamPlayer.new()
	add_child(_voice_player)
	_voice_player.finished.connect(_on_voice_finished)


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


func is_speaking() -> bool:
	return _voice_player != null and _voice_player.playing


func get_current_length() -> float:
	if _voice_player != null and _voice_player.stream != null:
		return _voice_player.stream.get_length()
	return 0.0
