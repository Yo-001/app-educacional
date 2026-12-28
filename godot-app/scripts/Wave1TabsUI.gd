class_name Wave1TabsUI
extends Control

signal subject_practice_requested(subject: String, count: int, label: String, is_blitz: bool)
signal explain_video_requested
signal revisao_requested(rev_id: String, label: String)
signal exam_plan_requested(plan: Dictionary)
signal daily_exam_plan_requested
signal explore_topic_selected(topic_id: String)
signal explore_prev_requested
signal explore_repeat_requested
signal explore_next_requested
signal explore_back_to_list_requested
signal explore_quiz_choice_selected(choice: String)
signal explore_video_finished
signal explore_go_to_quiz_requested
signal explore_video_use_scenes_requested
signal shop_item_action_requested(item_id: String)
signal shop_board_changed
signal colorear_requested
signal minigame_launch_requested(game_id: String)

const CARD_BG := Color(0.99, 0.97, 0.91, 0.98)
const SUB_CARD_BG := Color(0.95, 0.92, 0.84, 0.98)
const DARK_OUTLINE := Color(0.14, 0.10, 0.22, 1.0)
const MUTED_TEXT := Color(0.30, 0.25, 0.40, 1.0)

var _root_vbox: VBoxContainer
var _active_mode: String = ""
var _shop_category: String = "Pegatinas"
var _selected_board_sticker_id: String = ""
var _selected_board_idx: int = -1
var _video_player: VideoStreamPlayer


func _ready() -> void:
	anchor_left = 0.52
	anchor_top = 0.04
	anchor_right = 0.98
	anchor_bottom = 0.96
	mouse_filter = Control.MOUSE_FILTER_PASS
	_ensure_root()


func _ensure_root() -> void:
	if _root_vbox != null:
		return
	_root_vbox = VBoxContainer.new()
	_root_vbox.name = "Wave1RootVBox"
	_root_vbox.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root_vbox.mouse_filter = Control.MOUSE_FILTER_PASS
	_root_vbox.add_theme_constant_override("separation", 10)
	add_child(_root_vbox)


func get_active_mode() -> String:
	return _active_mode


func get_shop_category() -> String:
	return _shop_category


func _clear_root() -> void:
	stop_video_player()
	_ensure_root()
	for ch in _root_vbox.get_children():
		_root_vbox.remove_child(ch)
		ch.queue_free()


func _make_card_style(bg: Color = CARD_BG, radius: int = 20, pad_x: int = 14, pad_y: int = 10) -> StyleBoxFlat:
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


func _make_header(text: String, accent_text_color: Color = DARK_OUTLINE) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.add_theme_stylebox_override("panel", _make_card_style(CARD_BG, 20, 14, 10))
	var lbl := Label.new()
	lbl.text = text
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl.add_theme_font_size_override("font_size", 20)
	lbl.add_theme_color_override("font_color", accent_text_color)
	panel.add_child(lbl)
	return panel


func _make_scroll_list() -> Dictionary:
	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_root_vbox.add_child(scroll)

	var vbox := VBoxContainer.new()
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.add_theme_constant_override("separation", 10)
	scroll.add_child(vbox)
	return {"scroll": scroll, "vbox": vbox}


func _make_button(label_text: String, accent: Color, min_height: int = 56, font_size: int = 18) -> CartoonButton:
	var btn := CartoonButton.new()
	btn.accent_color = accent
	btn.text = label_text
	btn.custom_minimum_size = Vector2(0, min_height)
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	btn.clip_text = false
	btn.add_theme_font_size_override("font_size", font_size)
	return btn


func _make_label(text: String, font_size: int = 16, color: Color = DARK_OUTLINE, align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var lbl := Label.new()
	lbl.text = text
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl.horizontal_alignment = align
	lbl.add_theme_font_size_override("font_size", font_size)
	lbl.add_theme_color_override("font_color", color)
	return lbl


func show_exercises_hub(subject_catalog: Array[Dictionary], pending_errors_count: int = 0) -> void:
	_clear_root()
	_active_mode = "exercises_hub"
	_root_vbox.add_child(_make_header("⭐ Ejercicios · Elige una materia", Color(0.36, 0.24, 0.72, 1.0)))

	var list_parts := _make_scroll_list()
	var content_vbox: VBoxContainer = list_parts["vbox"]

	if pending_errors_count > 0:
		var explain_btn := _make_button("🎬 Vídeo de repaso (%d errores)" % pending_errors_count, Color(0.96, 0.48, 0.16, 1.0), 62, 18)
		explain_btn.pressed.connect(func() -> void:
			explain_video_requested.emit()
		)
		content_vbox.add_child(explain_btn)

	var grid := GridContainer.new()
	grid.columns = 2
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	content_vbox.add_child(grid)

	var subject_colors := {
		"ingles": Color(0.24, 0.56, 0.94, 1.0),
		"mat": Color(0.55, 0.42, 0.96, 1.0),
		"cast": Color(0.92, 0.36, 0.42, 1.0),
		"gal": Color(0.94, 0.68, 0.18, 1.0),
		"nat": Color(0.18, 0.74, 0.44, 1.0),
		"soc": Color(0.16, 0.68, 0.84, 1.0),
	}

	for entry in subject_catalog:
		var sid := str(entry.get("id", ""))
		var em := str(entry.get("em", "📘"))
		var sname := str(entry.get("name", sid))
		var cnt := int(entry.get("count", 0))
		var color: Color = subject_colors.get(sid, Color(0.38, 0.56, 0.92, 1.0))
		var btn := _make_button("%s %s (%d)" % [em, sname, cnt], color, 62, 17)
		btn.pressed.connect(func() -> void:
			subject_practice_requested.emit(sid, 8, sname, false)
		)
		grid.add_child(btn)

	var extra_row := HBoxContainer.new()
	extra_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	extra_row.add_theme_constant_override("separation", 10)
	content_vbox.add_child(extra_row)

	var mix_btn := _make_button("🔁 Práctica mixta", Color(0.14, 0.72, 0.58, 1.0), 58, 17)
	mix_btn.pressed.connect(func() -> void:
		subject_practice_requested.emit("__srs__", 10, "Práctica mixta", false)
	)
	extra_row.add_child(mix_btn)

	var blitz_btn := _make_button("⚡ Relámpago (12)", Color(0.74, 0.36, 0.92, 1.0), 58, 17)
	blitz_btn.pressed.connect(func() -> void:
		subject_practice_requested.emit("all", 12, "Relámpago", true)
	)
	extra_row.add_child(blitz_btn)

	var colorear_btn := _make_button("🎨 Colorear y aprender", Color(0.95, 0.44, 0.62, 1.0), 54, 17)
	colorear_btn.pressed.connect(func() -> void:
		colorear_requested.emit()
	)
	content_vbox.add_child(colorear_btn)


func show_explore_list(topics: Array[Dictionary], store: ProgressStore) -> void:
	_clear_root()
	_active_mode = "explore_list"
	_root_vbox.add_child(_make_header("🌱 Explorar · Próximos temas", Color(0.10, 0.54, 0.32, 1.0)))

	var list_parts := _make_scroll_list()
	var content_vbox: VBoxContainer = list_parts["vbox"]

	for topic in topics:
		var tid := str(topic.get("id", ""))
		var em := str(topic.get("em", "🌱"))
		var materia := str(topic.get("materia", ""))
		var unidad := str(topic.get("unidad", ""))
		var resumo := str(topic.get("resumo", ""))
		var done := store != null and store.is_intro_done(tid)

		var card := PanelContainer.new()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.add_theme_stylebox_override("panel", _make_card_style(CARD_BG, 18, 12, 10))
		content_vbox.add_child(card)

		var card_vbox := VBoxContainer.new()
		card_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card_vbox.add_theme_constant_override("separation", 6)
		card.add_child(card_vbox)

		var top_row := HBoxContainer.new()
		top_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		top_row.add_theme_constant_override("separation", 8)
		card_vbox.add_child(top_row)

		var title_lbl := _make_label("%s %s — %s" % [em, materia, unidad], 16, DARK_OUTLINE)
		title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		top_row.add_child(title_lbl)

		var badge_txt := "✅ Visto" if done else "✨ Nuevo"
		if not str(topic.get("video_id", "")).strip_edges().is_empty():
			badge_txt += " · 🎬 Vídeo"
		var badge_lbl := _make_label(badge_txt, 14, Color(0.12, 0.55, 0.32, 1.0) if done else Color(0.76, 0.42, 0.06, 1.0), HORIZONTAL_ALIGNMENT_RIGHT)
		top_row.add_child(badge_lbl)

		var sum_lbl := _make_label(resumo, 14, MUTED_TEXT)
		sum_lbl.max_lines_visible = 2
		sum_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		card_vbox.add_child(sum_lbl)

		var btn := _make_button("🔁 Repetir tema" if done else "🎬 Ver con Mía + Quiz", Color(0.20, 0.74, 0.42, 1.0), 54, 16)
		btn.pressed.connect(func() -> void:
			explore_topic_selected.emit(tid)
		)
		card_vbox.add_child(btn)


func show_explore_scene(topic: Dictionary, scene: Dictionary, idx: int, total: int) -> void:
	_clear_root()
	_active_mode = "explore_scene"
	var em := str(topic.get("em", "🌱"))
	var materia := str(topic.get("materia", ""))
	_root_vbox.add_child(_make_header("%s %s · Escena %d/%d" % [em, materia, idx + 1, total], Color(0.10, 0.54, 0.32, 1.0)))

	var list_parts := _make_scroll_list()
	var content_vbox: VBoxContainer = list_parts["vbox"]

	var scene_card := PanelContainer.new()
	scene_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scene_card.add_theme_stylebox_override("panel", _make_card_style(CARD_BG, 18, 14, 12))
	content_vbox.add_child(scene_card)

	var scene_vbox := VBoxContainer.new()
	scene_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scene_vbox.add_theme_constant_override("separation", 8)
	scene_card.add_child(scene_vbox)

	var raw_visual: Variant = scene.get("visual", {})
	var visual: Dictionary = raw_visual if raw_visual is Dictionary else {}
	var icon := str(visual.get("icon", em))
	var badge := str(scene.get("badge", ""))
	var stitle := str(scene.get("title", ""))
	var head_txt := "%s %s" % [icon, stitle]
	if not badge.is_empty():
		head_txt = "%s [%s] %s" % [icon, badge, stitle]
	scene_vbox.add_child(_make_label(head_txt, 18, Color(0.12, 0.44, 0.28, 1.0)))

	var highlight := str(visual.get("highlight", "")).strip_edges()
	if not highlight.is_empty():
		var hl_panel := PanelContainer.new()
		hl_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hl_panel.add_theme_stylebox_override("panel", _make_card_style(SUB_CARD_BG, 12, 10, 6))
		hl_panel.add_child(_make_label("✨ " + highlight, 15, Color(0.45, 0.24, 0.72, 1.0), HORIZONTAL_ALIGNMENT_CENTER))
		scene_vbox.add_child(hl_panel)

	var raw_beats: Variant = visual.get("beats", [])
	if raw_beats is Array and not (raw_beats as Array).is_empty():
		var beats_box := HFlowContainer.new()
		beats_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		beats_box.add_theme_constant_override("h_separation", 6)
		beats_box.add_theme_constant_override("v_separation", 6)
		scene_vbox.add_child(beats_box)
		var beats_arr := raw_beats as Array
		for i in range(mini(3, beats_arr.size())):
			if not (beats_arr[i] is Dictionary):
				continue
			var b := beats_arr[i] as Dictionary
			var chip := PanelContainer.new()
			chip.add_theme_stylebox_override("panel", _make_card_style(Color(0.91, 0.96, 1.0, 1.0), 12, 8, 4))
			chip.add_child(_make_label("%s %s" % [str(b.get("emoji", "•")), str(b.get("label", ""))], 14, DARK_OUTLINE))
			beats_box.add_child(chip)

	var narration := str(scene.get("narration", ""))
	if not narration.is_empty():
		scene_vbox.add_child(_make_label(narration, 16, DARK_OUTLINE))

	var controls := HBoxContainer.new()
	controls.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	controls.add_theme_constant_override("separation", 8)
	_root_vbox.add_child(controls)

	var prev_btn := _make_button("⬅️", Color(0.45, 0.42, 0.68, 1.0), 54, 18)
	prev_btn.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	prev_btn.custom_minimum_size = Vector2(58, 54)
	prev_btn.disabled = idx <= 0
	prev_btn.pressed.connect(func() -> void: explore_prev_requested.emit())
	controls.add_child(prev_btn)

	var rep_btn := _make_button("🔊 Repetir", Color(0.16, 0.68, 0.88, 1.0), 54, 16)
	rep_btn.pressed.connect(func() -> void: explore_repeat_requested.emit())
	controls.add_child(rep_btn)

	var next_label := "🎯 Mini-Quiz ➡️" if (idx + 1 >= total) else "Siguiente ➡️"
	var next_btn := _make_button(next_label, Color(0.20, 0.74, 0.42, 1.0), 54, 16)
	next_btn.pressed.connect(func() -> void: explore_next_requested.emit())
	controls.add_child(next_btn)

	var list_btn := _make_button("📋", Color(0.86, 0.56, 0.22, 1.0), 54, 18)
	list_btn.size_flags_horizontal = Control.SIZE_SHRINK_END
	list_btn.custom_minimum_size = Vector2(58, 54)
	list_btn.pressed.connect(func() -> void: explore_back_to_list_requested.emit())
	controls.add_child(list_btn)


func show_explore_video_loading(topic: Dictionary) -> void:
	_clear_root()
	_active_mode = "explore_video_loading"
	var em := str(topic.get("em", "🎬"))
	var materia := str(topic.get("materia", ""))
	_root_vbox.add_child(_make_header("%s %s" % [em, materia], Color(0.10, 0.54, 0.32, 1.0)))

	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	card.add_theme_stylebox_override("panel", _make_card_style(CARD_BG, 20, 16, 16))
	_root_vbox.add_child(card)

	var vbox := VBoxContainer.new()
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_theme_constant_override("separation", 12)
	card.add_child(vbox)
	vbox.add_child(_make_label("🎬 Preparando el vídeo de Mía...", 20, DARK_OUTLINE, HORIZONTAL_ALIGNMENT_CENTER))

	var controls := HBoxContainer.new()
	controls.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	controls.add_theme_constant_override("separation", 8)
	_root_vbox.add_child(controls)

	var scenes_btn := _make_button("✨ Ver en escenas", Color(0.16, 0.68, 0.88, 1.0), 54, 16)
	scenes_btn.pressed.connect(func() -> void: explore_video_use_scenes_requested.emit())
	controls.add_child(scenes_btn)

	var list_btn := _make_button("📋 Temas", Color(0.86, 0.56, 0.22, 1.0), 54, 16)
	list_btn.pressed.connect(func() -> void: explore_back_to_list_requested.emit())
	controls.add_child(list_btn)


func show_explore_video(topic: Dictionary, ogv_path: String) -> void:
	_clear_root()
	_active_mode = "explore_video"
	var em := str(topic.get("em", "🎬"))
	var materia := str(topic.get("materia", ""))
	_root_vbox.add_child(_make_header("🎬 %s %s" % [em, materia], Color(0.10, 0.54, 0.32, 1.0)))

	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	card.add_theme_stylebox_override("panel", _make_card_style(Color(0.06, 0.08, 0.16, 1.0), 18, 8, 8))
	_root_vbox.add_child(card)

	var player := VideoStreamPlayer.new()
	player.name = "ExploreVideoPlayer"
	player.expand = true
	player.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	player.size_flags_vertical = Control.SIZE_EXPAND_FILL
	player.custom_minimum_size = Vector2(0, 220)
	var stream := VideoStreamTheora.new()
	stream.file = ogv_path
	player.stream = stream
	_video_player = player
	card.add_child(player)
	player.finished.connect(func() -> void:
		explore_video_finished.emit()
	)
	if DisplayServer.get_name() != "headless":
		DisplayServer.screen_set_keep_on(true)
	player.play()

	var controls := HBoxContainer.new()
	controls.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	controls.add_theme_constant_override("separation", 6)
	_root_vbox.add_child(controls)

	var pause_btn := _make_button("⏸ Pausar", Color(0.45, 0.42, 0.68, 1.0), 52, 14)
	pause_btn.pressed.connect(func() -> void:
		if _video_player != null and is_instance_valid(_video_player):
			_video_player.paused = not _video_player.paused
			pause_btn.text = "▶ Seguir" if _video_player.paused else "⏸ Pausar"
	)
	controls.add_child(pause_btn)

	var rep_btn := _make_button("🔁 Repetir", Color(0.16, 0.68, 0.88, 1.0), 52, 14)
	rep_btn.pressed.connect(func() -> void:
		if _video_player != null and is_instance_valid(_video_player):
			_video_player.paused = false
			pause_btn.text = "⏸ Pausar"
			_video_player.stop()
			_video_player.play()
	)
	controls.add_child(rep_btn)

	var quiz_btn := _make_button("🎯 Mini-Quiz", Color(0.20, 0.74, 0.42, 1.0), 52, 14)
	quiz_btn.pressed.connect(func() -> void: explore_go_to_quiz_requested.emit())
	controls.add_child(quiz_btn)

	var list_btn := _make_button("📋 Temas", Color(0.86, 0.56, 0.22, 1.0), 52, 14)
	list_btn.pressed.connect(func() -> void: explore_back_to_list_requested.emit())
	controls.add_child(list_btn)


func stop_video_player() -> void:
	if _video_player != null and is_instance_valid(_video_player):
		_video_player.stop()
	_video_player = null
	if DisplayServer.get_name() != "headless":
		DisplayServer.screen_set_keep_on(false)


func show_explore_quiz(topic: Dictionary, question: Dictionary, idx: int, total: int) -> void:
	_clear_root()
	_active_mode = "explore_quiz"
	_root_vbox.add_child(_make_header("🎯 Mini-Quiz %d/%d · %s" % [idx + 1, total, str(topic.get("materia", ""))], Color(0.36, 0.24, 0.72, 1.0)))

	var list_parts := _make_scroll_list()
	var content_vbox: VBoxContainer = list_parts["vbox"]

	var q_panel := PanelContainer.new()
	q_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	q_panel.add_theme_stylebox_override("panel", _make_card_style(CARD_BG, 18, 14, 12))
	q_panel.add_child(_make_label(str(question.get("q", "")), 18, DARK_OUTLINE, HORIZONTAL_ALIGNMENT_CENTER))
	content_vbox.add_child(q_panel)

	var raw_opts: Variant = question.get("opts", [])
	var opt_colors: Array[Color] = [
		Color(0.98, 0.70, 0.20, 1.0),
		Color(0.55, 0.42, 0.96, 1.0),
		Color(0.16, 0.72, 0.88, 1.0),
		Color(0.20, 0.74, 0.42, 1.0),
	]
	if raw_opts is Array:
		var opts := raw_opts as Array
		for i in range(opts.size()):
			var opt_str := str(opts[i])
			var btn := _make_button("✨ " + opt_str, opt_colors[i % opt_colors.size()], 56, 18)
			btn.pressed.connect(func() -> void:
				explore_quiz_choice_selected.emit(opt_str)
			)
			content_vbox.add_child(btn)


func show_explore_done(topic: Dictionary, correct: int, total: int, coins: int) -> void:
	_clear_root()
	_active_mode = "explore_done"
	_root_vbox.add_child(_make_header("🎉 %s · ¡Completado!" % str(topic.get("materia", "Explorar")), Color(0.10, 0.54, 0.32, 1.0)))

	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	card.add_theme_stylebox_override("panel", _make_card_style(CARD_BG, 20, 16, 16))
	_root_vbox.add_child(card)

	var vbox := VBoxContainer.new()
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_theme_constant_override("separation", 14)
	card.add_child(vbox)

	vbox.add_child(_make_label("🎉 ¡Tema explorado! %d/%d aciertos (+%d 🪙)" % [correct, total, coins], 20, DARK_OUTLINE, HORIZONTAL_ALIGNMENT_CENTER))
	var back_btn := _make_button("📋 Ver otros temas", Color(0.20, 0.74, 0.42, 1.0), 58, 18)
	back_btn.pressed.connect(func() -> void: explore_back_to_list_requested.emit())
	vbox.add_child(back_btn)


func show_repaso(revisao_blocks: Array[Dictionary], exam_plans: Array, daily_done: int = 0, daily_target: int = 8) -> void:
	_clear_root()
	_active_mode = "repaso"
	_root_vbox.add_child(_make_header("📚 Repaso del examen", Color(0.18, 0.36, 0.74, 1.0)))

	var list_parts := _make_scroll_list()
	var content_vbox: VBoxContainer = list_parts["vbox"]

	if not exam_plans.is_empty():
		var daily_btn := _make_button("▶ Empezar meta de hoy (%d/%d)" % [daily_done, daily_target], Color(0.16, 0.74, 0.44, 1.0), 58, 17)
		daily_btn.name = "DailyExamPlanButton"
		daily_btn.pressed.connect(func() -> void:
			daily_exam_plan_requested.emit()
		)
		content_vbox.add_child(daily_btn)

	var plans_header := _make_label("📅 Planes de examen (Papás)", 17, Color(1.0, 0.94, 0.78, 1.0))
	content_vbox.add_child(plans_header)

	if exam_plans.is_empty():
		var empty_card := PanelContainer.new()
		empty_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		empty_card.add_theme_stylebox_override("panel", _make_card_style(CARD_BG, 16, 12, 10))
		empty_card.add_child(_make_label("Los exámenes que preparen tus papás aparecerán aquí.", 15, MUTED_TEXT))
		content_vbox.add_child(empty_card)
	else:
		for raw_plan in exam_plans:
			if not (raw_plan is Dictionary):
				continue
			var plan := raw_plan as Dictionary
			var pcard := PanelContainer.new()
			pcard.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			pcard.add_theme_stylebox_override("panel", _make_card_style(CARD_BG, 16, 12, 10))
			content_vbox.add_child(pcard)

			var pvbox := VBoxContainer.new()
			pvbox.add_theme_constant_override("separation", 6)
			pcard.add_child(pvbox)

			var ptitle := str(plan.get("title", plan.get("subject", "Examen")))
			var pdate := str(plan.get("date", ""))
			var ex_arr: Variant = plan.get("exercises", [])
			var ex_cnt := (ex_arr as Array).size() if ex_arr is Array else 0
			pvbox.add_child(_make_label("📝 %s · %s (%d preguntas)" % [ptitle, pdate, ex_cnt], 16, DARK_OUTLINE))

			var pbtn := _make_button("▶ Practicar", Color(0.32, 0.56, 0.94, 1.0), 54, 16)
			var plan_copy := plan.duplicate(true)
			pbtn.pressed.connect(func() -> void:
				exam_plan_requested.emit(plan_copy)
			)
			pvbox.add_child(pbtn)

	content_vbox.add_child(_make_label("📖 Repasos por materia", 17, Color(1.0, 0.94, 0.78, 1.0)))

	for block in revisao_blocks:
		var bid := str(block.get("id", ""))
		var em := str(block.get("em", "📚"))
		var materia := str(block.get("materia", bid))
		var data_str := str(block.get("data", ""))
		var playable := int(block.get("playable_count", 0))

		var bcard := PanelContainer.new()
		bcard.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bcard.add_theme_stylebox_override("panel", _make_card_style(CARD_BG, 16, 12, 10))
		content_vbox.add_child(bcard)

		var bvbox := VBoxContainer.new()
		bvbox.add_theme_constant_override("separation", 6)
		bcard.add_child(bvbox)

		bvbox.add_child(_make_label("%s %s · %s · %d preguntas" % [em, materia, data_str, playable], 16, DARK_OUTLINE))
		var rbtn := _make_button("▶ Repasar", Color(0.55, 0.42, 0.96, 1.0), 54, 16)
		rbtn.pressed.connect(func() -> void:
			revisao_requested.emit(bid, materia)
		)
		bvbox.add_child(rbtn)


func show_shop(store: ProgressStore, active_category: String = "Pegatinas") -> void:
	_clear_root()
	_active_mode = "shop"
	var valid_cats := ShopCatalog.get_categories()
	valid_cats.append("Mural")
	_shop_category = active_category if valid_cats.has(active_category) else "Pegatinas"

	_root_vbox.add_child(_make_header("🛍️ Tienda de recompensas", Color(0.76, 0.34, 0.12, 1.0)))

	# Barra de meta do próximo prêmio
	var coins := store.get_coins() if store != null else 0
	var next_item := _find_next_goal_item(store)
	var goal_card := PanelContainer.new()
	goal_card.name = "ShopGoalBarCard"
	goal_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	goal_card.add_theme_stylebox_override("panel", _make_card_style(SUB_CARD_BG, 14, 10, 6))
	_root_vbox.add_child(goal_card)

	var goal_vbox := VBoxContainer.new()
	goal_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	goal_vbox.add_theme_constant_override("separation", 4)
	goal_card.add_child(goal_vbox)

	var goal_lbl := _make_label("", 13, DARK_OUTLINE, HORIZONTAL_ALIGNMENT_CENTER)
	goal_lbl.name = "ShopGoalLabel"
	var goal_pb := ProgressBar.new()
	goal_pb.name = "ShopGoalProgress"
	goal_pb.custom_minimum_size = Vector2(0, 12)
	goal_pb.show_percentage = false
	var pb_bg := StyleBoxFlat.new()
	pb_bg.bg_color = Color(0.84, 0.79, 0.70, 1.0)
	pb_bg.corner_radius_top_left = 6
	pb_bg.corner_radius_top_right = 6
	pb_bg.corner_radius_bottom_left = 6
	pb_bg.corner_radius_bottom_right = 6
	goal_pb.add_theme_stylebox_override("background", pb_bg)
	var pb_fill := StyleBoxFlat.new()
	pb_fill.bg_color = Color(0.96, 0.62, 0.14, 1.0)
	pb_fill.corner_radius_top_left = 6
	pb_fill.corner_radius_top_right = 6
	pb_fill.corner_radius_bottom_left = 6
	pb_fill.corner_radius_bottom_right = 6
	goal_pb.add_theme_stylebox_override("fill", pb_fill)

	if next_item.is_empty():
		goal_lbl.text = "🎉 ¡Tienes todos los premios de la tienda!"
		goal_pb.value = 100.0
	else:
		var target_price := maxi(1, int(next_item.get("price", 1)))
		var pct := clampf(float(coins) / float(target_price) * 100.0, 0.0, 100.0)
		var missing := maxi(0, target_price - coins)
		if missing == 0:
			goal_lbl.text = "🎁 ¡Ya puedes comprar %s %s (%d 🪙)!" % [str(next_item.get("em", "")), str(next_item.get("name", "")), target_price]
		else:
			goal_lbl.text = "🎯 Próximo premio: %s %s · %d/%d 🪙 (faltan %d)" % [str(next_item.get("em", "")), str(next_item.get("name", "")), coins, target_price, missing]
		goal_pb.value = pct
	goal_vbox.add_child(goal_lbl)
	goal_vbox.add_child(goal_pb)

	var tabs_row := HBoxContainer.new()
	tabs_row.name = "ShopTabsRow"
	tabs_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tabs_row.add_theme_constant_override("separation", 4)
	_root_vbox.add_child(tabs_row)

	var tab_defs: Array[Array] = [
		["Pegatinas", "🐾 Pegatinas"],
		["Ropa", "👗 Ropa"],
		["Accesorios", "🕶️ Accesorios"],
		["Juegos", "🎮 Juegos"],
		["Mural", "🖼️ Mural"],
	]
	for tdef in tab_defs:
		var cat_id: String = tdef[0]
		var cat_label: String = tdef[1]
		var is_cur := (cat_id == _shop_category)
		var tbtn := _make_button(cat_label, Color(0.96, 0.54, 0.22, 1.0) if is_cur else Color(0.42, 0.38, 0.62, 1.0), 44, 12)
		tbtn.name = "ShopTab_" + cat_id
		tbtn.clip_text = true
		tbtn.autowrap_mode = TextServer.AUTOWRAP_OFF
		for st_name in ["normal", "hover", "pressed", "disabled"]:
			var sb: Variant = tbtn.get_theme_stylebox(st_name)
			if sb is StyleBoxFlat:
				var sb_copy := (sb as StyleBoxFlat).duplicate() as StyleBoxFlat
				sb_copy.content_margin_left = 6
				sb_copy.content_margin_right = 6
				tbtn.add_theme_stylebox_override(st_name, sb_copy)
		tbtn.pressed.connect(func() -> void:
			show_shop(store, cat_id)
		)
		tabs_row.add_child(tbtn)

	var list_parts := _make_scroll_list()
	var content_vbox: VBoxContainer = list_parts["vbox"]

	if _shop_category == "Mural":
		_build_shop_mural(content_vbox, store)
		return

	var grid := GridContainer.new()
	grid.columns = 2
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	content_vbox.add_child(grid)

	var items := ShopCatalog.get_items_by_category(_shop_category)

	for item in items:
		var iid := str(item.get("id", ""))
		var em := str(item.get("em", "🎁"))
		var iname := str(item.get("name", ""))
		var price := int(item.get("price", 0))
		var slot := str(item.get("slot", ""))
		var coming := bool(item.get("coming_soon", false))

		if coming:
			var cbtn := _make_button("%s %s\nPróximamente (Onda 2)" % [em, iname], Color(0.48, 0.46, 0.58, 1.0), 70, 14)
			cbtn.disabled = true
			grid.add_child(cbtn)
			continue

		var owned := store != null and store.has_owned_item(iid)
		if owned:
			if slot == "game" or _shop_category == "Juegos":
				var gbtn := _make_button("%s %s\n▶ Jugar" % [em, iname], Color(0.16, 0.76, 0.48, 1.0), 70, 15)
				gbtn.pressed.connect(func() -> void:
					minigame_launch_requested.emit(iid)
				)
				grid.add_child(gbtn)
			else:
				var is_equipped := (slot == "sticker") or (store != null and store.get_worn_item(slot) == iid)
				var status_txt := "✅ Equipado" if is_equipped else "✨ Equipar"
				var ocolor := Color(0.18, 0.72, 0.44, 1.0) if is_equipped else Color(0.28, 0.62, 0.94, 1.0)
				var obtn := _make_button("%s %s\n%s" % [em, iname, status_txt], ocolor, 70, 15)
				obtn.pressed.connect(func() -> void:
					shop_item_action_requested.emit(iid)
				)
				grid.add_child(obtn)
		else:
			var can_afford := coins >= price
			var bcolor := Color(0.96, 0.64, 0.18, 1.0) if can_afford else Color(0.56, 0.52, 0.64, 1.0)
			var bbtn := _make_button("%s %s\n🪙 %d" % [em, iname, price], bcolor, 70, 15)
			bbtn.pressed.connect(func() -> void:
				shop_item_action_requested.emit(iid)
			)
			grid.add_child(bbtn)


func _find_next_goal_item(store: ProgressStore) -> Dictionary:
	var best: Dictionary = {}
	var best_price := 999999
	for item in ShopCatalog.get_all_items():
		if bool(item.get("coming_soon", false)):
			continue
		var iid := str(item.get("id", ""))
		if store != null and store.has_owned_item(iid):
			continue
		var price := int(item.get("price", 0))
		if price > 0 and price < best_price:
			best_price = price
			best = item
	return best


func _build_shop_mural(content_vbox: VBoxContainer, store: ProgressStore) -> void:
	var owned_stickers: Array[Dictionary] = []
	for item in ShopCatalog.get_items_by_category("Pegatinas"):
		var iid := str(item.get("id", ""))
		if store != null and store.has_owned_item(iid):
			owned_stickers.append(item)

	if not _selected_board_sticker_id.is_empty():
		var still_owned := store != null and store.has_owned_item(_selected_board_sticker_id)
		if not still_owned:
			_selected_board_sticker_id = ""
	if _selected_board_sticker_id.is_empty() and not owned_stickers.is_empty():
		_selected_board_sticker_id = str(owned_stickers[0].get("id", ""))

	var bar_card := PanelContainer.new()
	bar_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar_card.add_theme_stylebox_override("panel", _make_card_style(CARD_BG, 16, 10, 8))
	content_vbox.add_child(bar_card)

	var bar_vbox := VBoxContainer.new()
	bar_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar_vbox.add_theme_constant_override("separation", 6)
	bar_card.add_child(bar_vbox)

	if owned_stickers.is_empty():
		bar_vbox.add_child(_make_label("Compra pegatinas en la pestaña 🐾 Pegatinas para decorar tu mural.", 14, MUTED_TEXT, HORIZONTAL_ALIGNMENT_CENTER))
	else:
		bar_vbox.add_child(_make_label("Elige una pegatina y toca el mural para pegarla:", 13, DARK_OUTLINE))
		var stk_flow := HFlowContainer.new()
		stk_flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		stk_flow.add_theme_constant_override("h_separation", 6)
		stk_flow.add_theme_constant_override("v_separation", 6)
		bar_vbox.add_child(stk_flow)

		for st in owned_stickers:
			var sid := str(st.get("id", ""))
			var is_pick := (sid == _selected_board_sticker_id)
			var sbtn := _make_button(str(st.get("em", "⭐")), Color(0.96, 0.64, 0.18, 1.0) if is_pick else Color(0.46, 0.58, 0.96, 1.0), 42, 20)
			sbtn.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
			sbtn.custom_minimum_size = Vector2(52, 42)
			sbtn.pressed.connect(func() -> void:
				_selected_board_sticker_id = sid
				_selected_board_idx = -1
				show_shop(store, "Mural")
			)
			stk_flow.add_child(sbtn)

	var board_panel := PanelContainer.new()
	board_panel.name = "StickerMuralBoard"
	board_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	board_panel.custom_minimum_size = Vector2(0, 190)
	board_panel.add_theme_stylebox_override("panel", _make_card_style(Color(1.0, 0.97, 0.90, 1.0), 18, 8, 8))
	content_vbox.add_child(board_panel)

	var board_canvas := Control.new()
	board_canvas.name = "StickerMuralCanvas"
	board_canvas.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	board_canvas.size_flags_vertical = Control.SIZE_EXPAND_FILL
	board_canvas.custom_minimum_size = Vector2(0, 174)
	board_canvas.clip_contents = true
	board_panel.add_child(board_canvas)

	board_canvas.gui_input.connect(func(ev: InputEvent) -> void:
		if store == null or _selected_board_sticker_id.is_empty():
			return
		var tapped := false
		var pos := Vector2.ZERO
		if ev is InputEventMouseButton and (ev as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT and (ev as InputEventMouseButton).pressed:
			tapped = true
			pos = (ev as InputEventMouseButton).position
		elif ev is InputEventScreenTouch and (ev as InputEventScreenTouch).pressed:
			tapped = true
			pos = (ev as InputEventScreenTouch).position
		if tapped:
			var bw := maxf(100.0, board_canvas.size.x)
			var bh := maxf(100.0, board_canvas.size.y)
			var xp := clampf((pos.x - 18.0) / bw * 100.0, 0.0, 88.0)
			var yp := clampf((pos.y - 18.0) / bh * 100.0, 0.0, 84.0)
			store.add_board_sticker(_selected_board_sticker_id, xp, yp)
			_selected_board_idx = -1
			shop_board_changed.emit()
			show_shop(store, "Mural")
	)

	var placed: Array = store.get_sticker_board() if store != null else []
	if placed.is_empty():
		var hint_lbl := _make_label("🖼️ Tu mural está listo para tus pegatinas", 14, MUTED_TEXT, HORIZONTAL_ALIGNMENT_CENTER)
		hint_lbl.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
		board_canvas.add_child(hint_lbl)
	else:
		for idx in range(placed.size()):
			var entry: Dictionary = placed[idx]
			var item := ShopCatalog.get_item(str(entry.get("id", "")))
			if item.is_empty():
				continue
			var x_pct := clampf(float(entry.get("x", 15.0)), 0.0, 88.0) / 100.0
			var y_pct := clampf(float(entry.get("y", 20.0)), 0.0, 84.0) / 100.0
			var stk_btn := Button.new()
			stk_btn.flat = true
			stk_btn.text = str(item.get("em", "⭐"))
			stk_btn.add_theme_font_size_override("font_size", 28)
			stk_btn.anchor_left = x_pct
			stk_btn.anchor_top = y_pct
			stk_btn.anchor_right = x_pct
			stk_btn.anchor_bottom = y_pct
			stk_btn.offset_right = 44
			stk_btn.offset_bottom = 44
			if idx == _selected_board_idx:
				stk_btn.modulate = Color(1.0, 0.85, 0.45, 1.0)
			var captured_idx := idx
			stk_btn.pressed.connect(func() -> void:
				_selected_board_idx = -1 if _selected_board_idx == captured_idx else captured_idx
				show_shop(store, "Mural")
			)
			board_canvas.add_child(stk_btn)

	var actions := HBoxContainer.new()
	actions.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	actions.add_theme_constant_override("separation", 8)
	content_vbox.add_child(actions)

	var add_btn := _make_button("➕ Pegar aquí", Color(0.20, 0.74, 0.42, 1.0), 44, 14)
	add_btn.disabled = _selected_board_sticker_id.is_empty()
	add_btn.pressed.connect(func() -> void:
		if store != null and not _selected_board_sticker_id.is_empty():
			store.add_board_sticker(_selected_board_sticker_id)
			shop_board_changed.emit()
			show_shop(store, "Mural")
	)
	actions.add_child(add_btn)

	var del_btn := _make_button("🗑️ Quitar", Color(0.92, 0.44, 0.36, 1.0), 44, 14)
	del_btn.disabled = (_selected_board_idx < 0 or _selected_board_idx >= placed.size())
	del_btn.pressed.connect(func() -> void:
		if store != null and _selected_board_idx >= 0:
			store.remove_board_sticker(_selected_board_idx)
			_selected_board_idx = -1
			shop_board_changed.emit()
			show_shop(store, "Mural")
	)
	actions.add_child(del_btn)

	var clr_btn := _make_button("🧹 Limpiar", Color(0.45, 0.42, 0.68, 1.0), 44, 14)
	clr_btn.disabled = placed.is_empty()
	clr_btn.pressed.connect(func() -> void:
		if store != null:
			store.clear_sticker_board()
			_selected_board_idx = -1
			shop_board_changed.emit()
			show_shop(store, "Mural")
	)
	actions.add_child(clr_btn)
