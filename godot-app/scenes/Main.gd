extends Control

enum Screen { HOME, CHAT, PRACTICE, HOMEWORK, PET_GATUNO }

const BG_PATH := "res://assets/bg/castle_room.jpg"
const DARK_OUTLINE := Color(0.14, 0.10, 0.22, 1.0)
const PILL_BG := Color(0.16, 0.12, 0.28, 0.88)

@onready var background: TextureRect = $Background
@onready var home_button: CartoonButton = $Center/SafeZone/SafeMargin/LayoutVBox/TopHUD/HomeButton
@onready var stars_bar: PanelContainer = $Center/SafeZone/SafeMargin/LayoutVBox/TopHUD/StarsBar
@onready var stars_icons: Label = $Center/SafeZone/SafeMargin/LayoutVBox/TopHUD/StarsBar/StarsHBox/StarsIcons
@onready var stars_progress: ProgressBar = $Center/SafeZone/SafeMargin/LayoutVBox/TopHUD/StarsBar/StarsHBox/StarsProgress
@onready var practice_progress_pill: PanelContainer = $Center/SafeZone/SafeMargin/LayoutVBox/TopHUD/PracticeProgressPill
@onready var practice_progress_label: Label = $Center/SafeZone/SafeMargin/LayoutVBox/TopHUD/PracticeProgressPill/PracticeProgressLabel
@onready var pet_meter_bar: PanelContainer = $Center/SafeZone/SafeMargin/LayoutVBox/TopHUD/PetMeterBar
@onready var pet_progress_bar: ProgressBar = $Center/SafeZone/SafeMargin/LayoutVBox/TopHUD/PetMeterBar/PetMeterHBox/PetProgressBar
@onready var coins_pill: PanelContainer = $Center/SafeZone/SafeMargin/LayoutVBox/TopHUD/CoinsPill
@onready var coins_label: Label = $Center/SafeZone/SafeMargin/LayoutVBox/TopHUD/CoinsPill/CoinsLabel
@onready var diag_button: CartoonButton = $Center/SafeZone/SafeMargin/LayoutVBox/TopHUD/DiagButton

@onready var mia: MiaCharacter = $Center/SafeZone/SafeMargin/LayoutVBox/Stage/MiaCharacter
@onready var gatuno: GatunoCharacter = $Center/SafeZone/SafeMargin/LayoutVBox/Stage/GatunoCharacter
@onready var gatuno_bubble: PanelContainer = $Center/SafeZone/SafeMargin/LayoutVBox/Stage/GatunoBubble
@onready var gatuno_bubble_label: Label = $Center/SafeZone/SafeMargin/LayoutVBox/Stage/GatunoBubble/BubbleLabel
@onready var home_grid: GridContainer = $Center/SafeZone/SafeMargin/LayoutVBox/Stage/HomeGrid
@onready var hub_chat_card: CartoonButton = $Center/SafeZone/SafeMargin/LayoutVBox/Stage/HomeGrid/HubChatCard
@onready var hub_practice_card: CartoonButton = $Center/SafeZone/SafeMargin/LayoutVBox/Stage/HomeGrid/HubPracticeCard
@onready var hub_homework_card: CartoonButton = $Center/SafeZone/SafeMargin/LayoutVBox/Stage/HomeGrid/HubHomeworkCard
@onready var hub_pet_card: CartoonButton = $Center/SafeZone/SafeMargin/LayoutVBox/Stage/HomeGrid/HubPetCard
@onready var right_area: VBoxContainer = $Center/SafeZone/SafeMargin/LayoutVBox/Stage/RightArea
@onready var practice_question_card: PanelContainer = $Center/SafeZone/SafeMargin/LayoutVBox/Stage/RightArea/PracticeQuestionCard
@onready var practice_question_label: Label = $Center/SafeZone/SafeMargin/LayoutVBox/Stage/RightArea/PracticeQuestionCard/PracticeQuestionLabel
@onready var choice_cards: VBoxContainer = $Center/SafeZone/SafeMargin/LayoutVBox/Stage/RightArea/ChoiceCards
@onready var choice_card_1: CartoonButton = $Center/SafeZone/SafeMargin/LayoutVBox/Stage/RightArea/ChoiceCards/ChoiceCard1
@onready var choice_card_2: CartoonButton = $Center/SafeZone/SafeMargin/LayoutVBox/Stage/RightArea/ChoiceCards/ChoiceCard2
@onready var homework_cards: VBoxContainer = $Center/SafeZone/SafeMargin/LayoutVBox/Stage/HomeworkCards
@onready var homework_photo_card: CartoonButton = $Center/SafeZone/SafeMargin/LayoutVBox/Stage/HomeworkCards/HomeworkPhotoCard
@onready var exam_photo_card: CartoonButton = $Center/SafeZone/SafeMargin/LayoutVBox/Stage/HomeworkCards/ExamPhotoCard

@onready var energy_bar: PanelContainer = $Center/SafeZone/SafeMargin/LayoutVBox/BottomHUD/ControlsRow/EnergyBar
@onready var energy_blocks_box: HBoxContainer = $Center/SafeZone/SafeMargin/LayoutVBox/BottomHUD/ControlsRow/EnergyBar/EnergyBlocks
@onready var treat_button: CartoonButton = $Center/SafeZone/SafeMargin/LayoutVBox/BottomHUD/ControlsRow/TreatButton
@onready var subtitle_bar: PanelContainer = $Center/SafeZone/SafeMargin/LayoutVBox/BottomHUD/ControlsRow/SubtitleBar
@onready var subtitle_label: Label = $Center/SafeZone/SafeMargin/LayoutVBox/BottomHUD/ControlsRow/SubtitleBar/SubtitleLabel
@onready var mic_button: CartoonButton = $Center/SafeZone/SafeMargin/LayoutVBox/BottomHUD/ControlsRow/MicButton
@onready var hint_button: CartoonButton = $Center/SafeZone/SafeMargin/LayoutVBox/BottomHUD/ControlsRow/HintButton
@onready var quick_actions: HBoxContainer = $Center/SafeZone/SafeMargin/LayoutVBox/BottomHUD/ControlsRow/QuickActions
@onready var high_five_button: CartoonButton = $Center/SafeZone/SafeMargin/LayoutVBox/BottomHUD/ControlsRow/QuickActions/HighFiveButton
@onready var type_button: CartoonButton = $Center/SafeZone/SafeMargin/LayoutVBox/BottomHUD/ControlsRow/QuickActions/TypeButton
@onready var pet_high_five_button: CartoonButton = $Center/SafeZone/SafeMargin/LayoutVBox/BottomHUD/ControlsRow/PetHighFiveButton

@onready var diag_overlay: ColorRect = $DiagOverlay
@onready var diag_panel: PanelContainer = $DiagOverlay/DiagCenter/DiagPanel
@onready var health_button: CartoonButton = $DiagOverlay/DiagCenter/DiagPanel/DiagVBox/HealthButton
@onready var local_fx_button: CartoonButton = $DiagOverlay/DiagCenter/DiagPanel/DiagVBox/LocalFxButton
@onready var tts_button: CartoonButton = $DiagOverlay/DiagCenter/DiagPanel/DiagVBox/TtsButton
@onready var status_label: Label = $DiagOverlay/DiagCenter/DiagPanel/DiagVBox/StatusLabel
@onready var close_diag_button: CartoonButton = $DiagOverlay/DiagCenter/DiagPanel/DiagVBox/CloseDiagButton

@onready var high_five_overlay: ColorRect = $HighFiveOverlay
@onready var high_five_panel: PanelContainer = $HighFiveOverlay/HighFiveCenter/HighFivePanel
@onready var high_five_title: Label = $HighFiveOverlay/HighFiveCenter/HighFivePanel/HighFiveVBox/HighFiveTitle
@onready var high_five_hand_button: CartoonButton = $HighFiveOverlay/HighFiveCenter/HighFivePanel/HighFiveVBox/HighFiveHandButton
@onready var close_high_five_button: CartoonButton = $HighFiveOverlay/HighFiveCenter/HighFivePanel/HighFiveVBox/CloseHighFiveButton

@onready var rest_overlay: ColorRect = $RestOverlay
@onready var rest_panel: PanelContainer = $RestOverlay/RestCenter/RestPanel
@onready var rest_summary_label: Label = $RestOverlay/RestCenter/RestPanel/RestVBox/RestSummaryLabel
@onready var rest_high_five_button: CartoonButton = $RestOverlay/RestCenter/RestPanel/RestVBox/RestHighFiveButton
@onready var recharge_button: CartoonButton = $RestOverlay/RestCenter/RestPanel/RestVBox/RechargeButton

@onready var text_input_overlay: ColorRect = $TextInputOverlay
@onready var text_input_panel: PanelContainer = $TextInputOverlay/TextInputCenter/TextInputPanel
@onready var chat_line_edit: LineEdit = $TextInputOverlay/TextInputCenter/TextInputPanel/TextInputVBox/ChatLineEdit
@onready var send_text_button: CartoonButton = $TextInputOverlay/TextInputCenter/TextInputPanel/TextInputVBox/TextInputButtons/SendTextButton
@onready var cancel_text_button: CartoonButton = $TextInputOverlay/TextInputCenter/TextInputPanel/TextInputVBox/TextInputButtons/CancelTextButton

@onready var photo_file_dialog: FileDialog = $PhotoFileDialog

var _stars: int = 0
var _coins: int = 0
var _energy: int = ChatSessionController.ENERGY_MAX
var _current_screen: Screen = Screen.HOME
var _pending_photo_action: String = "homework"
var _choice_1_value: String = "Un mapa"
var _choice_2_value: String = "Una estrella"
var _bubble_seq: int = 0
var _celebration_seq: int = 0

var stt_bridge: SttBridge
var chat_controller: ChatSessionController
var progress_store: ProgressStore
var exercise_bank: ExerciseBank
var practice_controller: PracticeController
var _stall_timer: Timer


func _ready() -> void:
	_ensure_background_texture()
	_apply_hud_styles()
	_setup_practice_runtime()
	_setup_chat_runtime()
	_refresh_hud()

	home_button.pressed.connect(func() -> void: navigate_to(Screen.HOME))
	hub_chat_card.pressed.connect(func() -> void: navigate_to(Screen.CHAT))
	hub_practice_card.pressed.connect(func() -> void: navigate_to(Screen.PRACTICE))
	hub_homework_card.pressed.connect(func() -> void: navigate_to(Screen.HOMEWORK))
	hub_pet_card.pressed.connect(func() -> void: navigate_to(Screen.PET_GATUNO))

	choice_card_1.pressed.connect(_on_choice_1_pressed)
	choice_card_2.pressed.connect(_on_choice_2_pressed)
	mic_button.pressed.connect(_on_mic_pressed)
	high_five_button.pressed.connect(_on_quick_high_five_pressed)
	hint_button.pressed.connect(_on_hint_pressed)
	type_button.pressed.connect(_on_type_button_pressed)
	treat_button.pressed.connect(_on_treat_pressed)
	pet_high_five_button.pressed.connect(_on_quick_high_five_pressed)

	gatuno.petted.connect(_on_gatuno_petted)
	gatuno.pet_progress_changed.connect(_on_gatuno_pet_progress_changed)
	gatuno.pet_completed.connect(_on_gatuno_pet_completed)

	homework_photo_card.pressed.connect(_on_homework_photo_pressed)
	exam_photo_card.pressed.connect(_on_exam_photo_pressed)
	photo_file_dialog.file_selected.connect(_on_photo_file_selected)

	diag_button.pressed.connect(_on_diag_toggle)
	close_diag_button.pressed.connect(_on_diag_close)
	health_button.pressed.connect(_on_health_pressed)
	local_fx_button.pressed.connect(_on_local_fx_pressed)
	tts_button.pressed.connect(_on_tts_pressed)

	high_five_hand_button.pressed.connect(_on_high_five_hand_pressed)
	close_high_five_button.pressed.connect(_on_high_five_close)
	rest_high_five_button.pressed.connect(_on_rest_high_five_pressed)
	recharge_button.pressed.connect(_on_recharge_pressed)
	send_text_button.pressed.connect(_on_send_text_pressed)
	cancel_text_button.pressed.connect(_on_cancel_text_pressed)
	chat_line_edit.text_submitted.connect(_on_chat_text_submitted)

	AudioManager.voice_started.connect(_on_voice_started)
	AudioManager.voice_finished.connect(_on_voice_finished)

	navigate_to(Screen.HOME)
	if DisplayServer.get_name() != "headless":
		ApiClient.warm_tts()
	_run_health_check()


func get_current_screen() -> Screen:
	return _current_screen


func navigate_to(screen: Screen) -> void:
	if stt_bridge != null:
		stt_bridge.stop_listening()
	if _current_screen != screen and AudioManager.is_voice_busy():
		AudioManager.stop_voice()

	_current_screen = screen

	home_button.visible = (screen != Screen.HOME)
	diag_button.visible = (screen == Screen.HOME)
	stars_bar.visible = (screen == Screen.HOME or screen == Screen.CHAT or screen == Screen.HOMEWORK)
	practice_progress_pill.visible = (screen == Screen.PRACTICE)
	pet_meter_bar.visible = (screen == Screen.PET_GATUNO)

	home_grid.visible = (screen == Screen.HOME)
	right_area.visible = (screen == Screen.CHAT or screen == Screen.PRACTICE)
	practice_question_card.visible = (screen == Screen.PRACTICE)
	homework_cards.visible = (screen == Screen.HOMEWORK)

	mia.visible = (screen != Screen.PET_GATUNO)
	if screen == Screen.PET_GATUNO:
		gatuno.anchor_left = 0.28
		gatuno.anchor_top = 0.14
		gatuno.anchor_right = 0.72
		gatuno.anchor_bottom = 1.0
		gatuno_bubble.anchor_left = 0.36
		gatuno_bubble.anchor_top = 0.02
		gatuno_bubble.anchor_right = 0.64
		gatuno_bubble.anchor_bottom = 0.13
	else:
		gatuno.anchor_left = 0.35
		gatuno.anchor_top = 0.56
		gatuno.anchor_right = 0.51
		gatuno.anchor_bottom = 1.0
		gatuno_bubble.anchor_left = 0.33
		gatuno_bubble.anchor_top = 0.42
		gatuno_bubble.anchor_right = 0.53
		gatuno_bubble.anchor_bottom = 0.54

	energy_bar.visible = (screen == Screen.CHAT)
	mic_button.visible = (screen == Screen.CHAT)
	quick_actions.visible = (screen == Screen.CHAT)
	hint_button.visible = (screen == Screen.PRACTICE)
	treat_button.visible = (screen == Screen.PET_GATUNO)
	pet_high_five_button.visible = (screen == Screen.PET_GATUNO)
	subtitle_bar.visible = true

	match screen:
		Screen.HOME:
			subtitle_label.text = "¡Hola! ¿Qué hacemos hoy?"
		Screen.CHAT:
			choice_card_1.disabled = false
			choice_card_2.disabled = false
			if chat_controller != null:
				chat_controller.reset_session()
			if not AudioManager.is_voice_busy():
				AudioManager.play_local_fx("chat_hola_maite")
		Screen.PRACTICE:
			if practice_controller != null and not practice_controller.start_session(6):
				practice_progress_label.text = "Pregunta 0 / 0"
				practice_question_label.text = "No hay ejercicios disponibles ahora."
				subtitle_label.text = "No hay ejercicios disponibles ahora."
				choice_card_1.disabled = true
				choice_card_2.disabled = true
		Screen.HOMEWORK:
			homework_photo_card.disabled = false
			exam_photo_card.disabled = false
			subtitle_label.text = "Elige una foto de tu deber o prueba."
		Screen.PET_GATUNO:
			pet_progress_bar.value = gatuno.get_pet_progress() * 100.0
			subtitle_label.text = "¡Acaricia a Gatuno con el dedo!"


func _setup_chat_runtime() -> void:
	stt_bridge = SttBridge.new()
	stt_bridge.name = "SttBridge"
	add_child(stt_bridge)

	chat_controller = ChatSessionController.new()
	chat_controller.name = "ChatSessionController"
	chat_controller.stt_bridge = stt_bridge
	add_child(chat_controller)

	stt_bridge.listening_started.connect(_on_stt_listening_started)
	stt_bridge.listening_stopped.connect(_on_stt_listening_stopped)
	stt_bridge.partial_result.connect(_on_stt_partial_result)
	stt_bridge.final_result.connect(_on_stt_final_result)
	stt_bridge.stt_error.connect(_on_stt_error)

	chat_controller.state_changed.connect(_on_chat_state_changed)
	chat_controller.subtitle_updated.connect(_on_chat_subtitle_updated)
	chat_controller.choices_updated.connect(_on_chat_choices_updated)
	chat_controller.energy_changed.connect(_on_chat_energy_changed)
	chat_controller.rewards_earned.connect(_on_chat_rewards_earned)
	chat_controller.gatuno_reaction_requested.connect(_on_chat_gatuno_reaction)
	chat_controller.high_five_requested.connect(_on_chat_high_five_requested)
	chat_controller.rest_requested.connect(_on_chat_rest_requested)

	_stall_timer = Timer.new()
	_stall_timer.wait_time = 1.0
	_stall_timer.one_shot = false
	add_child(_stall_timer)
	_stall_timer.timeout.connect(_on_stall_tick)
	_stall_timer.start()


func _setup_practice_runtime() -> void:
	progress_store = ProgressStore.new()
	progress_store.load_progress()
	_stars = progress_store.get_stars()
	_coins = progress_store.get_coins()

	exercise_bank = ExerciseBank.new()
	exercise_bank.load_all()

	practice_controller = PracticeController.new()
	practice_controller.name = "PracticeController"
	add_child(practice_controller)
	practice_controller.setup(exercise_bank, progress_store)

	practice_controller.exercise_presented.connect(_on_practice_exercise_presented)
	practice_controller.feedback_updated.connect(_on_practice_feedback_updated)
	practice_controller.hint_received.connect(_on_practice_hint_received)
	practice_controller.photo_reply_received.connect(_on_practice_photo_reply)
	practice_controller.rewards_earned.connect(_on_practice_rewards_earned)
	practice_controller.session_completed.connect(_on_practice_session_completed)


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
	practice_progress_pill.add_theme_stylebox_override("panel", _make_pill_style(PILL_BG, 22, 16, 6))
	pet_meter_bar.add_theme_stylebox_override("panel", _make_pill_style(PILL_BG, 22, 16, 6))
	coins_pill.add_theme_stylebox_override("panel", _make_pill_style(PILL_BG, 22, 16, 6))
	subtitle_bar.add_theme_stylebox_override("panel", _make_pill_style(Color(0.12, 0.09, 0.22, 0.90), 22, 22, 10))
	energy_bar.add_theme_stylebox_override("panel", _make_pill_style(PILL_BG, 18, 12, 8))
	gatuno_bubble.add_theme_stylebox_override("panel", _make_pill_style(Color(0.99, 0.94, 0.80, 0.96), 16, 12, 6))
	gatuno_bubble_label.add_theme_color_override("font_color", DARK_OUTLINE)

	practice_question_card.add_theme_stylebox_override("panel", _make_pill_style(Color(0.99, 0.97, 0.91, 0.98), 22, 18, 14))
	practice_question_label.add_theme_color_override("font_color", DARK_OUTLINE)

	var overlay_style := _make_pill_style(Color(0.18, 0.13, 0.30, 0.98), 24, 24, 20)
	diag_panel.add_theme_stylebox_override("panel", overlay_style)
	high_five_panel.add_theme_stylebox_override("panel", overlay_style)
	rest_panel.add_theme_stylebox_override("panel", overlay_style)
	text_input_panel.add_theme_stylebox_override("panel", overlay_style)

	var pb_bg := StyleBoxFlat.new()
	pb_bg.bg_color = Color(0.28, 0.23, 0.42, 1.0)
	pb_bg.corner_radius_top_left = 9
	pb_bg.corner_radius_top_right = 9
	pb_bg.corner_radius_bottom_left = 9
	pb_bg.corner_radius_bottom_right = 9
	stars_progress.add_theme_stylebox_override("background", pb_bg)
	pet_progress_bar.add_theme_stylebox_override("background", pb_bg)

	var pb_fill := StyleBoxFlat.new()
	pb_fill.bg_color = Color(1.0, 0.80, 0.22, 1.0)
	pb_fill.corner_radius_top_left = 9
	pb_fill.corner_radius_top_right = 9
	pb_fill.corner_radius_bottom_left = 9
	pb_fill.corner_radius_bottom_right = 9
	stars_progress.add_theme_stylebox_override("fill", pb_fill)

	var pet_fill := StyleBoxFlat.new()
	pet_fill.bg_color = Color(0.98, 0.44, 0.64, 1.0)
	pet_fill.corner_radius_top_left = 9
	pet_fill.corner_radius_top_right = 9
	pet_fill.corner_radius_bottom_left = 9
	pet_fill.corner_radius_bottom_right = 9
	pet_progress_bar.add_theme_stylebox_override("fill", pet_fill)


func _refresh_hud() -> void:
	var bar_stars := 3 if (_stars > 0 and _stars % 3 == 0) else (_stars % 3)
	stars_progress.value = bar_stars
	var glyphs: Array[String] = []
	for i in range(3):
		glyphs.append("⭐" if i < bar_stars else "☆")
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
	stt_bridge.stop_listening()
	if _current_screen == Screen.PRACTICE:
		if practice_controller.is_active():
			practice_controller.submit_answer(_choice_1_value)
		elif _choice_1_value == "__retry_practice__":
			practice_controller.start_session(6)
		return
	AudioManager.play_sfx_wav_if_quiet("star_chime")
	chat_controller.send_turn(_choice_1_value)


func _on_choice_2_pressed() -> void:
	stt_bridge.stop_listening()
	if _current_screen == Screen.PRACTICE:
		if practice_controller.is_active():
			practice_controller.submit_answer(_choice_2_value)
		elif _choice_2_value == "__go_home__":
			navigate_to(Screen.HOME)
		return
	AudioManager.play_sfx_wav_if_quiet("coin_bling")
	chat_controller.send_turn(_choice_2_value)


func _on_mic_pressed() -> void:
	if stt_bridge.is_listening():
		stt_bridge.stop_listening()
		return
	if stt_bridge.is_echo_blocked():
		subtitle_label.text = "Un segundito mientras Mía termina..."
		return
	var started := stt_bridge.start_listening("es-ES")
	if started and not stt_bridge.has_native_android_stt():
		_open_text_input()


func _on_stt_listening_started() -> void:
	mic_button.text = "🎙️ Escuchando..."
	mic_button.accent_color = Color(0.16, 0.85, 0.62, 1.0)
	subtitle_label.text = "Te escucho... dime tu respuesta"
	chat_controller.set_listening_state(true)


func _on_stt_listening_stopped() -> void:
	mic_button.text = "🎙️ Hablar"
	mic_button.accent_color = Color(0.08, 0.78, 0.88, 1.0)
	chat_controller.set_listening_state(false)


func _on_stt_partial_result(text: String) -> void:
	subtitle_label.text = "“%s…”" % text


func _on_stt_final_result(text: String) -> void:
	text_input_overlay.visible = false
	if _current_screen == Screen.PRACTICE:
		practice_controller.submit_answer(text)
	else:
		chat_controller.send_turn(text)


func _on_stt_error(reason: String) -> void:
	chat_controller.handle_stt_error(reason)


func _on_stall_tick() -> void:
	if _current_screen == Screen.CHAT and stt_bridge != null and stt_bridge.is_listening() and chat_controller.get_state() == ChatSessionController.TurnState.LISTENING:
		chat_controller.advance_stall_second()


func _on_chat_state_changed(new_state: ChatSessionController.TurnState) -> void:
	if _current_screen != Screen.CHAT:
		return
	match new_state:
		ChatSessionController.TurnState.IDLE:
			choice_card_1.disabled = false
			choice_card_2.disabled = false
			mic_button.disabled = false
			mia.set_state(MiaCharacter.State.TALKING if AudioManager.is_speaking() else MiaCharacter.State.IDLE)
			if gatuno.get_state() != GatunoCharacter.State.CHEER:
				gatuno.set_state(GatunoCharacter.State.IDLE)
		ChatSessionController.TurnState.LISTENING:
			choice_card_1.disabled = false
			choice_card_2.disabled = false
			mic_button.disabled = false
			mia.set_state(MiaCharacter.State.WAIT)
			gatuno.set_state(GatunoCharacter.State.WAIT)
		ChatSessionController.TurnState.BRIDGING_HTTP:
			choice_card_1.disabled = true
			choice_card_2.disabled = true
			mic_button.disabled = true
			mia.set_state(MiaCharacter.State.WAIT)
			gatuno.set_state(GatunoCharacter.State.WAIT)
			subtitle_label.text = "✨ Mía está pensando el cuento..."
		ChatSessionController.TurnState.MIA_SPEAKING:
			choice_card_1.disabled = true
			choice_card_2.disabled = true
			mic_button.disabled = true
			mia.set_state(MiaCharacter.State.TALKING)
		ChatSessionController.TurnState.GATUNO_REACT:
			mia.set_state(MiaCharacter.State.CHEER)
			gatuno.trigger_cheer_delayed(0.05)
			_schedule_gatuno_settle()
		ChatSessionController.TurnState.RESTING:
			choice_card_1.disabled = true
			choice_card_2.disabled = true
			mic_button.disabled = true
			mia.set_state(MiaCharacter.State.IDLE)
			gatuno.set_state(GatunoCharacter.State.IDLE)


func _schedule_gatuno_settle() -> void:
	_celebration_seq += 1
	var my_seq := _celebration_seq
	var timer := get_tree().create_timer(1.2)
	timer.timeout.connect(func() -> void:
		if not is_instance_valid(self) or my_seq != _celebration_seq:
			return
		if gatuno.get_state() == GatunoCharacter.State.CHEER:
			gatuno.set_state(GatunoCharacter.State.IDLE)
	)


func _on_chat_subtitle_updated(text: String) -> void:
	if _current_screen == Screen.CHAT:
		subtitle_label.text = text


func _on_chat_choices_updated(opt1_label: String, opt1_value: String, opt2_label: String, opt2_value: String) -> void:
	if _current_screen == Screen.CHAT:
		choice_card_1.text = opt1_label
		_choice_1_value = opt1_value
		choice_card_2.text = opt2_label
		_choice_2_value = opt2_value


func _on_chat_energy_changed(energy: int, _max_energy: int) -> void:
	_energy = energy
	_refresh_hud()


func _on_chat_rewards_earned(stars_delta: int, coins_delta: int) -> void:
	if progress_store != null:
		progress_store.add_rewards(stars_delta, coins_delta)
		_stars = progress_store.get_stars()
		_coins = progress_store.get_coins()
	else:
		_stars += stars_delta
		_coins += coins_delta
	_refresh_hud()


func _on_chat_gatuno_reaction(bubble_text: String) -> void:
	_show_gatuno_bubble(bubble_text)


func _show_gatuno_bubble(bubble_text: String) -> void:
	gatuno_bubble_label.text = bubble_text
	gatuno_bubble.visible = true
	_bubble_seq += 1
	var my_seq := _bubble_seq
	var timer := get_tree().create_timer(1.1)
	timer.timeout.connect(func() -> void:
		if is_instance_valid(self) and my_seq == _bubble_seq:
			gatuno_bubble.visible = false
	)


func _on_chat_high_five_requested(reason: String) -> void:
	high_five_title.text = "¡3 seguidas! ¡Campeona! ⭐" if reason == "streak" else "¡Choca esos cinco con Mía y Gatuno!"
	high_five_overlay.visible = true


func _on_chat_rest_requested(summary_text: String) -> void:
	rest_summary_label.text = summary_text
	rest_overlay.visible = true


func _on_quick_high_five_pressed() -> void:
	_on_chat_high_five_requested("manual")


func _on_high_five_hand_pressed() -> void:
	high_five_overlay.visible = false
	chat_controller.complete_high_five()
	mia.set_state(MiaCharacter.State.CHEER)
	gatuno.trigger_cheer_delayed(0.05)
	_schedule_gatuno_settle()


func _on_high_five_close() -> void:
	high_five_overlay.visible = false


func _on_rest_high_five_pressed() -> void:
	rest_overlay.visible = false
	_on_chat_high_five_requested("energy")


func _on_recharge_pressed() -> void:
	rest_overlay.visible = false
	chat_controller.reset_session()


func _on_type_button_pressed() -> void:
	_open_text_input()


func _open_text_input() -> void:
	text_input_overlay.visible = true
	chat_line_edit.text = ""
	chat_line_edit.grab_focus()


func _on_send_text_pressed() -> void:
	_submit_text_overlay(chat_line_edit.text)


func _on_chat_text_submitted(new_text: String) -> void:
	_submit_text_overlay(new_text)


func _submit_text_overlay(raw_text: String) -> void:
	var cleaned := raw_text.strip_edges()
	text_input_overlay.visible = false
	if cleaned.is_empty():
		stt_bridge.stop_listening()
		return
	stt_bridge.submit_text_input(cleaned)


func _on_cancel_text_pressed() -> void:
	text_input_overlay.visible = false
	stt_bridge.stop_listening()


func _on_gatuno_petted() -> void:
	_show_gatuno_bubble("🐱 ¡Miau! ♥")
	if _current_screen == Screen.PET_GATUNO:
		subtitle_label.text = "¡Miau! Sigue acariciando a Gatuno 💖"
	elif _current_screen == Screen.CHAT and chat_controller != null and chat_controller.get_state() == ChatSessionController.TurnState.IDLE:
		subtitle_label.text = "¡Miau! A Gatuno le encantan tus mimos ♥"


func _on_gatuno_pet_progress_changed(ratio: float, _zone: String) -> void:
	pet_progress_bar.value = ratio * 100.0


func _on_gatuno_pet_completed(zone: String) -> void:
	pet_progress_bar.value = 0.0
	_show_gatuno_bubble("🐱 ¡Ronroneo feliz! ♥")
	if _current_screen == Screen.PET_GATUNO:
		subtitle_label.text = "¡A Gatuno le encantó tu cariño en la %s! 💖" % ("cabecita" if zone == "head" else "pancita")
	_schedule_gatuno_settle()


func _on_treat_pressed() -> void:
	gatuno.trigger_treat_reaction()
	_show_gatuno_bubble("🐟 ¡Ñam ñam! ♥")
	if _current_screen == Screen.PET_GATUNO:
		subtitle_label.text = "¡Qué rico premio para Gatuno! 🐟"
	_schedule_gatuno_settle()


func _on_voice_started(_label: String) -> void:
	if mia != null:
		mia.set_state(MiaCharacter.State.TALKING)


func _on_voice_finished(_label: String) -> void:
	if mia != null and mia.get_state() == MiaCharacter.State.TALKING:
		var listening := stt_bridge != null and stt_bridge.is_listening()
		mia.set_state(MiaCharacter.State.WAIT if listening else MiaCharacter.State.IDLE)


func _on_diag_toggle() -> void:
	diag_overlay.visible = not diag_overlay.visible


func _on_hint_pressed() -> void:
	if _current_screen != Screen.PRACTICE:
		return
	hint_button.disabled = true
	await practice_controller.request_hint()
	if is_instance_valid(self):
		hint_button.disabled = false


func _on_homework_photo_pressed() -> void:
	_pending_photo_action = "homework"
	photo_file_dialog.popup_centered_ratio(0.75)


func _on_exam_photo_pressed() -> void:
	_pending_photo_action = "exam"
	photo_file_dialog.popup_centered_ratio(0.75)


func _on_photo_file_selected(path: String) -> void:
	homework_photo_card.disabled = true
	exam_photo_card.disabled = true
	subtitle_label.text = "Leyendo foto con Mía..."
	var res: Dictionary = await practice_controller.submit_photo(path, _pending_photo_action)
	if not is_instance_valid(self):
		return
	homework_photo_card.disabled = false
	exam_photo_card.disabled = false
	if bool(res.get("ok", false)):
		if _pending_photo_action == "exam":
			var added := int(res.get("added", 0))
			subtitle_label.text = "¡Listo! Agregados %d ejercicios nuevos." % added
			navigate_to(Screen.PRACTICE)
		else:
			subtitle_label.text = str(res.get("text", "¡Listo!"))
	else:
		subtitle_label.text = "Error: %s" % str(res.get("error", "fallo"))


func _on_practice_exercise_presented(ex: Dictionary, opt1_label: String, opt1_value: String, opt2_label: String, opt2_value: String, index: int, total: int) -> void:
	practice_progress_label.text = "Pregunta %d / %d" % [index + 1, total]
	practice_question_label.text = str(ex.get("q", ""))
	choice_card_1.text = opt1_label
	_choice_1_value = opt1_value
	choice_card_2.text = opt2_label
	_choice_2_value = opt2_value
	choice_card_1.disabled = false
	choice_card_2.disabled = false
	if index == 0:
		subtitle_label.text = "¡Elige la respuesta correcta!"


func _on_practice_feedback_updated(text: String, is_correct: bool) -> void:
	if is_correct:
		mia.set_state(MiaCharacter.State.CHEER)
		gatuno.trigger_cheer_delayed(0.05)
		_show_gatuno_bubble("🐱 ¡Genial! ♥")
		_schedule_gatuno_settle()
	else:
		_show_gatuno_bubble("🐱 ¡Ánimo!")
	subtitle_label.text = text


func _on_practice_hint_received(text: String, _step: int) -> void:
	subtitle_label.text = text


func _on_practice_photo_reply(text: String, _action: String) -> void:
	subtitle_label.text = text


func _on_practice_rewards_earned(_stars_delta: int, _coins_delta: int) -> void:
	if progress_store != null:
		_stars = progress_store.get_stars()
		_coins = progress_store.get_coins()
	_refresh_hud()


func _on_practice_session_completed(correct_count: int, total_count: int) -> void:
	practice_progress_label.text = "¡Completado! %d / %d" % [correct_count, total_count]
	practice_question_label.text = "¡Práctica terminada! %d/%d aciertos 🌟" % [correct_count, total_count]
	subtitle_label.text = "¡Práctica terminada! %d/%d aciertos 🌟" % [correct_count, total_count]
	choice_card_1.text = "🔄 Practicar otra vez"
	_choice_1_value = "__retry_practice__"
	choice_card_2.text = "🏠 Volver al inicio"
	_choice_2_value = "__go_home__"
	choice_card_1.disabled = false
	choice_card_2.disabled = false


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
