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

var _head_anchor: Node3D
var _skirt_anchor: Node3D
var _skirt_anchor_world_y: float = 0.74
var _slot_nodes: Dictionary = {}
var _dress_materials: Array[Dictionary] = []
var _active_accessories: Dictionary = {}
var _pending_worn: Dictionary = {}
var _has_pending_worn: bool = false

const DRESS_COLOR_FALLBACKS := {
	"dress_azul": "#60a5fa",
	"dress_lila": "#c084fc",
	"dress_verde": "#34d399",
	"dress_rojo": "#f43f5e",
	"dress_dorado": "#fbbf24",
}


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
			_setup_wear_anchors()
			_cache_dress_materials()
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


func get_active_3d_accessories() -> Dictionary:
	return _active_accessories.duplicate()


func apply_worn(worn: Dictionary) -> void:
	if _model_root == null:
		_pending_worn = worn.duplicate(true)
		_has_pending_worn = true
		return
	_setup_wear_anchors()
	_cache_dress_materials()

	_apply_hat_slot(str(worn.get("mia_hat", "")).strip_edges())
	_apply_eyes_slot(str(worn.get("mia_eyes", "")).strip_edges())
	_apply_mouth_slot(str(worn.get("mia_mouth", "")).strip_edges())
	_apply_dress_slot(str(worn.get("mia_dress", "")).strip_edges())
	_apply_shoes_slot(str(worn.get("mia_shoes", "")).strip_edges())


func _setup_wear_anchors() -> void:
	if _model_root == null or not _slot_nodes.is_empty():
		return
	if _skeleton != null and _skeleton.find_bone("head") >= 0:
		var ha := BoneAttachment3D.new()
		ha.name = "WearHeadAttachment"
		ha.bone_name = "head"
		_skeleton.add_child(ha)
		_head_anchor = ha
	else:
		var ha_fb := Node3D.new()
		ha_fb.name = "WearHeadFallback"
		ha_fb.position = Vector3(0.0, 1.38, 0.01)
		_model_root.add_child(ha_fb)
		_head_anchor = ha_fb

	if _skeleton != null and _skeleton.find_bone("skirt") >= 0:
		var sa := BoneAttachment3D.new()
		sa.name = "WearSkirtAttachment"
		sa.bone_name = "skirt"
		_skeleton.add_child(sa)
		_skirt_anchor = sa
		_skirt_anchor_world_y = 0.74
	elif _skeleton != null and _skeleton.find_bone("hips") >= 0:
		var ha_hips := BoneAttachment3D.new()
		ha_hips.name = "WearHipsAttachment"
		ha_hips.bone_name = "hips"
		_skeleton.add_child(ha_hips)
		_skirt_anchor = ha_hips
		_skirt_anchor_world_y = 0.78
	else:
		var sa_fb := Node3D.new()
		sa_fb.name = "WearSkirtFallback"
		sa_fb.position = Vector3(0.0, 0.74, 0.0)
		_model_root.add_child(sa_fb)
		_skirt_anchor = sa_fb
		_skirt_anchor_world_y = 0.74

	for slot_name in ["mia_hat", "mia_eyes", "mia_mouth"]:
		var n := Node3D.new()
		n.name = "Slot_" + slot_name
		_head_anchor.add_child(n)
		_slot_nodes[slot_name] = n

	var shoes_node := Node3D.new()
	shoes_node.name = "Slot_mia_shoes"
	shoes_node.position = Vector3(0.0, 0.05 - _skirt_anchor_world_y, 0.39)
	_skirt_anchor.add_child(shoes_node)
	_slot_nodes["mia_shoes"] = shoes_node


func _cache_dress_materials() -> void:
	if _model_root == null or not _dress_materials.is_empty():
		return
	_scan_dress_meshes(_model_root)


func _scan_dress_meshes(node: Node) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			for s_idx in range(mi.mesh.get_surface_count()):
				var mat := mi.get_active_material(s_idx)
				if mat is BaseMaterial3D:
					var mname := mat.resource_name.to_lower()
					if "dress" in mname or "gown" in mname:
						var dup := mat.duplicate() as BaseMaterial3D
						mi.set_surface_override_material(s_idx, dup)
						_dress_materials.append({"mat": dup, "orig_color": dup.albedo_color})
	for ch in node.get_children():
		_scan_dress_meshes(ch)


func _clear_slot_node(slot_name: String) -> Node3D:
	var n := _slot_nodes.get(slot_name) as Node3D
	if n == null:
		return null
	for ch in n.get_children():
		ch.queue_free()
	return n


func _make_glossy_mat(col: Color, metallic: float = 0.08, roughness: float = 0.20, alpha: float = 1.0) -> StandardMaterial3D:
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


func _apply_dress_slot(item_id: String) -> void:
	if item_id.is_empty():
		for entry in _dress_materials:
			var mat: BaseMaterial3D = entry["mat"]
			mat.albedo_color = entry["orig_color"]
		_active_accessories.erase("mia_dress")
		return

	var hex_col := str(DRESS_COLOR_FALLBACKS.get(item_id, ""))
	if hex_col.is_empty():
		var item := ShopCatalog.get_item(item_id)
		hex_col = str(item.get("color", ""))
	if hex_col.is_empty():
		for entry in _dress_materials:
			var mat: BaseMaterial3D = entry["mat"]
			mat.albedo_color = entry["orig_color"]
		_active_accessories.erase("mia_dress")
		return

	var target_col := Color(hex_col)
	for entry in _dress_materials:
		var mat: BaseMaterial3D = entry["mat"]
		mat.albedo_color = target_col
	_active_accessories["mia_dress"] = item_id


func _apply_hat_slot(item_id: String) -> void:
	var root := _clear_slot_node("mia_hat")
	if root == null or item_id.is_empty():
		_active_accessories.erase("mia_hat")
		return

	var built := true
	match item_id:
		"roupa1": # Gorra azul
			var blue_m := _make_glossy_mat(Color("#2563eb"), 0.05, 0.25)
			var white_m := _make_glossy_mat(Color("#f8fafc"), 0.02, 0.30)
			var dome := SphereMesh.new()
			dome.radius = 0.215
			dome.height = 0.26
			_add_part(root, dome, blue_m, Vector3(0.0, 0.17, -0.005), Vector3.ZERO, Vector3(1.02, 0.72, 1.02))
			var visor := CylinderMesh.new()
			visor.top_radius = 0.165
			visor.bottom_radius = 0.175
			visor.height = 0.018
			_add_part(root, visor, blue_m, Vector3(0.0, 0.155, 0.155), Vector3(10.0, 0.0, 0.0), Vector3(1.0, 1.0, 0.82))
			var badge := SphereMesh.new()
			badge.radius = 0.036
			badge.height = 0.072
			_add_part(root, badge, white_m, Vector3(0.0, 0.215, 0.195), Vector3.ZERO, Vector3(1.2, 0.9, 0.35))
			var btn := SphereMesh.new()
			btn.radius = 0.018
			btn.height = 0.024
			_add_part(root, btn, white_m, Vector3(0.0, 0.268, -0.005))
		"roupa2": # Chistera
			var black_m := _make_glossy_mat(Color("#1e1b2e"), 0.15, 0.22)
			var band_m := _make_glossy_mat(Color("#e11d48"), 0.12, 0.25)
			var brim := CylinderMesh.new()
			brim.top_radius = 0.24
			brim.bottom_radius = 0.245
			brim.height = 0.022
			_add_part(root, brim, black_m, Vector3(0.0, 0.265, 0.0), Vector3(-6.0, 0.0, 0.0))
			var crown := CylinderMesh.new()
			crown.top_radius = 0.165
			crown.bottom_radius = 0.145
			crown.height = 0.24
			_add_part(root, crown, black_m, Vector3(0.0, 0.385, -0.012), Vector3(-6.0, 0.0, 0.0))
			var band := CylinderMesh.new()
			band.top_radius = 0.152
			band.bottom_radius = 0.149
			band.height = 0.042
			_add_part(root, band, band_m, Vector3(0.0, 0.295, -0.003), Vector3(-6.0, 0.0, 0.0))
		"roupa3": # Sombrero dorado RARO
			var gold_m := _make_glossy_mat(Color("#fbbf24"), 0.35, 0.24)
			var ribbon_m := _make_glossy_mat(Color("#f472b6"), 0.10, 0.22)
			var brim := CylinderMesh.new()
			brim.top_radius = 0.31
			brim.bottom_radius = 0.33
			brim.height = 0.020
			_add_part(root, brim, gold_m, Vector3(0.0, 0.255, 0.005), Vector3(-5.0, 0.0, 0.0))
			var crown := CylinderMesh.new()
			crown.top_radius = 0.15
			crown.bottom_radius = 0.175
			crown.height = 0.14
			_add_part(root, crown, gold_m, Vector3(0.0, 0.325, -0.002), Vector3(-5.0, 0.0, 0.0))
			var ribbon := CylinderMesh.new()
			ribbon.top_radius = 0.176
			ribbon.bottom_radius = 0.179
			ribbon.height = 0.036
			_add_part(root, ribbon, ribbon_m, Vector3(0.0, 0.278, 0.003), Vector3(-5.0, 0.0, 0.0))
			var flower := SphereMesh.new()
			flower.radius = 0.038
			flower.height = 0.06
			_add_part(root, flower, ribbon_m, Vector3(0.165, 0.285, 0.095))
		"acc4": # Cuerno unicornio RARO
			var horn_m := _make_glossy_mat(Color("#fde68a"), 0.45, 0.18)
			var pink_m := _make_glossy_mat(Color("#f472b6"), 0.10, 0.22)
			var lav_m := _make_glossy_mat(Color("#c084fc"), 0.10, 0.22)
			var horn := CylinderMesh.new()
			horn.top_radius = 0.004
			horn.bottom_radius = 0.044
			horn.height = 0.25
			_add_part(root, horn, horn_m, Vector3(0.0, 0.365, 0.11), Vector3(24.0, 0.0, 0.0))
			for idx in range(3):
				var col_m := pink_m if idx % 2 == 0 else lav_m
				var fl := SphereMesh.new()
				fl.radius = 0.034
				fl.height = 0.048
				_add_part(root, fl, col_m, Vector3((idx - 1) * 0.055, 0.258, 0.095))
		"acc5": # Corona real RARO
			var gold_m := _make_glossy_mat(Color("#fbbf24"), 0.72, 0.18)
			var ruby_m := _make_glossy_mat(Color("#ef4444"), 0.15, 0.08)
			var sapph_m := _make_glossy_mat(Color("#3b82f6"), 0.15, 0.08)
			var base_ring := CylinderMesh.new()
			base_ring.top_radius = 0.145
			base_ring.bottom_radius = 0.135
			base_ring.height = 0.065
			_add_part(root, base_ring, gold_m, Vector3(0.0, 0.295, 0.015))
			for i in range(6):
				var ang := float(i) * TAU / 6.0
				var px := sin(ang) * 0.136
				var pz := 0.015 + cos(ang) * 0.136
				var peak := CylinderMesh.new()
				peak.top_radius = 0.005
				peak.bottom_radius = 0.030
				peak.height = 0.085
				_add_part(root, peak, gold_m, Vector3(px, 0.365, pz))
				var tip := SphereMesh.new()
				tip.radius = 0.016
				tip.height = 0.032
				_add_part(root, tip, ruby_m if i % 2 == 0 else sapph_m, Vector3(px, 0.412, pz))
		"acc8": # Arcoíris en la cabeza
			var arc_colors := ["#ef4444", "#f97316", "#facc15", "#22c55e", "#3b82f6", "#a855f7"]
			var cloud_m := _make_glossy_mat(Color("#ffffff"), 0.02, 0.28)
			for ci in range(arc_colors.size()):
				var cm := _make_glossy_mat(Color(arc_colors[ci]), 0.05, 0.22)
				var rad := 0.255 - float(ci) * 0.016
				for si in range(7):
					var t := (float(si) / 6.0 - 0.5) * PI * 0.88
					var seg := BoxMesh.new()
					seg.size = Vector3(0.065, 0.020, 0.040)
					_add_part(root, seg, cm, Vector3(sin(t) * rad, 0.22 + cos(t) * rad, 0.01), Vector3(0.0, 0.0, -rad_to_deg(t)))
			for sx: float in [-1.0, 1.0]:
				for offset in [Vector3(0.0, 0.0, 0.0), Vector3(0.03 * sx, 0.02, 0.01), Vector3(-0.02 * sx, 0.015, -0.01)]:
					var puff := SphereMesh.new()
					puff.radius = 0.042
					puff.height = 0.075
					_add_part(root, puff, cloud_m, Vector3(sx * 0.23, 0.24, 0.015) + offset)
		_:
			built = false

	if built:
		_active_accessories["mia_hat"] = item_id
	else:
		_active_accessories.erase("mia_hat")


func _apply_eyes_slot(item_id: String) -> void:
	var root := _clear_slot_node("mia_eyes")
	if root == null or item_id.is_empty():
		_active_accessories.erase("mia_eyes")
		return

	var built := true
	match item_id:
		"acc1": # Gafas de ver
			var frame_m := _make_glossy_mat(Color("#78350f"), 0.45, 0.20)
			var lens_m := _make_glossy_mat(Color("#e0f2fe"), 0.10, 0.05, 0.28)
			for sx: float in [-1.0, 1.0]:
				var rim := TorusMesh.new()
				rim.inner_radius = 0.044
				rim.outer_radius = 0.056
				_add_part(root, rim, frame_m, Vector3(sx * 0.078, 0.035, 0.222), Vector3(90.0, 0.0, 0.0))
				var lens := CylinderMesh.new()
				lens.top_radius = 0.046
				lens.bottom_radius = 0.046
				lens.height = 0.008
				_add_part(root, lens, lens_m, Vector3(sx * 0.078, 0.035, 0.220), Vector3(90.0, 0.0, 0.0))
				var arm := BoxMesh.new()
				arm.size = Vector3(0.012, 0.012, 0.17)
				_add_part(root, arm, frame_m, Vector3(sx * 0.145, 0.038, 0.14))
			var bridge := BoxMesh.new()
			bridge.size = Vector3(0.055, 0.010, 0.012)
			_add_part(root, bridge, frame_m, Vector3(0.0, 0.040, 0.222))
		"acc2": # Gafas de sol
			var frame_m := _make_glossy_mat(Color("#18181b"), 0.25, 0.14)
			var lens_m := _make_glossy_mat(Color("#09090b"), 0.35, 0.06, 0.92)
			for sx: float in [-1.0, 1.0]:
				var frame := BoxMesh.new()
				frame.size = Vector3(0.112, 0.088, 0.022)
				_add_part(root, frame, frame_m, Vector3(sx * 0.078, 0.035, 0.222))
				var lens := BoxMesh.new()
				lens.size = Vector3(0.094, 0.070, 0.026)
				_add_part(root, lens, lens_m, Vector3(sx * 0.078, 0.035, 0.224))
				var arm := BoxMesh.new()
				arm.size = Vector3(0.014, 0.018, 0.175)
				_add_part(root, arm, frame_m, Vector3(sx * 0.145, 0.042, 0.138))
			var bridge := BoxMesh.new()
			bridge.size = Vector3(0.056, 0.020, 0.018)
			_add_part(root, bridge, frame_m, Vector3(0.0, 0.052, 0.224))
		"acc3": # Gafas de bucear
			var aqua_m := _make_glossy_mat(Color("#06b6d4"), 0.10, 0.20)
			var glass_m := _make_glossy_mat(Color("#a5f3fc"), 0.15, 0.05, 0.48)
			var snork_m := _make_glossy_mat(Color("#facc15"), 0.10, 0.22)
			var mask_rim := BoxMesh.new()
			mask_rim.size = Vector3(0.245, 0.105, 0.038)
			_add_part(root, mask_rim, aqua_m, Vector3(0.0, 0.038, 0.218))
			var visor := BoxMesh.new()
			visor.size = Vector3(0.218, 0.080, 0.042)
			_add_part(root, visor, glass_m, Vector3(0.0, 0.038, 0.222))
			var strap := CylinderMesh.new()
			strap.top_radius = 0.206
			strap.bottom_radius = 0.206
			strap.height = 0.034
			_add_part(root, strap, aqua_m, Vector3(0.0, 0.038, 0.01))
			var snork := CylinderMesh.new()
			snork.top_radius = 0.016
			snork.bottom_radius = 0.016
			snork.height = 0.24
			_add_part(root, snork, snork_m, Vector3(0.185, 0.09, 0.12), Vector3(0.0, 0.0, -8.0))
		_:
			built = false

	if built:
		_active_accessories["mia_eyes"] = item_id
	else:
		_active_accessories.erase("mia_eyes")


func _apply_mouth_slot(item_id: String) -> void:
	var root := _clear_slot_node("mia_mouth")
	if root == null or item_id.is_empty():
		_active_accessories.erase("mia_mouth")
		return

	if item_id == "acc12": # Piruleta
		var stick_m := _make_glossy_mat(Color("#f8fafc"), 0.05, 0.25)
		var candy_m := _make_glossy_mat(Color("#ec4899"), 0.12, 0.08)
		var swirl_m := _make_glossy_mat(Color("#fef08a"), 0.10, 0.10)
		var stick := CylinderMesh.new()
		stick.top_radius = 0.008
		stick.bottom_radius = 0.008
		stick.height = 0.16
		_add_part(root, stick, stick_m, Vector3(0.08, -0.10, 0.235), Vector3(24.0, 0.0, -32.0))
		var disc := CylinderMesh.new()
		disc.top_radius = 0.062
		disc.bottom_radius = 0.062
		disc.height = 0.022
		_add_part(root, disc, candy_m, Vector3(0.125, -0.16, 0.265), Vector3(90.0, 12.0, 0.0))
		var swirl := TorusMesh.new()
		swirl.inner_radius = 0.024
		swirl.outer_radius = 0.040
		_add_part(root, swirl, swirl_m, Vector3(0.125, -0.16, 0.273), Vector3(90.0, 12.0, 0.0))
		_active_accessories["mia_mouth"] = item_id
	else:
		_active_accessories.erase("mia_mouth")


func _apply_shoes_slot(item_id: String) -> void:
	var root := _clear_slot_node("mia_shoes")
	if root == null or item_id.is_empty():
		_active_accessories.erase("mia_shoes")
		return

	var built := true
	var main_col := Color("#f472b6")
	var accent_col := Color("#fbbf24")
	var alpha := 1.0
	var is_boot := false
	var is_ballet := false

	match item_id:
		"shoe_princesa_rosa":
			main_col = Color("#f472b6")
			accent_col = Color("#fde047")
		"shoe_cristal":
			main_col = Color("#bae6fd")
			accent_col = Color("#ffffff")
			alpha = 0.78
		"shoe_princesa_oro":
			main_col = Color("#fbbf24")
			accent_col = Color("#ef4444")
		"shoe_bailarina":
			main_col = Color("#f9a8d4")
			accent_col = Color("#ec4899")
			is_ballet = true
		"shoe_bailarina_lila":
			main_col = Color("#c084fc")
			accent_col = Color("#7e22ce")
			is_ballet = true
		"shoe_botitas":
			main_col = Color("#6366f1")
			accent_col = Color("#facc15")
			is_boot = true
		_:
			built = false

	if not built:
		_active_accessories.erase("mia_shoes")
		return

	var shoe_m := _make_glossy_mat(main_col, 0.28 if item_id == "shoe_princesa_oro" else 0.12, 0.12, alpha)
	var acc_m := _make_glossy_mat(accent_col, 0.35, 0.15)
	var sole_m := _make_glossy_mat(Color("#475569"), 0.05, 0.45)

	for sx: float in [-1.0, 1.0]:
		var x_pos: float = sx * 0.125
		var base := SphereMesh.new()
		base.radius = 0.058
		base.height = 0.072
		_add_part(root, base, shoe_m, Vector3(x_pos, 0.0, 0.0), Vector3.ZERO, Vector3(0.95, 0.68, 1.45))

		var sole := CylinderMesh.new()
		sole.top_radius = 0.056
		sole.bottom_radius = 0.058
		sole.height = 0.016
		_add_part(root, sole, sole_m, Vector3(x_pos, -0.025, 0.0), Vector3.ZERO, Vector3(0.95, 1.0, 1.42))

		if is_boot:
			var shaft := CylinderMesh.new()
			shaft.top_radius = 0.052
			shaft.bottom_radius = 0.048
			shaft.height = 0.115
			_add_part(root, shaft, shoe_m, Vector3(x_pos, 0.055, -0.022))
			var star := SphereMesh.new()
			star.radius = 0.022
			star.height = 0.036
			_add_part(root, star, acc_m, Vector3(x_pos + sx * 0.042, 0.075, -0.015))
		elif is_ballet:
			var ribbon := TorusMesh.new()
			ribbon.inner_radius = 0.036
			ribbon.outer_radius = 0.048
			_add_part(root, ribbon, acc_m, Vector3(x_pos, 0.042, -0.015))
		else:
			var gem := SphereMesh.new()
			gem.radius = 0.020
			gem.height = 0.024
			_add_part(root, gem, acc_m, Vector3(x_pos, 0.024, 0.048))

	_active_accessories["mia_shoes"] = item_id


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
