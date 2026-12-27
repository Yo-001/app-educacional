class_name ColorearView
extends Control

signal rewards_earned(stars_delta: int, coins_delta: int)
signal feedback_message(text: String)
signal back_to_exercises_requested

const TOTAL_PARTS := 6
const UNPAINTED_COLOR := Color(0.86, 0.86, 0.90, 1.0)
const OUTLINE_COLOR := Color(0.25, 0.22, 0.35, 1.0)
const CARD_BG := Color(0.99, 0.97, 0.91, 0.98)
const SUB_CARD_BG := Color(0.95, 0.92, 0.84, 0.98)
const DARK_OUTLINE := Color(0.14, 0.10, 0.22, 1.0)

const ART_DEFS: Array[Dictionary] = [
	{"id": "coello", "em": "🐰", "name": "Conejito"},
	{"id": "unicornio", "em": "🦄", "name": "Unicornio"},
	{"id": "princesa", "em": "👸", "name": "Princesa"},
	{"id": "fada", "em": "🧚", "name": "Hada"},
	{"id": "mundo", "em": "🏰", "name": "Castillo"},
]

var _bank: ExerciseBank
var _store: ProgressStore
var _queue: Array[Dictionary] = []
var _q_idx: int = 0
var _current_q: Dictionary = {}
var _art_id: String = "coello"
var _painted_count: int = 0
var _art_completed: bool = false

var _root_vbox: VBoxContainer
var _chip_buttons: Dictionary = {}
var _title_label: Label
var _canvas: ArtCanvas
var _question_label: Label
var _option_buttons: Array[CartoonButton] = []


class ArtCanvas extends Control:
	var art_id: String = "coello"
	var painted_count: int = 0

	func _init() -> void:
		custom_minimum_size = Vector2(210, 165)
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		size_flags_vertical = Control.SIZE_EXPAND_FILL
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func set_art_state(p_art_id: String, p_painted: int) -> void:
		art_id = p_art_id
		painted_count = clampi(p_painted, 0, TOTAL_PARTS)
		queue_redraw()

	func _part_color(idx: int, vivid: Color) -> Color:
		return vivid if idx < painted_count else UNPAINTED_COLOR

	func _draw_poly_part(pts: PackedVector2Array, fill: Color, line_w: float = 2.5) -> void:
		draw_colored_polygon(pts, fill)
		var closed := PackedVector2Array(pts)
		closed.append(pts[0])
		draw_polyline(closed, OUTLINE_COLOR, line_w, true)

	func _draw_circle_part(center: Vector2, radius: float, fill: Color, line_w: float = 2.5) -> void:
		draw_circle(center, radius, fill)
		draw_arc(center, radius, 0.0, TAU, 36, OUTLINE_COLOR, line_w, true)

	func _draw_ellipse_part(center: Vector2, rx: float, ry: float, fill: Color, line_w: float = 2.5, rot: float = 0.0) -> void:
		var pts := PackedVector2Array()
		var cos_r := cos(rot)
		var sin_r := sin(rot)
		for i in range(28):
			var a := TAU * float(i) / 28.0
			var lx := cos(a) * rx
			var ly := sin(a) * ry
			pts.append(center + Vector2(lx * cos_r - ly * sin_r, lx * sin_r + ly * cos_r))
		_draw_poly_part(pts, fill, line_w)

	func _draw_star(center: Vector2, outer_r: float, inner_r: float, fill: Color, line_w: float = 2.0) -> void:
		var pts := PackedVector2Array()
		for i in range(10):
			var a := -PI * 0.5 + float(i) * PI / 5.0
			var r := outer_r if (i % 2 == 0) else inner_r
			pts.append(center + Vector2(cos(a) * r, sin(a) * r))
		_draw_poly_part(pts, fill, line_w)

	func _draw() -> void:
		var s := minf(size.x / 210.0, size.y / 165.0)
		if s <= 0.05:
			s = 1.0
		var c := size * 0.5

		match art_id:
			"coello":
				_draw_coello(c, s)
			"unicornio":
				_draw_unicornio(c, s)
			"princesa":
				_draw_princesa(c, s)
			"fada":
				_draw_fada(c, s)
			"mundo":
				_draw_mundo(c, s)
			_:
				_draw_coello(c, s)

	func _draw_coello(c: Vector2, s: float) -> void:
		# 0: orejas
		var ear_col := _part_color(0, Color(0.98, 0.84, 0.90, 1.0))
		_draw_ellipse_part(c + Vector2(-18, -46) * s, 11 * s, 26 * s, ear_col, 2.4, -0.15)
		_draw_ellipse_part(c + Vector2(18, -46) * s, 11 * s, 26 * s, ear_col, 2.4, 0.15)
		# 2: cuerpo
		_draw_ellipse_part(c + Vector2(0, 34) * s, 30 * s, 34 * s, _part_color(2, Color(0.96, 0.95, 0.98, 1.0)), 2.5)
		# 1: cabeza
		_draw_circle_part(c + Vector2(0, -12) * s, 27 * s, _part_color(1, Color(1.0, 0.97, 0.99, 1.0)), 2.5)
		# 3: mejillas + nariz
		var cheek_col := _part_color(3, Color(1.0, 0.58, 0.72, 1.0))
		_draw_circle_part(c + Vector2(-14, -7) * s, 6 * s, cheek_col, 1.8)
		_draw_circle_part(c + Vector2(14, -7) * s, 6 * s, cheek_col, 1.8)
		_draw_circle_part(c + Vector2(0, -11) * s, 3.5 * s, cheek_col, 1.5)
		# Ojos
		draw_circle(c + Vector2(-9, -17) * s, 2.6 * s, OUTLINE_COLOR)
		draw_circle(c + Vector2(9, -17) * s, 2.6 * s, OUTLINE_COLOR)
		# 4: zanahoria
		var carrot := PackedVector2Array([
			c + Vector2(24, 16) * s,
			c + Vector2(46, 10) * s,
			c + Vector2(36, 56) * s,
		])
		_draw_poly_part(carrot, _part_color(4, Color(1.0, 0.56, 0.16, 1.0)), 2.3)
		# 5: hojas
		var leaf_col := _part_color(5, Color(0.24, 0.78, 0.36, 1.0))
		_draw_ellipse_part(c + Vector2(31, 6) * s, 6 * s, 11 * s, leaf_col, 2.0, -0.4)
		_draw_ellipse_part(c + Vector2(40, 6) * s, 6 * s, 11 * s, leaf_col, 2.0, 0.35)

	func _draw_unicornio(c: Vector2, s: float) -> void:
		# 4: cola
		var tail := PackedVector2Array([
			c + Vector2(-34, 24) * s,
			c + Vector2(-62, 14) * s,
			c + Vector2(-58, 44) * s,
			c + Vector2(-34, 42) * s,
		])
		_draw_poly_part(tail, _part_color(4, Color(0.70, 0.44, 0.98, 1.0)), 2.3)
		# 0: cuerpo
		_draw_ellipse_part(c + Vector2(-8, 28) * s, 36 * s, 24 * s, _part_color(0, Color(0.99, 0.96, 1.0, 1.0)), 2.5)
		# 3: crin
		var mane := PackedVector2Array([
			c + Vector2(-2, -32) * s,
			c + Vector2(-20, -18) * s,
			c + Vector2(-18, 12) * s,
			c + Vector2(4, 4) * s,
		])
		_draw_poly_part(mane, _part_color(3, Color(1.0, 0.44, 0.76, 1.0)), 2.3)
		# 1: cabeza
		_draw_ellipse_part(c + Vector2(24, -14) * s, 24 * s, 18 * s, _part_color(1, Color(1.0, 0.94, 0.98, 1.0)), 2.5, 0.2)
		# 2: cuerno
		var horn := PackedVector2Array([
			c + Vector2(22, -30) * s,
			c + Vector2(36, -64) * s,
			c + Vector2(34, -26) * s,
		])
		_draw_poly_part(horn, _part_color(2, Color(1.0, 0.82, 0.20, 1.0)), 2.3)
		draw_circle(c + Vector2(30, -16) * s, 2.7 * s, OUTLINE_COLOR)
		# 5: estrellas
		var star_col := _part_color(5, Color(0.28, 0.80, 0.98, 1.0))
		_draw_star(c + Vector2(-52, -36) * s, 11 * s, 5 * s, star_col)
		_draw_star(c + Vector2(64, -34) * s, 9 * s, 4 * s, star_col)

	func _draw_princesa(c: Vector2, s: float) -> void:
		# 3: pelo (detrás)
		_draw_ellipse_part(c + Vector2(0, -14) * s, 29 * s, 32 * s, _part_color(3, Color(0.46, 0.26, 0.14, 1.0)), 2.4)
		# 0: vestido (falda)
		var skirt := PackedVector2Array([
			c + Vector2(-18, 18) * s,
			c + Vector2(18, 18) * s,
			c + Vector2(48, 68) * s,
			c + Vector2(-48, 68) * s,
		])
		_draw_poly_part(skirt, _part_color(0, Color(0.96, 0.42, 0.72, 1.0)), 2.5)
		# 1: blusa
		var bodice := PackedVector2Array([
			c + Vector2(-16, -2) * s,
			c + Vector2(16, -2) * s,
			c + Vector2(18, 20) * s,
			c + Vector2(-18, 20) * s,
		])
		_draw_poly_part(bodice, _part_color(1, Color(0.68, 0.46, 0.98, 1.0)), 2.4)
		# 2: cara
		_draw_circle_part(c + Vector2(0, -20) * s, 20 * s, _part_color(2, Color(1.0, 0.87, 0.76, 1.0)), 2.4)
		# 4: corona
		var crown := PackedVector2Array([
			c + Vector2(-14, -38) * s,
			c + Vector2(-16, -58) * s,
			c + Vector2(-6, -46) * s,
			c + Vector2(0, -62) * s,
			c + Vector2(6, -46) * s,
			c + Vector2(16, -58) * s,
			c + Vector2(14, -38) * s,
		])
		_draw_poly_part(crown, _part_color(4, Color(1.0, 0.80, 0.16, 1.0)), 2.2)
		# 5: mejillas
		var cheek := _part_color(5, Color(1.0, 0.52, 0.62, 1.0))
		_draw_circle_part(c + Vector2(-10, -16) * s, 4.2 * s, cheek, 1.4)
		_draw_circle_part(c + Vector2(10, -16) * s, 4.2 * s, cheek, 1.4)
		draw_circle(c + Vector2(-7, -23) * s, 2.2 * s, OUTLINE_COLOR)
		draw_circle(c + Vector2(7, -23) * s, 2.2 * s, OUTLINE_COLOR)

	func _draw_fada(c: Vector2, s: float) -> void:
		# 0: alas
		var wing_col := _part_color(0, Color(0.56, 0.88, 1.0, 0.95))
		_draw_ellipse_part(c + Vector2(-34, -2) * s, 26 * s, 16 * s, wing_col, 2.2, -0.35)
		_draw_ellipse_part(c + Vector2(34, -2) * s, 26 * s, 16 * s, wing_col, 2.2, 0.35)
		_draw_ellipse_part(c + Vector2(-26, 20) * s, 18 * s, 12 * s, wing_col, 2.2, 0.3)
		_draw_ellipse_part(c + Vector2(26, 20) * s, 18 * s, 12 * s, wing_col, 2.2, -0.3)
		# 3: pelo
		_draw_circle_part(c + Vector2(0, -24) * s, 23 * s, _part_color(3, Color(0.98, 0.72, 0.24, 1.0)), 2.3)
		# 1: vestido
		var dress := PackedVector2Array([
			c + Vector2(-13, -4) * s,
			c + Vector2(13, -4) * s,
			c + Vector2(30, 56) * s,
			c + Vector2(-30, 56) * s,
		])
		_draw_poly_part(dress, _part_color(1, Color(0.32, 0.86, 0.62, 1.0)), 2.4)
		# 2: cara
		_draw_circle_part(c + Vector2(0, -22) * s, 17 * s, _part_color(2, Color(1.0, 0.88, 0.78, 1.0)), 2.3)
		draw_circle(c + Vector2(-6, -24) * s, 2.1 * s, OUTLINE_COLOR)
		draw_circle(c + Vector2(6, -24) * s, 2.1 * s, OUTLINE_COLOR)
		# 4: varita
		var wand_col := _part_color(4, Color(0.76, 0.44, 0.96, 1.0))
		draw_line(c + Vector2(18, 16) * s, c + Vector2(54, -22) * s, OUTLINE_COLOR, 5.0)
		draw_line(c + Vector2(18, 16) * s, c + Vector2(54, -22) * s, wand_col, 3.0)
		_draw_star(c + Vector2(56, -24) * s, 11 * s, 5 * s, _part_color(4, Color(1.0, 0.84, 0.20, 1.0)))
		# 5: estrellas
		var sparkle_col := _part_color(5, Color(1.0, 0.56, 0.84, 1.0))
		_draw_star(c + Vector2(-58, -40) * s, 9 * s, 4 * s, sparkle_col)
		_draw_star(c + Vector2(58, 28) * s, 8 * s, 3.5 * s, sparkle_col)

	func _draw_mundo(c: Vector2, s: float) -> void:
		# 0: cielo
		var sky_rect := PackedVector2Array([
			c + Vector2(-94, -72) * s,
			c + Vector2(94, -72) * s,
			c + Vector2(94, 72) * s,
			c + Vector2(-94, 72) * s,
		])
		_draw_poly_part(sky_rect, _part_color(0, Color(0.32, 0.54, 0.92, 1.0)), 2.2)
		# 5: luna
		_draw_circle_part(c + Vector2(60, -44) * s, 15 * s, _part_color(5, Color(1.0, 0.90, 0.36, 1.0)), 2.2)
		# 1: montaña
		var mtn := PackedVector2Array([
			c + Vector2(-94, 72) * s,
			c + Vector2(-36, -8) * s,
			c + Vector2(22, 24) * s,
			c + Vector2(64, -4) * s,
			c + Vector2(94, 72) * s,
		])
		_draw_poly_part(mtn, _part_color(1, Color(0.28, 0.72, 0.42, 1.0)), 2.2)
		# 2: castillo
		var castle_col := _part_color(2, Color(0.96, 0.90, 0.76, 1.0))
		_draw_poly_part(PackedVector2Array([
			c + Vector2(-36, -4) * s,
			c + Vector2(36, -4) * s,
			c + Vector2(36, 62) * s,
			c + Vector2(-36, 62) * s,
		]), castle_col, 2.3)
		_draw_poly_part(PackedVector2Array([
			c + Vector2(-46, -24) * s,
			c + Vector2(-24, -24) * s,
			c + Vector2(-24, 62) * s,
			c + Vector2(-46, 62) * s,
		]), castle_col, 2.3)
		_draw_poly_part(PackedVector2Array([
			c + Vector2(24, -24) * s,
			c + Vector2(46, -24) * s,
			c + Vector2(46, 62) * s,
			c + Vector2(24, 62) * s,
		]), castle_col, 2.3)
		# 3: tejados
		var roof_col := _part_color(3, Color(0.92, 0.30, 0.44, 1.0))
		_draw_poly_part(PackedVector2Array([
			c + Vector2(-49, -24) * s,
			c + Vector2(-35, -52) * s,
			c + Vector2(-21, -24) * s,
		]), roof_col, 2.2)
		_draw_poly_part(PackedVector2Array([
			c + Vector2(21, -24) * s,
			c + Vector2(35, -52) * s,
			c + Vector2(49, -24) * s,
		]), roof_col, 2.2)
		_draw_poly_part(PackedVector2Array([
			c + Vector2(-16, -4) * s,
			c + Vector2(0, -34) * s,
			c + Vector2(16, -4) * s,
		]), roof_col, 2.2)
		# 4: ventanas + puerta
		var win_col := _part_color(4, Color(1.0, 0.78, 0.24, 1.0))
		_draw_circle_part(c + Vector2(-35, 6) * s, 5.5 * s, win_col, 1.8)
		_draw_circle_part(c + Vector2(35, 6) * s, 5.5 * s, win_col, 1.8)
		_draw_poly_part(PackedVector2Array([
			c + Vector2(-10, 32) * s,
			c + Vector2(10, 32) * s,
			c + Vector2(10, 62) * s,
			c + Vector2(-10, 62) * s,
		]), win_col, 2.0)


func _ready() -> void:
	anchor_left = 0.52
	anchor_top = 0.04
	anchor_right = 0.98
	anchor_bottom = 0.96
	mouse_filter = Control.MOUSE_FILTER_PASS
	_ensure_ui()


func _make_card_style(bg: Color = CARD_BG, radius: int = 20, pad_x: int = 12, pad_y: int = 8) -> StyleBoxFlat:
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
	_root_vbox.name = "ColorearRootVBox"
	_root_vbox.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root_vbox.mouse_filter = Control.MOUSE_FILTER_PASS
	_root_vbox.add_theme_constant_override("separation", 8)
	add_child(_root_vbox)

	# Linha topo: voltar + 5 chips
	var top_bar := HBoxContainer.new()
	top_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_bar.add_theme_constant_override("separation", 6)
	_root_vbox.add_child(top_bar)

	var back_btn := CartoonButton.new()
	back_btn.accent_color = Color(0.95, 0.50, 0.34, 1.0)
	back_btn.text = "⬅️"
	back_btn.custom_minimum_size = Vector2(52, 44)
	back_btn.add_theme_font_size_override("font_size", 18)
	back_btn.pressed.connect(func() -> void:
		back_to_exercises_requested.emit()
	)
	top_bar.add_child(back_btn)

	_chip_buttons.clear()
	for def in ART_DEFS:
		var aid := str(def["id"])
		var chip := CartoonButton.new()
		chip.accent_color = Color(0.46, 0.58, 0.96, 1.0)
		chip.text = str(def["em"])
		chip.custom_minimum_size = Vector2(0, 44)
		chip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		chip.add_theme_font_size_override("font_size", 17)
		chip.pressed.connect(select_art.bind(aid))
		top_bar.add_child(chip)
		_chip_buttons[aid] = chip

	# Cartão central com título + canvas vetorial
	var art_card := PanelContainer.new()
	art_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	art_card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	art_card.add_theme_stylebox_override("panel", _make_card_style(CARD_BG, 20, 12, 8))
	_root_vbox.add_child(art_card)

	var art_vbox := VBoxContainer.new()
	art_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	art_vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	art_vbox.add_theme_constant_override("separation", 4)
	art_card.add_child(art_vbox)

	_title_label = Label.new()
	_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title_label.add_theme_font_size_override("font_size", 17)
	_title_label.add_theme_color_override("font_color", DARK_OUTLINE)
	art_vbox.add_child(_title_label)

	_canvas = ArtCanvas.new()
	art_vbox.add_child(_canvas)

	# Cartão de pergunta
	var q_card := PanelContainer.new()
	q_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	q_card.add_theme_stylebox_override("panel", _make_card_style(SUB_CARD_BG, 18, 14, 10))
	_root_vbox.add_child(q_card)

	_question_label = Label.new()
	_question_label.text = "¡Responde para pintar!"
	_question_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_question_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_question_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_question_label.add_theme_font_size_override("font_size", 17)
	_question_label.add_theme_color_override("font_color", DARK_OUTLINE)
	q_card.add_child(_question_label)

	# Linha com 2 opções grandes
	var opts_row := HBoxContainer.new()
	opts_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	opts_row.add_theme_constant_override("separation", 10)
	_root_vbox.add_child(opts_row)

	_option_buttons.clear()
	var opt_colors := [Color(0.24, 0.72, 0.56, 1.0), Color(0.56, 0.44, 0.96, 1.0)]
	for i in range(2):
		var obtn := CartoonButton.new()
		obtn.accent_color = opt_colors[i]
		obtn.text = "..."
		obtn.custom_minimum_size = Vector2(0, 56)
		obtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		obtn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		obtn.clip_text = false
		obtn.add_theme_font_size_override("font_size", 17)
		obtn.pressed.connect(_on_option_pressed.bind(i))
		opts_row.add_child(obtn)
		_option_buttons.append(obtn)


func _find_art_def(art_id: String) -> Dictionary:
	for def in ART_DEFS:
		if str(def["id"]) == art_id:
			return def
	return ART_DEFS[0]


func _refresh_chips() -> void:
	for def in ART_DEFS:
		var aid := str(def["id"])
		var btn: CartoonButton = _chip_buttons.get(aid, null)
		if btn == null:
			continue
		var done := _store != null and _store.has_colored_art(aid)
		btn.text = ("✅" + str(def["em"])) if done else str(def["em"])
		if aid == _art_id:
			btn.accent_color = Color(0.98, 0.74, 0.20, 1.0)
		elif done:
			btn.accent_color = Color(0.26, 0.78, 0.48, 1.0)
		else:
			btn.accent_color = Color(0.46, 0.58, 0.96, 1.0)


func _refresh_art_header() -> void:
	var def := _find_art_def(_art_id)
	if _title_label != null:
		_title_label.text = "%s %s · %d/%d" % [str(def["em"]), str(def["name"]), _painted_count, TOTAL_PARTS]
	if _canvas != null:
		_canvas.set_art_state(_art_id, _painted_count)


func _rebuild_queue() -> void:
	_queue.clear()
	_q_idx = 0
	if _bank == null:
		return
	_queue = _bank.build_srs_queue(_store, 24)
	if _queue.is_empty():
		_queue = _bank.get_all_items()


func _present_next_question() -> void:
	if _bank == null:
		_current_q = {}
		if _question_label != null:
			_question_label.text = "Sin preguntas disponibles."
		for btn in _option_buttons:
			btn.text = "-"
			btn.disabled = true
		return

	if _q_idx >= _queue.size():
		_rebuild_queue()
	if _queue.is_empty():
		_current_q = {}
		return

	_current_q = _queue[_q_idx]
	_q_idx += 1

	if _question_label != null:
		_question_label.text = str(_current_q.get("q", ""))

	var opts := _bank.get_two_card_options(_current_q)
	for i in range(mini(_option_buttons.size(), opts.size())):
		_option_buttons[i].text = opts[i]
		_option_buttons[i].disabled = false


func open_colorear(bank: ExerciseBank, store: ProgressStore) -> void:
	_ensure_ui()
	_bank = bank
	_store = store
	_rebuild_queue()

	var initial_id := "coello"
	if _store != null:
		for def in ART_DEFS:
			var aid := str(def["id"])
			if not _store.has_colored_art(aid):
				initial_id = aid
				break

	select_art(initial_id)


func select_art(art_id: String) -> void:
	_ensure_ui()
	var valid := false
	for def in ART_DEFS:
		if str(def["id"]) == art_id:
			valid = true
			break
	_art_id = art_id if valid else "coello"
	_painted_count = 0
	_art_completed = false
	_refresh_chips()
	_refresh_art_header()
	_present_next_question()


func get_current_art_id() -> String:
	return _art_id


func get_painted_count() -> int:
	return _painted_count


func get_total_parts() -> int:
	return TOTAL_PARTS


func get_current_question() -> Dictionary:
	return _current_q.duplicate(true)


func _on_option_pressed(idx: int) -> void:
	if idx < 0 or idx >= _option_buttons.size():
		return
	submit_answer(_option_buttons[idx].text)


func submit_answer(given: String) -> bool:
	if _bank == null or _current_q.is_empty() or _art_completed:
		return false

	var correct := _bank.check_answer(_current_q, given)
	if correct:
		_painted_count += 1
		_refresh_art_header()
		if has_node("/root/AudioManager"):
			get_node("/root/AudioManager").call("play_sfx_wav", "star_chime")

		if _painted_count >= TOTAL_PARTS:
			_art_completed = true
			if _store != null:
				_store.mark_colored_done(_art_id)
				_store.add_rewards(1, 15)
			_refresh_chips()
			for btn in _option_buttons:
				btn.disabled = true
			if _question_label != null:
				_question_label.text = "🎉 ¡Dibujo completado! Elige otro arriba 🎨"
			rewards_earned.emit(1, 15)
			feedback_message.emit("🎨 ¡Dibujo completado! +15 🪙")
		else:
			feedback_message.emit("🎨 ¡Parte %d/6 pintada!" % _painted_count)
			_present_next_question()
		return true

	if has_node("/root/AudioManager"):
		get_node("/root/AudioManager").call("play_sfx_wav", "meow_soft")
	feedback_message.emit("¡Casi! Intenta con otra pregunta 💪")
	_present_next_question()
	return false
