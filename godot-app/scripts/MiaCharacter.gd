class_name MiaCharacter
extends Control

enum State { IDLE, TALKING, CHEER, WAIT }

signal state_changed(new_state: State)

const MIA_TEXTURE_PATH := "res://assets/mia/mia.webp"

var _state: State = State.IDLE
var _sprite: TextureRect
var _time: float = 0.0
var _smooth_mouth: float = 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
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
	if ResourceLoader.exists(MIA_TEXTURE_PATH):
		var res := load(MIA_TEXTURE_PATH)
		if res is Texture2D:
			_sprite.texture = res
			return
	var img := Image.load_from_file(MIA_TEXTURE_PATH)
	if img != null and not img.is_empty():
		_sprite.texture = ImageTexture.create_from_image(img)
		return
	var bytes := FileAccess.get_file_as_bytes(MIA_TEXTURE_PATH)
	if bytes.size() > 0:
		var fallback := Image.new()
		if fallback.load_webp_from_buffer(bytes) == OK:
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
			var breath := sin(_time * 2.3)
			target_pos.y = breath * 3.5
			target_scale = Vector2(1.0 - breath * 0.008, 1.0 + breath * 0.014)
		State.WAIT:
			var sway := sin(_time * 1.6)
			target_pos.y = sway * 2.0
			target_rot = sway * 0.02
			target_scale = Vector2(1.01, 1.01)
		State.TALKING:
			var level := 0
			if has_node("/root/AudioManager"):
				level = AudioManager.get_mouth_level()
			_smooth_mouth = lerpf(_smooth_mouth, float(level), clampf(delta * 18.0, 0.0, 1.0))
			var pulse := _smooth_mouth / 3.0
			target_pos.y = -pulse * 8.0 + sin(_time * 9.0) * (1.2 + pulse * 1.5)
			target_scale = Vector2(1.0 + pulse * 0.055, 1.0 + pulse * 0.045)
			target_rot = sin(_time * 4.5) * 0.018 * (0.3 + pulse)
		State.CHEER:
			var hop := absf(sin(_time * 7.2))
			target_pos.y = -hop * 22.0
			target_scale = Vector2(1.0 + (1.0 - hop) * 0.06, 1.0 + hop * 0.07)
			target_rot = sin(_time * 7.2) * 0.055

	var blend := clampf(delta * 14.0, 0.0, 1.0)
	_sprite.position = _sprite.position.lerp(target_pos, blend)
	_sprite.scale = _sprite.scale.lerp(target_scale, blend)
	_sprite.rotation = lerpf(_sprite.rotation, target_rot, blend)
