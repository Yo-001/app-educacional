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

var _chest_anchor: Node3D
var _head_anchor: Node3D
var _paw_l_anchor: Node3D
var _paw_r_anchor: Node3D
var _slot_nodes: Dictionary = {}
var _active_accessories: Dictionary = {}
var _pending_worn: Dictionary = {}
var _has_pending_worn: bool = false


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
			_setup_wear_anchors()
			if _has_pending_worn:
				_has_pending_worn = false
				apply_worn(_pending_worn)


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


func get_active_3d_accessories() -> Dictionary:
	return _active_accessories.duplicate()


func apply_worn(worn: Dictionary) -> void:
	if _model_root == null:
		_pending_worn = worn.duplicate(true)
		_has_pending_worn = true
		return
	_setup_wear_anchors()
	_apply_outfit_slot(str(worn.get("gatuno_outfit", "")).strip_edges())
	_apply_acc_slot(str(worn.get("gatuno_acc", "")).strip_edges())
	_apply_shoes_slot(str(worn.get("gatuno_shoes", "")).strip_edges())


func _make_bone_or_fallback(bone_name: String, fallback_pos: Vector3, node_prefix: String) -> Node3D:
	if _skeleton != null and _skeleton.find_bone(bone_name) >= 0:
		var ba := BoneAttachment3D.new()
		ba.name = node_prefix + "_Bone"
		ba.bone_name = bone_name
		_skeleton.add_child(ba)
		return ba
	var fb := Node3D.new()
	fb.name = node_prefix + "_Fallback"
	fb.position = fallback_pos
	_model_root.add_child(fb)
	return fb


func _setup_wear_anchors() -> void:
	if _model_root == null or not _slot_nodes.is_empty():
		return
	_chest_anchor = _make_bone_or_fallback("chest", Vector3(0.0, 0.52, 0.02), "WearChest")
	_head_anchor = _make_bone_or_fallback("head", Vector3(0.0, 0.82, 0.06), "WearHead")
	_paw_l_anchor = _make_bone_or_fallback("paw_L", Vector3(0.12, 0.12, 0.16), "WearPawL")
	_paw_r_anchor = _make_bone_or_fallback("paw_R", Vector3(-0.12, 0.12, 0.16), "WearPawR")

	var outfit_chest := Node3D.new()
	outfit_chest.name = "Slot_gatuno_outfit_chest"
	_chest_anchor.add_child(outfit_chest)
	_slot_nodes["gatuno_outfit_chest"] = outfit_chest

	var outfit_head := Node3D.new()
	outfit_head.name = "Slot_gatuno_outfit_head"
	_head_anchor.add_child(outfit_head)
	_slot_nodes["gatuno_outfit_head"] = outfit_head

	var acc_node := Node3D.new()
	acc_node.name = "Slot_gatuno_acc"
	_chest_anchor.add_child(acc_node)
	_slot_nodes["gatuno_acc"] = acc_node

	var shoe_l := Node3D.new()
	shoe_l.name = "Slot_gatuno_shoe_L"
	shoe_l.position = Vector3(0.0, -0.072, 0.015)
	_paw_l_anchor.add_child(shoe_l)
	_slot_nodes["gatuno_shoe_L"] = shoe_l

	var shoe_r := Node3D.new()
	shoe_r.name = "Slot_gatuno_shoe_R"
	shoe_r.position = Vector3(0.0, -0.072, 0.015)
	_paw_r_anchor.add_child(shoe_r)
	_slot_nodes["gatuno_shoe_R"] = shoe_r


func _clear_slot_node(key: String) -> Node3D:
	var n := _slot_nodes.get(key) as Node3D
	if n == null:
		return null
	for ch in n.get_children():
		ch.queue_free()
	return n


func _make_glossy_mat(col: Color, metallic: float = 0.08, roughness: float = 0.22, alpha: float = 1.0) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(col.r, col.g, col.b, alpha)
	mat.metallic = metallic
	mat.roughness = roughness
	if alpha < 0.99:
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return mat


func _add_part(parent: Node3D, mesh: Mesh, mat: Material, pos: Vector3 = Vector3.ZERO, rot_deg: Vector3 = Vector3.ZERO, scl: Vector3 = Vector3.ONE) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.rotation_degrees = rot_deg
	mi.scale = scl
	parent.add_child(mi)
	return mi


func _build_cape(chest_root: Node3D, cape_col: Color, trim_col: Color) -> void:
	var cape_m := _make_glossy_mat(cape_col, 0.05, 0.32)
	var trim_m := _make_glossy_mat(trim_col, 0.25, 0.24)
	var gold_m := _make_glossy_mat(Color("#fbbf24"), 0.72, 0.18)

	var back := CylinderMesh.new()
	back.top_radius = 0.155
	back.bottom_radius = 0.255
	back.height = 0.38
	_add_part(chest_root, back, cape_m, Vector3(0.0, -0.14, -0.135), Vector3(16.0, 0.0, 0.0), Vector3(1.12, 1.0, 0.55))

	var collar := TorusMesh.new()
	collar.inner_radius = 0.115
	collar.outer_radius = 0.155
	_add_part(chest_root, collar, trim_m, Vector3(0.0, 0.075, 0.005), Vector3(12.0, 0.0, 0.0))

	var clasp := SphereMesh.new()
	clasp.radius = 0.026
	clasp.height = 0.036
	_add_part(chest_root, clasp, gold_m, Vector3(0.0, 0.065, 0.155))


func _apply_outfit_slot(item_id: String) -> void:
	var chest_root := _clear_slot_node("gatuno_outfit_chest")
	var head_root := _clear_slot_node("gatuno_outfit_head")
	if chest_root == null or item_id.is_empty():
		_active_accessories.erase("gatuno_outfit")
		return

	var built := true
	match item_id:
		"pet_lazo": # Pajarita Gatuno
			var bow_m := _make_glossy_mat(Color("#e11d48"), 0.08, 0.20)
			var strap_m := _make_glossy_mat(Color("#be123c"), 0.05, 0.28)
			var collar := TorusMesh.new()
			collar.inner_radius = 0.115
			collar.outer_radius = 0.138
			_add_part(chest_root, collar, strap_m, Vector3(0.0, 0.08, 0.01), Vector3(10.0, 0.0, 0.0))
			for sx: float in [-1.0, 1.0]:
				var wing := CylinderMesh.new()
				wing.top_radius = 0.014
				wing.bottom_radius = 0.042
				wing.height = 0.068
				_add_part(chest_root, wing, bow_m, Vector3(sx * 0.044, 0.072, 0.152), Vector3(0.0, 0.0, sx * 90.0), Vector3(1.0, 1.0, 0.45))
			var knot := SphereMesh.new()
			knot.radius = 0.022
			knot.height = 0.036
			_add_part(chest_root, knot, bow_m, Vector3(0.0, 0.072, 0.158))
		"pet_casaco_azul": # Chaquetita azul Gatuno
			var coat_m := _make_glossy_mat(Color("#2563eb"), 0.05, 0.30)
			var trim_m := _make_glossy_mat(Color("#93c5fd"), 0.08, 0.25)
			var btn_m := _make_glossy_mat(Color("#fbbf24"), 0.65, 0.20)
			var body := CylinderMesh.new()
			body.top_radius = 0.152
			body.bottom_radius = 0.195
			body.height = 0.28
			_add_part(chest_root, body, coat_m, Vector3(0.0, -0.07, -0.025), Vector3.ZERO, Vector3(1.05, 1.0, 0.96))
			for sx: float in [-1.0, 1.0]:
				var lapel := BoxMesh.new()
				lapel.size = Vector3(0.075, 0.24, 0.065)
				_add_part(chest_root, lapel, coat_m, Vector3(sx * 0.095, -0.06, 0.115), Vector3(6.0, sx * -18.0, 0.0))
				var btn := SphereMesh.new()
				btn.radius = 0.014
				btn.height = 0.020
				_add_part(chest_root, btn, btn_m, Vector3(sx * 0.075, 0.01, 0.152))
				_add_part(chest_root, btn, btn_m, Vector3(sx * 0.082, -0.08, 0.165))
			var collar := TorusMesh.new()
			collar.inner_radius = 0.120
			collar.outer_radius = 0.152
			_add_part(chest_root, collar, trim_m, Vector3(0.0, 0.075, 0.005), Vector3(10.0, 0.0, 0.0))
		"pet_capa_real": # Capa real Gatuno RARO
			_build_cape(chest_root, Color("#dc2626"), Color("#f8fafc"))
		"pet_principe": # Traje príncipe Gatuno RARO (capa + mini coroa)
			_build_cape(chest_root, Color("#4f46e5"), Color("#fde047"))
			if head_root != null:
				var gold_m := _make_glossy_mat(Color("#fbbf24"), 0.75, 0.16)
				var ruby_m := _make_glossy_mat(Color("#ef4444"), 0.15, 0.08)
				var ring := CylinderMesh.new()
				ring.top_radius = 0.078
				ring.bottom_radius = 0.070
				ring.height = 0.042
				_add_part(head_root, ring, gold_m, Vector3(0.0, 0.235, 0.015))
				for i in range(5):
					var ang := float(i) * TAU / 5.0
					var px := sin(ang) * 0.072
					var pz := 0.015 + cos(ang) * 0.072
					var peak := CylinderMesh.new()
					peak.top_radius = 0.004
					peak.bottom_radius = 0.020
					peak.height = 0.055
					_add_part(head_root, peak, gold_m, Vector3(px, 0.278, pz))
				var gem := SphereMesh.new()
				gem.radius = 0.015
				gem.height = 0.024
				_add_part(head_root, gem, ruby_m, Vector3(0.0, 0.242, 0.088))
		_:
			built = false

	if built:
		_active_accessories["gatuno_outfit"] = item_id
	else:
		_active_accessories.erase("gatuno_outfit")


func _apply_acc_slot(item_id: String) -> void:
	var root := _clear_slot_node("gatuno_acc")
	if root == null or item_id.is_empty():
		_active_accessories.erase("gatuno_acc")
		return

	if item_id == "acc11": # Pececito Gatuno
		var fish_m := _make_glossy_mat(Color("#38bdf8"), 0.18, 0.14)
		var fin_m := _make_glossy_mat(Color("#f59e0b"), 0.12, 0.20)
		var eye_m := _make_glossy_mat(Color("#0f172a"), 0.10, 0.06)
		var fish_holder := Node3D.new()
		fish_holder.position = Vector3(0.195, 0.055, 0.145)
		fish_holder.rotation_degrees = Vector3(-10.0, -28.0, 18.0)
		root.add_child(fish_holder)
		var body := SphereMesh.new()
		body.radius = 0.044
		body.height = 0.088
		_add_part(fish_holder, body, fish_m, Vector3.ZERO, Vector3.ZERO, Vector3(1.25, 0.85, 0.55))
		var tail := CylinderMesh.new()
		tail.top_radius = 0.004
		tail.bottom_radius = 0.036
		tail.height = 0.048
		_add_part(fish_holder, tail, fin_m, Vector3(0.065, 0.0, 0.0), Vector3(0.0, 0.0, 90.0), Vector3(1.0, 1.0, 0.35))
		var dorsal := CylinderMesh.new()
		dorsal.top_radius = 0.004
		dorsal.bottom_radius = 0.022
		dorsal.height = 0.028
		_add_part(fish_holder, dorsal, fin_m, Vector3(0.005, 0.040, 0.0), Vector3(0.0, 0.0, -15.0), Vector3(1.0, 1.0, 0.35))
		var eye := SphereMesh.new()
		eye.radius = 0.009
		eye.height = 0.018
		_add_part(fish_holder, eye, eye_m, Vector3(-0.030, 0.010, 0.020))
		_active_accessories["gatuno_acc"] = item_id
	else:
		_active_accessories.erase("gatuno_acc")


func _apply_shoes_slot(item_id: String) -> void:
	var root_l := _clear_slot_node("gatuno_shoe_L")
	var root_r := _clear_slot_node("gatuno_shoe_R")
	if root_l == null or root_r == null or item_id.is_empty():
		_active_accessories.erase("gatuno_shoes")
		return

	var main_col := Color("#ef4444")
	var trim_col := Color("#f8fafc")
	var sole_col := Color("#f8fafc")
	var is_boot := false
	var is_ballet := false
	var built := true

	match item_id:
		"pet_shoe_tenis":
			main_col = Color("#ef4444")
			trim_col = Color("#f8fafc")
			sole_col = Color("#f8fafc")
		"pet_shoe_bailarina":
			main_col = Color("#f472b6")
			trim_col = Color("#db2777")
			sole_col = Color("#fbcfe8")
			is_ballet = true
		"pet_shoe_botas":
			main_col = Color("#b45309")
			trim_col = Color("#fef3c7")
			sole_col = Color("#292524")
			is_boot = true
		_:
			built = false

	if not built:
		_active_accessories.erase("gatuno_shoes")
		return

	var shoe_m := _make_glossy_mat(main_col, 0.08, 0.22)
	var trim_m := _make_glossy_mat(trim_col, 0.05, 0.28)
	var sole_m := _make_glossy_mat(sole_col, 0.04, 0.35)

	for root: Node3D in [root_l, root_r]:
		var upper := SphereMesh.new()
		upper.radius = 0.072
		upper.height = 0.095
		_add_part(root, upper, shoe_m, Vector3(0.0, 0.004, 0.006), Vector3.ZERO, Vector3(1.04, 0.62, 1.24))

		var sole := CylinderMesh.new()
		sole.top_radius = 0.074
		sole.bottom_radius = 0.076
		sole.height = 0.018
		_add_part(root, sole, sole_m, Vector3(0.0, -0.038, 0.006), Vector3.ZERO, Vector3(1.04, 1.0, 1.22))

		if is_boot:
			var shaft := CylinderMesh.new()
			shaft.top_radius = 0.064
			shaft.bottom_radius = 0.062
			shaft.height = 0.115
			_add_part(root, shaft, shoe_m, Vector3(0.0, 0.058, -0.014))
			var cuff := TorusMesh.new()
			cuff.inner_radius = 0.048
			cuff.outer_radius = 0.068
			_add_part(root, cuff, trim_m, Vector3(0.0, 0.114, -0.014))
		elif is_ballet:
			var ribbon := TorusMesh.new()
			ribbon.inner_radius = 0.046
			ribbon.outer_radius = 0.060
			_add_part(root, ribbon, trim_m, Vector3(0.0, 0.048, -0.012))
		else:
			var toe := SphereMesh.new()
			toe.radius = 0.048
			toe.height = 0.064
			_add_part(root, toe, trim_m, Vector3(0.0, -0.004, 0.062), Vector3.ZERO, Vector3(1.12, 0.72, 0.75))
			var lace := BoxMesh.new()
			lace.size = Vector3(0.046, 0.014, 0.045)
			_add_part(root, lace, trim_m, Vector3(0.0, 0.044, 0.018), Vector3(18.0, 0.0, 0.0))

	_active_accessories["gatuno_shoes"] = item_id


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
