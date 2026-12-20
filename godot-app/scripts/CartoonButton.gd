class_name CartoonButton
extends Button

@export var accent_color: Color = Color(0.98, 0.76, 0.24, 1.0):
	set(value):
		accent_color = value
		if is_inside_tree():
			_apply_cartoon_styles()

const BORDER_COLOR := Color(0.14, 0.10, 0.22, 1.0)
const CORNER_RADIUS := 20

var _spring_tween: Tween
var _down_handled: bool = false


func _ready() -> void:
	_apply_cartoon_styles()
	_update_pivot()
	resized.connect(_update_pivot)
	button_down.connect(_on_button_down)
	pressed.connect(_on_pressed)


func _update_pivot() -> void:
	pivot_offset = size * 0.5


func _make_box(fill: Color, bottom_border: int, top_pad_extra: int = 0) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = BORDER_COLOR
	box.border_width_left = 4
	box.border_width_top = 4
	box.border_width_right = 4
	box.border_width_bottom = bottom_border
	box.corner_radius_top_left = CORNER_RADIUS
	box.corner_radius_top_right = CORNER_RADIUS
	box.corner_radius_bottom_left = CORNER_RADIUS
	box.corner_radius_bottom_right = CORNER_RADIUS
	box.content_margin_left = 18
	box.content_margin_right = 18
	box.content_margin_top = 10 + top_pad_extra
	box.content_margin_bottom = 12 - mini(top_pad_extra, 4)
	return box


func _apply_cartoon_styles() -> void:
	var normal_box := _make_box(accent_color, 7, 0)
	var hover_box := _make_box(accent_color.lightened(0.10), 7, 0)
	var pressed_box := _make_box(accent_color.darkened(0.12), 4, 3)
	var disabled_box := _make_box(accent_color.darkened(0.35), 5, 0)
	var focus_box := StyleBoxEmpty.new()

	add_theme_stylebox_override("normal", normal_box)
	add_theme_stylebox_override("hover", hover_box)
	add_theme_stylebox_override("pressed", pressed_box)
	add_theme_stylebox_override("disabled", disabled_box)
	add_theme_stylebox_override("focus", focus_box)

	add_theme_color_override("font_color", Color.WHITE)
	add_theme_color_override("font_hover_color", Color.WHITE)
	add_theme_color_override("font_pressed_color", Color(0.96, 0.96, 1.0, 1.0))
	add_theme_color_override("font_disabled_color", Color(0.85, 0.85, 0.9, 0.7))
	add_theme_color_override("font_outline_color", BORDER_COLOR)
	add_theme_constant_override("outline_size", 5)


func _on_button_down() -> void:
	_down_handled = true
	_trigger_pop()


func _on_pressed() -> void:
	if _down_handled:
		_down_handled = false
		return
	_trigger_pop()


func _trigger_pop() -> void:
	if has_node("/root/AudioManager"):
		AudioManager.play_sfx_wav("btn_pop")
	_update_pivot()
	if _spring_tween != null and _spring_tween.is_valid():
		_spring_tween.kill()
	scale = Vector2(0.92, 0.92)
	_spring_tween = create_tween()
	_spring_tween.tween_property(self, "scale", Vector2(1.06, 1.06), 0.09).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_spring_tween.tween_property(self, "scale", Vector2.ONE, 0.09).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
