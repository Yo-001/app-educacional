class_name GatunoCharacter
extends Control

enum State { IDLE, TALKING, CHEER, WAIT }

signal petted
signal state_changed(new_state: State)
signal pet_progress_changed(ratio: float, zone: String)
signal pet_completed(zone: String)

const GATUNO_TEXTURE_PATH := "res://assets/cat/gatuno.png"
const PET_FULL_DISTANCE := 360.0

var _state: State = State.IDLE
var _shadow: Control
var _sprite: TextureRect
var _base_sprite_pos: Vector2 = Vector2.ZERO
var _time: float = 0.7
var _cheer_seq: int = 0
var _pet_tween: Tween
var _dragging: bool = false
var _pet_meter: float = 0.0
var _last_zone: String = "head"
var _last_purr_ms: int = -10000
var _last_meow_ms: int = -10000
var _particle_dist_accum: float = 0.0
var _rub_idle_sec: float = 0.0
var _rub_active_sec: float = 0.0
var _rub_zone: String = ""
var _rub_wiggle_phase: float = 0.0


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
	_sprite.modulate = Color(1.0, 0.97, 0.93, 1.0)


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


func _notification(what: int) -> void:
	if what == NOTIFICATION_MOUSE_EXIT:
		_dragging = false


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_dragging = true
			accept_event()
			_on_petted()
		else:
			_dragging = false
		return

	if event is InputEventScreenTouch:
		if event.pressed:
			_dragging = true
			accept_event()
			_on_petted()
		else:
			_dragging = false
		return

	if event is InputEventMouseMotion and _dragging:
		accept_event()
		rub_pet(event.position, event.relative.length())
		return

	if event is InputEventScreenDrag:
		accept_event()
		rub_pet(event.position, event.relative.length())


func get_pet_progress() -> float:
	return _pet_meter


func rub_pet(local_pos: Vector2, delta_dist: float) -> void:
	if delta_dist <= 0.01:
		return
	_rub_idle_sec = 0.0
	_rub_active_sec = 0.28
	_rub_wiggle_phase += delta_dist * 0.14

	var y_norm := local_pos.y / maxf(size.y, 1.0)
	var zone := "head" if y_norm < 0.48 else "belly"
	_last_zone = zone
	_rub_zone = zone

	var now_ms := Time.get_ticks_msec()
	_particle_dist_accum += delta_dist

	if zone == "head":
		if now_ms - _last_purr_ms >= 550:
			_last_purr_ms = now_ms
			if has_node("/root/AudioManager"):
				AudioManager.play_sfx_wav_if_quiet("purr_soft")
		if _particle_dist_accum >= 18.0:
			_particle_dist_accum = 0.0
			var glyph := "💕" if int(_pet_meter * 100.0) % 2 == 0 else "♥"
			_spawn_particle(glyph, local_pos, Color(1.0, 0.42, 0.62, 1.0), 28)
	else:
		if now_ms - _last_meow_ms >= 900:
			_last_meow_ms = now_ms
			if has_node("/root/AudioManager"):
				AudioManager.play_sfx_wav_if_quiet("meow_soft")
		if _particle_dist_accum >= 18.0:
			_particle_dist_accum = 0.0
			var glyph := "✨" if int(_pet_meter * 100.0) % 2 == 0 else "♥"
			var pcolor := Color(1.0, 0.85, 0.30, 1.0) if glyph == "✨" else Color(1.0, 0.42, 0.62, 1.0)
			_spawn_particle(glyph, local_pos, pcolor, 26)

	_pet_meter = clampf(_pet_meter + delta_dist / PET_FULL_DISTANCE, 0.0, 1.0)
	pet_progress_changed.emit(_pet_meter, zone)

	if _pet_meter >= 1.0:
		_pet_meter = 0.0
		pet_progress_changed.emit(0.0, zone)
		_burst_particles(["♥", "💕", "♥", "💖", "♥"], 5)
		set_state(State.CHEER)
		if has_node("/root/AudioManager"):
			AudioManager.play_sfx_wav_if_quiet("star_chime")
			if is_inside_tree():
				var t := get_tree().create_timer(0.22)
				t.timeout.connect(func() -> void:
					if is_instance_valid(self) and has_node("/root/AudioManager"):
						AudioManager.play_sfx_wav_if_quiet("meow_soft")
				)
		pet_completed.emit(zone)


func trigger_treat_reaction() -> void:
	if has_node("/root/AudioManager"):
		AudioManager.play_sfx_wav("coin_bling")
	set_state(State.CHEER)
	_burst_particles(["🐟", "♥", "🐟", "✨", "♥"], 5)
	if _sprite != null and is_inside_tree():
		_sprite.pivot_offset = Vector2(_sprite.size.x * 0.5, _sprite.size.y)
		if _pet_tween != null and _pet_tween.is_valid():
			_pet_tween.kill()
		_pet_tween = create_tween()
		_pet_tween.tween_property(_sprite, "scale", Vector2(1.14, 0.88), 0.09).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		_pet_tween.tween_property(_sprite, "scale", Vector2(0.95, 1.10), 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		_pet_tween.tween_property(_sprite, "scale", Vector2.ONE, 0.12)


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


func _burst_particles(glyphs: Array, count: int) -> void:
	var sprite_h := _sprite.size.y if _sprite != null and _sprite.size.y > 0.0 else size.y
	var cx := maxf(size.x * 0.5, 24.0)
	var cy := maxf(_base_sprite_pos.y + sprite_h * 0.25, 12.0)
	for i in range(count):
		var g := str(glyphs[i % glyphs.size()])
		var spread_x := (float(i) - float(count - 1) * 0.5) * 28.0
		var spread_y := absf(float(i) - float(count - 1) * 0.5) * 8.0
		var col := Color(0.32, 0.78, 0.98, 1.0) if g == "🐟" else Color(1.0, 0.36, 0.56, 1.0)
		_spawn_particle(g, Vector2(cx + spread_x, cy + spread_y), col, 30)


func _spawn_particle(glyph: String, local_pos: Vector2, color: Color, font_px: int = 28) -> void:
	if not is_inside_tree():
		return
	var p := Label.new()
	p.text = glyph
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_theme_font_size_override("font_size", font_px)
	p.add_theme_color_override("font_color", color)
	p.add_theme_color_override("font_outline_color", Color(0.18, 0.08, 0.18, 1.0))
	p.add_theme_constant_override("outline_size", 4)
	add_child(p)

	var start_x := clampf(local_pos.x - 14.0, 4.0, maxf(size.x - 32.0, 8.0))
	var start_y := clampf(local_pos.y - 14.0, 0.0, maxf(size.y - 24.0, 8.0))
	p.position = Vector2(start_x, start_y)

	var tween := create_tween()
	tween.set_parallel(true)
	tween.tween_property(p, "position:y", start_y - 58.0, 0.75).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(p, "modulate:a", 0.0, 0.75).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	tween.finished.connect(p.queue_free)


func _spawn_heart() -> void:
	var start_x := maxf(size.x * 0.5, 16.0)
	var sprite_h := _sprite.size.y if _sprite != null and _sprite.size.y > 0.0 else size.y
	var start_y := maxf(_base_sprite_pos.y + sprite_h * 0.14, 12.0)
	_spawn_particle("♥", Vector2(start_x, start_y), Color(1.0, 0.36, 0.56, 1.0), 32)


func _process(delta: float) -> void:
	if _sprite == null:
		return
	_time += delta
	_rub_idle_sec += delta
	if _rub_active_sec > 0.0:
		_rub_active_sec = maxf(0.0, _rub_active_sec - delta)
	if _rub_idle_sec > 2.5 and _pet_meter > 0.0:
		var prev := _pet_meter
		_pet_meter = maxf(0.0, _pet_meter - delta * 0.04)
		if absf(prev - _pet_meter) >= 0.005 or _pet_meter == 0.0:
			pet_progress_changed.emit(_pet_meter, _last_zone)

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

	if _rub_active_sec > 0.0:
		var rub_blend := clampf(_rub_active_sec / 0.28, 0.0, 1.0)
		if _rub_zone == "head":
			target_rot += 0.06 * rub_blend
			target_scale = Vector2(target_scale.x + 0.05 * rub_blend, target_scale.y - 0.04 * rub_blend)
		else:
			var wig := sin(_rub_wiggle_phase * 2.2)
			target_rot += wig * 0.09 * rub_blend
			target_scale = Vector2(target_scale.x + wig * 0.04 * rub_blend, target_scale.y - absf(wig) * 0.03 * rub_blend)

	var blend := clampf(delta * 14.0, 0.0, 1.0)
	_sprite.position = _sprite.position.lerp(target_pos, blend)
	if _pet_tween == null or not _pet_tween.is_valid():
		_sprite.scale = _sprite.scale.lerp(target_scale, blend)
	_sprite.rotation = lerpf(_sprite.rotation, target_rot, blend)
	if _shadow != null:
		_shadow.scale = _shadow.scale.lerp(target_shadow_scale, blend)
		_shadow.modulate.a = lerpf(_shadow.modulate.a, target_shadow_alpha, blend)
