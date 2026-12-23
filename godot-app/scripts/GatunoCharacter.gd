class_name GatunoCharacter
extends Control

enum State { IDLE, TALKING, CHEER, WAIT }

signal petted
signal state_changed(new_state: State)
signal pet_progress_changed(ratio: float, zone: String)
signal pet_completed(zone: String)
signal paw_given
signal food_eaten(food_id: String)

const GATUNO_MODEL_PATH := "res://assets/models/gatuno_3d.glb"
const CAM_POS := Vector3(0.0, 0.62, 2.35)
const CAM_TARGET := Vector3(0.0, 0.58, 0.0)
const PET_FULL_DISTANCE := 360.0

var _state: State = State.IDLE
var _shadow: Control
var _viewport_container: SubViewportContainer
var _viewport: SubViewport
var _stage_3d: Node3D
var _camera: Camera3D
var _model_root: Node3D
var _skeleton: Skeleton3D
var _anim_player: AnimationPlayer

var _head_bone_idx: int = -1
var _spine_bone_idx: int = -1
var _jaw_bone_idx: int = -1
var _ear_l_bone_idx: int = -1
var _ear_r_bone_idx: int = -1
var _bone_rest_rots: Dictionary = {}
var _anim_bone_tracks: Dictionary = {}

var _time: float = 0.7
var _cheer_seq: int = 0
var _feed_seq: int = 0
var _model_tween: Tween
var _dragging: bool = false
var _pet_meter: float = 0.0
var _last_zone: String = "head"
var _last_purr_ms: int = -10000
var _particle_dist_accum: float = 0.0
var _rub_idle_sec: float = 0.0
var _rub_active_sec: float = 0.0
var _rub_zone: String = ""
var _rub_wiggle_phase: float = 0.0
var _perk_strength: float = 0.0
var _giving_paw: bool = false
var _food_hovering: bool = false
var _is_eating: bool = false
var _had_procedural_bones: bool = false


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
	process_priority = 10
	_ensure_shadow()
	_ensure_3d_stage()
	_layout_shadow()
	resized.connect(_layout_shadow)
	_sync_animation()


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


func _ensure_3d_stage() -> void:
	if _viewport_container != null:
		return

	_viewport_container = SubViewportContainer.new()
	_viewport_container.name = "Viewport3DContainer"
	_viewport_container.stretch = true
	_viewport_container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_viewport_container.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_viewport_container)

	_viewport = SubViewport.new()
	_viewport.name = "Viewport3D"
	_viewport.transparent_bg = true
	_viewport.own_world_3d = true
	_viewport.msaa_3d = Viewport.MSAA_2X
	_viewport_container.add_child(_viewport)

	_stage_3d = Node3D.new()
	_stage_3d.name = "Stage3D"
	_viewport.add_child(_stage_3d)

	var env := Environment.new()
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(1.0, 0.96, 0.90)
	env.ambient_light_energy = 0.85

	var world_env := WorldEnvironment.new()
	world_env.name = "WorldEnvironment"
	world_env.environment = env
	_stage_3d.add_child(world_env)

	var key_light := DirectionalLight3D.new()
	key_light.name = "KeyLight"
	key_light.light_color = Color(1.0, 0.95, 0.86)
	key_light.light_energy = 1.25
	var key_pos := Vector3(-2.4, 2.8, 2.4)
	key_light.transform = Transform3D(Basis.looking_at((CAM_TARGET - key_pos).normalized(), Vector3.UP), key_pos)
	_stage_3d.add_child(key_light)

	var rim_light := DirectionalLight3D.new()
	rim_light.name = "RimLight"
	rim_light.light_color = Color(1.0, 0.94, 0.86)
	rim_light.light_energy = 0.45
	var rim_pos := Vector3(2.2, 2.1, -2.3)
	rim_light.transform = Transform3D(Basis.looking_at((CAM_TARGET - rim_pos).normalized(), Vector3.UP), rim_pos)
	_stage_3d.add_child(rim_light)

	_camera = Camera3D.new()
	_camera.name = "Camera3D"
	_camera.fov = 34.0
	_camera.near = 0.05
	_camera.far = 50.0
	_camera.current = true
	_camera.transform = Transform3D(Basis.looking_at((CAM_TARGET - CAM_POS).normalized(), Vector3.UP), CAM_POS)
	_stage_3d.add_child(_camera)

	var packed := ResourceLoader.load(GATUNO_MODEL_PATH) as PackedScene
	if packed != null:
		var inst := packed.instantiate()
		if inst is Node3D:
			_model_root = inst as Node3D
			_stage_3d.add_child(_model_root)
			_skeleton = _find_skeleton(_model_root)
			_anim_player = _find_animation_player(_model_root)
			_cache_bones()
			_configure_animations()


func _find_skeleton(node: Node) -> Skeleton3D:
	if node is Skeleton3D:
		return node as Skeleton3D
	for child in node.get_children():
		var found := _find_skeleton(child)
		if found != null:
			return found
	return null


func _find_animation_player(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node as AnimationPlayer
	for child in node.get_children():
		var found := _find_animation_player(child)
		if found != null:
			return found
	return null


func _cache_bones() -> void:
	if _skeleton == null:
		return
	_head_bone_idx = _skeleton.find_bone("head")
	_spine_bone_idx = _skeleton.find_bone("spine")
	_jaw_bone_idx = _skeleton.find_bone("jaw")
	_ear_l_bone_idx = _skeleton.find_bone("ear_L")
	_ear_r_bone_idx = _skeleton.find_bone("ear_R")
	for idx in [_head_bone_idx, _spine_bone_idx, _jaw_bone_idx, _ear_l_bone_idx, _ear_r_bone_idx]:
		if idx >= 0:
			_bone_rest_rots[idx] = _skeleton.get_bone_rest(idx).basis.get_rotation_quaternion()


func _configure_animations() -> void:
	if _anim_player == null:
		return
	for anim_name in ["idle", "wait", "purr", "cheer", "mouth_open", "eat_chew"]:
		if _anim_player.has_animation(anim_name):
			var anim := _anim_player.get_animation(anim_name)
			if anim != null:
				anim.loop_mode = Animation.LOOP_LINEAR
	if _anim_player.has_animation("give_paw"):
		var gp := _anim_player.get_animation("give_paw")
		if gp != null:
			gp.loop_mode = Animation.LOOP_NONE
	for anim_name in _anim_player.get_animation_list():
		var anim := _anim_player.get_animation(anim_name)
		var tracked: Dictionary = {}
		if anim != null:
			for i in range(anim.get_track_count()):
				var sub := anim.track_get_path(i).get_subname(0)
				if not sub.is_empty():
					tracked[sub] = true
		_anim_bone_tracks[anim_name] = tracked
	if not _anim_player.animation_finished.is_connected(_on_animation_finished):
		_anim_player.animation_finished.connect(_on_animation_finished)


func _on_animation_finished(anim_name: StringName) -> void:
	if anim_name == &"give_paw" and _giving_paw:
		_giving_paw = false
		_sync_animation()


func _layout_shadow() -> void:
	if _shadow == null or size.x <= 1.0 or size.y <= 1.0:
		return
	var shadow_w := clampf(size.x * 0.62, 40.0, size.x * 0.90)
	var shadow_h := maxf(shadow_w * 0.22, 14.0)
	_shadow.size = Vector2(shadow_w, shadow_h)
	_shadow.position = Vector2((size.x - shadow_w) * 0.5, size.y - shadow_h * 0.55)
	_shadow.pivot_offset = Vector2(shadow_w * 0.5, shadow_h * 0.5)
	_shadow.queue_redraw()


func has_3d_skeleton() -> bool:
	return _skeleton != null


func get_skeleton() -> Skeleton3D:
	return _skeleton


func get_bone_count() -> int:
	return _skeleton.get_bone_count() if _skeleton != null else 0


func get_animation_player() -> AnimationPlayer:
	return _anim_player


func set_state(new_state: State) -> void:
	if _state == new_state:
		return
	_state = new_state
	_time = 0.0
	_sync_animation()
	state_changed.emit(_state)


func get_state() -> State:
	return _state


func _sync_animation() -> void:
	if _anim_player == null:
		return
	if _is_eating:
		if _anim_player.has_animation("eat_chew") and (_anim_player.current_animation != "eat_chew" or not _anim_player.is_playing()):
			_anim_player.play("eat_chew", 0.10)
		return
	if _giving_paw:
		if _anim_player.has_animation("give_paw"):
			_anim_player.play("give_paw", 0.12)
		return
	if _food_hovering:
		if _anim_player.has_animation("mouth_open") and (_anim_player.current_animation != "mouth_open" or not _anim_player.is_playing()):
			_anim_player.play("mouth_open", 0.12)
		return
	if _rub_active_sec > 0.0 and _anim_player.has_animation("purr"):
		if _anim_player.current_animation != "purr" or not _anim_player.is_playing():
			_anim_player.play("purr", 0.15)
		return

	var target_anim := "idle"
	match _state:
		State.IDLE, State.TALKING:
			target_anim = "idle"
		State.WAIT:
			target_anim = "wait"
		State.CHEER:
			target_anim = "cheer"
	if _anim_player.has_animation(target_anim):
		if _anim_player.current_animation != target_anim or not _anim_player.is_playing():
			_anim_player.play(target_anim, 0.18)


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
	_sync_animation()

	var now_ms := Time.get_ticks_msec()
	_particle_dist_accum += delta_dist

	if now_ms - _last_purr_ms >= 550:
		_last_purr_ms = now_ms
		if has_node("/root/AudioManager"):
			AudioManager.play_sfx_wav_if_quiet("purr_soft")

	if zone == "head":
		if _particle_dist_accum >= 18.0:
			_particle_dist_accum = 0.0
			var glyph := "💕" if int(_pet_meter * 100.0) % 2 == 0 else "♥"
			_spawn_particle(glyph, local_pos, Color(1.0, 0.42, 0.62, 1.0), 28)
	else:
		if _particle_dist_accum >= 18.0:
			_particle_dist_accum = 0.0
			var glyph := "✨" if int(_pet_meter * 100.0) % 2 == 0 else "♥"
			var pcolor := Color(1.0, 0.85, 0.30, 1.0) if glyph == "✨" else Color(1.0, 0.42, 0.62, 1.0)
			_spawn_particle(glyph, local_pos, pcolor, 26)

	_pet_meter = clampf(_pet_meter + delta_dist / PET_FULL_DISTANCE, 0.0, 1.0)
	pet_progress_changed.emit(_pet_meter, zone)

	if _pet_meter >= 1.0:
		_pet_meter = 0.0
		_rub_active_sec = 0.0
		pet_progress_changed.emit(0.0, zone)
		_burst_particles(["♥", "💕", "♥", "💖", "♥"], 5)
		set_state(State.CHEER)
		if has_node("/root/AudioManager"):
			AudioManager.play_sfx_wav_if_quiet("purr_soft")
		pet_completed.emit(zone)


func trigger_treat_reaction() -> void:
	if has_node("/root/AudioManager"):
		AudioManager.play_sfx_wav("coin_bling")
	set_state(State.CHEER)
	_burst_particles(["🐟", "♥", "🐟", "✨", "♥"], 5)
	_bounce_model()


func play_give_paw() -> void:
	_giving_paw = true
	_sync_animation()
	if has_node("/root/AudioManager"):
		AudioManager.play_sfx_wav("clap_highfive")
		if is_inside_tree():
			var t := get_tree().create_timer(0.35)
			t.timeout.connect(func() -> void:
				if is_instance_valid(self) and has_node("/root/AudioManager"):
					AudioManager.play_sfx_wav_if_quiet("meow_soft")
			)
		else:
			AudioManager.play_sfx_wav_if_quiet("meow_soft")
	_burst_particles(["🐾", "✨", "♥", "🐾", "✨"], 5)
	paw_given.emit()
	if is_inside_tree():
		var fallback_t := get_tree().create_timer(1.85)
		fallback_t.timeout.connect(func() -> void:
			if is_instance_valid(self) and _giving_paw:
				_giving_paw = false
				_sync_animation()
		)


func get_mouth_global_position() -> Vector2:
	if _camera != null and _viewport != null and _viewport_container != null:
		var vp_size := Vector2(_viewport.size)
		var vc_size := _viewport_container.size
		if vp_size.x > 1.0 and vp_size.y > 1.0 and vc_size.x > 1.0 and vc_size.y > 1.0:
			var mouth_world := Vector3(0.0, 0.72, 0.24)
			if _skeleton != null:
				var bone_idx := _jaw_bone_idx if _jaw_bone_idx >= 0 else _head_bone_idx
				if bone_idx >= 0:
					mouth_world = _skeleton.to_global(_skeleton.get_bone_global_pose(bone_idx).origin + Vector3(0.0, 0.02, 0.06))
			var vp_pos := _camera.unproject_position(mouth_world)
			var local_pos := Vector2(vp_pos.x * (vc_size.x / vp_size.x), vp_pos.y * (vc_size.y / vp_size.y))
			return _viewport_container.get_global_transform() * local_pos
	return global_position + Vector2(size.x * 0.5, size.y * 0.34)


func is_point_near_mouth(global_pos: Vector2) -> bool:
	var radius := maxf(maxf(size.x, size.y) * 0.28, 48.0)
	return global_pos.distance_to(get_mouth_global_position()) <= radius


func set_food_hover(_global_pos: Vector2, hovering: bool) -> void:
	if _food_hovering == hovering:
		return
	_food_hovering = hovering
	if not _is_eating:
		_sync_animation()


func feed_food(food_id: String) -> void:
	_feed_seq += 1
	var my_seq := _feed_seq
	_is_eating = true
	_food_hovering = false
	_giving_paw = false
	_sync_animation()

	if has_node("/root/AudioManager"):
		AudioManager.play_sfx_wav("eat_crunch")
	_burst_particles([_food_glyph(food_id), "✨", "😋", "✨", _food_glyph(food_id)], 5)

	if is_inside_tree():
		await get_tree().create_timer(1.1).timeout
		if not is_instance_valid(self) or my_seq != _feed_seq:
			return

	_is_eating = false
	set_state(State.CHEER)
	_sync_animation()
	_bounce_model()
	if has_node("/root/AudioManager"):
		AudioManager.play_sfx_wav_if_quiet("purr_soft")
		if is_inside_tree():
			var t_meow := get_tree().create_timer(0.45)
			t_meow.timeout.connect(func() -> void:
				if is_instance_valid(self) and has_node("/root/AudioManager"):
					AudioManager.play_sfx_wav_if_quiet("meow_soft")
			)
	_burst_particles(["💖", "♥", "✨", "💖", "♥"], 5)
	food_eaten.emit(food_id)

	if is_inside_tree():
		var t_settle := get_tree().create_timer(1.4)
		t_settle.timeout.connect(func() -> void:
			if is_instance_valid(self) and my_seq == _feed_seq and not _is_eating and not _food_hovering:
				set_state(State.IDLE)
		)


func _food_glyph(food_id: String) -> String:
	var low := food_id.to_lower()
	if "milk" in low or "leche" in low:
		return "🥛"
	if "tuna" in low or "atun" in low or "lata" in low:
		return "🥫"
	if "treat" in low or "premio" in low or "cookie" in low:
		return "🍪"
	return "🐟"


func _on_petted() -> void:
	if has_node("/root/AudioManager"):
		AudioManager.play_sfx_wav_if_quiet("meow_soft")
	_perk_strength = 1.0
	petted.emit()
	_spawn_heart()
	_bounce_model()


func _bounce_model() -> void:
	if _model_root == null or not is_inside_tree():
		return
	if _model_tween != null and _model_tween.is_valid():
		_model_tween.kill()
	_model_tween = create_tween()
	_model_tween.tween_property(_model_root, "scale", Vector3(1.07, 0.93, 1.07), 0.08).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_model_tween.tween_property(_model_root, "scale", Vector3(0.97, 1.05, 0.97), 0.10).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_model_tween.tween_property(_model_root, "scale", Vector3.ONE, 0.10)


func _burst_particles(glyphs: Array, count: int) -> void:
	var cx := maxf(size.x * 0.5, 24.0)
	var cy := maxf(size.y * 0.25, 12.0)
	for i in range(count):
		var g := str(glyphs[i % glyphs.size()])
		var spread_x := (float(i) - float(count - 1) * 0.5) * 28.0
		var spread_y := absf(float(i) - float(count - 1) * 0.5) * 8.0
		var col := Color(0.32, 0.78, 0.98, 1.0) if g == "🐟" or g == "🐾" else Color(1.0, 0.36, 0.56, 1.0)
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
	var start_y := maxf(size.y * 0.18, 12.0)
	_spawn_particle("♥", Vector2(start_x, start_y), Color(1.0, 0.36, 0.56, 1.0), 32)


func _apply_bone_offset(bone_idx: int, bone_name: String, offset_rot: Quaternion) -> void:
	if _skeleton == null or bone_idx < 0:
		return
	var cur_anim: String = _anim_player.current_animation if _anim_player != null and _anim_player.is_playing() else ""
	var tracked: Dictionary = _anim_bone_tracks.get(cur_anim, {})
	var base_rot: Quaternion = _skeleton.get_bone_pose_rotation(bone_idx) if tracked.has(bone_name) else _bone_rest_rots.get(bone_idx, Quaternion.IDENTITY)
	_skeleton.set_bone_pose_rotation(bone_idx, base_rot * offset_rot)


func _reset_untracked_procedural_bones() -> void:
	if _skeleton == null:
		return
	var cur_anim: String = _anim_player.current_animation if _anim_player != null and _anim_player.is_playing() else ""
	var tracked: Dictionary = _anim_bone_tracks.get(cur_anim, {})
	for pair in [[_spine_bone_idx, "spine"], [_head_bone_idx, "head"], [_ear_l_bone_idx, "ear_L"], [_ear_r_bone_idx, "ear_R"]]:
		var idx: int = pair[0]
		var bname: String = pair[1]
		if idx >= 0 and not tracked.has(bname):
			_skeleton.set_bone_pose_rotation(idx, _bone_rest_rots.get(idx, Quaternion.IDENTITY))


func _process(delta: float) -> void:
	_time += delta
	_rub_idle_sec += delta
	var was_rubbing := _rub_active_sec > 0.0
	if _rub_active_sec > 0.0:
		_rub_active_sec = maxf(0.0, _rub_active_sec - delta)
		if _rub_active_sec == 0.0 and was_rubbing:
			_sync_animation()
	if _rub_idle_sec > 2.5 and _pet_meter > 0.0:
		var prev := _pet_meter
		_pet_meter = maxf(0.0, _pet_meter - delta * 0.04)
		if absf(prev - _pet_meter) >= 0.005 or _pet_meter == 0.0:
			pet_progress_changed.emit(_pet_meter, _last_zone)

	if _perk_strength > 0.0:
		_perk_strength = maxf(0.0, _perk_strength - delta * 3.2)

	var apply_rub := _rub_active_sec > 0.0 and not _is_eating and not _giving_paw
	var apply_perk := _perk_strength > 0.001

	if apply_rub or apply_perk:
		_had_procedural_bones = true
		var head_offset := Quaternion.IDENTITY
		var spine_offset := Quaternion.IDENTITY
		var ear_l_offset := Quaternion.IDENTITY
		var ear_r_offset := Quaternion.IDENTITY

		if apply_rub:
			var rub_blend := clampf(_rub_active_sec / 0.28, 0.0, 1.0)
			var wig := sin(_rub_wiggle_phase * 2.2)
			if _rub_zone == "head":
				head_offset = head_offset * Quaternion(Vector3.FORWARD, wig * 0.14 * rub_blend) * Quaternion(Vector3.RIGHT, -0.08 * rub_blend)
				spine_offset = spine_offset * Quaternion(Vector3.FORWARD, wig * 0.05 * rub_blend)
			else:
				spine_offset = spine_offset * Quaternion(Vector3.FORWARD, wig * 0.12 * rub_blend) * Quaternion(Vector3.RIGHT, 0.06 * rub_blend)
				head_offset = head_offset * Quaternion(Vector3.FORWARD, -wig * 0.08 * rub_blend)

		if apply_perk:
			var perk_wave := sin(_perk_strength * PI)
			head_offset = head_offset * Quaternion(Vector3.RIGHT, -0.10 * perk_wave)
			ear_l_offset = ear_l_offset * Quaternion(Vector3.FORWARD, -0.22 * perk_wave)
			ear_r_offset = ear_r_offset * Quaternion(Vector3.FORWARD, 0.22 * perk_wave)

		_apply_bone_offset(_spine_bone_idx, "spine", spine_offset)
		_apply_bone_offset(_head_bone_idx, "head", head_offset)
		_apply_bone_offset(_ear_l_bone_idx, "ear_L", ear_l_offset)
		_apply_bone_offset(_ear_r_bone_idx, "ear_R", ear_r_offset)
	elif _had_procedural_bones:
		_had_procedural_bones = false
		_reset_untracked_procedural_bones()

	var target_shadow_scale := Vector2.ONE
	var target_shadow_alpha := 1.0
	if _state == State.CHEER:
		var hop := absf(sin(_time * 8.4))
		target_shadow_scale = Vector2.ONE * (1.0 - hop * 0.25)
		target_shadow_alpha = 1.0 - hop * 0.40

	if _shadow != null:
		var blend := clampf(delta * 14.0, 0.0, 1.0)
		_shadow.scale = _shadow.scale.lerp(target_shadow_scale, blend)
		_shadow.modulate.a = lerpf(_shadow.modulate.a, target_shadow_alpha, blend)
