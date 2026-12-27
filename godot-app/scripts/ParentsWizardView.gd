class_name ParentsWizardView
extends ColorRect

signal plan_created(plan: Dictionary, added_count: int)
signal closed

const CARD_BG := Color(0.18, 0.13, 0.30, 0.98)
const SUB_BG := Color(0.99, 0.97, 0.91, 0.98)
const DARK_OUTLINE := Color(0.14, 0.10, 0.22, 1.0)

var ocr_transport: Callable
var exam_transport: Callable
var sync_plans_transport: Callable

var _store: ProgressStore
var _bank: ExerciseBank
var _photo_picker: AndroidPhotoPicker
var _awaiting_picker: bool = false

var _step: int = 1
var _selected_subject: String = "mat"
var _photos_count: int = 0
var _generated_exercises: Array = []

var _panel: PanelContainer
var _header_label: Label
var _status_label: Label

# Step 1
var _step1_box: VBoxContainer
var _subject_buttons: Dictionary = {}
var _title_edit: LineEdit
var _date_edit: LineEdit

# Step 2
var _step2_box: VBoxContainer
var _photos_btn: CartoonButton
var _ocr_edit: TextEdit
var _topics_edit: LineEdit
var _step2_next_btn: CartoonButton

# Step 3
var _step3_box: VBoxContainer
var _preview_label: Label
var _regen_btn: CartoonButton
var _save_btn: CartoonButton


func _ready() -> void:
	visible = false
	color = Color(0.06, 0.04, 0.12, 0.78)
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	z_index = 85
	_build_ui()


func setup(store: ProgressStore, bank: ExerciseBank, photo_picker: AndroidPhotoPicker = null) -> void:
	_store = store
	_bank = bank
	if _photo_picker != photo_picker:
		_photo_picker = photo_picker
		if _photo_picker != null and not _photo_picker.photos_selected.is_connected(_on_picker_photos_selected):
			_photo_picker.photos_selected.connect(_on_picker_photos_selected)
			_photo_picker.cancelled.connect(func() -> void: _awaiting_picker = false)


func is_awaiting_picker() -> bool:
	return _awaiting_picker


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


func _make_btn(label_text: String, accent: Color, height: int = 44, font_size: int = 15) -> CartoonButton:
	var btn := CartoonButton.new()
	btn.accent_color = accent
	btn.text = label_text
	btn.custom_minimum_size = Vector2(0, height)
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.add_theme_font_size_override("font_size", font_size)
	return btn


func _build_ui() -> void:
	if _panel != null:
		return

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(center)

	_panel = PanelContainer.new()
	_panel.custom_minimum_size = Vector2(680, 480)
	_panel.add_theme_stylebox_override("panel", _make_box_style(CARD_BG, 24, 20, 16))
	center.add_child(_panel)

	var root := VBoxContainer.new()
	root.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_theme_constant_override("separation", 10)
	_panel.add_child(root)

	var top_row := HBoxContainer.new()
	top_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_row.add_theme_constant_override("separation", 8)
	root.add_child(top_row)

	_header_label = Label.new()
	_header_label.text = "📝 Crear prueba · Paso 1/3"
	_header_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_header_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_header_label.add_theme_font_size_override("font_size", 20)
	top_row.add_child(_header_label)

	var close_btn := _make_btn("✖", Color(0.55, 0.44, 0.62, 1.0), 40, 16)
	close_btn.size_flags_horizontal = Control.SIZE_SHRINK_END
	close_btn.custom_minimum_size = Vector2(48, 40)
	close_btn.pressed.connect(close_wizard)
	top_row.add_child(close_btn)

	_status_label = Label.new()
	_status_label.text = ""
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status_label.add_theme_font_size_override("font_size", 14)
	_status_label.add_theme_color_override("font_color", Color(1.0, 0.88, 0.56, 1.0))
	_status_label.visible = false
	root.add_child(_status_label)

	# --- PASO 1: Materia, título, fecha ---
	_step1_box = VBoxContainer.new()
	_step1_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_step1_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_step1_box.add_theme_constant_override("separation", 10)
	root.add_child(_step1_box)

	var subj_lbl := Label.new()
	subj_lbl.text = "1. Elige la materia:"
	subj_lbl.add_theme_font_size_override("font_size", 16)
	_step1_box.add_child(subj_lbl)

	var subj_grid := GridContainer.new()
	subj_grid.columns = 3
	subj_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	subj_grid.add_theme_constant_override("h_separation", 8)
	subj_grid.add_theme_constant_override("v_separation", 8)
	_step1_box.add_child(subj_grid)

	_subject_buttons.clear()
	for meta in ExerciseBank.SUBJECT_META:
		var sid := str(meta.get("id", ""))
		var sbtn := _make_btn("%s %s" % [str(meta.get("em", "📘")), str(meta.get("name", sid))], Color(0.36, 0.42, 0.66, 1.0), 46, 14)
		sbtn.pressed.connect(func() -> void:
			_selected_subject = sid
			_refresh_subject_buttons()
		)
		subj_grid.add_child(sbtn)
		_subject_buttons[sid] = sbtn

	_title_edit = LineEdit.new()
	_title_edit.name = "WizardTitleEdit"
	_title_edit.placeholder_text = "Título de la prueba (ej: Tema 4 · Las plantas)"
	_title_edit.custom_minimum_size = Vector2(0, 44)
	_title_edit.add_theme_font_size_override("font_size", 16)
	_step1_box.add_child(_title_edit)

	_date_edit = LineEdit.new()
	_date_edit.name = "WizardDateEdit"
	_date_edit.placeholder_text = "Fecha del examen (YYYY-MM-DD)"
	_date_edit.custom_minimum_size = Vector2(0, 44)
	_date_edit.add_theme_font_size_override("font_size", 16)
	_step1_box.add_child(_date_edit)

	var step1_next := _make_btn("Siguiente (Fotos / Temas) ➡️", Color(0.20, 0.74, 0.42, 1.0), 48, 16)
	step1_next.name = "WizardStep1Next"
	step1_next.pressed.connect(func() -> void: go_to_step(2))
	_step1_box.add_child(step1_next)

	# --- PASO 2: Fotos OCR acumulativas + texto/temas ---
	_step2_box = VBoxContainer.new()
	_step2_box.visible = false
	_step2_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_step2_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_step2_box.add_theme_constant_override("separation", 8)
	root.add_child(_step2_box)

	_photos_btn = _make_btn("📷 Añadir fotos del libro/cuaderno (0)", Color(0.18, 0.68, 0.88, 1.0), 44, 15)
	_photos_btn.name = "WizardAddPhotosButton"
	_photos_btn.pressed.connect(_on_add_photos_pressed)
	_step2_box.add_child(_photos_btn)

	_ocr_edit = TextEdit.new()
	_ocr_edit.name = "WizardOcrTextEdit"
	_ocr_edit.placeholder_text = "Aquí aparecerá el texto de las fotos (o escríbelo manualmente)..."
	_ocr_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ocr_edit.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_ocr_edit.custom_minimum_size = Vector2(0, 150)
	_ocr_edit.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	_ocr_edit.add_theme_font_size_override("font_size", 14)
	_step2_box.add_child(_ocr_edit)

	_topics_edit = LineEdit.new()
	_topics_edit.name = "WizardTopicsEdit"
	_topics_edit.placeholder_text = "Temas clave (ej: partes de la planta, fotosíntesis)"
	_topics_edit.custom_minimum_size = Vector2(0, 42)
	_topics_edit.add_theme_font_size_override("font_size", 15)
	_step2_box.add_child(_topics_edit)

	var step2_nav := HBoxContainer.new()
	step2_nav.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	step2_nav.add_theme_constant_override("separation", 8)
	_step2_box.add_child(step2_nav)

	var step2_back := _make_btn("⬅️ Atrás", Color(0.45, 0.42, 0.62, 1.0), 46, 15)
	step2_back.pressed.connect(func() -> void: go_to_step(1))
	step2_nav.add_child(step2_back)

	_step2_next_btn = _make_btn("✨ Generar ejercicios ➡️", Color(0.55, 0.42, 0.96, 1.0), 46, 15)
	_step2_next_btn.name = "WizardStep2Generate"
	_step2_next_btn.pressed.connect(_on_step2_generate_pressed)
	step2_nav.add_child(_step2_next_btn)

	# --- PASO 3: Revisar, guardar, injetar y sincronizar ---
	_step3_box = VBoxContainer.new()
	_step3_box.visible = false
	_step3_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_step3_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_step3_box.add_theme_constant_override("separation", 10)
	root.add_child(_step3_box)

	var preview_card := PanelContainer.new()
	preview_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	preview_card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	preview_card.add_theme_stylebox_override("panel", _make_box_style(SUB_BG, 16, 12, 10))
	_step3_box.add_child(preview_card)

	var preview_scroll := ScrollContainer.new()
	preview_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	preview_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	preview_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	preview_card.add_child(preview_scroll)

	_preview_label = Label.new()
	_preview_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_preview_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_preview_label.add_theme_font_size_override("font_size", 14)
	_preview_label.add_theme_color_override("font_color", DARK_OUTLINE)
	_preview_label.text = "Generando ejercicios..."
	preview_scroll.add_child(_preview_label)

	var step3_nav := HBoxContainer.new()
	step3_nav.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	step3_nav.add_theme_constant_override("separation", 8)
	_step3_box.add_child(step3_nav)

	var step3_back := _make_btn("⬅️ Atrás", Color(0.45, 0.42, 0.62, 1.0), 46, 15)
	step3_back.pressed.connect(func() -> void: go_to_step(2))
	step3_nav.add_child(step3_back)

	_regen_btn = _make_btn("🔄 Regenerar", Color(0.96, 0.62, 0.18, 1.0), 46, 15)
	_regen_btn.pressed.connect(func() -> void: generate_step3_exercises())
	step3_nav.add_child(_regen_btn)

	_save_btn = _make_btn("💾 Guardar plan", Color(0.20, 0.74, 0.42, 1.0), 46, 15)
	_save_btn.name = "WizardSavePlanButton"
	_save_btn.pressed.connect(func() -> void: confirm_and_save_plan())
	step3_nav.add_child(_save_btn)

	_refresh_subject_buttons()


func _refresh_subject_buttons() -> void:
	for sid in _subject_buttons.keys():
		var btn: CartoonButton = _subject_buttons[sid]
		btn.accent_color = Color(0.96, 0.64, 0.18, 1.0) if str(sid) == _selected_subject else Color(0.36, 0.42, 0.66, 1.0)


func _set_status(msg: String) -> void:
	if _status_label == null:
		return
	_status_label.text = msg
	_status_label.visible = not msg.is_empty()


func open_wizard() -> void:
	_build_ui()
	_selected_subject = "mat"
	_photos_count = 0
	_generated_exercises.clear()
	_title_edit.text = ""
	_date_edit.text = Time.get_date_string_from_system()
	_ocr_edit.text = ""
	_topics_edit.text = ""
	_photos_btn.text = "📷 Añadir fotos del libro/cuaderno (0)"
	_set_status("")
	_refresh_subject_buttons()
	go_to_step(1)
	visible = true


func close_wizard() -> void:
	_awaiting_picker = false
	visible = false
	closed.emit()


func get_current_step() -> int:
	return _step


func go_to_step(step: int) -> void:
	_build_ui()
	_step = clampi(step, 1, 3)
	_step1_box.visible = (_step == 1)
	_step2_box.visible = (_step == 2)
	_step3_box.visible = (_step == 3)
	_header_label.text = "📝 Crear prueba · Paso %d/3" % _step
	_set_status("")


func set_step1_data(subject_id: String, title: String, date_str: String) -> void:
	_build_ui()
	var clean_subj := subject_id.strip_edges().to_lower()
	if _subject_buttons.has(clean_subj):
		_selected_subject = clean_subj
	_title_edit.text = title.strip_edges()
	_date_edit.text = date_str.strip_edges() if not date_str.strip_edges().is_empty() else Time.get_date_string_from_system()
	_refresh_subject_buttons()


func set_step2_text(text: String, topics: String = "") -> void:
	_build_ui()
	_ocr_edit.text = text
	_topics_edit.text = topics


func get_ocr_text() -> String:
	return _ocr_edit.text if _ocr_edit != null else ""


func get_generated_exercises() -> Array:
	return _generated_exercises.duplicate(true)


func _on_add_photos_pressed() -> void:
	if _photo_picker == null:
		_set_status("Selector de fotos no disponible.")
		return
	_awaiting_picker = true
	_photo_picker.open_picker(true)


func _on_picker_photos_selected(paths: Array[String]) -> void:
	if not _awaiting_picker:
		return
	_awaiting_picker = false
	add_photo_paths_ocr(paths)


func add_photo_paths_ocr(paths: Array[String]) -> Dictionary:
	var data_urls: Array = []
	for p in paths:
		var clean := str(p).strip_edges()
		if clean.begins_with("data:image/"):
			data_urls.append(clean)
		else:
			var url := ApiClient.image_file_to_data_url(clean)
			if not url.is_empty():
				data_urls.append(url)
	return await process_ocr_images(data_urls)


func process_ocr_images(images_data_urls: Array) -> Dictionary:
	_build_ui()
	if images_data_urls.is_empty():
		_set_status("No se pudieron cargar las imágenes.")
		return {"ok": false, "text": "", "error": "no_images"}
	_photos_btn.disabled = true
	_set_status("🔍 Leyendo %d foto(s) con IA..." % images_data_urls.size())
	var res: Dictionary = {}
	if ocr_transport.is_valid():
		res = await ocr_transport.call(images_data_urls)
	elif has_node("/root/ApiClient"):
		res = await ApiClient.send_ocr(images_data_urls)
	else:
		res = {"ok": false, "text": "", "error": "no_api"}
	if not is_instance_valid(self):
		return res
	_photos_btn.disabled = false
	var ocr_txt := str(res.get("text", "")).strip_edges()
	if bool(res.get("ok", false)) and not ocr_txt.is_empty():
		_photos_count += images_data_urls.size()
		_photos_btn.text = "📷 Añadir fotos del libro/cuaderno (%d)" % _photos_count
		var cur := _ocr_edit.text.strip_edges()
		_ocr_edit.text = ocr_txt if cur.is_empty() else (cur + "\n\n" + ocr_txt)
		_set_status("✅ Texto extraído (%d foto(s)). Puedes editarlo si quieres." % _photos_count)
	else:
		_set_status("⚠️ Error OCR: %s" % str(res.get("error", "fallo")))
	return res


func _on_step2_generate_pressed() -> void:
	var txt := _ocr_edit.text.strip_edges()
	var topics := _topics_edit.text.strip_edges()
	if txt.is_empty() and topics.is_empty():
		_set_status("Añade una foto o escribe los temas antes de continuar.")
		return
	go_to_step(3)
	await generate_step3_exercises()


func generate_step3_exercises() -> Dictionary:
	_build_ui()
	var txt := _ocr_edit.text.strip_edges()
	var topics := _topics_edit.text.strip_edges()
	if txt.is_empty() and topics.is_empty():
		_set_status("Falta texto o temas para generar ejercicios.")
		return {"ok": false, "ejercicios": [], "error": "empty_input"}

	_save_btn.disabled = true
	_regen_btn.disabled = true
	_preview_label.text = "✨ Mía está creando los ejercicios del examen..."
	_set_status("")

	var res: Dictionary = {}
	if exam_transport.is_valid():
		res = await exam_transport.call(txt, topics, _selected_subject)
	elif has_node("/root/ApiClient"):
		res = await ApiClient.send_exam(txt, topics, _selected_subject)
	else:
		res = {"ok": false, "ejercicios": [], "error": "no_api"}

	if not is_instance_valid(self):
		return res

	_regen_btn.disabled = false
	var raw_items: Variant = res.get("ejercicios", [])
	var items: Array = raw_items if raw_items is Array else []
	if bool(res.get("ok", false)) and not items.is_empty():
		_generated_exercises = items.duplicate(true)
		_save_btn.disabled = false
		var lines: Array[String] = ["✅ %d ejercicios generados:" % _generated_exercises.size()]
		for i in range(_generated_exercises.size()):
			var ex: Variant = _generated_exercises[i]
			if ex is Dictionary:
				lines.append("%d. %s" % [i + 1, str((ex as Dictionary).get("q", ""))])
		_preview_label.text = "\n".join(lines)
	else:
		_generated_exercises.clear()
		_save_btn.disabled = true
		_preview_label.text = "⚠️ No se pudieron generar ejercicios: %s" % str(res.get("error", "error"))
	return res


func _subject_label(sid: String) -> String:
	for meta in ExerciseBank.SUBJECT_META:
		if str(meta.get("id", "")) == sid:
			return str(meta.get("name", sid))
	return sid


func confirm_and_save_plan() -> Dictionary:
	if _generated_exercises.is_empty():
		_set_status("Genera los ejercicios primero.")
		return {"ok": false, "added": 0, "synced": false}

	var title := _title_edit.text.strip_edges()
	if title.is_empty():
		title = "Prueba de %s" % _subject_label(_selected_subject)
	var date_str := _date_edit.text.strip_edges()
	if date_str.is_empty():
		date_str = Time.get_date_string_from_system()

	var plan := {
		"id": "plan_%d" % int(Time.get_unix_time_from_system()),
		"subject": _selected_subject,
		"title": title,
		"date": date_str,
		"topics": _topics_edit.text.strip_edges(),
		"exercises": _generated_exercises.duplicate(true),
	}

	if _store != null:
		var plans := _store.get_exam_plans()
		plans.append(plan)
		_store.set_exam_plans(plans)

	var added := 0
	if _bank != null:
		added = _bank.add_exam_exercises(_generated_exercises, _selected_subject)

	var synced := false
	var fam_code := _store.get_family_code() if _store != null else ""
	if not fam_code.is_empty():
		_save_btn.disabled = true
		_set_status("☁️ Sincronizando plan con la familia...")
		var sync_res: Dictionary = {}
		var plans_to_sync := _store.get_exam_plans() if _store != null else [plan]
		if sync_plans_transport.is_valid():
			sync_res = await sync_plans_transport.call(fam_code, plans_to_sync)
		elif has_node("/root/ApiClient"):
			sync_res = await ApiClient.sync_plans(fam_code, plans_to_sync)
		synced = bool(sync_res.get("ok", false))
		if is_instance_valid(self):
			_save_btn.disabled = false

	plan_created.emit(plan, added)
	close_wizard()
	return {"ok": true, "plan": plan, "added": added, "synced": synced}
