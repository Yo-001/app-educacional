class_name MinigamesView
extends Control

signal rewards_earned(stars_delta: int, coins_delta: int)
signal feedback_message(text: String)
signal back_to_shop_requested

const CARD_BG := Color(0.99, 0.97, 0.91, 0.98)
const SUB_CARD_BG := Color(0.95, 0.92, 0.84, 0.98)
const DARK_OUTLINE := Color(0.14, 0.10, 0.22, 1.0)

const MEMORIA_EMOJIS: Array[String] = ["🐱", "🦄", "🌸", "⭐", "🍎", "🦋"]
const LLUVIA_FRUITS: Array[String] = ["🍎", "🍌", "🍓", "🍇", "🍊", "🍉"]
const SIMON_PADS: Array[Dictionary] = [
	{"label": "🐱 Gato", "color": Color(0.96, 0.44, 0.50, 1.0), "sfx": "simon_cat"},
	{"label": "🐸 Rana", "color": Color(0.24, 0.78, 0.44, 1.0), "sfx": "simon_frog"},
	{"label": "🦋 Mariposa", "color": Color(0.32, 0.62, 0.98, 1.0), "sfx": "simon_butterfly"},
	{"label": "🐝 Abeja", "color": Color(0.96, 0.74, 0.18, 1.0), "sfx": "simon_bee"},
]
const AHO_WORDS: Array[Dictionary] = [
	{"w": "FOTOSINTESE", "clue": "Proceso polo que as plantas fabrican o seu alimento coa luz do sol"},
	{"w": "CELULA", "clue": "Unidade máis pequena con vida dos seres vivos"},
	{"w": "RAIZ", "clue": "Parte da planta que absorbe auga e sales minerais da terra"},
	{"w": "FLOR", "clue": "Parte colorida da planta onde se forman as sementes"},
	{"w": "SEMENTE", "clue": "Orixina unha nova planta cando xermina"},
	{"w": "BACTERIA", "clue": "Ser vivo microscópico formado por unha soa célula"},
	{"w": "ECOSISTEMA", "clue": "Conxunto de seres vivos e o medio no que habitan"},
	{"w": "TARTARUGA", "clue": "Réptil cunha cuncha dura que o protexe"},
	{"w": "ESTRELA", "clue": "Astro que brilla con luz propia no ceo, como o Sol"},
	{"w": "GIRASOL", "clue": "Planta que xira a súa flor buscando a luz do sol"},
	{"w": "PLUMA", "clue": "Estrutura que cobre o corpo das aves e lles axuda a voar"},
	{"w": "POLBO", "clue": "Molusco mariño intelixente con oito tentáculos"},
	{"w": "VOLCAN", "clue": "Abertura da codia terrestre pola que sae magma"},
	{"w": "FOLERPA", "clue": "Cristal de xeo que cae das nubes cando neva"},
]
const AHO_FACES: Array[String] = ["😺", "😸", "😼", "🙀", "😾", "😿", "😵"]
const AHO_KEYS: Array[String] = [
	"A", "B", "C", "D", "E", "F", "G",
	"H", "I", "J", "K", "L", "M", "N",
	"Ñ", "O", "P", "Q", "R", "S", "T",
	"U", "V", "W", "X", "Y", "Z",
]

var _root_vbox: VBoxContainer
var _header_label: Label
var _game_area: VBoxContainer

var _game_id: String = ""
var _store: ProgressStore
var _active_timers: Array[Timer] = []

# Memoria
var _mem_cards: Array[String] = []
var _mem_buttons: Array[CartoonButton] = []
var _mem_matched: Array[bool] = []
var _mem_flipped: Array[int] = []
var _mem_locked: bool = false
var _mem_matches: int = 0
var _mem_moves: int = 0

# Lluvia
var _lluvia_field: Control
var _lluvia_play_btn: CartoonButton
var _lluvia_running: bool = false
var _lluvia_time_left: int = 30
var _lluvia_caught: int = 0
var _lluvia_coins: int = 0
var _lluvia_spawn_acc: float = 0.0
var _lluvia_fruits: Array[Dictionary] = []

# Simon
var _simon_buttons: Array[CartoonButton] = []
var _simon_play_btn: CartoonButton
var _simon_seq: Array[int] = []
var _simon_step: int = 0
var _simon_accepting: bool = false
var _simon_play_idx: int = 0
var _simon_flash_on: bool = false
var _simon_timer: Timer

# Sumas
var _sumas_q_label: Label
var _sumas_opt_buttons: Array[CartoonButton] = []
var _sumas_idx: int = 0
var _sumas_correct: int = 0
var _sumas_answer: int = 0
var _sumas_finished: bool = false

# Tres en raya
var _tres_board: Array[String] = []
var _tres_buttons: Array[CartoonButton] = []
var _tres_finished: bool = false

# Ahorcado
var _aho_word: String = ""
var _aho_clue: String = ""
var _aho_guessed: Dictionary = {}
var _aho_errors: int = 0
var _aho_finished: bool = false
var _aho_face_label: Label
var _aho_slots_label: Label
var _aho_key_buttons: Dictionary = {}

# 2048
var _p2048_grid: Array[int] = []
var _p2048_tiles: Array[Dictionary] = []
var _p2048_score: int = 0
var _p2048_rewarded: bool = false
var _p2048_swipe_start: Vector2 = Vector2.ZERO
var _p2048_swiping: bool = false

# Buscaminas 6x6
var _minas_mines: Array[bool] = []
var _minas_open: Array[bool] = []
var _minas_flags: Array[bool] = []
var _minas_adj: Array[int] = []
var _minas_buttons: Array[Button] = []
var _minas_mode_btn: CartoonButton
var _minas_flag_mode: bool = false
var _minas_finished: bool = false
var _minas_first_click: bool = true


func _ready() -> void:
	anchor_left = 0.52
	anchor_top = 0.04
	anchor_right = 0.98
	anchor_bottom = 0.96
	mouse_filter = Control.MOUSE_FILTER_PASS
	set_process(false)
	_ensure_ui()


func _make_card_style(bg: Color = CARD_BG, radius: int = 18, pad_x: int = 12, pad_y: int = 8) -> StyleBoxFlat:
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


func _ensure_ui() -> void:
	if _root_vbox != null:
		return

	_root_vbox = VBoxContainer.new()
	_root_vbox.name = "MinigamesRootVBox"
	_root_vbox.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root_vbox.mouse_filter = Control.MOUSE_FILTER_PASS
	_root_vbox.add_theme_constant_override("separation", 8)
	add_child(_root_vbox)

	var header_panel := PanelContainer.new()
	header_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header_panel.add_theme_stylebox_override("panel", _make_card_style(CARD_BG, 18, 10, 6))
	_root_vbox.add_child(header_panel)

	var header_row := HBoxContainer.new()
	header_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header_row.add_theme_constant_override("separation", 8)
	header_panel.add_child(header_row)

	_header_label = Label.new()
	_header_label.text = "🎮 Minijuegos"
	_header_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_header_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_header_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_header_label.add_theme_font_size_override("font_size", 17)
	_header_label.add_theme_color_override("font_color", DARK_OUTLINE)
	header_row.add_child(_header_label)

	var restart_btn := CartoonButton.new()
	restart_btn.accent_color = Color(0.32, 0.64, 0.98, 1.0)
	restart_btn.text = "🔄"
	restart_btn.custom_minimum_size = Vector2(48, 44)
	restart_btn.add_theme_font_size_override("font_size", 18)
	restart_btn.pressed.connect(func() -> void:
		if not _game_id.is_empty():
			launch_game(_game_id, _store)
	)
	header_row.add_child(restart_btn)

	var shop_btn := CartoonButton.new()
	shop_btn.accent_color = Color(0.95, 0.50, 0.34, 1.0)
	shop_btn.text = "🛍️"
	shop_btn.custom_minimum_size = Vector2(56, 44)
	shop_btn.add_theme_font_size_override("font_size", 18)
	shop_btn.pressed.connect(func() -> void:
		stop_active_game()
		back_to_shop_requested.emit()
	)
	header_row.add_child(shop_btn)

	_game_area = VBoxContainer.new()
	_game_area.name = "GameArea"
	_game_area.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_game_area.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_game_area.add_theme_constant_override("separation", 8)
	_root_vbox.add_child(_game_area)


func _set_status(text: String) -> void:
	if _header_label != null:
		_header_label.text = text


func _play_sfx(sfx_name: String) -> void:
	if has_node("/root/AudioManager"):
		get_node("/root/AudioManager").call("play_sfx_wav", sfx_name)


func _award_coins(coins_delta: int, stars_delta: int = 0) -> void:
	if coins_delta <= 0 and stars_delta <= 0:
		return
	if _store != null:
		_store.add_rewards(stars_delta, coins_delta)
	_play_sfx("coin_bling")
	rewards_earned.emit(stars_delta, coins_delta)


func _make_timer(wait_sec: float, one_shot: bool = true) -> Timer:
	var t := Timer.new()
	t.wait_time = wait_sec
	t.one_shot = one_shot
	_active_timers.append(t)
	if _game_area != null:
		_game_area.add_child(t)
	else:
		add_child(t)
	return t


func stop_active_game() -> void:
	_ensure_ui()
	set_process(false)
	_lluvia_running = false
	_simon_accepting = false
	_mem_locked = false
	_simon_timer = null

	for t in _active_timers:
		if is_instance_valid(t):
			t.stop()
			t.queue_free()
	_active_timers.clear()

	if _game_area != null:
		for ch in _game_area.get_children():
			_game_area.remove_child(ch)
			ch.queue_free()

	_mem_buttons.clear()
	_lluvia_fruits.clear()
	_simon_buttons.clear()
	_sumas_opt_buttons.clear()
	_tres_buttons.clear()
	_aho_key_buttons.clear()
	_p2048_tiles.clear()
	_minas_buttons.clear()


func get_active_game_id() -> String:
	return _game_id


func launch_game(game_id: String, store: ProgressStore) -> bool:
	_ensure_ui()
	stop_active_game()
	_store = store

	match game_id:
		"memoria":
			_game_id = "memoria"
			_build_memoria()
		"lluvia":
			_game_id = "lluvia"
			_build_lluvia()
		"simon":
			_game_id = "simon"
			_build_simon()
		"sumas":
			_game_id = "sumas"
			_build_sumas()
		"tres":
			_game_id = "tres"
			_build_tres()
		"aho":
			_game_id = "aho"
			_build_aho()
		"p2048":
			_game_id = "p2048"
			_build_p2048()
		"minas":
			_game_id = "minas"
			_build_minas()
		_:
			_game_id = ""
			_set_status("🎮 Juego no disponible")
			return false
	return true


# ==============================================================================
# 1. MEMORIA (4x3)
# ==============================================================================
func _build_memoria() -> void:
	_mem_cards.clear()
	for em in MEMORIA_EMOJIS:
		_mem_cards.append(em)
		_mem_cards.append(em)
	_mem_cards.shuffle()

	_mem_matched.clear()
	_mem_buttons.clear()
	_mem_flipped.clear()
	_mem_locked = false
	_mem_matches = 0
	_mem_moves = 0
	_set_status("🧠 Memoria · Pares: 0/6 · Mov: 0")

	var card_panel := PanelContainer.new()
	card_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	card_panel.add_theme_stylebox_override("panel", _make_card_style(SUB_CARD_BG, 20, 10, 10))
	_game_area.add_child(card_panel)

	var grid := GridContainer.new()
	grid.columns = 4
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	card_panel.add_child(grid)

	for i in range(12):
		_mem_matched.append(false)
		var btn := CartoonButton.new()
		btn.accent_color = Color(0.42, 0.56, 0.96, 1.0)
		btn.text = "❓"
		btn.custom_minimum_size = Vector2(0, 96)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.size_flags_vertical = Control.SIZE_EXPAND_FILL
		btn.add_theme_font_size_override("font_size", 32)
		btn.pressed.connect(_on_memoria_tap.bind(i))
		grid.add_child(btn)
		_mem_buttons.append(btn)


func _on_memoria_tap(idx: int) -> void:
	if _mem_locked or idx < 0 or idx >= _mem_cards.size():
		return
	if _mem_matched[idx] or _mem_flipped.has(idx):
		return

	_mem_flipped.append(idx)
	_mem_buttons[idx].text = _mem_cards[idx]
	_mem_buttons[idx].accent_color = Color(0.98, 0.78, 0.24, 1.0)

	if _mem_flipped.size() < 2:
		return

	_mem_moves += 1
	var a: int = _mem_flipped[0]
	var b: int = _mem_flipped[1]
	if _mem_cards[a] == _mem_cards[b]:
		_mem_matched[a] = true
		_mem_matched[b] = true
		_mem_buttons[a].accent_color = Color(0.24, 0.78, 0.46, 1.0)
		_mem_buttons[b].accent_color = Color(0.24, 0.78, 0.46, 1.0)
		_mem_flipped.clear()
		_mem_matches += 1
		_set_status("🧠 Memoria · Pares: %d/6 · Mov: %d" % [_mem_matches, _mem_moves])
		_play_sfx("star_chime")
		if _mem_matches >= 6:
			_award_coins(10)
			feedback_message.emit("🧠 ¡Memoria completada! +10 🪙")
	else:
		_set_status("🧠 Memoria · Pares: %d/6 · Mov: %d" % [_mem_matches, _mem_moves])
		_mem_locked = true
		var t := _make_timer(0.65, true)
		t.timeout.connect(func() -> void:
			if a < _mem_buttons.size() and is_instance_valid(_mem_buttons[a]) and not _mem_matched[a]:
				_mem_buttons[a].text = "❓"
				_mem_buttons[a].accent_color = Color(0.42, 0.56, 0.96, 1.0)
			if b < _mem_buttons.size() and is_instance_valid(_mem_buttons[b]) and not _mem_matched[b]:
				_mem_buttons[b].text = "❓"
				_mem_buttons[b].accent_color = Color(0.42, 0.56, 0.96, 1.0)
			_mem_flipped.clear()
			_mem_locked = false
			if is_instance_valid(t):
				_active_timers.erase(t)
				t.queue_free()
		)
		t.start()


# ==============================================================================
# 2. LLUVIA DE FRUTAS (30s)
# ==============================================================================
func _build_lluvia() -> void:
	_lluvia_running = false
	_lluvia_time_left = 30
	_lluvia_caught = 0
	_lluvia_coins = 0
	_lluvia_spawn_acc = 0.0
	_lluvia_fruits.clear()
	_set_status("🍎 Lluvia · 30s · Frutas: 0 · +0 🪙")

	var field_card := PanelContainer.new()
	field_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	field_card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	field_card.add_theme_stylebox_override("panel", _make_card_style(Color(0.86, 0.95, 1.0, 1.0), 20, 6, 6))
	_game_area.add_child(field_card)

	_lluvia_field = Control.new()
	_lluvia_field.clip_contents = true
	_lluvia_field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_lluvia_field.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_lluvia_field.custom_minimum_size = Vector2(0, 320)
	field_card.add_child(_lluvia_field)

	_lluvia_play_btn = CartoonButton.new()
	_lluvia_play_btn.accent_color = Color(0.24, 0.78, 0.44, 1.0)
	_lluvia_play_btn.text = "▶ Jugar · 30 s"
	_lluvia_play_btn.custom_minimum_size = Vector2(0, 52)
	_lluvia_play_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_lluvia_play_btn.add_theme_font_size_override("font_size", 19)
	_lluvia_play_btn.pressed.connect(_start_lluvia)
	_game_area.add_child(_lluvia_play_btn)


func _start_lluvia() -> void:
	for entry in _lluvia_fruits:
		var node: Control = entry.get("node", null)
		if is_instance_valid(node):
			node.queue_free()
	_lluvia_fruits.clear()
	for t in _active_timers:
		if is_instance_valid(t):
			t.stop()
			t.queue_free()
	_active_timers.clear()

	_lluvia_running = true
	_lluvia_time_left = 30
	_lluvia_caught = 0
	_lluvia_coins = 0
	_lluvia_spawn_acc = 0.45
	_lluvia_play_btn.disabled = true
	_set_status("🍎 Lluvia · 30s · Frutas: 0 · +0 🪙")
	set_process(true)

	var tick := _make_timer(1.0, false)
	tick.timeout.connect(_on_lluvia_tick)
	tick.start()


func _on_lluvia_tick() -> void:
	if not _lluvia_running:
		return
	_lluvia_time_left -= 1
	_set_status("🍎 Lluvia · %ds · Frutas: %d · +%d 🪙" % [_lluvia_time_left, _lluvia_caught, _lluvia_coins])
	if _lluvia_time_left <= 0:
		_lluvia_running = false
		set_process(false)
		for t in _active_timers:
			if is_instance_valid(t):
				t.stop()
				t.queue_free()
		_active_timers.clear()
		for entry in _lluvia_fruits:
			var node: Control = entry.get("node", null)
			if is_instance_valid(node):
				node.queue_free()
		_lluvia_fruits.clear()
		if is_instance_valid(_lluvia_play_btn):
			_lluvia_play_btn.disabled = false
			_lluvia_play_btn.text = "▶ Jugar otra vez · 30 s"
		feedback_message.emit("🍎 ¡Atrapaste %d frutas! +%d 🪙" % [_lluvia_caught, _lluvia_coins])


func _spawn_lluvia_fruit() -> void:
	if _lluvia_field == null or not is_instance_valid(_lluvia_field):
		return
	var fw := _lluvia_field.size.x if _lluvia_field.size.x > 80.0 else 420.0
	var fbtn := CartoonButton.new()
	fbtn.accent_color = Color(0.98, 0.84, 0.32, 1.0)
	fbtn.text = LLUVIA_FRUITS[randi() % LLUVIA_FRUITS.size()]
	fbtn.custom_minimum_size = Vector2(58, 58)
	fbtn.size = Vector2(58, 58)
	fbtn.add_theme_font_size_override("font_size", 26)
	var x_pos := randf_range(6.0, maxf(10.0, fw - 64.0))
	fbtn.position = Vector2(x_pos, -52.0)
	_lluvia_field.add_child(fbtn)

	var entry := {"node": fbtn, "speed": randf_range(95.0, 170.0)}
	_lluvia_fruits.append(entry)
	fbtn.pressed.connect(_on_lluvia_fruit_tapped.bind(fbtn))


func _on_lluvia_fruit_tapped(fbtn: CartoonButton) -> void:
	if not _lluvia_running or not is_instance_valid(fbtn):
		return
	for i in range(_lluvia_fruits.size() - 1, -1, -1):
		if _lluvia_fruits[i].get("node") == fbtn:
			_lluvia_fruits.remove_at(i)
			break
	fbtn.queue_free()
	_lluvia_caught += 1
	if _lluvia_caught % 3 == 0 and _lluvia_coins < 15:
		_lluvia_coins += 1
		_award_coins(1)
	_set_status("🍎 Lluvia · %ds · Frutas: %d · +%d 🪙" % [_lluvia_time_left, _lluvia_caught, _lluvia_coins])


func _process(delta: float) -> void:
	if not _lluvia_running or _game_id != "lluvia" or _lluvia_field == null:
		return
	_lluvia_spawn_acc += delta
	if _lluvia_spawn_acc >= 0.65:
		_lluvia_spawn_acc = 0.0
		_spawn_lluvia_fruit()

	var fh := _lluvia_field.size.y if _lluvia_field.size.y > 80.0 else 380.0
	for i in range(_lluvia_fruits.size() - 1, -1, -1):
		var entry := _lluvia_fruits[i]
		var node: Control = entry.get("node", null)
		if not is_instance_valid(node):
			_lluvia_fruits.remove_at(i)
			continue
		node.position.y += float(entry.get("speed", 120.0)) * delta
		if node.position.y > fh + 10.0:
			node.queue_free()
			_lluvia_fruits.remove_at(i)


# ==============================================================================
# 3. SIMÓN MUSICAL
# ==============================================================================
func _build_simon() -> void:
	_simon_buttons.clear()
	_simon_seq.clear()
	_simon_step = 0
	_simon_accepting = false
	var best := _store.get_simon_best() if _store != null else 0
	_set_status("🎵 Simón · Ronda: 0 · Récord: %d" % best)

	var grid := GridContainer.new()
	grid.columns = 2
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	_game_area.add_child(grid)

	for i in range(4):
		var pad: Dictionary = SIMON_PADS[i]
		var btn := CartoonButton.new()
		btn.accent_color = pad["color"]
		btn.text = str(pad["label"])
		btn.custom_minimum_size = Vector2(0, 120)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.size_flags_vertical = Control.SIZE_EXPAND_FILL
		btn.add_theme_font_size_override("font_size", 22)
		btn.pressed.connect(_on_simon_pad_pressed.bind(i))
		grid.add_child(btn)
		_simon_buttons.append(btn)

	_simon_play_btn = CartoonButton.new()
	_simon_play_btn.accent_color = Color(0.56, 0.42, 0.96, 1.0)
	_simon_play_btn.text = "▶ Jugar"
	_simon_play_btn.custom_minimum_size = Vector2(0, 52)
	_simon_play_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_simon_play_btn.add_theme_font_size_override("font_size", 19)
	_simon_play_btn.pressed.connect(_start_simon)
	_game_area.add_child(_simon_play_btn)


func _start_simon() -> void:
	_simon_seq.clear()
	_simon_step = 0
	_simon_accepting = false
	_simon_play_btn.disabled = true
	_simon_next_round()


func _simon_next_round() -> void:
	_simon_seq.append(randi() % 4)
	_simon_step = 0
	_simon_accepting = false
	_simon_play_idx = 0
	_simon_flash_on = false
	var best := _store.get_simon_best() if _store != null else 0
	_set_status("🎵 Simón · Ronda: %d · Récord: %d (Observa)" % [_simon_seq.size(), best])

	if _simon_timer != null and is_instance_valid(_simon_timer):
		_simon_timer.stop()
		_active_timers.erase(_simon_timer)
		_simon_timer.queue_free()

	_simon_timer = _make_timer(0.35, false)
	_simon_timer.timeout.connect(_on_simon_seq_tick)
	_simon_timer.start()


func _on_simon_seq_tick() -> void:
	if _game_id != "simon":
		return
	if _simon_flash_on:
		# Apaga o pad anterior
		var prev_idx := _simon_seq[_simon_play_idx]
		if prev_idx >= 0 and prev_idx < _simon_buttons.size():
			_simon_buttons[prev_idx].accent_color = SIMON_PADS[prev_idx]["color"]
			_simon_buttons[prev_idx].scale = Vector2.ONE
		_simon_flash_on = false
		_simon_play_idx += 1
		if _simon_play_idx >= _simon_seq.size():
			if is_instance_valid(_simon_timer):
				_simon_timer.stop()
				_active_timers.erase(_simon_timer)
				_simon_timer.queue_free()
			_simon_timer = null
			_simon_accepting = true
			var best := _store.get_simon_best() if _store != null else 0
			_set_status("🎵 Simón · Ronda: %d · Récord: %d (¡Tu turno!)" % [_simon_seq.size(), best])
		elif is_instance_valid(_simon_timer):
			_simon_timer.wait_time = 0.20
	else:
		var pad_idx := _simon_seq[_simon_play_idx]
		if pad_idx >= 0 and pad_idx < _simon_buttons.size():
			var base_col: Color = SIMON_PADS[pad_idx]["color"]
			_simon_buttons[pad_idx].accent_color = base_col.lightened(0.45)
			_simon_buttons[pad_idx].scale = Vector2(1.05, 1.05)
			_play_sfx(str(SIMON_PADS[pad_idx]["sfx"]))
		_simon_flash_on = true
		if is_instance_valid(_simon_timer):
			_simon_timer.wait_time = 0.42


func _on_simon_pad_pressed(idx: int) -> void:
	if not _simon_accepting or _simon_seq.is_empty():
		return
	_play_sfx(str(SIMON_PADS[idx]["sfx"]))
	if idx == _simon_seq[_simon_step]:
		_simon_step += 1
		if _simon_step >= _simon_seq.size():
			_simon_accepting = false
			var round_num := _simon_seq.size()
			if _store != null:
				_store.update_simon_best(round_num)
			_award_coins(3)
			var best := _store.get_simon_best() if _store != null else round_num
			_set_status("🎵 Simón · Ronda: %d · Récord: %d" % [round_num, best])
			feedback_message.emit("🎵 ¡Ronda %d superada! +3 🪙" % round_num)
			var next_t := _make_timer(0.65, true)
			next_t.timeout.connect(func() -> void:
				if is_instance_valid(next_t):
					_active_timers.erase(next_t)
					next_t.queue_free()
				if _game_id == "simon":
					_simon_next_round()
			)
			next_t.start()
	else:
		_simon_accepting = false
		_play_sfx("meow_soft")
		var achieved := maxi(0, _simon_seq.size() - 1)
		var best := _store.get_simon_best() if _store != null else achieved
		_set_status("🎵 Simón · Fin (Ronda %d) · Récord: %d" % [achieved, best])
		feedback_message.emit("🎵 ¡Ups! Llegaste a la ronda %d" % achieved)
		if is_instance_valid(_simon_play_btn):
			_simon_play_btn.disabled = false
			_simon_play_btn.text = "▶ Jugar otra vez"


# ==============================================================================
# 4. SUMAS RÁPIDAS (10 rondas)
# ==============================================================================
func _build_sumas() -> void:
	_sumas_idx = 0
	_sumas_correct = 0
	_sumas_finished = false
	_sumas_opt_buttons.clear()

	var q_card := PanelContainer.new()
	q_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	q_card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	q_card.add_theme_stylebox_override("panel", _make_card_style(CARD_BG, 20, 14, 14))
	_game_area.add_child(q_card)

	_sumas_q_label = Label.new()
	_sumas_q_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_sumas_q_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_sumas_q_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_sumas_q_label.add_theme_font_size_override("font_size", 34)
	_sumas_q_label.add_theme_color_override("font_color", DARK_OUTLINE)
	q_card.add_child(_sumas_q_label)

	var grid := GridContainer.new()
	grid.columns = 2
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	_game_area.add_child(grid)

	var colors := [
		Color(0.24, 0.72, 0.54, 1.0),
		Color(0.32, 0.62, 0.96, 1.0),
		Color(0.58, 0.44, 0.96, 1.0),
		Color(0.96, 0.64, 0.22, 1.0),
	]
	for i in range(4):
		var btn := CartoonButton.new()
		btn.accent_color = colors[i]
		btn.text = "0"
		btn.custom_minimum_size = Vector2(0, 74)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.add_theme_font_size_override("font_size", 26)
		btn.pressed.connect(_on_sumas_answer.bind(i))
		grid.add_child(btn)
		_sumas_opt_buttons.append(btn)

	_next_suma()


func _next_suma() -> void:
	if _sumas_idx >= 10:
		_sumas_finished = true
		_set_status("➕ Sumas · Fin: %d/10 aciertos" % _sumas_correct)
		_sumas_q_label.text = "🎉 ¡Terminaste!\n%d / 10 aciertos" % _sumas_correct
		for btn in _sumas_opt_buttons:
			btn.disabled = true
		feedback_message.emit("➕ ¡Serie terminada: %d/10 aciertos!" % _sumas_correct)
		return

	var a := randi_range(2, 20)
	var b := randi_range(2, 20)
	_sumas_answer = a + b
	_set_status("➕ Sumas · %d/10 · Aciertos: %d" % [_sumas_idx + 1, _sumas_correct])
	_sumas_q_label.text = "¿Cuánto es\n%d + %d?" % [a, b]

	var opts: Array[int] = [_sumas_answer]
	var offsets: Array[int] = [-4, -3, -2, -1, 1, 2, 3, 4, 5, -5]
	offsets.shuffle()
	for off in offsets:
		if opts.size() >= 4:
			break
		var cand := _sumas_answer + off
		if cand > 0 and not opts.has(cand):
			opts.append(cand)
	while opts.size() < 4:
		opts.append(_sumas_answer + opts.size() + 6)
	opts.shuffle()

	for i in range(4):
		_sumas_opt_buttons[i].text = str(opts[i])
		_sumas_opt_buttons[i].disabled = false


func _on_sumas_answer(btn_idx: int) -> void:
	if _sumas_finished or btn_idx < 0 or btn_idx >= _sumas_opt_buttons.size():
		return
	var chosen := _sumas_opt_buttons[btn_idx].text.to_int()
	if chosen == _sumas_answer:
		_sumas_correct += 1
		_award_coins(2)
		feedback_message.emit("➕ ¡Correcto! +2 🪙")
	else:
		_play_sfx("meow_soft")
		feedback_message.emit("➕ Era %d · ¡Seguimos!" % _sumas_answer)
	_sumas_idx += 1
	_next_suma()


# ==============================================================================
# 5. TRES EN RAYA (3x3 vs IA Gatuno)
# ==============================================================================
func _build_tres() -> void:
	_tres_board = []
	_tres_buttons.clear()
	_tres_finished = false
	_set_status("⭕ Tres en Raya · Tu turno (❌)")

	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	panel.add_theme_stylebox_override("panel", _make_card_style(SUB_CARD_BG, 20, 12, 12))
	_game_area.add_child(panel)

	var grid := GridContainer.new()
	grid.columns = 3
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	panel.add_child(grid)

	for i in range(9):
		_tres_board.append("")
		var btn := CartoonButton.new()
		btn.accent_color = Color(0.86, 0.90, 0.98, 1.0)
		btn.text = ""
		btn.custom_minimum_size = Vector2(0, 96)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.size_flags_vertical = Control.SIZE_EXPAND_FILL
		btn.add_theme_font_size_override("font_size", 34)
		btn.pressed.connect(play_tres_cell.bind(i))
		grid.add_child(btn)
		_tres_buttons.append(btn)


func _tres_check_winner(mark: String) -> bool:
	var lines := [
		[0, 1, 2], [3, 4, 5], [6, 7, 8],
		[0, 3, 6], [1, 4, 7], [2, 5, 8],
		[0, 4, 8], [2, 4, 6],
	]
	for line in lines:
		if _tres_board[line[0]] == mark and _tres_board[line[1]] == mark and _tres_board[line[2]] == mark:
			return true
	return false


func _tres_is_full() -> bool:
	for cell in _tres_board:
		if cell == "":
			return false
	return true


func _tres_pick_ai_cell() -> int:
	# 1. Ganar
	for i in range(9):
		if _tres_board[i] == "":
			_tres_board[i] = "O"
			var wins := _tres_check_winner("O")
			_tres_board[i] = ""
			if wins:
				return i
	# 2. Bloquear
	for i in range(9):
		if _tres_board[i] == "":
			_tres_board[i] = "X"
			var blocks := _tres_check_winner("X")
			_tres_board[i] = ""
			if blocks:
				return i
	# 3. Centro, esquinas, resto
	if _tres_board[4] == "":
		return 4
	for c in [0, 2, 6, 8, 1, 3, 5, 7]:
		if _tres_board[c] == "":
			return c
	return -1


func _tres_sync_cell(idx: int) -> void:
	if idx < 0 or idx >= _tres_buttons.size():
		return
	var btn := _tres_buttons[idx]
	if _tres_board[idx] == "X":
		btn.text = "❌"
		btn.accent_color = Color(0.28, 0.72, 0.96, 1.0)
	elif _tres_board[idx] == "O":
		btn.text = "⭕"
		btn.accent_color = Color(0.96, 0.44, 0.54, 1.0)


func play_tres_cell(idx: int) -> bool:
	if _game_id != "tres" or _tres_finished or idx < 0 or idx >= 9:
		return false
	if _tres_board[idx] != "":
		return false

	_tres_board[idx] = "X"
	_tres_sync_cell(idx)

	if _tres_check_winner("X"):
		_tres_finished = true
		_set_status("⭕ Tres en Raya · ¡Ganaste! 🎉")
		_award_coins(8)
		feedback_message.emit("⭕ ¡Ganaste a Gatuno! +8 🪙")
		return true

	if _tres_is_full():
		_tres_finished = true
		_set_status("⭕ Tres en Raya · Empate 🤝")
		feedback_message.emit("⭕ ¡Empate con Gatuno!")
		return true

	var ai_idx := _tres_pick_ai_cell()
	if ai_idx >= 0:
		_tres_board[ai_idx] = "O"
		_tres_sync_cell(ai_idx)
		if _tres_check_winner("O"):
			_tres_finished = true
			_set_status("⭕ Tres en Raya · Ganó Gatuno 😼")
			_play_sfx("meow_soft")
			feedback_message.emit("⭕ ¡Gatuno ganó esta vez! 😼")
			return true
		if _tres_is_full():
			_tres_finished = true
			_set_status("⭕ Tres en Raya · Empate 🤝")
			feedback_message.emit("⭕ ¡Empate con Gatuno!")
			return true

	_set_status("⭕ Tres en Raya · Tu turno (❌)")
	return true


# ==============================================================================
# 6. AHORCADO GALLEGO (14 palabras de Ciencias)
# ==============================================================================
func _build_aho() -> void:
	var item: Dictionary = AHO_WORDS[randi() % AHO_WORDS.size()]
	_aho_word = str(item["w"])
	_aho_clue = str(item["clue"])
	_aho_guessed.clear()
	_aho_errors = 0
	_aho_finished = false
	_aho_key_buttons.clear()
	_set_status("🔤 Ahorcado · Errores: 0/6")

	var top_card := PanelContainer.new()
	top_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_card.add_theme_stylebox_override("panel", _make_card_style(CARD_BG, 18, 12, 8))
	_game_area.add_child(top_card)

	var top_vbox := VBoxContainer.new()
	top_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_vbox.add_theme_constant_override("separation", 4)
	top_card.add_child(top_vbox)

	_aho_face_label = Label.new()
	_aho_face_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_aho_face_label.add_theme_font_size_override("font_size", 34)
	top_vbox.add_child(_aho_face_label)

	var clue_lbl := Label.new()
	clue_lbl.text = "💡 " + _aho_clue
	clue_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	clue_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	clue_lbl.add_theme_font_size_override("font_size", 15)
	clue_lbl.add_theme_color_override("font_color", DARK_OUTLINE)
	top_vbox.add_child(clue_lbl)

	_aho_slots_label = Label.new()
	_aho_slots_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_aho_slots_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_aho_slots_label.add_theme_font_size_override("font_size", 26)
	_aho_slots_label.add_theme_color_override("font_color", Color(0.28, 0.22, 0.62, 1.0))
	top_vbox.add_child(_aho_slots_label)

	var kb_grid := GridContainer.new()
	kb_grid.columns = 7
	kb_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	kb_grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	kb_grid.add_theme_constant_override("h_separation", 4)
	kb_grid.add_theme_constant_override("v_separation", 4)
	_game_area.add_child(kb_grid)

	for ch in AHO_KEYS:
		var kbtn := CartoonButton.new()
		kbtn.accent_color = Color(0.42, 0.58, 0.96, 1.0)
		kbtn.text = ch
		kbtn.custom_minimum_size = Vector2(0, 34)
		kbtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		kbtn.add_theme_font_size_override("font_size", 14)
		kbtn.pressed.connect(try_aho_letter.bind(ch))
		kb_grid.add_child(kbtn)
		_aho_key_buttons[ch] = kbtn

	_refresh_aho_ui()


func _refresh_aho_ui() -> void:
	if _aho_face_label != null:
		_aho_face_label.text = AHO_FACES[clampi(_aho_errors, 0, AHO_FACES.size() - 1)]
	if _aho_slots_label != null:
		var parts: Array[String] = []
		for i in range(_aho_word.length()):
			var c := _aho_word.substr(i, 1)
			parts.append(c if (_aho_guessed.has(c) or _aho_finished) else "_")
		_aho_slots_label.text = " ".join(parts)
	_set_status("🔤 Ahorcado · Errores: %d/6" % _aho_errors)


func get_aho_word() -> String:
	return _aho_word


func try_aho_letter(ch: String) -> bool:
	if _game_id != "aho" or _aho_finished:
		return false
	var letter := ch.strip_edges().to_upper()
	if letter.is_empty() or _aho_guessed.has(letter):
		return false

	_aho_guessed[letter] = true
	var btn: CartoonButton = _aho_key_buttons.get(letter, null)
	if btn != null:
		btn.disabled = true

	if _aho_word.contains(letter):
		if btn != null:
			btn.accent_color = Color(0.24, 0.78, 0.44, 1.0)
		var all_found := true
		for i in range(_aho_word.length()):
			if not _aho_guessed.has(_aho_word.substr(i, 1)):
				all_found = false
				break
		if all_found:
			_aho_finished = true
			_refresh_aho_ui()
			_award_coins(10)
			feedback_message.emit("🔤 ¡Palabra acertada: %s! +10 🪙" % _aho_word)
		else:
			_play_sfx("star_chime")
			_refresh_aho_ui()
	else:
		if btn != null:
			btn.accent_color = Color(0.86, 0.36, 0.42, 1.0)
		_aho_errors += 1
		if _aho_errors >= 6:
			_aho_finished = true
			_play_sfx("meow_soft")
			_refresh_aho_ui()
			feedback_message.emit("🔤 Era %s · ¡Intenta outra vez!" % _aho_word)
		else:
			_play_sfx("meow_soft")
			_refresh_aho_ui()
	return true


# ==============================================================================
# 7. 2048 (4x4 + swipe + 4 botões)
# ==============================================================================
func _build_p2048() -> void:
	_p2048_grid = []
	for i in range(16):
		_p2048_grid.append(0)
	_p2048_tiles.clear()
	_p2048_score = 0
	_p2048_rewarded = false
	_p2048_swiping = false

	var board_panel := PanelContainer.new()
	board_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	board_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	board_panel.add_theme_stylebox_override("panel", _make_card_style(Color(0.76, 0.72, 0.66, 1.0), 18, 8, 8))
	board_panel.gui_input.connect(_on_p2048_gui_input)
	_game_area.add_child(board_panel)

	var grid := GridContainer.new()
	grid.columns = 4
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	board_panel.add_child(grid)

	for i in range(16):
		var tile_panel := PanelContainer.new()
		tile_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tile_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
		tile_panel.custom_minimum_size = Vector2(0, 68)
		tile_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		grid.add_child(tile_panel)

		var lbl := Label.new()
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		lbl.add_theme_font_size_override("font_size", 22)
		lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tile_panel.add_child(lbl)

		_p2048_tiles.append({"panel": tile_panel, "label": lbl})

	var controls_row := HBoxContainer.new()
	controls_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	controls_row.add_theme_constant_override("separation", 8)
	_game_area.add_child(controls_row)

	var dirs := [
		{"txt": "⬅️", "dir": "left"},
		{"txt": "⬆️", "dir": "up"},
		{"txt": "⬇️", "dir": "down"},
		{"txt": "➡️", "dir": "right"},
	]
	for d in dirs:
		var btn := CartoonButton.new()
		btn.accent_color = Color(0.56, 0.44, 0.96, 1.0)
		btn.text = str(d["txt"])
		btn.custom_minimum_size = Vector2(0, 46)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.add_theme_font_size_override("font_size", 20)
		btn.pressed.connect(slide_2048.bind(str(d["dir"])))
		controls_row.add_child(btn)

	_p2048_spawn_tile()
	_p2048_spawn_tile()
	_refresh_p2048_ui()


func _p2048_spawn_tile() -> void:
	var empties: Array[int] = []
	for i in range(16):
		if _p2048_grid[i] == 0:
			empties.append(i)
	if empties.is_empty():
		return
	var pick := empties[randi() % empties.size()]
	_p2048_grid[pick] = 2 if randf() < 0.9 else 4


func _p2048_tile_color(val: int) -> Color:
	match val:
		0:
			return Color(0.84, 0.80, 0.75, 1.0)
		2:
			return Color(0.95, 0.92, 0.86, 1.0)
		4:
			return Color(0.94, 0.88, 0.74, 1.0)
		8:
			return Color(0.96, 0.68, 0.44, 1.0)
		16:
			return Color(0.96, 0.56, 0.36, 1.0)
		32:
			return Color(0.96, 0.44, 0.34, 1.0)
		64:
			return Color(0.92, 0.32, 0.24, 1.0)
		128:
			return Color(0.96, 0.82, 0.36, 1.0)
		256:
			return Color(0.94, 0.76, 0.24, 1.0)
		_:
			return Color(0.56, 0.42, 0.92, 1.0)


func _refresh_p2048_ui() -> void:
	_set_status("🔢 2048 · Puntos: %d" % _p2048_score)
	for i in range(mini(_p2048_tiles.size(), 16)):
		var val := _p2048_grid[i]
		var entry: Dictionary = _p2048_tiles[i]
		var panel: PanelContainer = entry["panel"]
		var lbl: Label = entry["label"]
		var style := StyleBoxFlat.new()
		style.bg_color = _p2048_tile_color(val)
		style.border_color = DARK_OUTLINE
		style.border_width_left = 2
		style.border_width_top = 2
		style.border_width_right = 2
		style.border_width_bottom = 3
		style.corner_radius_top_left = 10
		style.corner_radius_top_right = 10
		style.corner_radius_bottom_left = 10
		style.corner_radius_bottom_right = 10
		panel.add_theme_stylebox_override("panel", style)
		lbl.text = "" if val == 0 else str(val)
		lbl.add_theme_color_override("font_color", DARK_OUTLINE if val <= 4 else Color.WHITE)


func _on_p2048_gui_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		if touch.pressed:
			_p2048_swipe_start = touch.position
			_p2048_swiping = true
		elif _p2048_swiping:
			_p2048_swiping = false
			_handle_p2048_swipe(touch.position - _p2048_swipe_start)
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_p2048_swipe_start = mb.position
				_p2048_swiping = true
			elif _p2048_swiping:
				_p2048_swiping = false
				_handle_p2048_swipe(mb.position - _p2048_swipe_start)


func _handle_p2048_swipe(delta: Vector2) -> void:
	if delta.length() < 28.0:
		return
	if absf(delta.x) >= absf(delta.y):
		slide_2048("right" if delta.x > 0.0 else "left")
	else:
		slide_2048("down" if delta.y > 0.0 else "up")


func _collapse_line(line: Array[int]) -> Dictionary:
	var compact: Array[int] = []
	for v in line:
		if v != 0:
			compact.append(v)
	var out: Array[int] = []
	var gained := 0
	var i := 0
	while i < compact.size():
		if i + 1 < compact.size() and compact[i] == compact[i + 1]:
			var merged := compact[i] * 2
			out.append(merged)
			gained += merged
			i += 2
		else:
			out.append(compact[i])
			i += 1
	while out.size() < 4:
		out.append(0)
	return {"line": out, "gained": gained}


func slide_2048(dir: String) -> bool:
	if _game_id != "p2048":
		return false
	var d := dir.strip_edges().to_lower()
	if d not in ["left", "right", "up", "down"]:
		return false

	var moved := false
	var gained_total := 0

	for r in range(4):
		var line: Array[int] = []
		for c in range(4):
			var idx := 0
			match d:
				"left":
					idx = r * 4 + c
				"right":
					idx = r * 4 + (3 - c)
				"up":
					idx = c * 4 + r
				"down":
					idx = (3 - c) * 4 + r
			line.append(_p2048_grid[idx])

		var res := _collapse_line(line)
		var newline: Array = res["line"]
		gained_total += int(res["gained"])
		for c in range(4):
			var idx := 0
			match d:
				"left":
					idx = r * 4 + c
				"right":
					idx = r * 4 + (3 - c)
				"up":
					idx = c * 4 + r
				"down":
					idx = (3 - c) * 4 + r
			if _p2048_grid[idx] != int(newline[c]):
				moved = true
			_p2048_grid[idx] = int(newline[c])

	if not moved:
		return false

	_p2048_score += gained_total
	_p2048_spawn_tile()

	var max_tile := 0
	for v in _p2048_grid:
		max_tile = maxi(max_tile, v)
	if max_tile >= 128 and not _p2048_rewarded:
		_p2048_rewarded = true
		_award_coins(10)
		feedback_message.emit("🔢 ¡Llegaste a %d! +10 🪙" % max_tile)

	_refresh_p2048_ui()
	return true


func get_2048_score() -> int:
	return _p2048_score


# ==============================================================================
# 8. BUSCAMINAS 6x6 (5 minas)
# ==============================================================================
func _build_minas() -> void:
	_minas_mines = []
	_minas_open = []
	_minas_flags = []
	_minas_adj = []
	_minas_buttons.clear()
	_minas_flag_mode = false
	_minas_finished = false
	_minas_first_click = true

	for i in range(36):
		_minas_mines.append(false)
		_minas_open.append(false)
		_minas_flags.append(false)
		_minas_adj.append(0)

	var positions: Array[int] = []
	for i in range(36):
		positions.append(i)
	positions.shuffle()
	for i in range(5):
		_minas_mines[positions[i]] = true
	_minas_recompute_adj()

	_minas_mode_btn = CartoonButton.new()
	_minas_mode_btn.accent_color = Color(0.28, 0.72, 0.56, 1.0)
	_minas_mode_btn.text = "⛏️ Abrir (toca para cambiar a 🚩)"
	_minas_mode_btn.custom_minimum_size = Vector2(0, 44)
	_minas_mode_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_minas_mode_btn.add_theme_font_size_override("font_size", 16)
	_minas_mode_btn.pressed.connect(_toggle_minas_mode)
	_game_area.add_child(_minas_mode_btn)

	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	panel.add_theme_stylebox_override("panel", _make_card_style(SUB_CARD_BG, 18, 8, 8))
	_game_area.add_child(panel)

	var grid := GridContainer.new()
	grid.columns = 6
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 4)
	grid.add_theme_constant_override("v_separation", 4)
	panel.add_child(grid)

	for i in range(36):
		var btn := CartoonButton.new()
		btn.accent_color = Color(0.46, 0.58, 0.96, 1.0)
		btn.text = ""
		btn.custom_minimum_size = Vector2(0, 48)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.size_flags_vertical = Control.SIZE_EXPAND_FILL
		btn.add_theme_font_size_override("font_size", 17)
		btn.pressed.connect(_on_minas_cell.bind(i))
		grid.add_child(btn)
		_minas_buttons.append(btn)

	_set_status("💣 Buscaminas 6×6 · 5 minas")


func _toggle_minas_mode() -> void:
	_minas_flag_mode = not _minas_flag_mode
	if _minas_flag_mode:
		_minas_mode_btn.text = "🚩 Bandera (toca para cambiar a ⛏️)"
		_minas_mode_btn.accent_color = Color(0.96, 0.60, 0.22, 1.0)
	else:
		_minas_mode_btn.text = "⛏️ Abrir (toca para cambiar a 🚩)"
		_minas_mode_btn.accent_color = Color(0.28, 0.72, 0.56, 1.0)


func _minas_recompute_adj() -> void:
	for r in range(6):
		for c in range(6):
			var idx := r * 6 + c
			if _minas_mines[idx]:
				_minas_adj[idx] = -1
				continue
			var cnt := 0
			for dr: int in [-1, 0, 1]:
				for dc: int in [-1, 0, 1]:
					if dr == 0 and dc == 0:
						continue
					var nr: int = r + dr
					var nc: int = c + dc
					if nr >= 0 and nr < 6 and nc >= 0 and nc < 6 and _minas_mines[nr * 6 + nc]:
						cnt += 1
			_minas_adj[idx] = cnt


func _on_minas_cell(idx: int) -> void:
	if _minas_finished or idx < 0 or idx >= 36 or _minas_open[idx]:
		return

	if _minas_flag_mode:
		_minas_flags[idx] = not _minas_flags[idx]
		var btn := _minas_buttons[idx]
		btn.text = "🚩" if _minas_flags[idx] else ""
		return

	if _minas_flags[idx]:
		return

	if _minas_first_click:
		_minas_first_click = false
		if _minas_mines[idx]:
			for alt in range(36):
				if alt != idx and not _minas_mines[alt]:
					_minas_mines[idx] = false
					_minas_mines[alt] = true
					_minas_recompute_adj()
					break

	if _minas_mines[idx]:
		_minas_finished = true
		for i in range(36):
			if _minas_mines[i]:
				var mb := _minas_buttons[i]
				if mb is CartoonButton:
					(mb as CartoonButton).accent_color = Color(0.92, 0.30, 0.36, 1.0)
				mb.text = "💣"
		_play_sfx("meow_soft")
		_set_status("💣 Buscaminas · ¡Boom!")
		feedback_message.emit("💣 ¡Boom! Inténtalo de nuevo")
		return

	# Flood fill en 0
	var queue: Array[int] = [idx]
	while not queue.is_empty():
		var cur: int = int(queue.pop_front())
		if _minas_open[cur] or _minas_mines[cur] or _minas_flags[cur]:
			continue
		_minas_open[cur] = true
		var b := _minas_buttons[cur]
		var n := _minas_adj[cur]
		if b is CartoonButton:
			(b as CartoonButton).accent_color = Color(0.84, 0.90, 0.84, 1.0)
		b.text = "" if n == 0 else str(n)
		b.disabled = true
		if n == 0:
			var r: int = cur / 6
			var c: int = cur % 6
			for dr: int in [-1, 0, 1]:
				for dc: int in [-1, 0, 1]:
					var nr: int = r + dr
					var nc: int = c + dc
					if nr >= 0 and nr < 6 and nc >= 0 and nc < 6:
						var nidx: int = nr * 6 + nc
						if not _minas_open[nidx]:
							queue.append(nidx)

	var opened_safe := 0
	for i in range(36):
		if _minas_open[i] and not _minas_mines[i]:
			opened_safe += 1
	if opened_safe >= 31:
		_minas_finished = true
		_set_status("💣 Buscaminas · ¡Despejado! 🎉")
		_award_coins(12)
		feedback_message.emit("💣 ¡Campo despejado! +12 🪙")
