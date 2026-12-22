class_name MiaCharacter
extends Control

enum State { IDLE, TALKING, CHEER, WAIT }

signal state_changed(new_state: State)

const MIA_TEXTURE_PATH := "res://assets/mia/mia.webp"

var _state: State = State.IDLE
var _shadow: Control
var _sprite: TextureRect
var _base_sprite_pos: Vector2 = Vector2.ZERO
var _time: float = 0.0
var _smooth_mouth: float = 0.0


class _GroundShadow extends Control:
	func _draw() -> void:
		var w := size.x
		var h := size.y
		if w <= 1.0 or h <= 1.0:
			return
		draw_set_transform(Vector2(w * 0.5, h * 0.5), 0.0, Vector2(1.0, h / w))
		draw_circle(Vector2.ZERO, w * 0.5, Color(0.08, 0.04, 0.12, 0.18))
		draw_circle(Vector2.ZERO, w * 0.34, Color(0.08, 0.04, 0.12, 0.34))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ensure_shadow()
	_ensure_sprite()
	_load_texture()
	_layout_sprite()
	resized.connect(_layout_sprite)


func _ensure_shadow() -> void:
	if _shadow != null:
		return
	_shadow = get_node_or_null("Shadow") as Control
	if _shadow == null:
		_shadow = _GroundShadow.new()
		_shadow.name = "Shadow"
		add_child(_shadow)
	move_child(_shadow, 0)
	_shadow.mouse_filter = Control.MOUSE_FILTER_IGNORE


func _ensure_sprite() -> void:
	if _sprite != null:
		return
	_sprite = get_node_or_null("Sprite") as TextureRect
	if _sprite == null:
		_sprite = TextureRect.new()
		_sprite.name = "Sprite"
		add_child(_sprite)
	_sprite.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_sprite.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_sprite.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sprite.modulate = Color(1.0, 0.97, 0.93, 1.0)


func _load_texture() -> void:
	if _sprite == null:
		return
	if ResourceLoader.exists(MIA_TEXTURE_PATH):
		var res := load(MIA_TEXTURE_PATH)
		if res is Texture2D:
			_sprite.texture = res
			_layout_sprite()
			return
	var img := Image.load_from_file(MIA_TEXTURE_PATH)
	if img != null and not img.is_empty():
		_sprite.texture = ImageTexture.create_from_image(img)
		_layout_sprite()
		return
	var bytes := FileAccess.get_file_as_bytes(MIA_TEXTURE_PATH)
	if bytes.size() > 0:
		var fallback := Image.new()
		if fallback.load_webp_from_buffer(bytes) == OK:
			_sprite.texture = ImageTexture.create_from_image(fallback)
			_layout_sprite()


func _layout_sprite() -> void:
	if _sprite == null or size.x <= 1.0 or size.y <= 1.0:
		return
	var w := size.x
	var h := size.y
	if _sprite.texture != null:
		var tex_size := _sprite.texture.get_size()
		if tex_size.x > 0.0 and tex_size.y > 0.0:
			var fit := minf(size.x / tex_size.x, size.y / tex_size.y)
			w = tex_size.x * fit
			h = tex_size.y * fit
	_base_sprite_pos = Vector2((size.x - w) * 0.5, size.y - h)
	_sprite.position = _base_sprite_pos
	_sprite.size = Vector2(w, h)
	_sprite.pivot_offset = Vector2(w * 0.5, h)

	if _shadow != null:
		var shadow_w := clampf(w * 0.68, 44.0, size.x * 0.92)
		var shadow_h := maxf(shadow_w * 0.22, 16.0)
		_shadow.size = Vector2(shadow_w, shadow_h)
		_shadow.position = Vector2((size.x - shadow_w) * 0.5, size.y - shadow_h * 0.55)
		_shadow.pivot_offset = Vector2(shadow_w * 0.5, shadow_h * 0.5)
		_shadow.queue_redraw()


func set_state(new_state: State) -> void:
	if _state == new_state:
		return
	_state = new_state
	_time = 0.0
	state_changed.emit(_state)


func get_state() -> State:
	return _state


func _process(delta: float) -> void:
	if _sprite == null:
		return
	_time += delta

	var target_pos := _base_sprite_pos
	var target_scale := Vector2.ONE
	var target_rot := 0.0
	var target_shadow_scale := Vector2.ONE
	var target_shadow_alpha := 1.0

	match _state:
		State.IDLE:
			var breath := sin(_time * 2.3)
			target_scale = Vector2(1.0 - breath * 0.012, 1.0 + breath * 0.018)
		State.WAIT:
			var sway := sin(_time * 1.6)
			target_rot = sway * 0.02
			target_scale = Vector2(1.0 - sway * 0.008, 1.0 + sway * 0.012)
		State.TALKING:
			var level := 0
			if has_node("/root/AudioManager"):
				level = AudioManager.get_mouth_level()
			_smooth_mouth = lerpf(_smooth_mouth, float(level), clampf(delta * 18.0, 0.0, 1.0))
			var pulse := _smooth_mouth / 3.0
			target_scale = Vector2(1.0 - pulse * 0.018 + sin(_time * 9.0) * 0.006, 1.0 + pulse * 0.045 + sin(_time * 9.0) * 0.010)
			target_rot = sin(_time * 4.5) * 0.018 * (0.3 + pulse)
		State.CHEER:
			var hop := absf(sin(_time * 7.2))
			target_pos.y = _base_sprite_pos.y - hop * 22.0
			target_scale = Vector2(1.0 + (1.0 - hop) * 0.05, 1.0 + hop * 0.06)
			target_rot = sin(_time * 7.2) * 0.055
			target_shadow_scale = Vector2.ONE * (1.0 - hop * 0.25)
			target_shadow_alpha = 1.0 - hop * 0.40

	var blend := clampf(delta * 14.0, 0.0, 1.0)
	_sprite.position = _sprite.position.lerp(target_pos, blend)
	_sprite.scale = _sprite.scale.lerp(target_scale, blend)
	_sprite.rotation = lerpf(_sprite.rotation, target_rot, blend)
	if _shadow != null:
		_shadow.scale = _shadow.scale.lerp(target_shadow_scale, blend)
		_shadow.modulate.a = lerpf(_shadow.modulate.a, target_shadow_alpha, blend)
