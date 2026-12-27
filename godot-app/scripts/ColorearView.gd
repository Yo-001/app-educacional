class_name ColorearView
extends Control

signal rewards_earned(stars_delta: int, coins_delta: int)
signal feedback_message(text: String)
signal back_to_exercises_requested

const TOTAL_PARTS := 6
const UNPAINTED_COLOR := Color(0.86, 0.86, 0.90, 1.0)
const SILHOUETTE_COLOR := Color(0.18, 0.20, 0.28, 1.0)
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
	{"id": "gato", "em": "🐱", "name": "Gatito"},
	{"id": "estrela", "em": "⭐", "name": "Estrella"},
	{"id": "bolboreta", "em": "🦋", "name": "Mariposa"},
]

const CO_MODES: Array[Array] = [
	["pintar", "🎨 Pintar"],
	["revelar", "🌈 Revelar"],
	["descubrir", "🫣 Descubrir"],
	["sombra", "🌑 ¿Qué es?"],
]

var _bank: ExerciseBank
var _store: ProgressStore
var _queue: Array[Dictionary] = []
var _q_idx: int = 0
var _current_q: Dictionary = {}
var _art_id: String = "coello"
var _mode: String = "pintar"
var _painted_count: int = 0
var _art_completed: bool = false
var _album_open: bool = false
var _cover_order: Array[int] = [0, 1, 2, 3, 4, 5]

var _root_vbox: VBoxContainer
var _chip_buttons: Dictionary = {}
var _mode_buttons: Dictionary = {}
var _album_button: CartoonButton
var _title_label: Label
var _canvas: ArtCanvas
var _album_panel: GridContainer
var _q_card: PanelContainer
var _question_label: Label
var _opts_grid: GridContainer
var _option_buttons: Array[CartoonButton] = []


class ArtCanvas extends Control:
	var art_id: String = "coello"
	var painted_count: int = 0
	var mode: String = "pintar"
	var cover_order: Array[int] = [0, 1, 2, 3, 4, 5]
	var sombra_revealed: bool = false

	func _init() -> void:
		custom_minimum_size = Vector2(210, 150)
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		size_flags_vertical = Control.SIZE_EXPAND_FILL
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func set_art_state(p_art_id: String, p_painted: int, p_mode: String = "pintar", p_cover_order: Array[int] = [0, 1, 2, 3, 4, 5], p_sombra_revealed: bool = false) -> void:
		art_id = p_art_id
		painted_count = clampi(p_painted, 0, TOTAL_PARTS)
		mode = p_mode
		cover_order = p_cover_order.duplicate()
		sombra_revealed = p_sombra_revealed
		queue_redraw()

	func _part_color(idx: int, vivid: Color) -> Color:
		if mode == "descubrir":
			return vivid
		if mode == "sombra":
			return vivid if sombra_revealed else SILHOUETTE_COLOR
		if mode == "revelar":
			return vivid if idx < painted_count else SILHOUETTE_COLOR
		return vivid if idx < painted_count else UNPAINTED_COLOR

	func _stroke_color(idx: int) -> Color:
		if mode == "sombra" and not sombra_revealed:
			return SILHOUETTE_COLOR
		if mode == "revelar" and idx >= painted_count:
			return SILHOUETTE_COLOR
		return OUTLINE_COLOR

	func _draw_poly_part(pts: PackedVector2Array, fill: Color, line_w: float = 2.5, stroke_col: Color = OUTLINE_COLOR) -> void:
		draw_colored_polygon(pts, fill)
		var closed := PackedVector2Array(pts)
		closed.append(pts[0])
		draw_polyline(closed, stroke_col, line_w, true)

	func _draw_circle_part(center: Vector2, radius: float, fill: Color, line_w: float = 2.5, stroke_col: Color = OUTLINE_COLOR) -> void:
		draw_circle(center, radius, fill)
		draw_arc(center, radius, 0.0, TAU, 36, stroke_col, line_w, true)

	func _draw_ellipse_part(center: Vector2, rx: float, ry: float, fill: Color, line_w: float = 2.5, rot: float = 0.0, stroke_col: Color = OUTLINE_COLOR) -> void:
		var pts := PackedVector2Array()
		var cos_r := cos(rot)
		var sin_r := sin(rot)
		for i in range(28):
			var a := TAU * float(i) / 28.0
			var lx := cos(a) * rx
			var ly := sin(a) * ry
			pts.append(center + Vector2(lx * cos_r - ly * sin_r, lx * sin_r + ly * cos_r))
		_draw_poly_part(pts, fill, line_w, stroke_col)

	func _draw_star(center: Vector2, outer_r: float, inner_r: float, fill: Color, line_w: float = 2.0, stroke_col: Color = OUTLINE_COLOR) -> void:
		var pts := PackedVector2Array()
		for i in range(10):
			var a := -PI * 0.5 + float(i) * PI / 5.0
			var r := outer_r if (i % 2 == 0) else inner_r
			pts.append(center + Vector2(cos(a) * r, sin(a) * r))
		_draw_poly_part(pts, fill, line_w, stroke_col)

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
			"gato":
				_draw_gato(c, s)
			"estrela":
				_draw_estrela(c, s)
			"bolboreta":
				_draw_bolboreta(c, s)
			_:
				_draw_coello(c, s)

		if mode == "descubrir":
			_draw_descubrir_tiles()

	func _draw_descubrir_tiles() -> void:
		var cols := 3
		var rows := 2
		var tile_w := size.x / float(cols)
		var tile_h := size.y / float(rows)
		for step in range(painted_count, TOTAL_PARTS):
			var tile_idx: int = cover_order[step] if step < cover_order.size() else step
			var r: int = tile_idx / cols
			var col: int = tile_idx % cols
			var rect := Rect2(Vector2(float(col) * tile_w + 2.0, float(r) * tile_h + 2.0), Vector2(maxf(4.0, tile_w - 4.0), maxf(4.0, tile_h - 4.0)))
			draw_rect(rect, Color(0.28, 0.24, 0.44, 0.96), true)
			draw_rect(rect, Color(0.98, 0.80, 0.26, 0.9), false, 2.0)

	func _draw_coello(c: Vector2, s: float) -> void:
		var ear_col := _part_color(0, Color(0.98, 0.84, 0.90, 1.0))
		_draw_ellipse_part(c + Vector2(-18, -46) * s, 11 * s, 26 * s, ear_col, 2.4, -0.15, _stroke_color(0))
		_draw_ellipse_part(c + Vector2(18, -46) * s, 11 * s, 26 * s, ear_col, 2.4, 0.15, _stroke_color(0))
		_draw_ellipse_part(c + Vector2(0, 34) * s, 30 * s, 34 * s, _part_color(2, Color(0.96, 0.95, 0.98, 1.0)), 2.5, 0.0, _stroke_color(2))
		_draw_circle_part(c + Vector2(0, -12) * s, 27 * s, _part_color(1, Color(1.0, 0.97, 0.99, 1.0)), 2.5, _stroke_color(1))
		var cheek_col := _part_color(3, Color(1.0, 0.58, 0.72, 1.0))
		_draw_circle_part(c + Vector2(-14, -7) * s, 6 * s, cheek_col, 1.8, _stroke_color(3))
		_draw_circle_part(c + Vector2(14, -7) * s, 6 * s, cheek_col, 1.8, _stroke_color(3))
		_draw_circle_part(c + Vector2(0, -11) * s, 3.5 * s, cheek_col, 1.5, _stroke_color(3))
		if mode != "sombra" or sombra_revealed:
			draw_circle(c + Vector2(-9, -17) * s, 2.6 * s, OUTLINE_COLOR)
			draw_circle(c + Vector2(9, -17) * s, 2.6 * s, OUTLINE_COLOR)
		var carrot := PackedVector2Array([
			c + Vector2(24, 16) * s,
			c + Vector2(46, 10) * s,
			c + Vector2(36, 56) * s,
		])
		_draw_poly_part(carrot, _part_color(4, Color(1.0, 0.56, 0.16, 1.0)), 2.3, _stroke_color(4))
		var leaf_col := _part_color(5, Color(0.24, 0.78, 0.36, 1.0))
		_draw_ellipse_part(c + Vector2(31, 6) * s, 6 * s, 11 * s, leaf_col, 2.0, -0.4, _stroke_color(5))
		_draw_ellipse_part(c + Vector2(40, 6) * s, 6 * s, 11 * s, leaf_col, 2.0, 0.35, _stroke_color(5))

	func _draw_unicornio(c: Vector2, s: float) -> void:
		var tail := PackedVector2Array([
			c + Vector2(-34, 24) * s,
			c + Vector2(-62, 14) * s,
			c + Vector2(-58, 44) * s,
			c + Vector2(-34, 42) * s,
		])
		_draw_poly_part(tail, _part_color(4, Color(0.70, 0.44, 0.98, 1.0)), 2.3, _stroke_color(4))
		_draw_ellipse_part(c + Vector2(-8, 28) * s, 36 * s, 24 * s, _part_color(0, Color(0.99, 0.96, 1.0, 1.0)), 2.5, 0.0, _stroke_color(0))
		var mane := PackedVector2Array([
			c + Vector2(-2, -32) * s,
			c + Vector2(-20, -18) * s,
			c + Vector2(-18, 12) * s,
			c + Vector2(4, 4) * s,
		])
		_draw_poly_part(mane, _part_color(3, Color(1.0, 0.44, 0.76, 1.0)), 2.3, _stroke_color(3))
		_draw_ellipse_part(c + Vector2(24, -14) * s, 24 * s, 18 * s, _part_color(1, Color(1.0, 0.94, 0.98, 1.0)), 2.5, 0.2, _stroke_color(1))
		var horn := PackedVector2Array([
			c + Vector2(22, -30) * s,
			c + Vector2(36, -64) * s,
			c + Vector2(34, -26) * s,
		])
		_draw_poly_part(horn, _part_color(2, Color(1.0, 0.82, 0.20, 1.0)), 2.3, _stroke_color(2))
		if mode != "sombra" or sombra_revealed:
			draw_circle(c + Vector2(30, -16) * s, 2.7 * s, OUTLINE_COLOR)
		var star_col := _part_color(5, Color(0.28, 0.80, 0.98, 1.0))
		_draw_star(c + Vector2(-52, -36) * s, 11 * s, 5 * s, star_col, 2.0, _stroke_color(5))
		_draw_star(c + Vector2(64, -34) * s, 9 * s, 4 * s, star_col, 2.0, _stroke_color(5))

	func _draw_princesa(c: Vector2, s: float) -> void:
		_draw_ellipse_part(c + Vector2(0, -14) * s, 29 * s, 32 * s, _part_color(3, Color(0.46, 0.26, 0.14, 1.0)), 2.4, 0.0, _stroke_color(3))
		var skirt := PackedVector2Array([
			c + Vector2(-18, 18) * s,
			c + Vector2(18, 18) * s,
			c + Vector2(48, 68) * s,
			c + Vector2(-48, 68) * s,
		])
		_draw_poly_part(skirt, _part_color(0, Color(0.96, 0.42, 0.72, 1.0)), 2.5, _stroke_color(0))
		var bodice := PackedVector2Array([
			c + Vector2(-16, -2) * s,
			c + Vector2(16, -2) * s,
			c + Vector2(18, 20) * s,
			c + Vector2(-18, 20) * s,
		])
		_draw_poly_part(bodice, _part_color(1, Color(0.68, 0.46, 0.98, 1.0)), 2.4, _stroke_color(1))
		_draw_circle_part(c + Vector2(0, -20) * s, 20 * s, _part_color(2, Color(1.0, 0.87, 0.76, 1.0)), 2.4, _stroke_color(2))
		var crown := PackedVector2Array([
			c + Vector2(-14, -38) * s,
			c + Vector2(-16, -58) * s,
			c + Vector2(-6, -46) * s,
			c + Vector2(0, -62) * s,
			c + Vector2(6, -46) * s,
			c + Vector2(16, -58) * s,
			c + Vector2(14, -38) * s,
		])
		_draw_poly_part(crown, _part_color(4, Color(1.0, 0.80, 0.16, 1.0)), 2.2, _stroke_color(4))
		var cheek := _part_color(5, Color(1.0, 0.52, 0.62, 1.0))
		_draw_circle_part(c + Vector2(-10, -16) * s, 4.2 * s, cheek, 1.4, _stroke_color(5))
		_draw_circle_part(c + Vector2(10, -16) * s, 4.2 * s, cheek, 1.4, _stroke_color(5))
		if mode != "sombra" or sombra_revealed:
			draw_circle(c + Vector2(-7, -23) * s, 2.2 * s, OUTLINE_COLOR)
			draw_circle(c + Vector2(7, -23) * s, 2.2 * s, OUTLINE_COLOR)

	func _draw_fada(c: Vector2, s: float) -> void:
		var wing_col := _part_color(0, Color(0.56, 0.88, 1.0, 0.95))
		_draw_ellipse_part(c + Vector2(-34, -2) * s, 26 * s, 16 * s, wing_col, 2.2, -0.35, _stroke_color(0))
		_draw_ellipse_part(c + Vector2(34, -2) * s, 26 * s, 16 * s, wing_col, 2.2, 0.35, _stroke_color(0))
		_draw_ellipse_part(c + Vector2(-26, 20) * s, 18 * s, 12 * s, wing_col, 2.2, 0.3, _stroke_color(0))
		_draw_ellipse_part(c + Vector2(26, 20) * s, 18 * s, 12 * s, wing_col, 2.2, -0.3, _stroke_color(0))
		_draw_circle_part(c + Vector2(0, -24) * s, 23 * s, _part_color(3, Color(0.98, 0.72, 0.24, 1.0)), 2.3, _stroke_color(3))
		var dress := PackedVector2Array([
			c + Vector2(-13, -4) * s,
			c + Vector2(13, -4) * s,
			c + Vector2(30, 56) * s,
			c + Vector2(-30, 56) * s,
		])
		_draw_poly_part(dress, _part_color(1, Color(0.32, 0.86, 0.62, 1.0)), 2.4, _stroke_color(1))
		_draw_circle_part(c + Vector2(0, -22) * s, 17 * s, _part_color(2, Color(1.0, 0.88, 0.78, 1.0)), 2.3, _stroke_color(2))
		if mode != "sombra" or sombra_revealed:
			draw_circle(c + Vector2(-6, -24) * s, 2.1 * s, OUTLINE_COLOR)
			draw_circle(c + Vector2(6, -24) * s, 2.1 * s, OUTLINE_COLOR)
		var wand_col := _part_color(4, Color(0.76, 0.44, 0.96, 1.0))
		draw_line(c + Vector2(18, 16) * s, c + Vector2(54, -22) * s, _stroke_color(4), 5.0)
		draw_line(c + Vector2(18, 16) * s, c + Vector2(54, -22) * s, wand_col, 3.0)
		_draw_star(c + Vector2(56, -24) * s, 11 * s, 5 * s, _part_color(4, Color(1.0, 0.84, 0.20, 1.0)), 2.0, _stroke_color(4))
		var sparkle_col := _part_color(5, Color(1.0, 0.56, 0.84, 1.0))
		_draw_star(c + Vector2(-58, -40) * s, 9 * s, 4 * s, sparkle_col, 2.0, _stroke_color(5))
		_draw_star(c + Vector2(58, 28) * s, 8 * s, 3.5 * s, sparkle_col, 2.0, _stroke_color(5))

	func _draw_mundo(c: Vector2, s: float) -> void:
		var sky_rect := PackedVector2Array([
			c + Vector2(-94, -72) * s,
			c + Vector2(94, -72) * s,
			c + Vector2(94, 72) * s,
			c + Vector2(-94, 72) * s,
		])
		_draw_poly_part(sky_rect, _part_color(0, Color(0.32, 0.54, 0.92, 1.0)), 2.2, _stroke_color(0))
		_draw_circle_part(c + Vector2(60, -44) * s, 15 * s, _part_color(5, Color(1.0, 0.90, 0.36, 1.0)), 2.2, _stroke_color(5))
		var mtn := PackedVector2Array([
			c + Vector2(-94, 72) * s,
			c + Vector2(-36, -8) * s,
			c + Vector2(22, 24) * s,
			c + Vector2(64, -4) * s,
			c + Vector2(94, 72) * s,
		])
		_draw_poly_part(mtn, _part_color(1, Color(0.28, 0.72, 0.42, 1.0)), 2.2, _stroke_color(1))
		var castle_col := _part_color(2, Color(0.96, 0.90, 0.76, 1.0))
		_draw_poly_part(PackedVector2Array([
			c + Vector2(-36, -4) * s, c + Vector2(36, -4) * s,
			c + Vector2(36, 62) * s, c + Vector2(-36, 62) * s,
		]), castle_col, 2.3, _stroke_color(2))
		_draw_poly_part(PackedVector2Array([
			c + Vector2(-46, -24) * s, c + Vector2(-24, -24) * s,
			c + Vector2(-24, 62) * s, c + Vector2(-46, 62) * s,
		]), castle_col, 2.3, _stroke_color(2))
		_draw_poly_part(PackedVector2Array([
			c + Vector2(24, -24) * s, c + Vector2(46, -24) * s,
			c + Vector2(46, 62) * s, c + Vector2(24, 62) * s,
		]), castle_col, 2.3, _stroke_color(2))
		var roof_col := _part_color(3, Color(0.92, 0.30, 0.44, 1.0))
		_draw_poly_part(PackedVector2Array([
			c + Vector2(-49, -24) * s, c + Vector2(-35, -52) * s, c + Vector2(-21, -24) * s,
		]), roof_col, 2.2, _stroke_color(3))
		_draw_poly_part(PackedVector2Array([
			c + Vector2(21, -24) * s, c + Vector2(35, -52) * s, c + Vector2(49, -24) * s,
		]), roof_col, 2.2, _stroke_color(3))
		_draw_poly_part(PackedVector2Array([
			c + Vector2(-16, -4) * s, c + Vector2(0, -34) * s, c + Vector2(16, -4) * s,
		]), roof_col, 2.2, _stroke_color(3))
		var win_col := _part_color(4, Color(1.0, 0.78, 0.24, 1.0))
		_draw_circle_part(c + Vector2(-35, 6) * s, 5.5 * s, win_col, 1.8, _stroke_color(4))
		_draw_circle_part(c + Vector2(35, 6) * s, 5.5 * s, win_col, 1.8, _stroke_color(4))
		_draw_poly_part(PackedVector2Array([
			c + Vector2(-10, 32) * s, c + Vector2(10, 32) * s,
			c + Vector2(10, 62) * s, c + Vector2(-10, 62) * s,
		]), win_col, 2.0, _stroke_color(4))

	func _draw_gato(c: Vector2, s: float) -> void:
		# 0: orejas
		var ear_col := _part_color(0, Color(0.97, 0.70, 0.40, 1.0))
		_draw_poly_part(PackedVector2Array([c + Vector2(-30, -32) * s, c + Vector2(-42, -62) * s, c + Vector2(-8, -44) * s]), ear_col, 2.4, _stroke_color(0))
		_draw_poly_part(PackedVector2Array([c + Vector2(30, -32) * s, c + Vector2(42, -62) * s, c + Vector2(8, -44) * s]), ear_col, 2.4, _stroke_color(0))
		# 4: cola
		var tail := PackedVector2Array([
			c + Vector2(32, 36) * s, c + Vector2(64, 16) * s,
			c + Vector2(68, 30) * s, c + Vector2(34, 52) * s,
		])
		_draw_poly_part(tail, _part_color(4, Color(0.91, 0.58, 0.25, 1.0)), 2.3, _stroke_color(4))
		# 2: cuerpo
		_draw_ellipse_part(c + Vector2(0, 34) * s, 34 * s, 28 * s, _part_color(2, Color(0.97, 0.70, 0.40, 1.0)), 2.5, 0.0, _stroke_color(2))
		# 1: cabeza
		_draw_ellipse_part(c + Vector2(0, -14) * s, 36 * s, 30 * s, _part_color(1, Color(0.98, 0.78, 0.52, 1.0)), 2.5, 0.0, _stroke_color(1))
		# 3: barriga + mejillas
		_draw_ellipse_part(c + Vector2(0, 38) * s, 18 * s, 16 * s, _part_color(3, Color(1.0, 0.90, 0.76, 1.0)), 2.0, 0.0, _stroke_color(3))
		var cheek := _part_color(3, Color(1.0, 0.64, 0.72, 1.0))
		_draw_circle_part(c + Vector2(-20, -6) * s, 6 * s, cheek, 1.6, _stroke_color(3))
		_draw_circle_part(c + Vector2(20, -6) * s, 6 * s, cheek, 1.6, _stroke_color(3))
		# 5: nariz + collar
		_draw_circle_part(c + Vector2(0, -10) * s, 4 * s, _part_color(5, Color(0.94, 0.48, 0.52, 1.0)), 1.6, _stroke_color(5))
		_draw_poly_part(PackedVector2Array([
			c + Vector2(-20, 12) * s, c + Vector2(20, 12) * s,
			c + Vector2(18, 20) * s, c + Vector2(-18, 20) * s,
		]), _part_color(5, Color(0.28, 0.68, 0.96, 1.0)), 2.0, _stroke_color(5))
		if mode != "sombra" or sombra_revealed:
			draw_circle(c + Vector2(-12, -18) * s, 3.0 * s, OUTLINE_COLOR)
			draw_circle(c + Vector2(12, -18) * s, 3.0 * s, OUTLINE_COLOR)

	func _draw_estrela(c: Vector2, s: float) -> void:
		# 0: aura exterior / rayos
		_draw_star(c, 66 * s, 34 * s, _part_color(0, Color(1.0, 0.92, 0.52, 1.0)), 2.4, _stroke_color(0))
		# 1: cuerpo estrella principal
		_draw_star(c, 52 * s, 24 * s, _part_color(1, Color(1.0, 0.80, 0.22, 1.0)), 2.5, _stroke_color(1))
		# 2: mejillas
		var cheek := _part_color(2, Color(1.0, 0.54, 0.66, 1.0))
		_draw_circle_part(c + Vector2(-14, 4) * s, 5.5 * s, cheek, 1.6, _stroke_color(2))
		_draw_circle_part(c + Vector2(14, 4) * s, 5.5 * s, cheek, 1.6, _stroke_color(2))
		# 3: estrellitas pequeñas izquierda
		_draw_star(c + Vector2(-62, -36) * s, 14 * s, 6 * s, _part_color(3, Color(0.42, 0.78, 1.0, 1.0)), 2.0, _stroke_color(3))
		# 4: estrellita derecha
		_draw_star(c + Vector2(62, -32) * s, 13 * s, 5.5 * s, _part_color(4, Color(0.98, 0.54, 0.82, 1.0)), 2.0, _stroke_color(4))
		# 5: nube abajo
		var cloud := _part_color(5, Color(0.94, 0.97, 1.0, 1.0))
		_draw_ellipse_part(c + Vector2(-18, 54) * s, 22 * s, 13 * s, cloud, 2.0, 0.0, _stroke_color(5))
		_draw_ellipse_part(c + Vector2(14, 54) * s, 24 * s, 14 * s, cloud, 2.0, 0.0, _stroke_color(5))
		if mode != "sombra" or sombra_revealed:
			draw_circle(c + Vector2(-9, -6) * s, 2.8 * s, OUTLINE_COLOR)
			draw_circle(c + Vector2(9, -6) * s, 2.8 * s, OUTLINE_COLOR)

	func _draw_bolboreta(c: Vector2, s: float) -> void:
		# 0: alas superiores
		var top_wing := _part_color(0, Color(0.98, 0.48, 0.76, 1.0))
		_draw_ellipse_part(c + Vector2(-38, -18) * s, 32 * s, 24 * s, top_wing, 2.4, -0.35, _stroke_color(0))
		_draw_ellipse_part(c + Vector2(38, -18) * s, 32 * s, 24 * s, top_wing, 2.4, 0.35, _stroke_color(0))
		# 1: alas inferiores
		var bot_wing := _part_color(1, Color(0.56, 0.46, 0.98, 1.0))
		_draw_ellipse_part(c + Vector2(-30, 24) * s, 24 * s, 19 * s, bot_wing, 2.4, 0.35, _stroke_color(1))
		_draw_ellipse_part(c + Vector2(30, 24) * s, 24 * s, 19 * s, bot_wing, 2.4, -0.35, _stroke_color(1))
		# 3: lunares en alas
		var spot_col := _part_color(3, Color(1.0, 0.84, 0.24, 1.0))
		_draw_circle_part(c + Vector2(-42, -20) * s, 9 * s, spot_col, 1.8, _stroke_color(3))
		_draw_circle_part(c + Vector2(42, -20) * s, 9 * s, spot_col, 1.8, _stroke_color(3))
		# 4: lunares inferiores
		var bot_spot := _part_color(4, Color(0.32, 0.86, 0.96, 1.0))
		_draw_circle_part(c + Vector2(-30, 24) * s, 7 * s, bot_spot, 1.8, _stroke_color(4))
		_draw_circle_part(c + Vector2(30, 24) * s, 7 * s, bot_spot, 1.8, _stroke_color(4))
		# 2: cuerpo
		_draw_ellipse_part(c + Vector2(0, 6) * s, 10 * s, 38 * s, _part_color(2, Color(0.38, 0.26, 0.50, 1.0)), 2.4, 0.0, _stroke_color(2))
		# 5: cabeza + antenas
		_draw_circle_part(c + Vector2(0, -34) * s, 12 * s, _part_color(5, Color(0.98, 0.82, 0.62, 1.0)), 2.2, _stroke_color(5))
		draw_line(c + Vector2(-5, -44) * s, c + Vector2(-18, -62) * s, _stroke_color(5), 2.4)
		draw_line(c + Vector2(5, -44) * s, c + Vector2(18, -62) * s, _stroke_color(5), 2.4)
		_draw_circle_part(c + Vector2(-18, -62) * s, 4 * s, _part_color(5, Color(1.0, 0.80, 0.20, 1.0)), 1.6, _stroke_color(5))
		_draw_circle_part(c + Vector2(18, -62) * s, 4 * s, _part_color(5, Color(1.0, 0.80, 0.20, 1.0)), 1.6, _stroke_color(5))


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


func _compact_button_margins(btn: CartoonButton, pad_x: int = 4) -> void:
	for st_name in ["normal", "hover", "pressed", "disabled"]:
		var sb: Variant = btn.get_theme_stylebox(st_name)
		if sb is StyleBoxFlat:
			var cp := (sb as StyleBoxFlat).duplicate() as StyleBoxFlat
			cp.content_margin_left = pad_x
			cp.content_margin_right = pad_x
			btn.add_theme_stylebox_override(st_name, cp)


func _ensure_ui() -> void:
	if _root_vbox != null:
		return

	_root_vbox = VBoxContainer.new()
	_root_vbox.name = "ColorearRootVBox"
	_root_vbox.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root_vbox.mouse_filter = Control.MOUSE_FILTER_PASS
	_root_vbox.add_theme_constant_override("separation", 6)
	add_child(_root_vbox)

	# Linha 1: voltar + 8 chips de desenhos + botão Álbum
	var top_bar := HBoxContainer.new()
	top_bar.name = "ColorearTopBar"
	top_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_bar.add_theme_constant_override("separation", 3)
	_root_vbox.add_child(top_bar)

	var back_btn := CartoonButton.new()
	back_btn.accent_color = Color(0.95, 0.50, 0.34, 1.0)
	back_btn.text = "⬅️"
	back_btn.custom_minimum_size = Vector2(44, 38)
	back_btn.add_theme_font_size_override("font_size", 16)
	_compact_button_margins(back_btn, 4)
	back_btn.pressed.connect(func() -> void:
		back_to_exercises_requested.emit()
	)
	top_bar.add_child(back_btn)

	_chip_buttons.clear()
	for def in ART_DEFS:
		var aid := str(def["id"])
		var chip := CartoonButton.new()
		chip.name = "ArtChip_" + aid
		chip.accent_color = Color(0.46, 0.58, 0.96, 1.0)
		chip.text = str(def["em"])
		chip.custom_minimum_size = Vector2(0, 38)
		chip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		chip.clip_text = true
		chip.add_theme_font_size_override("font_size", 14)
		_compact_button_margins(chip, 2)
		chip.pressed.connect(func() -> void:
			_album_open = false
			select_art(aid)
		)
		top_bar.add_child(chip)
		_chip_buttons[aid] = chip

	_album_button = CartoonButton.new()
	_album_button.name = "AlbumButton"
	_album_button.accent_color = Color(0.76, 0.48, 0.92, 1.0)
	_album_button.text = "🖼️ Álbum"
	_album_button.custom_minimum_size = Vector2(82, 38)
	_album_button.clip_text = true
	_album_button.add_theme_font_size_override("font_size", 12)
	_compact_button_margins(_album_button, 6)
	_album_button.pressed.connect(toggle_album)
	top_bar.add_child(_album_button)

	# Linha 2: 4 modos
	var modes_bar := HBoxContainer.new()
	modes_bar.name = "ColorearModesBar"
	modes_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	modes_bar.add_theme_constant_override("separation", 4)
	_root_vbox.add_child(modes_bar)

	_mode_buttons.clear()
	for mdef in CO_MODES:
		var mid: String = mdef[0]
		var mlabel: String = mdef[1]
		var mbtn := CartoonButton.new()
		mbtn.name = "ModeBtn_" + mid
		mbtn.accent_color = Color(0.42, 0.38, 0.62, 1.0)
		mbtn.text = mlabel
		mbtn.custom_minimum_size = Vector2(0, 36)
		mbtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mbtn.clip_text = true
		mbtn.add_theme_font_size_override("font_size", 12)
		_compact_button_margins(mbtn, 4)
		mbtn.pressed.connect(set_mode.bind(mid))
		modes_bar.add_child(mbtn)
		_mode_buttons[mid] = mbtn

	# Cartão central com título + canvas vetorial OU grid do Álbum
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
	_title_label.add_theme_font_size_override("font_size", 16)
	_title_label.add_theme_color_override("font_color", DARK_OUTLINE)
	art_vbox.add_child(_title_label)

	_canvas = ArtCanvas.new()
	art_vbox.add_child(_canvas)

	_album_panel = GridContainer.new()
	_album_panel.name = "ColorearAlbumGrid"
	_album_panel.columns = 4
	_album_panel.visible = false
	_album_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_album_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_album_panel.add_theme_constant_override("h_separation", 6)
	_album_panel.add_theme_constant_override("v_separation", 6)
	art_vbox.add_child(_album_panel)

	# Cartão de pergunta
	_q_card = PanelContainer.new()
	_q_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_q_card.add_theme_stylebox_override("panel", _make_card_style(SUB_CARD_BG, 18, 12, 8))
	_root_vbox.add_child(_q_card)

	_question_label = Label.new()
	_question_label.text = "¡Responde para pintar!"
	_question_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_question_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_question_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_question_label.add_theme_font_size_override("font_size", 16)
	_question_label.add_theme_color_override("font_color", DARK_OUTLINE)
	_q_card.add_child(_question_label)

	# Grid 2x2 de opções (suporta 2 opções ou 4 em ¿Qué es?)
	_opts_grid = GridContainer.new()
	_opts_grid.columns = 2
	_opts_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_opts_grid.add_theme_constant_override("h_separation", 8)
	_opts_grid.add_theme_constant_override("v_separation", 8)
	_root_vbox.add_child(_opts_grid)

	_option_buttons.clear()
	var opt_colors := [
		Color(0.24, 0.72, 0.56, 1.0),
		Color(0.56, 0.44, 0.96, 1.0),
		Color(0.96, 0.64, 0.18, 1.0),
		Color(0.18, 0.68, 0.88, 1.0),
	]
	for i in range(4):
		var obtn := CartoonButton.new()
		obtn.accent_color = opt_colors[i]
		obtn.text = "..."
		obtn.custom_minimum_size = Vector2(0, 50)
		obtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		obtn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		obtn.clip_text = false
		obtn.add_theme_font_size_override("font_size", 16)
		obtn.visible = (i < 2)
		obtn.pressed.connect(_on_option_pressed.bind(i))
		_opts_grid.add_child(obtn)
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

	for mdef in CO_MODES:
		var mid: String = mdef[0]
		var mbtn: CartoonButton = _mode_buttons.get(mid, null)
		if mbtn != null:
			mbtn.accent_color = Color(0.96, 0.54, 0.22, 1.0) if mid == _mode else Color(0.42, 0.38, 0.62, 1.0)

	if _album_button != null:
		var cnt := _store.get_colored_album().size() if _store != null else 0
		_album_button.text = "🎨 Pintar" if _album_open else ("🖼️ Álbum (%d/%d)" % [cnt, ART_DEFS.size()])
		_album_button.accent_color = Color(0.24, 0.74, 0.46, 1.0) if _album_open else Color(0.76, 0.48, 0.92, 1.0)


func _refresh_art_header() -> void:
	var def := _find_art_def(_art_id)
	if _title_label != null:
		if _album_open:
			var cnt := _store.get_colored_album().size() if _store != null else 0
			_title_label.text = "🖼️ Álbum de dibujos · %d / %d" % [cnt, ART_DEFS.size()]
		elif _mode == "sombra":
			_title_label.text = "🌑 ¿Qué dibujo se esconde?" if not _art_completed else "%s ¡Era %s!" % [str(def["em"]), str(def["name"])]
		elif _mode == "descubrir":
			_title_label.text = "🫣 Descubre · %d/%d" % [_painted_count, TOTAL_PARTS]
		else:
			_title_label.text = "%s %s · %d/%d" % [str(def["em"]), str(def["name"]), _painted_count, TOTAL_PARTS]
	if _canvas != null:
		_canvas.set_art_state(_art_id, _painted_count, _mode, _cover_order, _art_completed)


func _rebuild_album_grid() -> void:
	if _album_panel == null:
		return
	for ch in _album_panel.get_children():
		_album_panel.remove_child(ch)
		ch.queue_free()
	for def in ART_DEFS:
		var aid := str(def["id"])
		var done := _store != null and _store.has_colored_art(aid)
		var slot_btn := CartoonButton.new()
		slot_btn.accent_color = Color(0.24, 0.76, 0.48, 1.0) if done else Color(0.52, 0.48, 0.68, 1.0)
		slot_btn.text = "%s\n%s" % [str(def["em"]) if done else "❓", str(def["name"])]
		slot_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slot_btn.size_flags_vertical = Control.SIZE_EXPAND_FILL
		slot_btn.add_theme_font_size_override("font_size", 14)
		_compact_button_margins(slot_btn, 4)
		slot_btn.pressed.connect(func() -> void:
			_album_open = false
			_apply_album_visibility()
			select_art(aid)
		)
		_album_panel.add_child(slot_btn)


func _apply_album_visibility() -> void:
	if _canvas != null:
		_canvas.visible = not _album_open
	if _album_panel != null:
		_album_panel.visible = _album_open
	if _q_card != null:
		_q_card.visible = not _album_open
	if _opts_grid != null:
		_opts_grid.visible = not _album_open
	if _album_open:
		_rebuild_album_grid()
	_refresh_chips()
	_refresh_art_header()


func toggle_album() -> void:
	_ensure_ui()
	_album_open = not _album_open
	_apply_album_visibility()


func is_album_open() -> bool:
	return _album_open


func _rebuild_queue() -> void:
	_queue.clear()
	_q_idx = 0
	if _bank == null:
		return
	_queue = _bank.build_srs_queue(_store, 24)
	if _queue.is_empty():
		_queue = _bank.get_all_items()


func _present_next_question() -> void:
	if _mode == "sombra":
		_present_sombra_question()
		return

	for i in range(_option_buttons.size()):
		_option_buttons[i].visible = (i < 2)

	if _bank == null:
		_current_q = {}
		if _question_label != null:
			_question_label.text = "Sin preguntas disponibles."
		for i in range(2):
			_option_buttons[i].text = "-"
			_option_buttons[i].disabled = true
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
	for i in range(mini(2, opts.size())):
		_option_buttons[i].text = opts[i]
		_option_buttons[i].disabled = false


func _present_sombra_question() -> void:
	var target_def := _find_art_def(_art_id)
	var target_name := str(target_def["name"])
	var others: Array[String] = []
	for def in ART_DEFS:
		var nm := str(def["name"])
		if nm != target_name:
			others.append(nm)
	others.shuffle()
	var opts: Array[String] = [target_name, others[0], others[1], others[2]]
	opts.shuffle()
	_current_q = {"id": "sombra:" + _art_id, "q": "¿Qué dibujo se esconde?", "a": target_name, "opts": opts}
	if _question_label != null:
		_question_label.text = "🌑 ¿Qué dibujo se esconde?"
	for i in range(_option_buttons.size()):
		_option_buttons[i].visible = (i < opts.size())
		if i < opts.size():
			_option_buttons[i].text = opts[i]
			_option_buttons[i].disabled = false


func open_colorear(bank: ExerciseBank, store: ProgressStore) -> void:
	_ensure_ui()
	_bank = bank
	_store = store
	_album_open = false
	_rebuild_queue()

	var initial_id := "coello"
	if _store != null:
		for def in ART_DEFS:
			var aid := str(def["id"])
			if not _store.has_colored_art(aid):
				initial_id = aid
				break

	_apply_album_visibility()
	select_art(initial_id)


func set_mode(mode_id: String) -> void:
	_ensure_ui()
	var valid := false
	for mdef in CO_MODES:
		if str(mdef[0]) == mode_id:
			valid = true
			break
	_mode = mode_id if valid else "pintar"
	_album_open = false
	_apply_album_visibility()
	select_art(_art_id)


func get_mode() -> String:
	return _mode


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
	_cover_order = [0, 1, 2, 3, 4, 5]
	_cover_order.shuffle()
	_refresh_chips()
	_refresh_art_header()
	_present_next_question()


func get_art_defs() -> Array[Dictionary]:
	return ART_DEFS.duplicate(true)


func get_modes() -> Array[Array]:
	return CO_MODES.duplicate(true)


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
	if _current_q.is_empty() or _art_completed:
		return false

	if _mode == "sombra":
		var target_name := str(_current_q.get("a", ""))
		var ok_sombra := given.strip_edges().to_lower() == target_name.strip_edges().to_lower()
		if ok_sombra:
			_painted_count = TOTAL_PARTS
			_art_completed = true
			if _store != null:
				_store.mark_colored_done(_art_id)
				_store.add_rewards(0, 6)
			_refresh_chips()
			_refresh_art_header()
			for btn in _option_buttons:
				btn.disabled = true
			if _question_label != null:
				_question_label.text = "🎉 ¡Era %s! Elige otro dibujo arriba" % target_name
			if has_node("/root/AudioManager"):
				get_node("/root/AudioManager").call("play_sfx_wav", "star_chime")
			rewards_earned.emit(0, 6)
			feedback_message.emit("🌑 ¡Era %s! +6 🪙" % target_name)
			return true
		if has_node("/root/AudioManager"):
			get_node("/root/AudioManager").call("play_sfx_wav", "meow_soft")
		feedback_message.emit("¡Casi! Mira bien la silueta 👀")
		return false

	if _bank == null:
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
			feedback_message.emit("🎨 ¡Parte %d/6 %s!" % [_painted_count, "descubierta" if _mode == "descubrir" else "pintada"])
			_present_next_question()
		return true

	if has_node("/root/AudioManager"):
		get_node("/root/AudioManager").call("play_sfx_wav", "meow_soft")
	feedback_message.emit("¡Casi! Intenta con otra pregunta 💪")
	_present_next_question()
	return false
