extends Control

enum Screen { HOME, CHAT, STORY, PRACTICE, HOMEWORK, PET_GATUNO, EXERCISES_HUB, EXPLORE, REPASO, SHOP, COLOREAR, MINIGAME }

const BG_PATH := "res://assets/bg/castle_room.jpg"
const DARK_OUTLINE := Color(0.14, 0.10, 0.22, 1.0)
const PILL_BG := Color(0.16, 0.12, 0.28, 0.88)
const FOOD_ITEMS: Array[Dictionary] = [
	{"id": "fish", "label": "🐟 Pescado", "model": "res://assets/models/food_fish.glb"},
	{"id": "tuna", "label": "🥫 Atún", "model": "res://assets/models/food_tuna.glb"},
	{"id": "treat", "label": "🍪 Galleta", "model": "res://assets/models/food_treat.glb"},
	{"id": "milk", "label": "🥛 Leche", "model": "res://assets/models/food_milk.glb"},
]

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

@onready var stage_node: Control = $Center/SafeZone/SafeMargin/LayoutVBox/Stage
@onready var mia: MiaCharacter = $Center/SafeZone/SafeMargin/LayoutVBox/Stage/MiaCharacter
@onready var gatuno: GatunoCharacter = $Center/SafeZone/SafeMargin/LayoutVBox/Stage/GatunoCharacter
@onready var gatuno_bubble: PanelContainer = $Center/SafeZone/SafeMargin/LayoutVBox/Stage/GatunoBubble
@onready var gatuno_bubble_label: Label = $Center/SafeZone/SafeMargin/LayoutVBox/Stage/GatunoBubble/BubbleLabel
@onready var home_panel: VBoxContainer = $Center/SafeZone/SafeMargin/LayoutVBox/Stage/HomePanel
@onready var hub_chat_card: CartoonButton = $Center/SafeZone/SafeMargin/LayoutVBox/Stage/HomePanel/HubChatCard
@onready var home_grid: GridContainer = $Center/SafeZone/SafeMargin/LayoutVBox/Stage/HomePanel/HomeGrid
@onready var hub_story_card: CartoonButton = $Center/SafeZone/SafeMargin/LayoutVBox/Stage/HomePanel/HomeGrid/HubStoryCard
@onready var hub_practice_card: CartoonButton = $Center/SafeZone/SafeMargin/LayoutVBox/Stage/HomePanel/HomeGrid/HubPracticeCard
@onready var hub_explore_card: CartoonButton = $Center/SafeZone/SafeMargin/LayoutVBox/Stage/HomePanel/HomeGrid/HubExploreCard
@onready var hub_repaso_card: CartoonButton = $Center/SafeZone/SafeMargin/LayoutVBox/Stage/HomePanel/HomeGrid/HubRepasoCard
@onready var hub_shop_card: CartoonButton = $Center/SafeZone/SafeMargin/LayoutVBox/Stage/HomePanel/HomeGrid/HubShopCard
@onready var hub_blitz_card: CartoonButton = $Center/SafeZone/SafeMargin/LayoutVBox/Stage/HomePanel/HomeGrid/HubBlitzCard
@onready var hub_homework_card: CartoonButton = $Center/SafeZone/SafeMargin/LayoutVBox/Stage/HomePanel/HomeGrid/HubHomeworkCard
@onready var hub_pet_card: CartoonButton = $Center/SafeZone/SafeMargin/LayoutVBox/Stage/HomePanel/HomeGrid/HubPetCard
@onready var right_area: VBoxContainer = $Center/SafeZone/SafeMargin/LayoutVBox/Stage/RightArea
@onready var section_header_card: PanelContainer = $Center/SafeZone/SafeMargin/LayoutVBox/Stage/RightArea/SectionHeaderCard
@onready var section_title_label: Label = $Center/SafeZone/SafeMargin/LayoutVBox/Stage/RightArea/SectionHeaderCard/SectionHeaderVBox/SectionTitleLabel
@onready var section_prompt_label: Label = $Center/SafeZone/SafeMargin/LayoutVBox/Stage/RightArea/SectionHeaderCard/SectionHeaderVBox/SectionPromptLabel
@onready var practice_question_card: PanelContainer = $Center/SafeZone/SafeMargin/LayoutVBox/Stage/RightArea/PracticeQuestionCard
@onready var practice_question_label: Label = $Center/SafeZone/SafeMargin/LayoutVBox/Stage/RightArea/PracticeQuestionCard/PracticeQuestionLabel
@onready var free_chat_card: PanelContainer = $Center/SafeZone/SafeMargin/LayoutVBox/Stage/RightArea/FreeChatCard
@onready var free_chat_title_label: Label = $Center/SafeZone/SafeMargin/LayoutVBox/Stage/RightArea/FreeChatCard/FreeChatVBox/FreeChatTitleLabel
@onready var free_chat_reply_label: Label = $Center/SafeZone/SafeMargin/LayoutVBox/Stage/RightArea/FreeChatCard/FreeChatVBox/FreeChatReplyLabel
@onready var big_mic_button: CartoonButton = $Center/SafeZone/SafeMargin/LayoutVBox/Stage/RightArea/FreeChatCard/FreeChatVBox/BigMicButton
@onready var choice_cards: VBoxContainer = $Center/SafeZone/SafeMargin/LayoutVBox/Stage/RightArea/ChoiceCards
@onready var choice_card_1: CartoonButton = $Center/SafeZone/SafeMargin/LayoutVBox/Stage/RightArea/ChoiceCards/ChoiceCard1
@onready var choice_card_2: CartoonButton = $Center/SafeZone/SafeMargin/LayoutVBox/Stage/RightArea/ChoiceCards/ChoiceCard2
@onready var homework_cards: VBoxContainer = $Center/SafeZone/SafeMargin/LayoutVBox/Stage/HomeworkCards
@onready var homework_header_card: PanelContainer = $Center/SafeZone/SafeMargin/LayoutVBox/Stage/HomeworkCards/HomeworkHeaderCard
@onready var homework_title_label: Label = $Center/SafeZone/SafeMargin/LayoutVBox/Stage/HomeworkCards/HomeworkHeaderCard/HomeworkHeaderVBox/HomeworkTitleLabel
@onready var homework_sub_label: Label = $Center/SafeZone/SafeMargin/LayoutVBox/Stage/HomeworkCards/HomeworkHeaderCard/HomeworkHeaderVBox/HomeworkSubLabel
@onready var homework_photo_card: CartoonButton = $Center/SafeZone/SafeMargin/LayoutVBox/Stage/HomeworkCards/HomeworkPhotoCard
@onready var exam_photo_card: CartoonButton = $Center/SafeZone/SafeMargin/LayoutVBox/Stage/HomeworkCards/ExamPhotoCard
@onready var food_tray_panel: PanelContainer = $Center/SafeZone/SafeMargin/LayoutVBox/Stage/FoodTrayPanel
@onready var food_tray_title: Label = $Center/SafeZone/SafeMargin/LayoutVBox/Stage/FoodTrayPanel/FoodTrayVBox/FoodTrayTitle
@onready var food_items_list: VBoxContainer = $Center/SafeZone/SafeMargin/LayoutVBox/Stage/FoodTrayPanel/FoodTrayVBox/FoodItemsList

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
@onready var diag_vbox: VBoxContainer = $DiagOverlay/DiagCenter/DiagPanel/DiagVBox
@onready var diag_title: Label = $DiagOverlay/DiagCenter/DiagPanel/DiagVBox/DiagTitle
@onready var health_button: CartoonButton = $DiagOverlay/DiagCenter/DiagPanel/DiagVBox/HealthButton
@onready var local_fx_button: CartoonButton = $DiagOverlay/DiagCenter/DiagPanel/DiagVBox/LocalFxButton
@onready var tts_button: CartoonButton = $DiagOverlay/DiagCenter/DiagPanel/DiagVBox/TtsButton
@onready var status_label: Label = $DiagOverlay/DiagCenter/DiagPanel/DiagVBox/StatusLabel
@onready var family_code_edit: LineEdit = $DiagOverlay/DiagCenter/DiagPanel/DiagVBox/FamilyCodeEdit
@onready var gen_family_code_button: CartoonButton = $DiagOverlay/DiagCenter/DiagPanel/DiagVBox/GenFamilyCodeButton
@onready var sync_now_button: CartoonButton = $DiagOverlay/DiagCenter/DiagPanel/DiagVBox/SyncNowButton
@onready var copy_parent_link_button: CartoonButton = $DiagOverlay/DiagCenter/DiagPanel/DiagVBox/CopyParentLinkButton
@onready var sync_status_label: Label = $DiagOverlay/DiagCenter/DiagPanel/DiagVBox/SyncStatusLabel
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
var _dragging_food_id: String = ""
var _dragged_food_preview: SubViewportContainer
var _dragged_food_pivot: Node3D
var _dragged_food_models: Dictionary = {}
var _food_spin_pivots: Array[Node3D] = []
var _free_chat_mic_open: bool = false
var _auto_reopen_seq: int = 0
var _free_chat_error_streak: int = 0

var stt_bridge: SttBridge
var chat_controller: ChatSessionController
var progress_store: ProgressStore
var exercise_bank: ExerciseBank
var practice_controller: PracticeController
var family_sync: FamilySyncManager
var explore_controller: ExploreController
var wave1_ui: Wave1TabsUI
var colorear_view: ColorearView
var minigames_view: MinigamesView
var _pending_minigame_id: String = "memoria"
var _stall_timer: Timer
var _skip_next_default_practice_start: bool = false

var _wear_mia_hat: Label
var _wear_mia_eyes: Label
var _wear_mia_mouth: Label
var _wear_mia_dress: Label
var _wear_gatuno_outfit: Label
var _wear_gatuno_acc: Label

var _parents_unlocked: bool = false
var _parent_gate_a: int = 6
var _parent_gate_b: int = 7
var _parent_rng := RandomNumberGenerator.new()
var _parent_gate_box: VBoxContainer
var _parent_gate_prompt: Label
var _parent_gate_edit: LineEdit
var _parent_gate_btn: CartoonButton
var _parent_gate_err: Label
var _parent_summary_label: Label
var _open_parent_web_btn: CartoonButton
var _parent_exam_photo_btn: CartoonButton


func _ready() -> void:
	_parent_rng.randomize()
	_ensure_background_texture()
	_apply_hud_styles()
	_setup_food_tray()
	_setup_practice_runtime()
	_setup_wave1_runtime()
	_setup_wear_overlays()
	_refresh_wear_overlays()
	_setup_parents_overlay()
	_set_parents_locked(true)
	_setup_chat_runtime()
	_refresh_hud()

	home_button.pressed.connect(func() -> void: navigate_to(Screen.HOME))
	hub_chat_card.pressed.connect(func() -> void: navigate_to(Screen.CHAT))
	hub_story_card.pressed.connect(func() -> void: navigate_to(Screen.STORY))
	hub_practice_card.pressed.connect(func() -> void: navigate_to(Screen.EXERCISES_HUB))
	hub_explore_card.pressed.connect(func() -> void: navigate_to(Screen.EXPLORE))
	hub_repaso_card.pressed.connect(func() -> void: navigate_to(Screen.REPASO))
	hub_shop_card.pressed.connect(func() -> void: navigate_to(Screen.SHOP))
	hub_blitz_card.pressed.connect(_on_hub_blitz_pressed)
	hub_homework_card.pressed.connect(func() -> void: navigate_to(Screen.HOMEWORK))
	hub_pet_card.pressed.connect(func() -> void: navigate_to(Screen.PET_GATUNO))

	choice_card_1.pressed.connect(_on_choice_1_pressed)
	choice_card_2.pressed.connect(_on_choice_2_pressed)
	mic_button.pressed.connect(_on_mic_pressed)
	big_mic_button.pressed.connect(_on_mic_pressed)
	high_five_button.pressed.connect(_on_quick_high_five_pressed)
	hint_button.pressed.connect(_on_hint_pressed)
	type_button.pressed.connect(_on_type_button_pressed)
	treat_button.pressed.connect(_on_treat_pressed)
	pet_high_five_button.pressed.connect(_on_pet_high_five_pressed)

	gatuno.petted.connect(_on_gatuno_petted)
	gatuno.pet_progress_changed.connect(_on_gatuno_pet_progress_changed)
	gatuno.pet_completed.connect(_on_gatuno_pet_completed)
	gatuno.food_eaten.connect(_on_gatuno_food_eaten)

	homework_photo_card.pressed.connect(_on_homework_photo_pressed)
	exam_photo_card.pressed.connect(_on_exam_photo_pressed)
	photo_file_dialog.file_selected.connect(_on_photo_file_selected)

	diag_button.pressed.connect(_on_diag_toggle)
	close_diag_button.pressed.connect(_on_diag_close)
	health_button.pressed.connect(_on_health_pressed)
	local_fx_button.pressed.connect(_on_local_fx_pressed)
	tts_button.pressed.connect(_on_tts_pressed)
	gen_family_code_button.pressed.connect(_on_gen_family_code_pressed)
	sync_now_button.pressed.connect(_on_sync_now_pressed)
	copy_parent_link_button.pressed.connect(_on_copy_parent_link_pressed)
	family_code_edit.text_submitted.connect(_on_family_code_submitted)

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
	if progress_store != null and not progress_store.get_family_code().is_empty():
		_run_family_sync(progress_store.get_family_code(), true)


func get_current_screen() -> Screen:
	return _current_screen


func is_free_chat_mic_open() -> bool:
	return _free_chat_mic_open


func navigate_to(screen: Screen) -> void:
	_free_chat_mic_open = false
	_auto_reopen_seq += 1
	_free_chat_error_streak = 0
	if stt_bridge != null:
		stt_bridge.cancel_all()
	_refresh_free_chat_mic_button()
	if _current_screen == Screen.EXPLORE and screen != Screen.EXPLORE and explore_controller != null:
		explore_controller.stop_playback()
	if _current_screen == Screen.MINIGAME and screen != Screen.MINIGAME and minigames_view != null:
		minigames_view.stop_active_game()
	if _current_screen != screen and AudioManager.is_voice_busy():
		AudioManager.stop_voice()

	_cancel_food_drag()
	_current_screen = screen

	home_button.visible = (screen != Screen.HOME)
	diag_button.visible = (screen == Screen.HOME)
	stars_bar.visible = (
		screen == Screen.HOME
		or screen == Screen.CHAT
		or screen == Screen.STORY
		or screen == Screen.HOMEWORK
		or screen == Screen.EXERCISES_HUB
		or screen == Screen.EXPLORE
		or screen == Screen.REPASO
		or screen == Screen.SHOP
		or screen == Screen.COLOREAR
		or screen == Screen.MINIGAME
	)
	practice_progress_pill.visible = (screen == Screen.PRACTICE)
	pet_meter_bar.visible = (screen == Screen.PET_GATUNO)

	home_panel.visible = (screen == Screen.HOME)
	right_area.visible = (screen == Screen.CHAT or screen == Screen.STORY or screen == Screen.PRACTICE)
	section_header_card.visible = (screen == Screen.STORY)
	practice_question_card.visible = (screen == Screen.PRACTICE)
	free_chat_card.visible = (screen == Screen.CHAT)
	choice_cards.visible = (screen == Screen.STORY or screen == Screen.PRACTICE)
	homework_cards.visible = (screen == Screen.HOMEWORK)
	food_tray_panel.visible = false
	if wave1_ui != null:
		wave1_ui.visible = (
			screen == Screen.EXERCISES_HUB
			or screen == Screen.EXPLORE
			or screen == Screen.REPASO
			or screen == Screen.SHOP
		)
	if colorear_view != null:
		colorear_view.visible = (screen == Screen.COLOREAR)
	if minigames_view != null:
		minigames_view.visible = (screen == Screen.MINIGAME)

	mia.visible = (screen != Screen.PET_GATUNO)
	if screen == Screen.PET_GATUNO:
		gatuno.anchor_left = 0.16
		gatuno.anchor_top = 0.14
		gatuno.anchor_right = 0.68
		gatuno.anchor_bottom = 0.98
		gatuno_bubble.anchor_left = 0.27
		gatuno_bubble.anchor_top = 0.02
		gatuno_bubble.anchor_right = 0.57
		gatuno_bubble.anchor_bottom = 0.13
	else:
		gatuno.anchor_left = 0.31
		gatuno.anchor_top = 0.64
		gatuno.anchor_right = 0.48
		gatuno.anchor_bottom = 1.0
		gatuno_bubble.anchor_left = 0.29
		gatuno_bubble.anchor_top = 0.49
		gatuno_bubble.anchor_right = 0.50
		gatuno_bubble.anchor_bottom = 0.61

	energy_bar.visible = (screen == Screen.STORY)
	mic_button.visible = (screen == Screen.STORY)
	quick_actions.visible = (screen == Screen.CHAT or screen == Screen.STORY)
	high_five_button.visible = (screen == Screen.STORY)
	type_button.visible = (screen == Screen.CHAT or screen == Screen.STORY)
	hint_button.visible = (screen == Screen.PRACTICE)
	treat_button.visible = (screen == Screen.PET_GATUNO)
	pet_high_five_button.visible = (screen == Screen.PET_GATUNO)
	subtitle_bar.visible = true

	match screen:
		Screen.HOME:
			subtitle_label.text = "¡Hola! ¿Qué hacemos hoy?"
		Screen.CHAT:
			big_mic_button.disabled = false
			if chat_controller != null:
				chat_controller.set_session_mode(ChatSessionController.SessionMode.FREE_CHAT)
				chat_controller.reset_session()
			if not AudioManager.is_voice_busy():
				AudioManager.play_local_fx("chat_hola_maite")
		Screen.STORY:
			choice_card_1.disabled = false
			choice_card_2.disabled = false
			if chat_controller != null:
				chat_controller.set_session_mode(ChatSessionController.SessionMode.STORY)
				chat_controller.reset_session()
			if not AudioManager.is_voice_busy():
				AudioManager.play_local_fx("chat_hola_maite")
		Screen.PRACTICE:
			if _skip_next_default_practice_start:
				_skip_next_default_practice_start = false
			elif practice_controller != null and not practice_controller.start_session(6):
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
			subtitle_label.text = "¡Acaricia a Gatuno con el dedo o dale un premio!"
		Screen.EXERCISES_HUB:
			if wave1_ui != null and exercise_bank != null:
				wave1_ui.show_exercises_hub(exercise_bank.get_subject_catalog())
			subtitle_label.text = "¡Elige una materia o juega al Relámpago!"
		Screen.EXPLORE:
			if wave1_ui != null and explore_controller != null:
				wave1_ui.show_explore_list(explore_controller.get_topics(), progress_store)
			subtitle_label.text = "¡Descubre los próximos temas con Mía!"
		Screen.REPASO:
			if wave1_ui != null and exercise_bank != null:
				var plans := progress_store.get_exam_plans() if progress_store != null else []
				wave1_ui.show_repaso(exercise_bank.get_revisao_blocks(), plans)
			subtitle_label.text = "¡Repasamos juntas para tus exámenes!"
		Screen.SHOP:
			if wave1_ui != null:
				wave1_ui.show_shop(progress_store, wave1_ui.get_shop_category())
			subtitle_label.text = "¡Tienda de recompensas para Mía y Gatuno!"
		Screen.COLOREAR:
			if colorear_view != null:
				colorear_view.open_colorear(exercise_bank, progress_store)
			subtitle_label.text = "🎨 Responde y pinta tu dibujo"
		Screen.MINIGAME:
			var gid := _pending_minigame_id if not _pending_minigame_id.is_empty() else "memoria"
			if minigames_view != null:
				minigames_view.launch_game(gid, progress_store)
			subtitle_label.text = "🎮 ¡A jugar!"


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
	stt_bridge.voice_level_changed.connect(_on_stt_voice_level)
	stt_bridge.transcribing_started.connect(_on_stt_transcribing_started)
	stt_bridge.empty_speech_detected.connect(_on_stt_empty_speech)
	stt_bridge.permission_pending.connect(_on_stt_permission_pending)

	chat_controller.state_changed.connect(_on_chat_state_changed)
	chat_controller.subtitle_updated.connect(_on_chat_subtitle_updated)
	chat_controller.prompt_updated.connect(_on_chat_prompt_updated)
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

	family_sync = FamilySyncManager.new()
	family_sync.name = "FamilySyncManager"
	add_child(family_sync)
	family_sync.setup(progress_store, exercise_bank)
	var saved_code := progress_store.get_family_code()
	family_code_edit.text = saved_code
	sync_status_label.text = "Sync familiar: %s" % saved_code if not saved_code.is_empty() else "Sync familiar: sin código"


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

	section_header_card.add_theme_stylebox_override("panel", _make_pill_style(Color(0.99, 0.97, 0.91, 0.98), 22, 18, 12))
	section_title_label.add_theme_color_override("font_color", Color(0.08, 0.52, 0.34, 1.0))
	section_prompt_label.add_theme_color_override("font_color", DARK_OUTLINE)

	free_chat_card.add_theme_stylebox_override("panel", _make_pill_style(Color(0.99, 0.97, 0.91, 0.98), 24, 22, 20))
	free_chat_title_label.add_theme_color_override("font_color", Color(0.86, 0.45, 0.08, 1.0))
	free_chat_reply_label.add_theme_color_override("font_color", DARK_OUTLINE)

	homework_header_card.add_theme_stylebox_override("panel", _make_pill_style(Color(0.99, 0.97, 0.91, 0.98), 22, 18, 12))
	homework_title_label.add_theme_color_override("font_color", Color(0.08, 0.48, 0.68, 1.0))
	homework_sub_label.add_theme_color_override("font_color", DARK_OUTLINE)

	food_tray_panel.add_theme_stylebox_override("panel", _make_pill_style(Color(0.16, 0.12, 0.28, 0.94), 22, 14, 14))
	food_tray_title.add_theme_color_override("font_color", Color(1.0, 0.92, 0.72, 1.0))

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
	if _current_screen == Screen.CHAT:
		if _free_chat_mic_open:
			_free_chat_mic_open = false
			_auto_reopen_seq += 1
			_free_chat_error_streak = 0
			stt_bridge.cancel_all()
			_refresh_free_chat_mic_button()
			subtitle_label.text = "Micrófono en pausa. Toca para hablar con Mía."
			return
		_free_chat_mic_open = true
		_free_chat_error_streak = 0
		if chat_controller.get_state() == ChatSessionController.TurnState.IDLE and AudioManager.is_voice_busy():
			AudioManager.stop_voice()
			stt_bridge.set_echo_blocked(false, 0)
		if stt_bridge.is_echo_blocked():
			_refresh_free_chat_mic_button()
			subtitle_label.text = "🎙️ Micrófono abierto · te escucho al terminar Mía"
			return
		stt_bridge.start_listening("es-ES")
		_refresh_free_chat_mic_button()
		return

	if stt_bridge.is_listening():
		stt_bridge.stop_listening()
		return
	if stt_bridge.is_echo_blocked():
		subtitle_label.text = "Un segundito mientras Mía termina..."
		return
	var started := stt_bridge.start_listening("es-ES")
	if started and not stt_bridge.can_use_voice_mic():
		_open_text_input()


func _on_stt_listening_started() -> void:
	mic_button.text = "🎙️ Escuchando..."
	mic_button.accent_color = Color(0.16, 0.85, 0.62, 1.0)
	_refresh_free_chat_mic_button()
	subtitle_label.text = "Te escucho... dime tu respuesta"
	chat_controller.set_listening_state(true)


func _on_stt_listening_stopped() -> void:
	mic_button.text = "🎙️ Hablar"
	mic_button.accent_color = Color(0.08, 0.78, 0.88, 1.0)
	_refresh_free_chat_mic_button()
	chat_controller.set_listening_state(false)


func _on_stt_partial_result(text: String) -> void:
	subtitle_label.text = "“%s…”" % text


func _on_stt_voice_level(_level: float, speech_active: bool) -> void:
	if _current_screen == Screen.CHAT and _free_chat_mic_open and stt_bridge.is_listening() and speech_active:
		subtitle_label.text = "🗣️ Te escucho... sigue hablando"


func _on_stt_transcribing_started() -> void:
	_refresh_free_chat_mic_button()
	subtitle_label.text = "✨ Entendiendo tu voz..."


func _on_stt_final_result(text: String) -> void:
	_free_chat_error_streak = 0
	subtitle_label.text = "“%s”" % text
	text_input_overlay.visible = false
	if _current_screen == Screen.PRACTICE:
		practice_controller.submit_answer(text)
	else:
		chat_controller.send_turn(text)


func _on_stt_empty_speech() -> void:
	_refresh_free_chat_mic_button()
	if _current_screen == Screen.CHAT and _free_chat_mic_open:
		subtitle_label.text = "🎙️ Sigo escuchando... cuéntame lo que quieras"
		_schedule_free_chat_mic_reopen(0.25)


func _on_stt_permission_pending() -> void:
	subtitle_label.text = "🎙️ Permite el acceso al micrófono para hablar con Mía"
	_refresh_free_chat_mic_button()


func _on_stt_error(reason: String) -> void:
	var low := reason.to_lower()
	var is_perm := low.contains("permission") or low.contains("denied") or low.contains("not-allowed")
	if is_perm:
		_free_chat_mic_open = false
		_auto_reopen_seq += 1
		_refresh_free_chat_mic_button()
		chat_controller.handle_stt_error(reason)
		return
	if _current_screen == Screen.CHAT and _free_chat_mic_open:
		_free_chat_error_streak += 1
		if _free_chat_error_streak <= 3:
			subtitle_label.text = "No te escuché bien. Sigo escuchando..."
			_refresh_free_chat_mic_button()
			_schedule_free_chat_mic_reopen(1.2)
		else:
			_free_chat_mic_open = false
			_auto_reopen_seq += 1
			_refresh_free_chat_mic_button()
			chat_controller.handle_stt_error(reason)
		return
	chat_controller.handle_stt_error(reason)


func _refresh_free_chat_mic_button() -> void:
	if big_mic_button == null:
		return
	if not _free_chat_mic_open:
		big_mic_button.text = "🎙️ Toca para hablar"
		big_mic_button.accent_color = Color(0.08, 0.78, 0.88, 1.0)
	elif stt_bridge != null and stt_bridge.is_listening():
		big_mic_button.text = "⏹️ Escuchando... (toca para pausar)"
		big_mic_button.accent_color = Color(0.16, 0.85, 0.62, 1.0)
	elif stt_bridge != null and stt_bridge.is_transcribing():
		big_mic_button.text = "✨ Escuché tu voz... (toca para pausar)"
		big_mic_button.accent_color = Color(0.96, 0.68, 0.16, 1.0)
	else:
		big_mic_button.text = "🎙️ Micrófono activo (Mía hablando)"
		big_mic_button.accent_color = Color(0.14, 0.66, 0.74, 1.0)


func _schedule_free_chat_mic_reopen(delay_sec: float) -> void:
	_auto_reopen_seq += 1
	var my_seq := _auto_reopen_seq
	var tree := get_tree()
	if tree == null:
		return
	tree.create_timer(delay_sec).timeout.connect(func() -> void:
		if not is_instance_valid(self) or my_seq != _auto_reopen_seq or _current_screen != Screen.CHAT or not _free_chat_mic_open:
			return
		if chat_controller == null or stt_bridge == null:
			return
		if chat_controller.get_state() != ChatSessionController.TurnState.IDLE or stt_bridge.is_listening() or stt_bridge.is_transcribing():
			return
		if stt_bridge.is_echo_blocked() or AudioManager.is_voice_busy():
			_schedule_free_chat_mic_reopen(0.25)
			return
		stt_bridge.start_listening("es-ES")
		_refresh_free_chat_mic_button()
	)


func _is_chat_or_story_screen() -> bool:
	return _current_screen == Screen.CHAT or _current_screen == Screen.STORY


func _on_stall_tick() -> void:
	if _is_chat_or_story_screen() and stt_bridge != null and stt_bridge.is_listening() and chat_controller.get_state() == ChatSessionController.TurnState.LISTENING:
		chat_controller.advance_stall_second()


func _on_chat_state_changed(new_state: ChatSessionController.TurnState) -> void:
	if not _is_chat_or_story_screen():
		return
	match new_state:
		ChatSessionController.TurnState.IDLE:
			choice_card_1.disabled = false
			choice_card_2.disabled = false
			mic_button.disabled = false
			big_mic_button.disabled = false
			_refresh_free_chat_mic_button()
			mia.set_state(MiaCharacter.State.TALKING if AudioManager.is_speaking() else MiaCharacter.State.IDLE)
			if gatuno.get_state() != GatunoCharacter.State.CHEER:
				gatuno.set_state(GatunoCharacter.State.IDLE)
			if _current_screen == Screen.CHAT and _free_chat_mic_open:
				_schedule_free_chat_mic_reopen(0.55)
		ChatSessionController.TurnState.LISTENING:
			choice_card_1.disabled = false
			choice_card_2.disabled = false
			mic_button.disabled = false
			big_mic_button.disabled = false
			_refresh_free_chat_mic_button()
			mia.set_state(MiaCharacter.State.WAIT)
			gatuno.set_state(GatunoCharacter.State.WAIT)
		ChatSessionController.TurnState.BRIDGING_HTTP:
			choice_card_1.disabled = true
			choice_card_2.disabled = true
			mic_button.disabled = true
			big_mic_button.disabled = (_current_screen != Screen.CHAT) or (not _free_chat_mic_open)
			_refresh_free_chat_mic_button()
			mia.set_state(MiaCharacter.State.WAIT)
			gatuno.set_state(GatunoCharacter.State.WAIT)
			subtitle_label.text = "✨ Mía está pensando..." if _current_screen == Screen.CHAT else "✨ Mía está pensando el cuento..."
		ChatSessionController.TurnState.MIA_SPEAKING:
			choice_card_1.disabled = true
			choice_card_2.disabled = true
			mic_button.disabled = true
			big_mic_button.disabled = (_current_screen != Screen.CHAT) or (not _free_chat_mic_open)
			_refresh_free_chat_mic_button()
			mia.set_state(MiaCharacter.State.TALKING)
		ChatSessionController.TurnState.GATUNO_REACT:
			mia.set_state(MiaCharacter.State.CHEER)
			gatuno.trigger_cheer_delayed(0.05)
			_schedule_gatuno_settle()
		ChatSessionController.TurnState.RESTING:
			choice_card_1.disabled = true
			choice_card_2.disabled = true
			mic_button.disabled = true
			big_mic_button.disabled = true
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
	if _is_chat_or_story_screen():
		subtitle_label.text = text


func _on_chat_prompt_updated(title: String, prompt_text: String) -> void:
	if _current_screen == Screen.STORY:
		section_title_label.text = title
		section_prompt_label.text = prompt_text
	elif _current_screen == Screen.CHAT:
		free_chat_title_label.text = title
		free_chat_reply_label.text = prompt_text


func _on_chat_choices_updated(opt1_label: String, opt1_value: String, opt2_label: String, opt2_value: String) -> void:
	if _current_screen == Screen.STORY:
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
	elif _is_chat_or_story_screen() and chat_controller != null and chat_controller.get_state() == ChatSessionController.TurnState.IDLE:
		subtitle_label.text = "¡Miau! A Gatuno le encantan tus mimos ♥"


func _on_gatuno_pet_progress_changed(ratio: float, _zone: String) -> void:
	pet_progress_bar.value = ratio * 100.0


func _on_gatuno_pet_completed(zone: String) -> void:
	pet_progress_bar.value = 0.0
	_show_gatuno_bubble("🐱 ¡Ronroneo feliz! ♥")
	if _current_screen == Screen.PET_GATUNO:
		subtitle_label.text = "¡A Gatuno le encantó tu cariño en la %s! 💖" % ("cabecita" if zone == "head" else "pancita")
	_schedule_gatuno_settle()


func _on_pet_high_five_pressed() -> void:
	gatuno.play_give_paw()
	_show_gatuno_bubble("🐾 ¡Choca esa patita!")
	if _current_screen == Screen.PET_GATUNO:
		subtitle_label.text = "¡Patita! ¡Buen chico, Gatuno! 🐾"


func _on_treat_pressed() -> void:
	food_tray_panel.visible = not food_tray_panel.visible
	if food_tray_panel.visible:
		subtitle_label.text = "¡Arrastra un premio hasta la boquita de Gatuno!"
	else:
		_cancel_food_drag()
		subtitle_label.text = "¡Acaricia a Gatuno con el dedo!"


func _on_gatuno_food_eaten(_food_id: String) -> void:
	_on_chat_rewards_earned(0, 5)
	_show_gatuno_bubble("🐱 ¡Gracias! ¡Qué rico! ♥")
	if _current_screen == Screen.PET_GATUNO:
		subtitle_label.text = "¡Gracias! ¡Qué rico! (+5 🪙)"


func _process(delta: float) -> void:
	for pivot in _food_spin_pivots:
		if is_instance_valid(pivot):
			pivot.rotate_y(delta * 1.6)


func _setup_food_tray() -> void:
	for child in food_items_list.get_children():
		child.queue_free()

	for item in FOOD_ITEMS:
		var food_id: String = str(item["id"])
		var food_label_text: String = str(item["label"])
		var model_path: String = str(item["model"])

		var card := PanelContainer.new()
		card.name = "FoodItem_%s" % food_id
		card.size_flags_vertical = Control.SIZE_EXPAND_FILL
		card.mouse_filter = Control.MOUSE_FILTER_STOP
		card.add_theme_stylebox_override("panel", _make_pill_style(Color(0.99, 0.96, 0.88, 0.96), 16, 10, 8))
		food_items_list.add_child(card)

		var row := HBoxContainer.new()
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_theme_constant_override("separation", 8)
		card.add_child(row)

		var vp_data := _create_food_viewport(model_path, Vector2i(128, 128))
		var vp_container: SubViewportContainer = vp_data["container"]
		vp_container.custom_minimum_size = Vector2(64, 64)
		vp_container.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(vp_container)
		_food_spin_pivots.append(vp_data["pivot"] as Node3D)

		var lbl := Label.new()
		lbl.text = food_label_text
		lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		lbl.add_theme_font_size_override("font_size", 18)
		lbl.add_theme_color_override("font_color", DARK_OUTLINE)
		row.add_child(lbl)

		card.gui_input.connect(_on_food_card_gui_input.bind(card, food_id))

	var drag_vp := _create_food_viewport("", Vector2i(224, 224))
	_dragged_food_preview = drag_vp["container"] as SubViewportContainer
	_dragged_food_preview.name = "DraggedFoodPreview"
	_dragged_food_preview.custom_minimum_size = Vector2(112, 112)
	_dragged_food_preview.size = Vector2(112, 112)
	_dragged_food_preview.visible = false
	_dragged_food_preview.z_index = 100
	add_child(_dragged_food_preview)

	_dragged_food_pivot = drag_vp["pivot"] as Node3D
	_food_spin_pivots.append(_dragged_food_pivot)
	for item in FOOD_ITEMS:
		var fid: String = str(item["id"])
		var m := _instantiate_fitted_food(str(item["model"]))
		if m != null:
			m.visible = false
			_dragged_food_pivot.add_child(m)
			_dragged_food_models[fid] = m


func _create_food_viewport(model_path: String, vp_size: Vector2i) -> Dictionary:
	var container := SubViewportContainer.new()
	container.stretch = true
	container.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var vp := SubViewport.new()
	vp.size = vp_size
	vp.transparent_bg = true
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_2X
	container.add_child(vp)

	var stage := Node3D.new()
	vp.add_child(stage)

	var env := Environment.new()
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(1.0, 0.96, 0.90)
	env.ambient_light_energy = 0.95
	var world_env := WorldEnvironment.new()
	world_env.environment = env
	stage.add_child(world_env)

	var key_light := DirectionalLight3D.new()
	key_light.light_color = Color(1.0, 0.95, 0.88)
	key_light.light_energy = 1.25
	var key_pos := Vector3(-1.8, 2.2, 2.0)
	key_light.transform = Transform3D(Basis.looking_at((-key_pos).normalized(), Vector3.UP), key_pos)
	stage.add_child(key_light)

	var cam := Camera3D.new()
	cam.fov = 34.0
	cam.near = 0.05
	cam.far = 20.0
	cam.current = true
	var cam_pos := Vector3(0.0, 0.42, 2.05)
	cam.transform = Transform3D(Basis.looking_at((-cam_pos).normalized(), Vector3.UP), cam_pos)
	stage.add_child(cam)

	var pivot := Node3D.new()
	stage.add_child(pivot)

	if not model_path.is_empty():
		var fitted := _instantiate_fitted_food(model_path)
		if fitted != null:
			pivot.add_child(fitted)

	return {"container": container, "viewport": vp, "pivot": pivot}


func _instantiate_fitted_food(model_path: String) -> Node3D:
	var packed := ResourceLoader.load(model_path) as PackedScene
	if packed == null:
		return null
	var inst := packed.instantiate() as Node3D
	if inst == null:
		return null
	var holder := Node3D.new()
	holder.add_child(inst)
	var bounds := _compute_mesh_aabb(inst)
	if bounds.size != Vector3.ZERO:
		var max_dim := maxf(bounds.size.x, maxf(bounds.size.y, bounds.size.z))
		var scale_factor := 1.05 / maxf(max_dim, 0.001)
		inst.scale = Vector3.ONE * scale_factor
		inst.position = -bounds.get_center() * scale_factor
	return holder


func _compute_mesh_aabb(node: Node) -> AABB:
	var combined := AABB()
	var has_bounds := false
	var stack: Array[Array] = [[node, Transform3D.IDENTITY]]
	while not stack.is_empty():
		var entry: Array = stack.pop_back()
		var cur: Node = entry[0]
		var xf: Transform3D = entry[1]
		if cur is Node3D and cur != node:
			xf = xf * (cur as Node3D).transform
		if cur is MeshInstance3D:
			var mi := cur as MeshInstance3D
			var local_aabb := mi.get_aabb()
			if local_aabb.size != Vector3.ZERO:
				var world_aabb := xf * local_aabb
				combined = world_aabb if not has_bounds else combined.merge(world_aabb)
				has_bounds = true
		for ch in cur.get_children():
			stack.append([ch, xf])
	return combined if has_bounds else AABB()


func _on_food_card_gui_input(event: InputEvent, card: Control, food_id: String) -> void:
	if _current_screen != Screen.PET_GATUNO:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		card.accept_event()
		_start_food_drag(food_id, card.get_global_transform() * event.position)
	elif event is InputEventScreenTouch and event.pressed:
		card.accept_event()
		_start_food_drag(food_id, card.get_global_transform() * event.position)


func _input(event: InputEvent) -> void:
	if _dragging_food_id.is_empty() or _current_screen != Screen.PET_GATUNO:
		return
	var canvas_xf := get_viewport().get_canvas_transform().affine_inverse()
	if event is InputEventMouseMotion:
		_update_food_drag(canvas_xf * event.position)
	elif event is InputEventScreenDrag:
		_update_food_drag(canvas_xf * event.position)
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		_finish_food_drag(canvas_xf * event.position)
	elif event is InputEventScreenTouch and not event.pressed:
		_finish_food_drag(canvas_xf * event.position)


func _start_food_drag(food_id: String, canvas_pos: Vector2) -> void:
	_dragging_food_id = food_id
	for fid in _dragged_food_models.keys():
		var m := _dragged_food_models[fid] as Node3D
		if m != null:
			m.visible = (fid == food_id)
	if _dragged_food_preview != null:
		_dragged_food_preview.visible = true
	_update_food_drag(canvas_pos)


func _update_food_drag(canvas_pos: Vector2) -> void:
	if _dragged_food_preview != null:
		_dragged_food_preview.global_position = canvas_pos - _dragged_food_preview.size * 0.5
	var near := gatuno.is_point_near_mouth(canvas_pos)
	gatuno.set_food_hover(canvas_pos, near)


func _finish_food_drag(canvas_pos: Vector2) -> void:
	var food_id := _dragging_food_id
	_dragging_food_id = ""
	if _dragged_food_preview != null:
		_dragged_food_preview.visible = false
	var near := gatuno.is_point_near_mouth(canvas_pos)
	gatuno.set_food_hover(canvas_pos, false)
	if near and not food_id.is_empty():
		subtitle_label.text = "¡Ñam ñam! Gatuno está comiendo..."
		gatuno.feed_food(food_id)


func _cancel_food_drag() -> void:
	if not _dragging_food_id.is_empty():
		_dragging_food_id = ""
		gatuno.set_food_hover(Vector2.ZERO, false)
	if _dragged_food_preview != null:
		_dragged_food_preview.visible = false


func _on_voice_started(_label: String) -> void:
	if mia != null:
		mia.set_state(MiaCharacter.State.TALKING)


func _on_voice_finished(_label: String) -> void:
	if mia != null and mia.get_state() == MiaCharacter.State.TALKING:
		var listening := stt_bridge != null and stt_bridge.is_listening()
		mia.set_state(MiaCharacter.State.WAIT if listening else MiaCharacter.State.IDLE)


func _on_diag_toggle() -> void:
	diag_overlay.visible = not diag_overlay.visible
	if diag_overlay.visible:
		_regenerate_parent_gate()
		_set_parents_locked(true)


func _setup_wave1_runtime() -> void:
	explore_controller = ExploreController.new()
	explore_controller.name = "ExploreController"
	add_child(explore_controller)
	explore_controller.setup(progress_store)
	explore_controller.load_topics()

	wave1_ui = Wave1TabsUI.new()
	wave1_ui.name = "Wave1TabsUI"
	wave1_ui.visible = false
	wave1_ui.anchor_left = 0.52
	wave1_ui.anchor_top = 0.04
	wave1_ui.anchor_right = 0.98
	wave1_ui.anchor_bottom = 0.96
	wave1_ui.mouse_filter = Control.MOUSE_FILTER_PASS
	stage_node.add_child(wave1_ui)

	wave1_ui.subject_practice_requested.connect(_on_wave1_subject_practice_requested)
	wave1_ui.revisao_requested.connect(_on_wave1_revisao_requested)
	wave1_ui.exam_plan_requested.connect(_on_wave1_exam_plan_requested)
	wave1_ui.explore_topic_selected.connect(_on_wave1_explore_topic_selected)
	wave1_ui.explore_prev_requested.connect(func() -> void:
		if explore_controller != null:
			explore_controller.prev_scene()
	)
	wave1_ui.explore_repeat_requested.connect(func() -> void:
		if explore_controller != null:
			explore_controller.repeat_scene()
	)
	wave1_ui.explore_next_requested.connect(func() -> void:
		if explore_controller != null:
			explore_controller.next_scene()
	)
	wave1_ui.explore_back_to_list_requested.connect(_on_wave1_explore_back_to_list)
	wave1_ui.explore_quiz_choice_selected.connect(func(choice: String) -> void:
		if explore_controller != null:
			explore_controller.submit_quiz_answer(choice)
	)
	wave1_ui.shop_item_action_requested.connect(_on_wave1_shop_item_action)
	wave1_ui.colorear_requested.connect(func() -> void: navigate_to(Screen.COLOREAR))
	wave1_ui.minigame_launch_requested.connect(launch_minigame)

	colorear_view = ColorearView.new()
	colorear_view.name = "ColorearView"
	colorear_view.visible = false
	colorear_view.anchor_left = 0.52
	colorear_view.anchor_top = 0.04
	colorear_view.anchor_right = 0.98
	colorear_view.anchor_bottom = 0.96
	colorear_view.mouse_filter = Control.MOUSE_FILTER_PASS
	stage_node.add_child(colorear_view)
	colorear_view.rewards_earned.connect(_on_practice_rewards_earned)
	colorear_view.feedback_message.connect(func(msg: String) -> void: subtitle_label.text = msg)
	colorear_view.back_to_exercises_requested.connect(func() -> void: navigate_to(Screen.EXERCISES_HUB))

	minigames_view = MinigamesView.new()
	minigames_view.name = "MinigamesView"
	minigames_view.visible = false
	minigames_view.anchor_left = 0.52
	minigames_view.anchor_top = 0.04
	minigames_view.anchor_right = 0.98
	minigames_view.anchor_bottom = 0.96
	minigames_view.mouse_filter = Control.MOUSE_FILTER_PASS
	stage_node.add_child(minigames_view)
	minigames_view.rewards_earned.connect(_on_practice_rewards_earned)
	minigames_view.feedback_message.connect(func(msg: String) -> void: subtitle_label.text = msg)
	minigames_view.back_to_shop_requested.connect(func() -> void: navigate_to(Screen.SHOP))

	explore_controller.scene_presented.connect(_on_explore_scene_presented)
	explore_controller.quiz_presented.connect(_on_explore_quiz_presented)
	explore_controller.quiz_feedback.connect(_on_explore_quiz_feedback)
	explore_controller.topic_completed.connect(_on_explore_topic_completed)


func _on_hub_blitz_pressed() -> void:
	if practice_controller != null and practice_controller.start_subject_session("all", 12, "Relámpago", true):
		_skip_next_default_practice_start = true
		navigate_to(Screen.PRACTICE)
	else:
		subtitle_label.text = "No hay ejercicios disponibles ahora."


func _on_wave1_subject_practice_requested(subject: String, count: int, label: String, is_blitz: bool) -> void:
	if practice_controller == null:
		return
	var ok := false
	if subject == "__srs__":
		var srs_items := exercise_bank.build_srs_queue(progress_store, count) if exercise_bank != null else []
		ok = practice_controller.start_custom_queue(srs_items, label, is_blitz)
	else:
		ok = practice_controller.start_subject_session(subject, count, label, is_blitz)
	if ok:
		_skip_next_default_practice_start = true
		navigate_to(Screen.PRACTICE)
	else:
		subtitle_label.text = "No hay ejercicios disponibles ahora."


func _on_wave1_revisao_requested(rev_id: String, label: String) -> void:
	if practice_controller != null and practice_controller.start_revisao_session(rev_id, 10, label):
		_skip_next_default_practice_start = true
		navigate_to(Screen.PRACTICE)
	else:
		subtitle_label.text = "No hay ejercicios disponibles para este repaso."


func _on_wave1_exam_plan_requested(plan: Dictionary) -> void:
	if practice_controller == null or exercise_bank == null:
		return
	var items := exercise_bank.build_exam_plan_queue(plan, progress_store, 10)
	var title := str(plan.get("title", "Examen"))
	if practice_controller.start_custom_queue(items, title, false):
		_skip_next_default_practice_start = true
		navigate_to(Screen.PRACTICE)
	else:
		subtitle_label.text = "Este plan aún no tiene preguntas listas."


func _on_wave1_explore_topic_selected(topic_id: String) -> void:
	if explore_controller != null:
		explore_controller.start_topic(topic_id)


func _on_wave1_explore_back_to_list() -> void:
	if explore_controller != null:
		explore_controller.stop_playback()
		if wave1_ui != null:
			wave1_ui.show_explore_list(explore_controller.get_topics(), progress_store)
	subtitle_label.text = "¡Elige otro tema para explorar!"


func _on_explore_scene_presented(scene: Dictionary, idx: int, total: int) -> void:
	if wave1_ui != null and explore_controller != null:
		wave1_ui.show_explore_scene(explore_controller.get_current_topic(), scene, idx, total)
	subtitle_label.text = str(scene.get("narration", "Escucha a Mía..."))


func _on_explore_quiz_presented(question: Dictionary, idx: int, total: int) -> void:
	if wave1_ui != null and explore_controller != null:
		wave1_ui.show_explore_quiz(explore_controller.get_current_topic(), question, idx, total)
	subtitle_label.text = "¡Mini-Quiz! Elige la mejor opción."


func _on_explore_quiz_feedback(text: String, is_correct: bool) -> void:
	subtitle_label.text = text
	if is_correct:
		mia.set_state(MiaCharacter.State.CHEER)
		gatuno.trigger_cheer_delayed(0.05)
		_show_gatuno_bubble("🐱 ¡Muy bien! ♥")
		_schedule_gatuno_settle()


func _on_explore_topic_completed(_topic_id: String, correct_count: int, total_questions: int, coins_earned: int) -> void:
	if progress_store != null:
		_stars = progress_store.get_stars()
		_coins = progress_store.get_coins()
		_refresh_hud()
	mia.set_state(MiaCharacter.State.CHEER)
	gatuno.trigger_cheer_delayed(0.05)
	_show_gatuno_bubble("🐱 ¡Tema listo! +%d 🪙" % coins_earned)
	_schedule_gatuno_settle()
	if wave1_ui != null and explore_controller != null:
		wave1_ui.show_explore_done(explore_controller.get_current_topic(), correct_count, total_questions, coins_earned)
	subtitle_label.text = "¡Genial! +%d monedas por explorar 🌟" % coins_earned


func launch_minigame(game_id: String) -> void:
	_pending_minigame_id = game_id.strip_edges()
	navigate_to(Screen.MINIGAME)


func _on_wave1_shop_item_action(item_id: String) -> void:
	if progress_store == null:
		return
	var item := ShopCatalog.get_item(item_id)
	if item.is_empty() or bool(item.get("coming_soon", false)):
		return
	var slot := str(item.get("slot", ""))
	var price := int(item.get("price", 0))
	var item_name := str(item.get("name", ""))

	if progress_store.has_owned_item(item_id):
		if slot == "game":
			launch_minigame(item_id)
			return
		if slot == "sticker":
			subtitle_label.text = "¡Qué bonita pegatina %s %s!" % [str(item.get("em", "")), item_name]
		else:
			if progress_store.get_worn_item(slot) == item_id:
				progress_store.set_worn_item(slot, "")
				subtitle_label.text = "Guardamos %s en el armario." % item_name
			else:
				progress_store.set_worn_item(slot, item_id)
				subtitle_label.text = "¡%s equipado! Mira qué bien queda ✨" % item_name
			_refresh_wear_overlays()
		if wave1_ui != null:
			wave1_ui.show_shop(progress_store, wave1_ui.get_shop_category())
		return

	if progress_store.buy_item(item_id, price):
		AudioManager.play_sfx_wav("coin_bling")
		_coins = progress_store.get_coins()
		_refresh_hud()
		mia.set_state(MiaCharacter.State.CHEER)
		gatuno.trigger_cheer_delayed(0.05)
		_show_gatuno_bubble("🐱 ¡Nuevo regalo! ♥")
		_schedule_gatuno_settle()
		if slot != "sticker" and slot != "game" and not slot.is_empty():
			progress_store.set_worn_item(slot, item_id)
			_refresh_wear_overlays()
		subtitle_label.text = "¡Compraste %s! ✨" % item_name
		if wave1_ui != null:
			var target_cat := "Juegos" if slot == "game" else wave1_ui.get_shop_category()
			wave1_ui.show_shop(progress_store, target_cat)
	else:
		var missing := maxi(1, price - progress_store.get_coins())
		AudioManager.play_sfx_wav("meow_soft")
		subtitle_label.text = "Te faltan %d monedas 🪙 ¡Haz más ejercicios!" % missing


func _make_wear_badge(parent_ctrl: Control, name_str: String, al: float, at: float, ar: float, ab: float, font_size: int) -> Label:
	var lbl := Label.new()
	lbl.name = name_str
	lbl.anchor_left = al
	lbl.anchor_top = at
	lbl.anchor_right = ar
	lbl.anchor_bottom = ab
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", font_size)
	lbl.visible = false
	parent_ctrl.add_child(lbl)
	return lbl


func _setup_wear_overlays() -> void:
	_wear_mia_hat = _make_wear_badge(mia, "WearMiaHat", 0.25, 0.0, 0.75, 0.18, 32)
	_wear_mia_eyes = _make_wear_badge(mia, "WearMiaEyes", 0.25, 0.16, 0.75, 0.30, 26)
	_wear_mia_mouth = _make_wear_badge(mia, "WearMiaMouth", 0.36, 0.28, 0.70, 0.40, 22)
	_wear_mia_dress = _make_wear_badge(mia, "WearMiaDress", 0.26, 0.52, 0.74, 0.64, 22)
	_wear_gatuno_outfit = _make_wear_badge(gatuno, "WearGatunoOutfit", 0.25, 0.48, 0.75, 0.66, 26)
	_wear_gatuno_acc = _make_wear_badge(gatuno, "WearGatunoAcc", 0.58, 0.28, 0.94, 0.48, 24)


func _apply_wear_slot(lbl: Label, slot: String) -> void:
	if lbl == null:
		return
	var item_id := progress_store.get_worn_item(slot) if progress_store != null else ""
	if item_id.is_empty():
		lbl.text = ""
		lbl.visible = false
		return
	var item := ShopCatalog.get_item(item_id)
	if item.is_empty():
		lbl.text = ""
		lbl.visible = false
		return
	lbl.text = str(item.get("em", "✨"))
	lbl.visible = true


func _refresh_wear_overlays() -> void:
	_apply_wear_slot(_wear_mia_hat, "mia_hat")
	_apply_wear_slot(_wear_mia_eyes, "mia_eyes")
	_apply_wear_slot(_wear_mia_mouth, "mia_mouth")
	_apply_wear_slot(_wear_mia_dress, "mia_dress")
	_apply_wear_slot(_wear_gatuno_outfit, "gatuno_outfit")
	_apply_wear_slot(_wear_gatuno_acc, "gatuno_acc")


func _setup_parents_overlay() -> void:
	diag_vbox.add_theme_constant_override("separation", 5)
	for ch in diag_vbox.get_children():
		if ch is CartoonButton:
			(ch as CartoonButton).custom_minimum_size.y = 38
			(ch as CartoonButton).add_theme_font_size_override("font_size", 15)
		elif ch is LineEdit:
			(ch as LineEdit).custom_minimum_size.y = 38
			(ch as LineEdit).add_theme_font_size_override("font_size", 15)

	_parent_gate_box = VBoxContainer.new()
	_parent_gate_box.name = "ParentGateBox"
	_parent_gate_box.add_theme_constant_override("separation", 8)
	diag_vbox.add_child(_parent_gate_box)
	diag_vbox.move_child(_parent_gate_box, 1)

	_parent_gate_prompt = Label.new()
	_parent_gate_prompt.name = "ParentGatePrompt"
	_parent_gate_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_parent_gate_prompt.add_theme_font_size_override("font_size", 20)
	_parent_gate_box.add_child(_parent_gate_prompt)

	_parent_gate_edit = LineEdit.new()
	_parent_gate_edit.name = "ParentGateEdit"
	_parent_gate_edit.custom_minimum_size = Vector2(260, 44)
	_parent_gate_edit.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_parent_gate_edit.alignment = HORIZONTAL_ALIGNMENT_CENTER
	_parent_gate_edit.placeholder_text = "Resultado (solo adultos)"
	_parent_gate_edit.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_NUMBER
	_parent_gate_edit.add_theme_font_size_override("font_size", 18)
	_parent_gate_edit.text_submitted.connect(func(txt: String) -> void: submit_parent_gate_answer(txt))
	_parent_gate_box.add_child(_parent_gate_edit)

	_parent_gate_btn = CartoonButton.new()
	_parent_gate_btn.name = "ParentGateUnlockButton"
	_parent_gate_btn.accent_color = Color(0.20, 0.72, 0.44, 1.0)
	_parent_gate_btn.text = "🔓 Entrar"
	_parent_gate_btn.custom_minimum_size = Vector2(240, 48)
	_parent_gate_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_parent_gate_btn.add_theme_font_size_override("font_size", 18)
	_parent_gate_btn.pressed.connect(func() -> void: submit_parent_gate_answer(_parent_gate_edit.text))
	_parent_gate_box.add_child(_parent_gate_btn)

	_parent_gate_err = Label.new()
	_parent_gate_err.name = "ParentGateErrorLabel"
	_parent_gate_err.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_parent_gate_err.add_theme_font_size_override("font_size", 14)
	_parent_gate_err.add_theme_color_override("font_color", Color(1.0, 0.52, 0.52, 1.0))
	_parent_gate_err.visible = false
	_parent_gate_box.add_child(_parent_gate_err)

	_parent_summary_label = Label.new()
	_parent_summary_label.name = "ParentSummaryLabel"
	_parent_summary_label.custom_minimum_size = Vector2(460, 36)
	_parent_summary_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_parent_summary_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_parent_summary_label.add_theme_font_size_override("font_size", 14)
	diag_vbox.add_child(_parent_summary_label)
	diag_vbox.move_child(_parent_summary_label, 2)

	_open_parent_web_btn = CartoonButton.new()
	_open_parent_web_btn.name = "OpenParentWebButton"
	_open_parent_web_btn.accent_color = Color(0.18, 0.62, 0.88, 1.0)
	_open_parent_web_btn.text = "🌐 Abrir área dos pais (Web)"
	_open_parent_web_btn.custom_minimum_size = Vector2(360, 38)
	_open_parent_web_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_open_parent_web_btn.add_theme_font_size_override("font_size", 15)
	_open_parent_web_btn.pressed.connect(_on_open_parent_web_pressed)
	diag_vbox.add_child(_open_parent_web_btn)
	diag_vbox.move_child(_open_parent_web_btn, copy_parent_link_button.get_index() + 1)

	_parent_exam_photo_btn = CartoonButton.new()
	_parent_exam_photo_btn.name = "ParentExamPhotoButton"
	_parent_exam_photo_btn.accent_color = Color(0.55, 0.42, 0.96, 1.0)
	_parent_exam_photo_btn.text = "📷 Enviar foto de prueba"
	_parent_exam_photo_btn.custom_minimum_size = Vector2(360, 38)
	_parent_exam_photo_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_parent_exam_photo_btn.add_theme_font_size_override("font_size", 15)
	_parent_exam_photo_btn.pressed.connect(_on_parent_exam_photo_pressed)
	diag_vbox.add_child(_parent_exam_photo_btn)
	diag_vbox.move_child(_parent_exam_photo_btn, _open_parent_web_btn.get_index() + 1)

	_regenerate_parent_gate()


func _regenerate_parent_gate() -> void:
	_parent_gate_a = _parent_rng.randi_range(4, 9)
	_parent_gate_b = _parent_rng.randi_range(4, 9)
	if _parent_gate_prompt != null:
		_parent_gate_prompt.text = "Para entrar, resuelve: %d × %d = ?" % [_parent_gate_a, _parent_gate_b]
	if _parent_gate_edit != null:
		_parent_gate_edit.text = ""
	if _parent_gate_err != null:
		_parent_gate_err.visible = false


func _set_parents_locked(locked: bool) -> void:
	_parents_unlocked = not locked
	diag_title.text = "🔒 Área dos Papás" if locked else "👨‍👩‍👧 Área dos Papás"
	if _parent_gate_box != null:
		_parent_gate_box.visible = locked
	if not locked and _parent_summary_label != null:
		var ex_done := progress_store.get_ex_done() if progress_store != null else 0
		var ex_right := progress_store.get_ex_right() if progress_store != null else 0
		var sessions := progress_store.get_session_log().size() if progress_store != null else 0
		var intro_cnt := progress_store.get_intro_done().size() if progress_store != null else 0
		_parent_summary_label.text = "📊 Boletim: %d acertos de %d ejercicios · %d sesiones · %d temas explorados" % [
			ex_right, ex_done, sessions, intro_cnt
		]
	var unlocked_nodes: Array[Control] = [
		_parent_summary_label,
		health_button,
		local_fx_button,
		tts_button,
		status_label,
		family_code_edit,
		gen_family_code_button,
		sync_now_button,
		copy_parent_link_button,
		_open_parent_web_btn,
		_parent_exam_photo_btn,
		sync_status_label,
	]
	for ctrl in unlocked_nodes:
		if ctrl != null:
			ctrl.visible = not locked
	close_diag_button.visible = true


func is_parents_unlocked() -> bool:
	return _parents_unlocked


func get_parent_gate_answer() -> int:
	return _parent_gate_a * _parent_gate_b


func submit_parent_gate_answer(answer_text: String) -> bool:
	var clean := answer_text.strip_edges()
	if clean.is_valid_int() and clean.to_int() == get_parent_gate_answer():
		_set_parents_locked(false)
		return true
	if _parent_gate_err != null:
		_parent_gate_err.text = "Respuesta incorrecta. Intenta otra vez."
		_parent_gate_err.visible = true
	_set_parents_locked(true)
	return false


func _on_open_parent_web_pressed() -> void:
	if family_sync == null:
		return
	var raw := family_code_edit.text.strip_edges()
	if raw.is_empty() and progress_store != null:
		raw = progress_store.get_family_code()
	var url := family_sync.get_parent_web_url(raw)
	if url.is_empty():
		url = "https://leonardocorrea-dev.github.io/app-educacional/"
	OS.shell_open(url)


func _on_parent_exam_photo_pressed() -> void:
	diag_overlay.visible = false
	navigate_to(Screen.HOMEWORK)
	_on_exam_photo_pressed()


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
	if progress_store != null:
		progress_store.append_session_log({
			"ts": int(Time.get_unix_time_from_system()) * 1000,
			"ok": correct_count,
			"total": total_count,
		})
		if not progress_store.get_family_code().is_empty():
			_run_family_sync(progress_store.get_family_code(), true)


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


func _on_gen_family_code_pressed() -> void:
	if family_sync == null or progress_store == null:
		return
	var code := family_sync.generate_code()
	family_code_edit.text = code
	progress_store.set_family_code(code)
	sync_status_label.text = "Código generado: %s" % code
	_run_family_sync(code, false)


func _on_family_code_submitted(_text: String) -> void:
	_on_sync_now_pressed()


func _on_sync_now_pressed() -> void:
	if family_sync == null:
		return
	var norm := family_sync.normalize_code(family_code_edit.text)
	if norm.is_empty():
		sync_status_label.text = "Código inválido. Usa formato FAM-XXXX-XXXX."
		return
	family_code_edit.text = norm
	_run_family_sync(norm, false)


func _on_copy_parent_link_pressed() -> void:
	if family_sync == null:
		return
	var raw := family_code_edit.text.strip_edges()
	if raw.is_empty() and progress_store != null:
		raw = progress_store.get_family_code()
	var url := family_sync.get_parent_web_url(raw)
	if url.is_empty():
		sync_status_label.text = "Genera o escribe un código familiar primero."
		return
	DisplayServer.clipboard_set(url)
	sync_status_label.text = "Enlace copiado: %s" % url


func _run_family_sync(code: String, silent: bool) -> void:
	if family_sync == null:
		return
	sync_now_button.disabled = true
	if not silent:
		sync_status_label.text = "Sincronizando %s..." % code
	var res: Dictionary = await family_sync.sync_now(code)
	if not is_instance_valid(self) or is_queued_for_deletion():
		return
	sync_now_button.disabled = false
	if bool(res.get("ok", false)):
		if progress_store != null:
			_stars = progress_store.get_stars()
			_coins = progress_store.get_coins()
			_refresh_hud()
		var injected := int(res.get("injected", 0))
		var extra := (" · +%d exámenes" % injected) if injected > 0 else ""
		sync_status_label.text = "✅ Sync OK (%s)%s" % [str(res.get("code", code)), extra]
	elif not silent:
		sync_status_label.text = "⚠️ Sync falló: %s" % str(res.get("error", "error"))
