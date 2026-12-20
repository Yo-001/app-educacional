class_name GatunoCharacter
extends Control

enum State { IDLE, TALKING, CHEER, WAIT }

signal petted
signal state_changed(new_state: State)

const GATUNO_TEXTURE_PATH := "res://assets/cat/gatuno.png"

var _state: State = State.IDLE
var _sprite: TextureRect
var _time: float = 0.7
var _cheer_seq: int = 0
var _pet_tween: Tween


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	_ensure_sprite()
	_load_texture()
	_update_sprite_pivot()
	resized.connect(_update_sprite_pivot)


func _ensure_sprite() -> void:
	if _sprite != null:
		return
	_sprite = get_node_or_null("Sprite") as TextureRect
	if _sprite == null:
		_sprite = TextureRect.new()
		_sprite.name = "Sprite"
		add_child(_sprite)
	_sprite.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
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
			return
	var img := Image.load_from_file(GATUNO_TEXTURE_PATH)
	if img != null and not img.is_empty():
		_sprite.texture = ImageTexture.create_from_image(img)
		return
	var bytes := FileAccess.get_file_as_bytes(GATUNO_TEXTURE_PATH)
	if bytes.size() > 0:
		var fallback := Image.new()
		if fallback.load_png_from_buffer(bytes) == OK:
			_sprite.texture = ImageTexture.create_from_image(fallback)


func _update_sprite_pivot() -> void:
	if _sprite != null:
		_sprite.pivot_offset = Vector2(size.x * 0.5, size.y * 0.9)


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
		_update_sprite_pivot()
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
	var start_y := maxf(size.y * 0.15, 0.0)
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
	_update_sprite_pivot()

	var target_pos := Vector2.ZERO
	var target_scale := Vector2.ONE
	var target_rot := 0.0

	match _state:
		State.IDLE:
			var breath := sin(_time * 2.7)
			target_pos.y = breath * 2.8
			target_scale = Vector2(1.0 + breath * 0.012, 1.0 - breath * 0.010)
		State.WAIT:
			var tilt := sin(_time * 1.9)
			target_pos.y = tilt * 2.0
			target_rot = tilt * 0.035
		State.TALKING:
			var bob := sin(_time * 3.4)
			target_pos.y = bob * 3.0
			target_rot = bob * 0.025
		State.CHEER:
			var hop := absf(sin(_time * 8.4))
			target_pos.y = -hop * 20.0
			target_scale = Vector2(1.0 + (1.0 - hop) * 0.07, 1.0 + hop * 0.08)
			target_rot = sin(_time * 8.4) * 0.07

	var blend := clampf(delta * 14.0, 0.0, 1.0)
	_sprite.position = _sprite.position.lerp(target_pos, blend)
	if _pet_tween == null or not _pet_tween.is_valid():
		_sprite.scale = _sprite.scale.lerp(target_scale, blend)
	_sprite.rotation = lerpf(_sprite.rotation, target_rot, blend)
