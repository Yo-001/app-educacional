extends Control

const BG_PATH := "res://assets/bg/castle_room.jpg"
const DARK_OUTLINE := Color(0.14, 0.10, 0.22, 1.0)
const PILL_BG := Color(0.16, 0.12, 0.28, 0.88)

@onready var background: TextureRect = $Background
@onready var diag_button: CartoonButton = $Center/SafeZone/SafeMargin/LayoutVBox/TopHUD/DiagButton
@onready var stars_bar: PanelContainer = $Center/SafeZone/SafeMargin/LayoutVBox/TopHUD/StarsBar
@onready var stars_icons: Label = $Center/SafeZone/SafeMargin/LayoutVBox/TopHUD/StarsBar/StarsHBox/StarsIcons
@onready var stars_progress: ProgressBar = $Center/SafeZone/SafeMargin/LayoutVBox/TopHUD/StarsBar/StarsHBox/StarsProgress
@onready var coins_pill: PanelContainer = $Center/SafeZone/SafeMargin/LayoutVBox/TopHUD/CoinsPill
@onready var coins_label: Label = $Center/SafeZone/SafeMargin/LayoutVBox/TopHUD/CoinsPill/CoinsLabel

@onready var mia: MiaCharacter = $Center/SafeZone/SafeMargin/LayoutVBox/Stage/MiaCharacter
@onready var gatuno: GatunoCharacter = $Center/SafeZone/SafeMargin/LayoutVBox/Stage/GatunoCharacter
@onready var choice_card_1: CartoonButton = $Center/SafeZone/SafeMargin/LayoutVBox/Stage/ChoiceCards/ChoiceCard1
@onready var choice_card_2: CartoonButton = $Center/SafeZone/SafeMargin/LayoutVBox/Stage/ChoiceCards/ChoiceCard2

@onready var subtitle_bar: PanelContainer = $Center/SafeZone/SafeMargin/LayoutVBox/BottomHUD/SubtitleBar
@onready var subtitle_label: Label = $Center/SafeZone/SafeMargin/LayoutVBox/BottomHUD/SubtitleBar/SubtitleLabel
@onready var energy_bar: PanelContainer = $Center/SafeZone/SafeMargin/LayoutVBox/BottomHUD/ControlsRow/EnergyBar
@onready var energy_blocks_box: HBoxContainer = $Center/SafeZone/SafeMargin/LayoutVBox/BottomHUD/ControlsRow/EnergyBar/EnergyBlocks
@onready var mic_button: CartoonButton = $Center/SafeZone/SafeMargin/LayoutVBox/BottomHUD/ControlsRow/MicButton

@onready var diag_overlay: ColorRect = $DiagOverlay
@onready var diag_panel: PanelContainer = $DiagOverlay/DiagCenter/DiagPanel
@onready var health_button: CartoonButton = $DiagOverlay/DiagCenter/DiagPanel/DiagVBox/HealthButton
@onready var local_fx_button: CartoonButton = $DiagOverlay/DiagCenter/DiagPanel/DiagVBox/LocalFxButton
@onready var tts_button: CartoonButton = $DiagOverlay/DiagCenter/DiagPanel/DiagVBox/TtsButton
@onready var status_label: Label = $DiagOverlay/DiagCenter/DiagPanel/DiagVBox/StatusLabel
@onready var close_diag_button: CartoonButton = $DiagOverlay/DiagCenter/DiagPanel/DiagVBox/CloseDiagButton

var _stars: int = 0
var _coins: int = 0
var _energy: int = 6
var _listening: bool = false
var _celebration_seq: int = 0


func _ready() -> void:
	_ensure_background_texture()
	_apply_hud_styles()
	_refresh_hud()

	choice_card_1.pressed.connect(_on_choice_1_pressed)
	choice_card_2.pressed.connect(_on_choice_2_pressed)
	mic_button.pressed.connect(_on_mic_pressed)
	gatuno.petted.connect(_on_gatuno_petted)

	diag_button.pressed.connect(_on_diag_toggle)
	close_diag_button.pressed.connect(_on_diag_close)
	health_button.pressed.connect(_on_health_pressed)
	local_fx_button.pressed.connect(_on_local_fx_pressed)
	tts_button.pressed.connect(_on_tts_pressed)

	AudioManager.voice_started.connect(_on_voice_started)
	AudioManager.voice_finished.connect(_on_voice_finished)
	_run_health_check()


func _ensure_background_texture() -> void:
	if background == null or background.texture != null:
		return
	if ResourceLoader.exists(BG_PATH):
		var res := load(BG_PATH)
		if res is Texture2D:
			background.texture = res
			return
	var img := Image.load_from_file(BG_PATH)
	if img != null and not img.is_empty():
		background.texture = ImageTexture.create_from_image(img)


func _make_pill_style(bg: Color, radius: int = 20, pad_x: int = 16, pad_y: int = 8) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = bg
	box.border_color = DARK_OUTLINE
	box.border_width_left = 3
	box.border_width_top = 3
	box.border_width_right = 3
	box.border_width_bottom = 5
	box.corner_radius_top_left = radius
	box.corner_radius_top_right = radius
	box.corner_radius_bottom_left = radius
	box.corner_radius_bottom_right = radius
	box.content_margin_left = pad_x
	box.content_margin_right = pad_x
	box.content_margin_top = pad_y
	box.content_margin_bottom = pad_y
	return box


func _apply_hud_styles() -> void:
	stars_bar.add_theme_stylebox_override("panel", _make_pill_style(PILL_BG, 22, 16, 6))
	coins_pill.add_theme_stylebox_override("panel", _make_pill_style(PILL_BG, 22, 16, 6))
	subtitle_bar.add_theme_stylebox_override("panel", _make_pill_style(Color(0.12, 0.09, 0.22, 0.90), 22, 22, 10))
	energy_bar.add_theme_stylebox_override("panel", _make_pill_style(PILL_BG, 18, 12, 8))
	diag_panel.add_theme_stylebox_override("panel", _make_pill_style(Color(0.18, 0.13, 0.30, 0.98), 24, 24, 20))

	var pb_bg := StyleBoxFlat.new()
	pb_bg.bg_color = Color(0.28, 0.23, 0.42, 1.0)
	pb_bg.corner_radius_top_left = 9
	pb_bg.corner_radius_top_right = 9
	pb_bg.corner_radius_bottom_left = 9
	pb_bg.corner_radius_bottom_right = 9
	stars_progress.add_theme_stylebox_override("background", pb_bg)

	var pb_fill := StyleBoxFlat.new()
	pb_fill.bg_color = Color(1.0, 0.80, 0.22, 1.0)
	pb_fill.corner_radius_top_left = 9
	pb_fill.corner_radius_top_right = 9
	pb_fill.corner_radius_bottom_left = 9
	pb_fill.corner_radius_bottom_right = 9
	stars_progress.add_theme_stylebox_override("fill", pb_fill)


func _refresh_hud() -> void:
	stars_progress.value = _stars
	var glyphs: Array[String] = []
	for i in range(3):
		glyphs.append("⭐" if i < _stars else "☆")
	stars_icons.text = " ".join(glyphs)
	coins_label.text = "🪙 %d" % _coins

	var block_count := energy_blocks_box.get_child_count()
	for i in range(block_count):
		var block := energy_blocks_box.get_child(i) as Panel
		if block == null:
			continue
		var active := i < _energy
		var style := StyleBoxFlat.new()
		style.bg_color = Color(0.25, 0.88, 0.62, 1.0) if active else Color(0.26, 0.22, 0.38, 0.7)
		style.corner_radius_top_left = 6
		style.corner_radius_top_right = 6
		style.corner_radius_bottom_left = 6
		style.corner_radius_bottom_right = 6
		style.border_color = DARK_OUTLINE
		style.border_width_left = 2
		style.border_width_top = 2
		style.border_width_right = 2
		style.border_width_bottom = 2
		block.add_theme_stylebox_override("panel", style)


func _on_choice_1_pressed() -> void:
	AudioManager.play_sfx_wav("star_chime")
	_reward_choice("¡Sí! ¡Un mapa del tesoro del castillo!")


func _on_choice_2_pressed() -> void:
	AudioManager.play_sfx_wav("coin_bling")
	_reward_choice("¡Brillante! ¡Una estrella mágica para ti!")


func _reward_choice(msg: String) -> void:
	_listening = false
	mic_button.text = "🎙️ Hablar"
	mic_button.accent_color = Color(0.08, 0.78, 0.88, 1.0)
	_stars = mini(_stars + 1, 3)
	_coins += 10
	subtitle_label.text = msg
	_refresh_hud()

	mia.set_state(MiaCharacter.State.CHEER)
	gatuno.trigger_cheer_delayed(0.15)

	_celebration_seq += 1
	var my_seq := _celebration_seq
	var timer := get_tree().create_timer(1.6)
	timer.timeout.connect(func() -> void:
		if not is_instance_valid(self) or my_seq != _celebration_seq:
			return
		if AudioManager.is_speaking():
			mia.set_state(MiaCharacter.State.TALKING)
		elif not _listening:
			mia.set_state(MiaCharacter.State.IDLE)
		if gatuno.get_state() == GatunoCharacter.State.CHEER:
			gatuno.set_state(GatunoCharacter.State.IDLE)
	)


func _on_mic_pressed() -> void:
	_listening = not _listening
	if _listening:
		mia.set_state(MiaCharacter.State.WAIT)
		gatuno.set_state(GatunoCharacter.State.WAIT)
		mic_button.text = "🎙️ Escuchando..."
		mic_button.accent_color = Color(0.16, 0.85, 0.62, 1.0)
		subtitle_label.text = "Te escucho... dime tu respuesta"
	else:
		_energy = _energy - 1 if _energy > 1 else 6
		_refresh_hud()
		mia.set_state(MiaCharacter.State.IDLE)
		gatuno.set_state(GatunoCharacter.State.IDLE)
		mic_button.text = "🎙️ Hablar"
		mic_button.accent_color = Color(0.08, 0.78, 0.88, 1.0)
		subtitle_label.text = "¡Muy bien! Elige una carta o vuelve a hablar."


func _on_gatuno_petted() -> void:
	subtitle_label.text = "¡Miau! A Gatuno le encantan tus mimos ♥"


func _on_voice_started(_label: String) -> void:
	if mia != null:
		mia.set_state(MiaCharacter.State.TALKING)


func _on_voice_finished(_label: String) -> void:
	if mia != null and mia.get_state() == MiaCharacter.State.TALKING:
		mia.set_state(MiaCharacter.State.WAIT if _listening else MiaCharacter.State.IDLE)


func _on_diag_toggle() -> void:
	diag_overlay.visible = not diag_overlay.visible


func _on_diag_close() -> void:
	diag_overlay.visible = false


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
