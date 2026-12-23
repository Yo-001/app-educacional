class_name MiaCharacter
extends Control

enum State { IDLE, TALKING, CHEER, WAIT }

signal state_changed(new_state: State)

const MIA_MODEL_PATH := "res://assets/models/mia_3d.glb"
const CAM_POS := Vector3(0.0, 0.92, 3.35)
const CAM_TARGET := Vector3(0.0, 0.90, 0.0)
const MAX_JAW_OPEN_RAD := 0.44

var _state: State = State.IDLE
var _shadow: Control
var _viewport_container: SubViewportContainer
var _viewport: SubViewport
var _stage_3d: Node3D
var _camera: Camera3D
var _model_root: Node3D
var _skeleton: Skeleton3D
var _anim_player: AnimationPlayer
var _jaw_bone_idx: int = -1
var _jaw_rest_rot: Quaternion = Quaternion.IDENTITY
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
	var key_pos := Vector3(-2.6, 3.0, 2.5)
	key_light.transform = Transform3D(Basis.looking_at((CAM_TARGET - key_pos).normalized(), Vector3.UP), key_pos)
	_stage_3d.add_child(key_light)

	var rim_light := DirectionalLight3D.new()
	rim_light.name = "RimLight"
	rim_light.light_color = Color(1.0, 0.94, 0.86)
	rim_light.light_energy = 0.45
	var rim_pos := Vector3(2.4, 2.3, -2.5)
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

	var packed := ResourceLoader.load(MIA_MODEL_PATH) as PackedScene
	if packed != null:
		var inst := packed.instantiate()
		if inst is Node3D:
			_model_root = inst as Node3D
			_stage_3d.add_child(_model_root)
			_skeleton = _find_skeleton(_model_root)
			_anim_player = _find_animation_player(_model_root)
			_configure_animations()
			if _skeleton != null:
				_jaw_bone_idx = _skeleton.find_bone("jaw")
				if _jaw_bone_idx >= 0:
					_jaw_rest_rot = _skeleton.get_bone_rest(_jaw_bone_idx).basis.get_rotation_quaternion()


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


func _configure_animations() -> void:
	if _anim_player == null:
		return
	for anim_name in ["idle", "talking", "wait", "cheer"]:
		if _anim_player.has_animation(anim_name):
			var anim := _anim_player.get_animation(anim_name)
			if anim != null:
				anim.loop_mode = Animation.LOOP_LINEAR


func _layout_shadow() -> void:
	if _shadow == null or size.x <= 1.0 or size.y <= 1.0:
		return
	var shadow_w := clampf(size.x * 0.54, 44.0, size.x * 0.88)
	var shadow_h := maxf(shadow_w * 0.22, 16.0)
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
	var target_anim := "idle"
	match _state:
		State.IDLE:
			target_anim = "idle"
		State.TALKING:
			target_anim = "talking"
		State.WAIT:
			target_anim = "wait"
		State.CHEER:
			target_anim = "cheer"
	if _anim_player.has_animation(target_anim):
		if _anim_player.current_animation != target_anim or not _anim_player.is_playing():
			_anim_player.play(target_anim, 0.18)


func _process(delta: float) -> void:
	_time += delta

	var target_shadow_scale := Vector2.ONE
	var target_shadow_alpha := 1.0

	if _state == State.TALKING:
		var amp := 0.0
		var level := 0
		if has_node("/root/AudioManager"):
			amp = AudioManager.get_voice_amplitude()
			level = AudioManager.get_mouth_level()
		var target_mouth := clampf(maxf(amp, float(level) / 3.0), 0.0, 1.0)
		_smooth_mouth = lerpf(_smooth_mouth, target_mouth, clampf(delta * 20.0, 0.0, 1.0))
		if _skeleton != null and _jaw_bone_idx >= 0:
			var voice_active := has_node("/root/AudioManager") and AudioManager.is_voice_busy()
			if voice_active or _smooth_mouth > 0.01:
				var jaw_angle := _smooth_mouth * MAX_JAW_OPEN_RAD
				_skeleton.set_bone_pose_rotation(_jaw_bone_idx, _jaw_rest_rot * Quaternion(Vector3.RIGHT, jaw_angle))
	else:
		_smooth_mouth = lerpf(_smooth_mouth, 0.0, clampf(delta * 16.0, 0.0, 1.0))
		if _state == State.CHEER:
			var hop := absf(sin(_time * 6.0))
			target_shadow_scale = Vector2.ONE * (1.0 - hop * 0.22)
			target_shadow_alpha = 1.0 - hop * 0.35

	if _shadow != null:
		var blend := clampf(delta * 14.0, 0.0, 1.0)
		_shadow.scale = _shadow.scale.lerp(target_shadow_scale, blend)
		_shadow.modulate.a = lerpf(_shadow.modulate.a, target_shadow_alpha, blend)
