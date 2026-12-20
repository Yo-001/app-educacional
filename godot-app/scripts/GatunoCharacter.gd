class_name GatunoCharacter
extends Control

enum State { IDLE, TALKING, CHEER, WAIT }

signal petted
signal state_changed(new_state: State)

const GATUNO_TEXTURE_PATH := "res://assets/cat/gatuno.png"

var _state: State = State.IDLE
var _shadow: Control
var _sprite: TextureRect
var _base_sprite_pos: Vector2 = Vector2.ZERO
var _time: float = 0.7
var _cheer_seq: int = 0
var _pet_tween: Tween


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
	mouse_filter = Control.MOUSE_FILTER_STOP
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


func _load_texture() -> void:
	if _sprite == null:
		return
	if ResourceLoader.exists(GATUNO_TEXTURE_PATH):
		var res := load(GATUNO_TEXTURE_PATH)
		if res is Texture2D:
			_sprite.texture = res
			_layout_sprite()
			return
	var img := Image.load_from_file(GATUNO_TEXTURE_PATH)
	if img != null and not img.is_empty():
		_sprite.texture = ImageTexture.create_from_image(img)
		_layout_sprite()
		return
	var bytes := FileAccess.get_file_as_bytes(GATUNO_TEXTURE_PATH)
	if bytes.size() > 0:
		var fallback := Image.new()
		if fallback.load_png_from_buffer(bytes) == OK:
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
		var shadow_w := clampf(w * 0.72, 40.0, size.x * 0.92)
		var shadow_h := maxf(shadow_w * 0.22, 14.0)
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


func trigger_cheer_delayed(delay_s: float = 0.15) -> void:
	_cheer_seq += 1
	var my_seq := _cheer_seq
	if not is_inside_tree():
		set_state(State.CHEER)
		return
	var timer := get_tree().create_timer(maxf(delay_s, 0.0))
	timer.timeout.connect(func() -> void:
		if is_instance_valid(self) and my_seq == _cheer_seq:
			set_state(State.CHEER)
	)


func _gui_input(event: InputEvent) -> void:
	var tapped := false
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		tapped = true
	elif event is InputEventScreenTouch and event.pressed:
		tapped = true

	if tapped:
		accept_event()
		_on_petted()


func _on_petted() -> void:
	if has_node("/root/AudioManager"):
		AudioManager.play_sfx_wav_if_quiet("meow_soft")
	petted.emit()
	_spawn_heart()
	if _sprite != null:
		_sprite.pivot_offset = Vector2(_sprite.size.x * 0.5, _sprite.size.y)
		if _pet_tween != null and _pet_tween.is_valid():
			_pet_tween.kill()
		_pet_tween = create_tween()
		_pet_tween.tween_property(_sprite, "scale", Vector2(1.10, 0.92), 0.08).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		_pet_tween.tween_property(_sprite, "scale", Vector2(0.97, 1.06), 0.10).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		_pet_tween.tween_property(_sprite, "scale", Vector2.ONE, 0.10)


func _spawn_heart() -> void:
	var heart := Label.new()
	heart.text = "♥"
	heart.mouse_filter = Control.MOUSE_FILTER_IGNORE
	heart.add_theme_font_size_override("font_size", 32)
	heart.add_theme_color_override("font_color", Color(1.0, 0.36, 0.56, 1.0))
	heart.add_theme_color_override("font_outline_color", Color(0.18, 0.08, 0.18, 1.0))
	heart.add_theme_constant_override("outline_size", 4)
	add_child(heart)

	var start_x := maxf(size.x * 0.5 - 14.0, 8.0)
	var sprite_h := _sprite.size.y if _sprite != null and _sprite.size.y > 0.0 else size.y
	var start_y := maxf(_base_sprite_pos.y + sprite_h * 0.12, 0.0)
	heart.position = Vector2(start_x, start_y)

	var tween := create_tween()
	tween.set_parallel(true)
	tween.tween_property(heart, "position:y", start_y - 58.0, 0.75).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(heart, "modulate:a", 0.0, 0.75).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	tween.finished.connect(heart.queue_free)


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
			var breath := sin(_time * 2.7)
			target_scale = Vector2(1.0 - breath * 0.012, 1.0 + breath * 0.018)
		State.WAIT:
			var tilt := sin(_time * 1.9)
			target_rot = tilt * 0.035
			target_scale = Vector2(1.0 - tilt * 0.008, 1.0 + tilt * 0.012)
		State.TALKING:
			var bob := sin(_time * 3.4)
			target_rot = bob * 0.025
			target_scale = Vector2(1.0 - bob * 0.010, 1.0 + bob * 0.016)
		State.CHEER:
			var hop := absf(sin(_time * 8.4))
			target_pos.y = _base_sprite_pos.y - hop * 22.0
			target_scale = Vector2(1.0 + (1.0 - hop) * 0.06, 1.0 + hop * 0.07)
			target_rot = sin(_time * 8.4) * 0.07
			target_shadow_scale = Vector2.ONE * (1.0 - hop * 0.25)
			target_shadow_alpha = 1.0 - hop * 0.40

	var blend := clampf(delta * 14.0, 0.0, 1.0)
	_sprite.position = _sprite.position.lerp(target_pos, blend)
	if _pet_tween == null or not _pet_tween.is_valid():
		_sprite.scale = _sprite.scale.lerp(target_scale, blend)
	_sprite.rotation = lerpf(_sprite.rotation, target_rot, blend)
	if _shadow != null:
		_shadow.scale = _shadow.scale.lerp(target_shadow_scale, blend)
		_shadow.modulate.a = lerpf(_shadow.modulate.a, target_shadow_alpha, blend)
