extends Control

@onready var mia_portrait: TextureRect = $Center/VBox/MiaPortrait
@onready var health_button: Button = $Center/VBox/HealthButton
@onready var local_fx_button: Button = $Center/VBox/LocalFxButton
@onready var tts_button: Button = $Center/VBox/TtsButton
@onready var status_label: Label = $Center/VBox/StatusLabel

var _pulse_tween: Tween


func _ready() -> void:
	_load_mia_texture()
	health_button.pressed.connect(_on_health_pressed)
	local_fx_button.pressed.connect(_on_local_fx_pressed)
	tts_button.pressed.connect(_on_tts_pressed)
	AudioManager.voice_started.connect(_on_voice_started)
	_run_health_check()


func _load_mia_texture() -> void:
	if mia_portrait == null:
		return
	var path := "res://assets/mia/mia.webp"
	if ResourceLoader.exists(path):
		var res := load(path)
		if res is Texture2D:
			mia_portrait.texture = res
			return
	var img := Image.load_from_file(path)
	if img != null and not img.is_empty():
		mia_portrait.texture = ImageTexture.create_from_image(img)
		return
	var bytes := FileAccess.get_file_as_bytes(path)
	if bytes.size() > 0:
		var fallback_img := Image.new()
		if fallback_img.load_webp_from_buffer(bytes) == OK:
			mia_portrait.texture = ImageTexture.create_from_image(fallback_img)


func _on_voice_started(_label: String) -> void:
	if mia_portrait == null:
		return
	mia_portrait.pivot_offset = mia_portrait.size * 0.5
	if _pulse_tween != null and _pulse_tween.is_valid():
		_pulse_tween.kill()
	_pulse_tween = create_tween()
	_pulse_tween.tween_property(mia_portrait, "scale", Vector2(1.06, 1.06), 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_pulse_tween.tween_property(mia_portrait, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


func _on_health_pressed() -> void:
	_run_health_check()


func _run_health_check() -> void:
	status_label.text = "Conectando em /health..."
	var res: Dictionary = await ApiClient.check_health()
	if not is_instance_valid(self) or is_queued_for_deletion():
		return
	if bool(res.get("ok", false)):
		var data: Dictionary = res.get("data", {})
		status_label.text = "Health OK · HTTP %d · %d ms · engine=%s" % [
			int(res.get("status", 0)),
			int(res.get("elapsed_ms", 0)),
			str(data.get("tts_engine", "?")),
		]
	else:
		status_label.text = "Health FALHOU · HTTP %d · %d ms · %s" % [
			int(res.get("status", 0)),
			int(res.get("elapsed_ms", 0)),
			str(res.get("error", "erro")),
		]


func _on_local_fx_pressed() -> void:
	var ok := AudioManager.play_local_fx("saudacao_maite")
	if ok:
		status_label.text = "FX local tocando (saudacao_maite) · %.2fs" % AudioManager.get_current_length()
	else:
		status_label.text = "FX local falhou ao carregar saudacao_maite.mp3"


func _on_tts_pressed() -> void:
	tts_button.disabled = true
	status_label.text = "Solicitando /tts na nuvem..."
	var res: Dictionary = await ApiClient.fetch_tts_mp3("¡Hola! Soy Mía, la princesa.")
	if not is_instance_valid(self) or is_queued_for_deletion():
		return
	tts_button.disabled = false
	if bool(res.get("ok", false)):
		var bytes: PackedByteArray = res.get("bytes", PackedByteArray())
		var played := AudioManager.play_mp3_bytes(bytes, "tts:demo")
		status_label.text = "TTS %s · HTTP %d · %d bytes · %d ms · play=%s (%.2fs)" % [
			"CACHE" if bool(res.get("cached", false)) else "OK",
			int(res.get("status", 0)),
			bytes.size(),
			int(res.get("elapsed_ms", 0)),
			str(played),
			AudioManager.get_current_length(),
		]
	else:
		status_label.text = "TTS FALHOU · HTTP %d · %d ms · %s" % [
			int(res.get("status", 0)),
			int(res.get("elapsed_ms", 0)),
			str(res.get("error", "erro")),
		]
