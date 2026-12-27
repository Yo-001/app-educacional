class_name AndroidPhotoPicker
extends ColorRect

signal photos_selected(paths: Array[String])
signal fallback_file_dialog_requested
signal cancelled

const MAX_PHOTOS := 18
const THUMB_DIM := 128
const IMAGE_EXTS := ["jpg", "jpeg", "png", "webp"]
const CARD_BG := Color(0.99, 0.97, 0.91, 0.98)
const ITEM_BG := Color(0.94, 0.91, 0.84, 0.98)
const ITEM_SELECTED_BG := Color(0.80, 0.96, 0.84, 1.0)
const DARK_OUTLINE := Color(0.14, 0.10, 0.22, 1.0)

var _multi_select: bool = false
var _is_test_mode: bool = false
var _listed_paths: Array[String] = []
var _selected_paths: Array[String] = []
var _item_buttons: Array[CartoonButton] = []

var _panel: PanelContainer
var _header_label: Label
var _status_label: Label
var _grid: GridContainer
var _refresh_btn: CartoonButton
var _fallback_btn: CartoonButton
var _use_btn: CartoonButton
var _cancel_btn: CartoonButton


func _ready() -> void:
	visible = false
	color = Color(0.06, 0.04, 0.12, 0.78)
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	z_index = 90
	_build_ui()


func _build_ui() -> void:
	if _panel != null:
		return
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(center)

	_panel = PanelContainer.new()
	_panel.custom_minimum_size = Vector2(720, 460)
	_panel.add_theme_stylebox_override("panel", _make_box_style(CARD_BG, 22, 18, 16))
	center.add_child(_panel)

	var vbox := VBoxContainer.new()
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_theme_constant_override("separation", 10)
	_panel.add_child(vbox)

	_header_label = Label.new()
	_header_label.text = "📷 Elige tu foto"
	_header_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_header_label.add_theme_font_size_override("font_size", 22)
	_header_label.add_theme_color_override("font_color", DARK_OUTLINE)
	vbox.add_child(_header_label)

	_status_label = Label.new()
	_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status_label.add_theme_font_size_override("font_size", 14)
	_status_label.add_theme_color_override("font_color", Color(0.32, 0.26, 0.42, 1.0))
	_status_label.visible = false
	vbox.add_child(_status_label)

	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vbox.add_child(scroll)

	_grid = GridContainer.new()
	_grid.columns = 3
	_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_grid.add_theme_constant_override("h_separation", 10)
	_grid.add_theme_constant_override("v_separation", 10)
	scroll.add_child(_grid)

	var footer := HBoxContainer.new()
	footer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer.add_theme_constant_override("separation", 8)
	vbox.add_child(footer)

	_refresh_btn = _make_footer_btn("🔄 Atualizar", Color(0.18, 0.68, 0.88, 1.0))
	_refresh_btn.pressed.connect(_on_refresh_pressed)
	footer.add_child(_refresh_btn)

	_fallback_btn = _make_footer_btn("📂 Outro arquivo", Color(0.55, 0.42, 0.96, 1.0))
	_fallback_btn.pressed.connect(_on_fallback_pressed)
	footer.add_child(_fallback_btn)

	_use_btn = _make_footer_btn("✅ Usar (0)", Color(0.20, 0.74, 0.42, 1.0))
	_use_btn.visible = false
	_use_btn.pressed.connect(_on_use_pressed)
	footer.add_child(_use_btn)

	_cancel_btn = _make_footer_btn("✖ Cancelar", Color(0.88, 0.36, 0.42, 1.0))
	_cancel_btn.pressed.connect(_on_cancel_pressed)
	footer.add_child(_cancel_btn)


func _make_box_style(bg: Color, radius: int, pad_x: int, pad_y: int) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = bg
	box.border_color = DARK_OUTLINE
	box.border_width_left = 3
	box.border_width_top = 3
	box.border_width_right = 3
	box.border_width_bottom = 5
	box.corner_radius_top_left = radius
	box.corner_radius_top_right = radius
	box.corner_radius_bottom_left = radius
	box.corner_radius_bottom_right = radius
	box.content_margin_left = pad_x
	box.content_margin_right = pad_x
	box.content_margin_top = pad_y
	box.content_margin_bottom = pad_y
	return box


func _make_footer_btn(label_text: String, accent: Color) -> CartoonButton:
	var btn := CartoonButton.new()
	btn.accent_color = accent
	btn.text = label_text
	btn.custom_minimum_size = Vector2(0, 48)
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.add_theme_font_size_override("font_size", 15)
	return btn


func open_picker(multi_select: bool = false) -> void:
	_build_ui()
	_multi_select = multi_select
	_is_test_mode = false
	_selected_paths.clear()
	if OS.get_name() == "Android":
		var granted := OS.get_granted_permissions()
		var has_perm := granted.has("android.permission.READ_MEDIA_IMAGES") or granted.has("android.permission.READ_EXTERNAL_STORAGE")
		if not has_perm:
			OS.request_permissions()
	_listed_paths = _scan_photo_paths()
	_populate_grid()
	visible = true


func refresh_if_open() -> void:
	if not visible:
		return
	if not _is_test_mode:
		_listed_paths = _scan_photo_paths()
	_populate_grid()


func open_with_paths_for_test(paths: Array[String], multi: bool = false) -> void:
	_build_ui()
	_multi_select = multi
	_is_test_mode = true
	_selected_paths.clear()
	_listed_paths.clear()
	for p in paths:
		var clean := str(p).strip_edges()
		if not clean.is_empty() and not _listed_paths.has(clean):
			_listed_paths.append(clean)
		if _listed_paths.size() >= MAX_PHOTOS:
			break
	_populate_grid()
	visible = true


func get_listed_count() -> int:
	return _listed_paths.size()


func get_item_buttons() -> Array[CartoonButton]:
	return _item_buttons.duplicate()


func _scan_photo_paths() -> Array[String]:
	var dirs: Array[String] = []
	if OS.get_name() == "Android":
		dirs = [
			"/sdcard/DCIM/Camera",
			"/sdcard/Pictures",
			"/sdcard/Download",
			"/sdcard/DCIM/Screenshots",
		]
	else:
		for sys_dir in [OS.SYSTEM_DIR_PICTURES, OS.SYSTEM_DIR_DOWNLOADS, OS.SYSTEM_DIR_DCIM]:
			var p := OS.get_system_dir(sys_dir)
			if not p.is_empty() and not dirs.has(p):
				dirs.append(p)

	var seen := {}
	var records: Array[Dictionary] = []
	for dir_path in dirs:
		var da := DirAccess.open(dir_path)
		if da == null:
			continue
		da.list_dir_begin()
		var fname := da.get_next()
		while not fname.is_empty():
			if not da.current_is_dir():
				var ext := fname.get_extension().to_lower()
				if IMAGE_EXTS.has(ext):
					var full := dir_path.path_join(fname)
					if not seen.has(full):
						seen[full] = true
						records.append({
							"path": full,
							"mtime": int(FileAccess.get_modified_time(full)),
						})
			fname = da.get_next()
		da.list_dir_end()

	records.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a.get("mtime", 0)) > int(b.get("mtime", 0))
	)

	var out: Array[String] = []
	for i in range(mini(MAX_PHOTOS, records.size())):
		out.append(str(records[i]["path"]))
	return out


func _populate_grid() -> void:
	_build_ui()
	_item_buttons.clear()
	for ch in _grid.get_children():
		_grid.remove_child(ch)
		ch.queue_free()

	_use_btn.visible = _multi_select
	_update_use_button()

	if _listed_paths.is_empty():
		_status_label.text = "No encontramos fotos recientes aquí. Toca '📂 Outro arquivo' o '🔄 Atualizar'."
		_status_label.visible = true
		return

	_status_label.visible = false
	for p in _listed_paths:
		var is_sel := _selected_paths.has(p)
		var card := PanelContainer.new()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.add_theme_stylebox_override("panel", _make_box_style(ITEM_SELECTED_BG if is_sel else ITEM_BG, 14, 8, 8))
		_grid.add_child(card)

		var cvbox := VBoxContainer.new()
		cvbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cvbox.add_theme_constant_override("separation", 6)
		card.add_child(cvbox)

		var tex_rect := TextureRect.new()
		tex_rect.custom_minimum_size = Vector2(THUMB_DIM, THUMB_DIM)
		tex_rect.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		tex_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tex_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		var thumb := _load_thumbnail(p)
		if thumb != null:
			tex_rect.texture = thumb
		cvbox.add_child(tex_rect)

		var name_lbl := Label.new()
		name_lbl.text = p.get_file()
		name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		name_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		name_lbl.add_theme_font_size_override("font_size", 13)
		name_lbl.add_theme_color_override("font_color", DARK_OUTLINE)
		cvbox.add_child(name_lbl)

		var btn := CartoonButton.new()
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(0, 40)
		btn.add_theme_font_size_override("font_size", 14)
		if _multi_select:
			btn.text = "✅ Elegida" if is_sel else "☑️ Elegir"
			btn.accent_color = Color(0.20, 0.74, 0.42, 1.0) if is_sel else Color(0.32, 0.56, 0.94, 1.0)
		else:
			btn.text = "📷 Usar"
			btn.accent_color = Color(0.20, 0.74, 0.42, 1.0)
		var captured_path := p
		btn.pressed.connect(func() -> void:
			_on_item_pressed(captured_path)
		)
		cvbox.add_child(btn)
		_item_buttons.append(btn)


func _load_thumbnail(path: String) -> Texture2D:
	if not FileAccess.file_exists(path):
		return null
	var img := Image.load_from_file(path)
	if img == null or img.is_empty():
		return null
	var w := img.get_width()
	var h := img.get_height()
	if w > THUMB_DIM or h > THUMB_DIM:
		var scale_f := float(THUMB_DIM) / float(maxi(w, h))
		var nw := maxi(1, int(round(float(w) * scale_f)))
		var nh := maxi(1, int(round(float(h) * scale_f)))
		img.resize(nw, nh, Image.INTERPOLATE_BILINEAR)
	return ImageTexture.create_from_image(img)


func _on_item_pressed(path: String) -> void:
	if not _multi_select:
		visible = false
		var single: Array[String] = [path]
		photos_selected.emit(single)
		return
	if _selected_paths.has(path):
		_selected_paths.erase(path)
	else:
		_selected_paths.append(path)
	_populate_grid()


func _update_use_button() -> void:
	if _use_btn == null:
		return
	_use_btn.text = "✅ Usar (%d)" % _selected_paths.size()
	_use_btn.disabled = _selected_paths.is_empty()


func _on_refresh_pressed() -> void:
	if _is_test_mode:
		_populate_grid()
	else:
		_listed_paths = _scan_photo_paths()
		_populate_grid()


func _on_fallback_pressed() -> void:
	visible = false
	fallback_file_dialog_requested.emit()


func _on_use_pressed() -> void:
	if _selected_paths.is_empty():
		return
	visible = false
	var chosen: Array[String] = _selected_paths.duplicate()
	photos_selected.emit(chosen)


func _on_cancel_pressed() -> void:
	visible = false
	cancelled.emit()
