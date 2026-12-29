extends Node


func _ready() -> void:
	var failsafe := get_tree().create_timer(30.0)
	failsafe.timeout.connect(_on_timeout)
	call_deferred("_run_smoke")


func _on_timeout() -> void:
	push_error("SMOKE GOD-04: FAIL (timeout 30s)")
	get_tree().quit(1)


func _fail(reason: String) -> void:
	push_error("SMOKE GOD-04: FAIL - " + reason)
	get_tree().quit(1)


func _check_screen_layout(main_inst: Control, screen: int, target_size: Vector2i) -> String:
	main_inst.navigate_to(screen)
	if main_inst.get_current_screen() != screen:
		return "get_current_screen mismatch for screen %d" % screen

	var win := get_tree().root
	win.size = target_size
	await get_tree().process_frame
	await get_tree().process_frame

	var root_rect := main_inst.get_global_rect()
	if root_rect.size.x < float(target_size.x) - 2.0 or root_rect.size.y < float(target_size.y) - 2.0:
		return "viewport did not resize to %s (got %s)" % [str(target_size), str(root_rect.size)]

	var home_btn := main_inst.get_node_or_null("Center/SafeZone/SafeMargin/LayoutVBox/TopHUD/HomeButton") as Control
	var diag_btn := main_inst.get_node_or_null("Center/SafeZone/SafeMargin/LayoutVBox/TopHUD/DiagButton") as Control
	if home_btn == null or diag_btn == null:
		return "missing HomeButton or DiagButton"
	if home_btn.visible != (screen != 0):
		return "HomeButton.visible=%s expected %s on screen %d" % [str(home_btn.visible), str(screen != 0), screen]
	if diag_btn.visible != (screen == 0):
		return "DiagButton.visible=%s expected %s on screen %d" % [str(diag_btn.visible), str(screen == 0), screen]

	var top_hud := main_inst.get_node_or_null("Center/SafeZone/SafeMargin/LayoutVBox/TopHUD") as Control
	var bottom_hud := main_inst.get_node_or_null("Center/SafeZone/SafeMargin/LayoutVBox/BottomHUD") as Control
	if top_hud == null or bottom_hud == null:
		return "missing TopHUD or BottomHUD"

	# Check TopHUD visible children
	var top_rect := top_hud.get_global_rect()
	if not root_rect.encloses(top_rect):
		return "TopHUD overflows root on screen %d at %s" % [screen, str(target_size)]
	var top_ctrls: Array[Control] = []
	for ch in top_hud.get_children():
		if ch is Control and (ch as Control).visible and not ch.name.begins_with("Spacer"):
			var c := ch as Control
			var cr := c.get_global_rect()
			if cr.size.x <= 1.0 or cr.size.y <= 1.0:
				return "degenerate TopHUD child %s on screen %d" % [c.name, screen]
			if not top_rect.encloses(cr):
				return "TopHUD child %s overflows TopHUD on screen %d at %s" % [c.name, screen, str(target_size)]
			top_ctrls.append(c)
	for i in range(top_ctrls.size()):
		for j in range(i + 1, top_ctrls.size()):
			if top_ctrls[i].get_global_rect().intersects(top_ctrls[j].get_global_rect()):
				return "overlap in TopHUD between %s and %s on screen %d at %s" % [top_ctrls[i].name, top_ctrls[j].name, screen, str(target_size)]

	# Check BottomHUD/ControlsRow visible children
	var controls_row := main_inst.get_node_or_null("Center/SafeZone/SafeMargin/LayoutVBox/BottomHUD/ControlsRow") as Control
	if controls_row == null:
		return "missing ControlsRow"
	var bottom_rect := bottom_hud.get_global_rect()
	if not root_rect.encloses(bottom_rect):
		return "BottomHUD overflows root on screen %d at %s" % [screen, str(target_size)]
	var row_ctrls: Array[Control] = []
	for ch in controls_row.get_children():
		if ch is Control and (ch as Control).visible:
			var c := ch as Control
			var cr := c.get_global_rect()
			if cr.size.x <= 1.0 or cr.size.y <= 1.0:
				return "degenerate ControlsRow child %s on screen %d" % [c.name, screen]
			if not bottom_rect.encloses(cr):
				return "ControlsRow child %s overflows BottomHUD on screen %d at %s" % [c.name, screen, str(target_size)]
			row_ctrls.append(c)
	for i in range(row_ctrls.size()):
		for j in range(i + 1, row_ctrls.size()):
			if row_ctrls[i].get_global_rect().intersects(row_ctrls[j].get_global_rect()):
				return "overlap in ControlsRow between %s and %s on screen %d at %s" % [row_ctrls[i].name, row_ctrls[j].name, screen, str(target_size)]

	# Check Stage visible items + characters floor grounding
	var mia := main_inst.get_node_or_null("Center/SafeZone/SafeMargin/LayoutVBox/Stage/MiaCharacter") as Control
	var gatuno := main_inst.get_node_or_null("Center/SafeZone/SafeMargin/LayoutVBox/Stage/GatunoCharacter") as Control
	if mia == null or gatuno == null:
		return "missing MiaCharacter or GatunoCharacter"

	var stage_entries: Array[Array] = [
		["TopHUD", top_hud],
		["BottomHUD", bottom_hud],
		["GatunoCharacter", gatuno],
	]
	if mia.visible:
		stage_entries.append(["MiaCharacter", mia])

	var gatuno_r := gatuno.get_global_rect()
	var gatuno_bottom := gatuno_r.position.y + gatuno_r.size.y
	if gatuno_bottom < 570.0:
		return "floor-grounding screen %d %s: gatuno_bottom=%.1f (< 570.0)" % [screen, str(target_size), gatuno_bottom]
	if mia.visible:
		var mia_r := mia.get_global_rect()
		var mia_bottom := mia_r.position.y + mia_r.size.y
		if mia_bottom < 570.0:
			return "floor-grounding screen %d %s: mia_bottom=%.1f (< 570.0)" % [screen, str(target_size), mia_bottom]
		if absf(mia_bottom - gatuno_bottom) > 28.0:
			return "floor-grounding screen %d %s: mia_bottom=%.1f vs gatuno_bottom=%.1f" % [screen, str(target_size), mia_bottom, gatuno_bottom]

	match screen:
		0: # HOME
			var explain_banner := main_inst.get_node_or_null("Center/SafeZone/SafeMargin/LayoutVBox/Stage/HomePanel/HomeExplainBanner") as Control
			if explain_banner != null and explain_banner.visible:
				stage_entries.append(["HomeExplainBanner", explain_banner])
			var chat_card := main_inst.get_node_or_null("Center/SafeZone/SafeMargin/LayoutVBox/Stage/HomePanel/HubChatCard") as Control
			if chat_card == null or not chat_card.visible:
				return "HOME missing/hidden card HubChatCard"
			stage_entries.append(["HubChatCard", chat_card])
			for card_name in [
				"HubPracticeCard",
				"HubExploreCard",
				"HubRepasoCard",
				"HubShopCard",
				"HubStoryCard",
				"HubBlitzCard",
				"HubHomeworkCard",
				"HubPetCard",
			]:
				var card := main_inst.get_node_or_null("Center/SafeZone/SafeMargin/LayoutVBox/Stage/HomePanel/HomeGrid/" + card_name) as Control
				if card == null or not card.visible:
					return "HOME missing/hidden card " + card_name
				stage_entries.append([card_name, card])
		1: # CHAT
			var fcard := main_inst.get_node_or_null("Center/SafeZone/SafeMargin/LayoutVBox/Stage/RightArea/FreeChatCard") as Control
			var bmic := main_inst.get_node_or_null("Center/SafeZone/SafeMargin/LayoutVBox/Stage/RightArea/FreeChatCard/FreeChatVBox/BigMicButton") as Control
			var ccards := main_inst.get_node_or_null("Center/SafeZone/SafeMargin/LayoutVBox/Stage/RightArea/ChoiceCards") as Control
			var shcard := main_inst.get_node_or_null("Center/SafeZone/SafeMargin/LayoutVBox/Stage/RightArea/SectionHeaderCard") as Control
			var ebar := main_inst.get_node_or_null("Center/SafeZone/SafeMargin/LayoutVBox/BottomHUD/ControlsRow/EnergyBar") as Control
			if fcard == null or not fcard.visible or bmic == null or not bmic.visible:
				return "CHAT missing/hidden FreeChatCard or BigMicButton"
			if ebar == null or not ebar.visible:
				return "CHAT missing/hidden EnergyBar"
			if ccards == null or ccards.visible:
				return "CHAT ChoiceCards should be hidden"
			if shcard == null or shcard.visible:
				return "CHAT SectionHeaderCard should be hidden"
			stage_entries.append(["FreeChatCard", fcard])
		2: # STORY
			var shcard := main_inst.get_node_or_null("Center/SafeZone/SafeMargin/LayoutVBox/Stage/RightArea/SectionHeaderCard") as Control
			var c1 := main_inst.get_node_or_null("Center/SafeZone/SafeMargin/LayoutVBox/Stage/RightArea/ChoiceCards/ChoiceCard1") as Control
			var c2 := main_inst.get_node_or_null("Center/SafeZone/SafeMargin/LayoutVBox/Stage/RightArea/ChoiceCards/ChoiceCard2") as Control
			if shcard == null or not shcard.visible or c1 == null or not c1.visible or c2 == null or not c2.visible:
				return "STORY missing/hidden SectionHeaderCard or choice cards"
			stage_entries.append(["SectionHeaderCard", shcard])
			stage_entries.append(["ChoiceCard1", c1])
			stage_entries.append(["ChoiceCard2", c2])
			if shcard.get_global_rect().end.y > c1.get_global_rect().position.y + 2.0:
				return "STORY SectionHeaderCard (end.y=%.1f) not above ChoiceCard1 (pos.y=%.1f) at %s" % [
					shcard.get_global_rect().end.y, c1.get_global_rect().position.y, str(target_size)
				]
		3: # PRACTICE
			var qcard := main_inst.get_node_or_null("Center/SafeZone/SafeMargin/LayoutVBox/Stage/RightArea/PracticeQuestionCard") as Control
			var ccards := main_inst.get_node_or_null("Center/SafeZone/SafeMargin/LayoutVBox/Stage/RightArea/ChoiceCards") as Control
			var c1 := main_inst.get_node_or_null("Center/SafeZone/SafeMargin/LayoutVBox/Stage/RightArea/ChoiceCards/ChoiceCard1") as Control
			var c2 := main_inst.get_node_or_null("Center/SafeZone/SafeMargin/LayoutVBox/Stage/RightArea/ChoiceCards/ChoiceCard2") as Control
			var extra_ui := main_inst.get_node_or_null("Center/SafeZone/SafeMargin/LayoutVBox/Stage/RightArea/PracticeExtraUI") as Control
			if qcard == null or not qcard.visible:
				return "PRACTICE missing/hidden PracticeQuestionCard"
			stage_entries.append(["PracticeQuestionCard", qcard])
			var has_choices := ccards != null and ccards.visible and c1 != null and c1.visible and c2 != null and c2.visible
			var has_extra := extra_ui != null and extra_ui.visible
			if not has_choices and not has_extra:
				return "PRACTICE missing visible ChoiceCards or PracticeExtraUI"
			if has_choices:
				stage_entries.append(["ChoiceCard1", c1])
				stage_entries.append(["ChoiceCard2", c2])
				if qcard.get_global_rect().end.y > c1.get_global_rect().position.y + 2.0:
					return "PRACTICE PracticeQuestionCard (end.y=%.1f) not above ChoiceCard1 (pos.y=%.1f) at %s" % [
						qcard.get_global_rect().end.y, c1.get_global_rect().position.y, str(target_size)
					]
			if has_extra:
				stage_entries.append(["PracticeExtraUI", extra_ui])
				if qcard.get_global_rect().end.y > extra_ui.get_global_rect().position.y + 2.0:
					return "PRACTICE PracticeQuestionCard (end.y=%.1f) not above PracticeExtraUI (pos.y=%.1f) at %s" % [
						qcard.get_global_rect().end.y, extra_ui.get_global_rect().position.y, str(target_size)
					]
		4: # HOMEWORK
			for card_name in ["HomeworkHeaderCard", "HomeworkPhotoCard", "ExamPhotoCard"]:
				var card := main_inst.get_node_or_null("Center/SafeZone/SafeMargin/LayoutVBox/Stage/HomeworkCards/" + card_name) as Control
				if card == null or not card.visible:
					return "HOMEWORK missing/hidden card " + card_name
				stage_entries.append([card_name, card])
		5: # PET_GATUNO
			if mia.visible:
				return "PET_GATUNO should hide MiaCharacter"
			if not gatuno.visible:
				return "PET_GATUNO should show GatunoCharacter"
		6, 7, 8, 9: # EXERCISES_HUB, EXPLORE, REPASO, SHOP
			var stage_ctrl := main_inst.get_node_or_null("Center/SafeZone/SafeMargin/LayoutVBox/Stage") as Control
			var wui := main_inst.get_node_or_null("Center/SafeZone/SafeMargin/LayoutVBox/Stage/Wave1TabsUI") as Control
			if stage_ctrl == null or wui == null or not wui.visible:
				return "Wave1 screen %d missing/hidden Wave1TabsUI" % screen
			if not stage_ctrl.get_global_rect().encloses(wui.get_global_rect()):
				return "Wave1TabsUI (%s) overflows Stage (%s) on screen %d at %s" % [
					str(wui.get_global_rect()), str(stage_ctrl.get_global_rect()), screen, str(target_size)
				]
			stage_entries.append(["Wave1TabsUI", wui])
		10: # COLOREAR
			var stage_ctrl := main_inst.get_node_or_null("Center/SafeZone/SafeMargin/LayoutVBox/Stage") as Control
			var cview := main_inst.get_node_or_null("Center/SafeZone/SafeMargin/LayoutVBox/Stage/ColorearView") as Control
			if stage_ctrl == null or cview == null or not cview.visible:
				return "COLOREAR screen missing/hidden ColorearView"
			if not stage_ctrl.get_global_rect().encloses(cview.get_global_rect()):
				return "ColorearView (%s) overflows Stage (%s) at %s" % [
					str(cview.get_global_rect()), str(stage_ctrl.get_global_rect()), str(target_size)
				]
			stage_entries.append(["ColorearView", cview])
		11: # MINIGAME
			var stage_ctrl := main_inst.get_node_or_null("Center/SafeZone/SafeMargin/LayoutVBox/Stage") as Control
			var mview := main_inst.get_node_or_null("Center/SafeZone/SafeMargin/LayoutVBox/Stage/MinigamesView") as Control
			if stage_ctrl == null or mview == null or not mview.visible:
				return "MINIGAME screen missing/hidden MinigamesView"
			if not stage_ctrl.get_global_rect().encloses(mview.get_global_rect()):
				return "MinigamesView (%s) overflows Stage (%s) at %s" % [
					str(mview.get_global_rect()), str(stage_ctrl.get_global_rect()), str(target_size)
				]
			stage_entries.append(["MinigamesView", mview])

	var rects: Array[Rect2] = []
	var names: Array[String] = []
	for entry in stage_entries:
		var n: String = entry[0]
		var ctrl: Control = entry[1]
		var r := ctrl.get_global_rect()
		if r.size.x <= 1.0 or r.size.y <= 1.0:
			return "degenerate rect for %s on screen %d at %s: %s" % [n, screen, str(target_size), str(r)]
		if not root_rect.encloses(r):
			return "%s (%s) outside root (%s) on screen %d at %s" % [n, str(r), str(root_rect), screen, str(target_size)]
		rects.append(r)
		names.append(n)

	for i in range(rects.size()):
		for j in range(i + 1, rects.size()):
			if rects[i].intersects(rects[j]):
				var is_char_pair := (names[i] == "MiaCharacter" and names[j] == "GatunoCharacter") or (names[i] == "GatunoCharacter" and names[j] == "MiaCharacter")
				if is_char_pair and rects[i].intersection(rects[j]).size.x <= 20.0:
					continue
				return "overlap on screen %d at %s between %s %s and %s %s" % [
					screen, str(target_size), names[i], str(rects[i]), names[j], str(rects[j])
				]
	return ""


func _run_smoke() -> void:
	# GOD-00 + GOD-02: autoloads + AudioManager contract
	if not has_node("/root/ApiClient") or not has_node("/root/AudioManager"):
		_fail("GOD-00: missing autoloads")
		return
	for sig_name in ["voice_started", "voice_finished"]:
		if not AudioManager.has_signal(sig_name):
			_fail("GOD-00: missing AudioManager signal " + sig_name)
			return
	for m_name in [
		"play_local_fx", "play_mp3_bytes", "stop_voice", "is_speaking", "get_current_length",
		"play_sfx_wav", "get_voice_amplitude", "get_mouth_level",
		"is_voice_busy", "is_bridge_playing", "play_bridge_fx", "play_sfx_wav_if_quiet",
	]:
		if not AudioManager.has_method(m_name):
			_fail("missing AudioManager method " + m_name)
			return
	for api_m in ["warm_tts", "prefetch_tts", "fetch_tts_mp3", "sync_pull", "sync_push"]:
		if not ApiClient.has_method(api_m):
			_fail("POLISH/GOD-04: missing ApiClient method " + api_m)
			return

	# GOD-00 + GOD-01 + GOD-02 + POLISH: load and instantiate Main.tscn
	var packed := load("res://scenes/Main.tscn") as PackedScene
	if packed == null:
		_fail("Main.tscn load null")
		return
	var main_inst := packed.instantiate() as Control
	if main_inst == null:
		_fail("Main.tscn instantiate null")
		return
	add_child(main_inst)
	await get_tree().process_frame

	var required_paths := [
		"Background",
		"Center/SafeZone/SafeMargin/LayoutVBox/TopHUD/HomeButton",
		"Center/SafeZone/SafeMargin/LayoutVBox/TopHUD/StarsBar",
		"Center/SafeZone/SafeMargin/LayoutVBox/TopHUD/PracticeProgressPill",
		"Center/SafeZone/SafeMargin/LayoutVBox/TopHUD/PetMeterBar",
		"Center/SafeZone/SafeMargin/LayoutVBox/TopHUD/CoinsPill",
		"Center/SafeZone/SafeMargin/LayoutVBox/TopHUD/DiagButton",
		"Center/SafeZone/SafeMargin/LayoutVBox/Stage/MiaCharacter",
		"Center/SafeZone/SafeMargin/LayoutVBox/Stage/GatunoCharacter",
		"Center/SafeZone/SafeMargin/LayoutVBox/Stage/GatunoBubble",
		"Center/SafeZone/SafeMargin/LayoutVBox/Stage/HomePanel/HubChatCard",
		"Center/SafeZone/SafeMargin/LayoutVBox/Stage/HomePanel/HomeGrid/HubStoryCard",
		"Center/SafeZone/SafeMargin/LayoutVBox/Stage/HomePanel/HomeGrid/HubPracticeCard",
		"Center/SafeZone/SafeMargin/LayoutVBox/Stage/HomePanel/HomeGrid/HubHomeworkCard",
		"Center/SafeZone/SafeMargin/LayoutVBox/Stage/HomePanel/HomeGrid/HubPetCard",
		"Center/SafeZone/SafeMargin/LayoutVBox/Stage/RightArea/SectionHeaderCard",
		"Center/SafeZone/SafeMargin/LayoutVBox/Stage/RightArea/PracticeQuestionCard/PracticeQuestionLabel",
		"Center/SafeZone/SafeMargin/LayoutVBox/Stage/RightArea/FreeChatCard",
		"Center/SafeZone/SafeMargin/LayoutVBox/Stage/RightArea/FreeChatCard/FreeChatVBox/BigMicButton",
		"Center/SafeZone/SafeMargin/LayoutVBox/Stage/RightArea/ChoiceCards/ChoiceCard1",
		"Center/SafeZone/SafeMargin/LayoutVBox/Stage/RightArea/ChoiceCards/ChoiceCard2",
		"Center/SafeZone/SafeMargin/LayoutVBox/Stage/HomeworkCards/HomeworkHeaderCard",
		"Center/SafeZone/SafeMargin/LayoutVBox/Stage/HomeworkCards/HomeworkPhotoCard",
		"Center/SafeZone/SafeMargin/LayoutVBox/Stage/HomeworkCards/ExamPhotoCard",
		"Center/SafeZone/SafeMargin/LayoutVBox/Stage/FoodTrayPanel",
		"Center/SafeZone/SafeMargin/LayoutVBox/BottomHUD/ControlsRow/SubtitleBar",
		"Center/SafeZone/SafeMargin/LayoutVBox/BottomHUD/ControlsRow/EnergyBar",
		"Center/SafeZone/SafeMargin/LayoutVBox/BottomHUD/ControlsRow/TreatButton",
		"Center/SafeZone/SafeMargin/LayoutVBox/BottomHUD/ControlsRow/MicButton",
		"Center/SafeZone/SafeMargin/LayoutVBox/BottomHUD/ControlsRow/HintButton",
		"Center/SafeZone/SafeMargin/LayoutVBox/BottomHUD/ControlsRow/QuickActions/HighFiveButton",
		"Center/SafeZone/SafeMargin/LayoutVBox/BottomHUD/ControlsRow/QuickActions/TypeButton",
		"Center/SafeZone/SafeMargin/LayoutVBox/BottomHUD/ControlsRow/PetHighFiveButton",
		"DiagOverlay",
		"DiagOverlay/DiagCenter/DiagPanel/DiagVBox/FamilyCodeEdit",
		"DiagOverlay/DiagCenter/DiagPanel/DiagVBox/GenFamilyCodeButton",
		"DiagOverlay/DiagCenter/DiagPanel/DiagVBox/SyncNowButton",
		"DiagOverlay/DiagCenter/DiagPanel/DiagVBox/CopyParentLinkButton",
		"DiagOverlay/DiagCenter/DiagPanel/DiagVBox/SyncStatusLabel",
		"HighFiveOverlay",
		"RestOverlay",
		"TextInputOverlay",
		"PhotoFileDialog",
	]
	for p in required_paths:
		if main_inst.get_node_or_null(p) == null:
			main_inst.queue_free()
			_fail("missing Main.tscn node " + p)
			return

	# Verify 3D skeleton, bone counts, and AnimationPlayer on Mia & Gatuno
	var mia := main_inst.get_node("Center/SafeZone/SafeMargin/LayoutVBox/Stage/MiaCharacter") as MiaCharacter
	var gatuno := main_inst.get_node("Center/SafeZone/SafeMargin/LayoutVBox/Stage/GatunoCharacter") as GatunoCharacter
	if mia == null or gatuno == null:
		main_inst.queue_free()
		_fail("GOD-01: MiaCharacter/GatunoCharacter script type mismatch")
		return

	if not mia.has_3d_skeleton() or not gatuno.has_3d_skeleton():
		main_inst.queue_free()
		_fail("3D: missing Mia or Gatuno Skeleton3D")
		return
	if mia.get_bone_count() < 10 or gatuno.get_bone_count() < 10:
		main_inst.queue_free()
		_fail("3D: bone count too low (mia=%d gatuno=%d)" % [mia.get_bone_count(), gatuno.get_bone_count()])
		return
	if mia.get_animation_player() == null or gatuno.get_animation_player() == null:
		main_inst.queue_free()
		_fail("3D: missing Mia or Gatuno AnimationPlayer")
		return

	# Verify state transitions on MiaCharacter & GatunoCharacter
	for st in [MiaCharacter.State.IDLE, MiaCharacter.State.TALKING, MiaCharacter.State.CHEER, MiaCharacter.State.WAIT, MiaCharacter.State.IDLE]:
		mia.set_state(st)
		if mia.get_state() != st:
			main_inst.queue_free()
			_fail("GOD-01: Mia state mismatch")
			return
	for st in [GatunoCharacter.State.IDLE, GatunoCharacter.State.TALKING, GatunoCharacter.State.CHEER, GatunoCharacter.State.WAIT, GatunoCharacter.State.IDLE]:
		gatuno.set_state(st)
		if gatuno.get_state() != st:
			main_inst.queue_free()
			_fail("GOD-01: Gatuno state mismatch")
			return

	# Verify all 12 screens at BOTH 1280x720 and 1600x720
	for vp_size in [Vector2i(1280, 720), Vector2i(1600, 720)]:
		for scr in [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11]:
			var layout_err := await _check_screen_layout(main_inst, scr, vp_size)
			if not layout_err.is_empty():
				main_inst.queue_free()
				_fail("UX layout: " + layout_err)
				return

	# Talking Tom petting + give_paw + feed_food test on GatunoCharacter
	main_inst.navigate_to(5) # Screen.PET_GATUNO
	await get_tree().process_frame
	var progress_events: Array[Array] = []
	var completed_zones: Array[String] = []
	var paw_events: Array[bool] = []
	var foods_eaten: Array[String] = []
	gatuno.pet_progress_changed.connect(func(ratio: float, zone: String) -> void:
		progress_events.append([ratio, zone])
	)
	gatuno.pet_completed.connect(func(zone: String) -> void:
		completed_zones.append(zone)
	)
	gatuno.paw_given.connect(func() -> void:
		paw_events.append(true)
	)
	gatuno.food_eaten.connect(func(food_id: String) -> void:
		foods_eaten.append(food_id)
	)

	var g_size := gatuno.size
	var head_pos := Vector2(g_size.x * 0.5, g_size.y * 0.25)
	var belly_pos := Vector2(g_size.x * 0.5, g_size.y * 0.72)
	for step in range(6):
		gatuno.rub_pet(head_pos if step % 2 == 0 else belly_pos, 65.0)
	await get_tree().process_frame

	if progress_events.is_empty():
		main_inst.queue_free()
		_fail("POLISH #2: pet_progress_changed never fired")
		return
	if completed_zones.is_empty():
		main_inst.queue_free()
		_fail("POLISH #2: pet_completed never fired after >=360px rub_pet")
		return
	if gatuno.get_pet_progress() != 0.0:
		main_inst.queue_free()
		_fail("POLISH #2: pet_meter did not reset after completion")
		return
	gatuno.trigger_treat_reaction()
	if gatuno.get_state() != GatunoCharacter.State.CHEER:
		main_inst.queue_free()
		_fail("POLISH #2: trigger_treat_reaction did not set State.CHEER")
		return
	gatuno.play_give_paw()
	if paw_events.size() != 1:
		main_inst.queue_free()
		_fail("3D/UX: play_give_paw did not emit paw_given")
		return
	await gatuno.feed_food("fish")
	if foods_eaten != ["fish"]:
		main_inst.queue_free()
		_fail("3D/UX: feed_food('fish') did not emit food_eaten('fish'): " + str(foods_eaten))
		return

	AudioManager.stop_voice()
	main_inst.queue_free()

	# Verify AudioManager SFX wav (GOD-01 + GOD-02 + POLISH #1 purr_soft) + quiet gate
	for sfx_name in ["btn_pop", "star_chime", "coin_bling", "meow_soft", "clap_highfive", "purr_soft"]:
		if not AudioManager.play_sfx_wav(sfx_name):
			_fail("play_sfx_wav failed for " + sfx_name)
			return

	if not AudioManager.play_bridge_fx("chat_claro"):
		_fail("GOD-02: play_bridge_fx(chat_claro) failed")
		return
	if not AudioManager.is_bridge_playing() or not AudioManager.is_voice_busy():
		AudioManager.stop_voice()
		_fail("GOD-02: is_bridge_playing / is_voice_busy should be true during bridge fx")
		return
	if AudioManager.play_sfx_wav_if_quiet("meow_soft"):
		AudioManager.stop_voice()
		_fail("GOD-02: play_sfx_wav_if_quiet should return false while voice busy")
		return
	AudioManager.stop_voice()
	if not AudioManager.play_sfx_wav_if_quiet("meow_soft"):
		_fail("GOD-02: play_sfx_wav_if_quiet should return true when quiet")
		return

	var amp_idle := AudioManager.get_voice_amplitude()
	var mouth_idle := AudioManager.get_mouth_level()
	if is_nan(amp_idle) or is_inf(amp_idle) or amp_idle < 0.0 or amp_idle > 1.0:
		_fail("GOD-01: invalid idle amplitude %f" % amp_idle)
		return
	if mouth_idle < 0 or mouth_idle > 3:
		_fail("GOD-01: invalid idle mouth_level %d" % mouth_idle)
		return

	# GOD-02: SttBridge echo gate & hooks
	var stt := SttBridge.new()
	add_child(stt)
	await get_tree().process_frame

	var stt_results: Array[String] = []
	var stt_errors: Array[String] = []
	stt.final_result.connect(func(t: String) -> void: stt_results.append(t))
	stt.stt_error.connect(func(r: String) -> void: stt_errors.append(r))

	stt.set_echo_blocked(true)
	if not stt.is_echo_blocked() or stt.start_listening():
		_fail("GOD-02: SttBridge echo block failed")
		return
	stt.simulate_voice_result("eco bloqueado")
	if not stt_results.is_empty():
		_fail("GOD-02: simulate_voice_result emitted during echo block")
		return

	stt.set_echo_blocked(false, 4000)
	if not stt.is_echo_blocked():
		_fail("GOD-02: SttBridge cooldown check failed")
		return

	stt.set_echo_blocked(false, 0)
	if stt.is_echo_blocked() or not stt.start_listening() or not stt.is_listening():
		_fail("GOD-02: SttBridge start_listening failed after unblock")
		return
	stt.submit_text_input("  Un dragón azul  ")
	if stt.is_listening() or stt_results != ["Un dragón azul"]:
		_fail("GOD-02: SttBridge submit_text_input failed: " + str(stt_results))
		return
	stt.simulate_error("no-speech")
	if stt_errors != ["no-speech"]:
		_fail("GOD-02: SttBridge simulate_error failed")
		return

	# GOD-02 + POLISH #3: ChatSessionController pure helpers + split_into_tts_chunks + chunked TTFA + 6-block session
	var ctrl := ChatSessionController.new()
	ctrl.stt_bridge = stt
	ctrl.skip_audio_wait_for_tests = true
	add_child(ctrl)
	await get_tree().process_frame

	var chunks := ctrl.split_into_tts_chunks("¡Qué emoción en el castillo! ¿Eliges un mapa o una estrella?")
	if chunks.size() != 2 or chunks[0] != "¡Qué emoción en el castillo!" or chunks[1] != "¿Eliges un mapa o una estrella?":
		_fail("POLISH #3: split_into_tts_chunks mismatch: " + str(chunks))
		return

	# Verify send_turn plays chunk 1 before chunk 2 finishes
	var sample_mp3 := FileAccess.get_file_as_bytes("res://assets/audio/fx/chat_claro.mp3")
	var chunk_events: Array[String] = []
	var voice_order_conn := func(lbl: String) -> void:
		if lbl.begins_with("tts:chat:"):
			chunk_events.append("play:" + lbl)
	AudioManager.voice_started.connect(voice_order_conn)
	ctrl.chat_transport = func(_text: String, _opts: Dictionary) -> Dictionary:
		return {
			"ok": true,
			"status": 200,
			"text": "¡Qué emoción en el castillo! ¿Eliges un mapa o una estrella?",
			"error": "",
			"elapsed_ms": 2,
		}
	ctrl.tts_transport = func(chunk_text: String) -> Dictionary:
		chunk_events.append("fetch:" + chunk_text)
		return {
			"ok": true,
			"status": 200,
			"bytes": sample_mp3,
			"cached": false,
			"error": "",
			"elapsed_ms": 2,
		}
	await ctrl.send_turn("Un mapa")
	AudioManager.voice_started.disconnect(voice_order_conn)
	var idx_play0 := chunk_events.find("play:tts:chat:0")
	var idx_fetch1 := chunk_events.find("fetch:¿Eliges un mapa o una estrella?")
	var idx_play1 := chunk_events.find("play:tts:chat:1")
	if idx_play0 == -1 or idx_fetch1 == -1 or idx_play1 == -1 or not (idx_play0 < idx_fetch1 and idx_fetch1 < idx_play1):
		_fail("POLISH #3: chunk 1 did not play before chunk 2 finished: " + str(chunk_events))
		return
	ctrl.reset_session()

	var cloze := ctrl.extract_cloze_options("Caminamos por el castillo. ¿Un árbol mágico o una flor brillante?")
	if cloze.size() != 2 or cloze[0] != "Un árbol mágico" or cloze[1] != "una flor brillante":
		_fail("GOD-02: extract_cloze_options mismatch: " + str(cloze))
		return
	var cloze_fb := ctrl.extract_cloze_options("El barco navega por el mar azul.")
	if cloze_fb != ["Un pez azul", "Un barco"]:
		_fail("GOD-02: extract_cloze_options fallback mismatch: " + str(cloze_fb))
		return

	var long_base := "Base muy larga ".repeat(20)
	var ctx_norm := ctrl.build_buddy_context(long_base, 6)
	var ctx_low := ctrl.build_buddy_context(long_base, 1)
	if ctx_norm.length() > 195 or ctx_low.length() > 195 or ctx_norm.is_empty() or ctx_low.is_empty():
		_fail("GOD-02: build_buddy_context length constraint violated (%d, %d)" % [ctx_norm.length(), ctx_low.length()])
		return
	if ctx_norm == ctx_low:
		_fail("GOD-02: build_buddy_context should differ for energy <= 1")
		return

	var stall_subs: Array[String] = []
	var stall_choices: Array[Array] = []
	ctrl.subtitle_updated.connect(func(s: String) -> void: stall_subs.append(s))
	ctrl.choices_updated.connect(func(l1: String, v1: String, l2: String, v2: String) -> void: stall_choices.append([l1, v1, l2, v2]))

	for _i in range(4):
		ctrl.advance_stall_second()
	if not stall_subs.is_empty():
		_fail("GOD-02: anti-stall triggered before 5s")
		return
	ctrl.advance_stall_second() # 5s
	if stall_subs.size() != 1 or stall_choices.size() != 1:
		_fail("GOD-02: anti-stall stage 1 failed at 5s")
		return
	for _i in range(6):
		ctrl.advance_stall_second() # 11s
	if stall_subs.size() != 2 or stall_choices.size() != 2:
		_fail("GOD-02: anti-stall stage 2 failed at 11s")
		return
	ctrl.handle_stt_error("no-speech")
	if ctrl.get_state() != ChatSessionController.TurnState.IDLE or stall_subs.size() != 3:
		_fail("GOD-02: handle_stt_error recovery failed")
		return

	# Full 6-block mock session + SessionMode.FREE_CHAT + SessionMode.STORY + history role/content validation
	var captured_histories: Array[Array] = []
	var free_chat_prompts: Array[String] = []
	var free_chat_choices: Array[bool] = []
	var prompt_conn := func(title: String, _p: String) -> void:
		free_chat_prompts.append(title)
	var fc_choice_conn := func(_l1: String, _v1: String, _l2: String, _v2: String) -> void:
		free_chat_choices.append(true)
	ctrl.prompt_updated.connect(prompt_conn)
	ctrl.choices_updated.connect(fc_choice_conn)

	ctrl.set_session_mode(ChatSessionController.SessionMode.FREE_CHAT)
	ctrl.reset_session()
	free_chat_prompts.clear()
	free_chat_choices.clear()
	ctrl.chat_transport = func(text: String, opts: Dictionary) -> Dictionary:
		var msgs: Variant = opts.get("messages", [])
		captured_histories.append((msgs as Array).duplicate(true) if msgs is Array else [])
		return {
			"ok": true,
			"status": 200,
			"text": "¡Qué bonito lo que cuentas sobre %s! ¿Qué más pasó?" % text,
			"error": "",
			"elapsed_ms": 2,
		}
	ctrl.tts_transport = func(_text: String) -> Dictionary:
		return {"ok": true, "status": 200, "bytes": PackedByteArray(), "cached": false, "error": "", "elapsed_ms": 2}
	await ctrl.send_turn("Vi un arcoíris")
	await ctrl.send_turn("Tenía muchos colores")
	ctrl.prompt_updated.disconnect(prompt_conn)
	ctrl.choices_updated.disconnect(fc_choice_conn)
	if ctrl.get_session_mode() != ChatSessionController.SessionMode.FREE_CHAT or ctrl.get_energy() != ChatSessionController.ENERGY_MAX - 2:
		_fail("UX: SessionMode.FREE_CHAT energy/mode mismatch (got %d)" % ctrl.get_energy())
		return
	if not ctrl.build_buddy_context("Castillo", 1).contains(ChatSessionController.FREE_CHAT_SOFT_CLOSE_DIRECTIVE):
		_fail("UX: SessionMode.FREE_CHAT soft close directive missing at energy=1")
		return
	var fc_rest_events: Array[String] = []
	var fc_rest_conn := func(summary: String) -> void:
		fc_rest_events.append(summary)
	ctrl.rest_requested.connect(fc_rest_conn)
	for turn_i in range(4):
		await ctrl.send_turn("Turno %d" % (turn_i + 3))
	ctrl.rest_requested.disconnect(fc_rest_conn)
	if ctrl.get_energy() != 0 or ctrl.get_state() != ChatSessionController.TurnState.RESTING or fc_rest_events.size() != 1:
		_fail("UX: SessionMode.FREE_CHAT did not enter RESTING after 6 turns (energy=%d state=%d rest=%d)" % [
			ctrl.get_energy(), int(ctrl.get_state()), fc_rest_events.size()
		])
		return
	if not free_chat_choices.is_empty() or free_chat_prompts.size() != 2 or free_chat_prompts[0] != ChatSessionController.FREE_CHAT_PROMPT_TITLE:
		_fail("UX: SessionMode.FREE_CHAT prompts/choices mismatch")
		return
	if captured_histories.size() < 2 or captured_histories[1].size() != 2:
		_fail("UX: ChatSessionController history not propagated on turn 2")
		return
	for h_entry in captured_histories[1]:
		if not (h_entry is Dictionary) or not ["user", "assistant"].has(str((h_entry as Dictionary).get("role", ""))) or str((h_entry as Dictionary).get("content", "")).is_empty():
			_fail("UX: ChatSessionController history entry invalid (expected role user|assistant + content): " + str(h_entry))
			return

	ctrl.set_session_mode(ChatSessionController.SessionMode.STORY)
	ctrl.reset_session()
	if ctrl.get_session_mode() != ChatSessionController.SessionMode.STORY:
		_fail("UX: SessionMode.STORY switch failed")
		return

	var bridge_labels: Array[String] = []
	var voice_conn := func(lbl: String) -> void:
		if lbl.begins_with("bridge:"):
			bridge_labels.append(lbl)
	AudioManager.voice_started.connect(voice_conn)

	var gatuno_bubbles: Array[String] = []
	var high_fives: Array[String] = []
	var rests: Array[String] = []
	var reward_events: Array[Array] = []
	var states_seen: Array[int] = []
	var story_histories: Array[Array] = []
	ctrl.gatuno_reaction_requested.connect(func(b: String) -> void: gatuno_bubbles.append(b))
	ctrl.high_five_requested.connect(func(r: String) -> void: high_fives.append(r))
	ctrl.rest_requested.connect(func(s: String) -> void: rests.append(s))
	ctrl.rewards_earned.connect(func(st: int, co: int) -> void: reward_events.append([st, co]))
	ctrl.state_changed.connect(func(st: ChatSessionController.TurnState) -> void: states_seen.append(int(st)))

	ctrl.chat_transport = func(text: String, opts: Dictionary) -> Dictionary:
		var msgs: Variant = opts.get("messages", [])
		story_histories.append((msgs as Array).duplicate(true) if msgs is Array else [])
		return {
			"ok": true,
			"status": 200,
			"text": "¡Genial, %s! ¿Prefieres un oso o un gato?" % text,
			"error": "",
			"elapsed_ms": 5,
		}
	ctrl.tts_transport = func(_text: String) -> Dictionary:
		return {
			"ok": true,
			"status": 200,
			"bytes": PackedByteArray(),
			"cached": false,
			"error": "",
			"elapsed_ms": 2,
		}

	for turn in range(6):
		await ctrl.send_turn("Turno %d" % (turn + 1))
		var expected_energy := 6 - (turn + 1)
		if ctrl.get_energy() != expected_energy:
			AudioManager.voice_started.disconnect(voice_conn)
			_fail("GOD-02: expected energy %d, got %d" % [expected_energy, ctrl.get_energy()])
			return

	AudioManager.voice_started.disconnect(voice_conn)

	if bridge_labels.size() != 6:
		_fail("GOD-02: expected 6 bridge FX plays, got %d" % bridge_labels.size())
		return
	if gatuno_bubbles.size() != 6:
		_fail("GOD-02: expected 6 Gatuno reactions, got %d" % gatuno_bubbles.size())
		return
	if high_fives != ["streak"]:
		_fail("GOD-02: expected 1 high-five at turn 3, got %s" % str(high_fives))
		return
	if rests.size() != 1 or ctrl.get_state() != ChatSessionController.TurnState.RESTING:
		_fail("GOD-02: expected RESTING at energy 0, state=%d rests=%d" % [ctrl.get_state(), rests.size()])
		return
	if not states_seen.has(int(ChatSessionController.TurnState.GATUNO_REACT)):
		_fail("GOD-02: GATUNO_REACT state never observed")
		return

	ctrl.complete_high_five()
	if reward_events.is_empty() or reward_events[reward_events.size() - 1] != [1, 15]:
		_fail("GOD-02: complete_high_five rewards mismatch")
		return

	ctrl.reset_session()
	if ctrl.get_energy() != 6 or ctrl.get_state() != ChatSessionController.TurnState.IDLE:
		_fail("GOD-02: reset_session failed")
		return

	AudioManager.stop_voice()
	ctrl.queue_free()
	stt.queue_free()

	# GOD-00: check_health()
	var h: Dictionary = await ApiClient.check_health()
	if not (bool(h.get("ok", false)) and int(h.get("status", 0)) == 200):
		_fail("GOD-00: check_health %s" % str(h))
		return

	# GOD-00: play_local_fx("saudacao_maite") + amplitude check while playing
	var fx_ok := AudioManager.play_local_fx("saudacao_maite")
	var fx_len := AudioManager.get_current_length()
	await get_tree().process_frame
	var amp_play := AudioManager.get_voice_amplitude()
	var mouth_play := AudioManager.get_mouth_level()
	AudioManager.stop_voice()
	if not (fx_ok and fx_len > 0.5):
		_fail("GOD-00: fx_ok=%s fx_len=%f" % [str(fx_ok), fx_len])
		return
	if is_nan(amp_play) or is_inf(amp_play) or amp_play < 0.0 or amp_play > 1.0:
		_fail("GOD-01: invalid playing amplitude %f" % amp_play)
		return
	if mouth_play < 0 or mouth_play > 3:
		_fail("GOD-01: invalid playing mouth_level %d" % mouth_play)
		return

	# GOD-00: fetch_tts_mp3 + play_mp3_bytes + cache hit
	var phrase := "¡Hola! Soy Mía, la princesa."
	var tts: Dictionary = await ApiClient.fetch_tts_mp3(phrase)
	var tts_bytes: PackedByteArray = tts.get("bytes", PackedByteArray())
	if not (bool(tts.get("ok", false)) and int(tts.get("status", 0)) == 200 and tts_bytes.size() > 1000):
		_fail("GOD-00: tts1 ok=%s status=%s bytes=%d err=%s" % [
			str(tts.get("ok", false)),
			str(tts.get("status", 0)),
			tts_bytes.size(),
			str(tts.get("error", "")),
		])
		return

	var play_ok := AudioManager.play_mp3_bytes(tts_bytes, "smoke:tts")
	var tts_len := AudioManager.get_current_length()
	AudioManager.stop_voice()
	if not (play_ok and tts_len > 0.3):
		_fail("GOD-00: play_ok=%s tts_len=%f" % [str(play_ok), tts_len])
		return

	var tts2: Dictionary = await ApiClient.fetch_tts_mp3(phrase)
	if not (bool(tts2.get("ok", false)) and bool(tts2.get("cached", false))):
		_fail("GOD-00: cache miss on 2nd call: %s" % str(tts2))
		return

	# GOD-03: ExerciseBank load_all()
	var bank := ExerciseBank.new()
	if not bank.load_all():
		_fail("GOD-03: ExerciseBank.load_all() returned false")
		return
	var counts := bank.get_counts()
	if int(counts.get("libro", 0)) <= 100 or int(counts.get("revisao", 0)) <= 10:
		_fail("GOD-03: ExerciseBank counts too low: " + str(counts))
		return

	# GOD-03: ProgressStore SRS 1/3/7/21 + wrong reset + persistence
	var smoke_prog_path := "user://smoke_progress_test.json"
	var abs_prog_path := ProjectSettings.globalize_path(smoke_prog_path)
	if FileAccess.file_exists(smoke_prog_path):
		DirAccess.remove_absolute(abs_prog_path)

	var store := ProgressStore.new(smoke_prog_path)
	var t0 := 1700000000
	var e_wrong := store.record_result("test:srs:1", false, t0)
	if int(e_wrong.get("box", -1)) != 0 or int(e_wrong.get("next_due_unix", -1)) != t0 or str(e_wrong.get("last_result", "")) != "wrong":
		_fail("GOD-03: ProgressStore wrong reset failed: " + str(e_wrong))
		return

	var expected_days: Array[int] = [1, 3, 7, 21]
	for step in range(4):
		var cur_t := t0 + (step + 1) * 100
		var e_right := store.record_result("test:srs:1", true, cur_t)
		var expected_due: int = cur_t + expected_days[step] * 86400
		if int(e_right.get("box", -1)) != step or int(e_right.get("next_due_unix", -1)) != expected_due:
			_fail("GOD-03: ProgressStore right step %d mismatch: %s" % [step, str(e_right)])
			return

	store.add_rewards(2, 35)
	var reloaded := ProgressStore.new(smoke_prog_path)
	if not reloaded.load_progress() or reloaded.get_stars() != 2 or reloaded.get_coins() != 35:
		_fail("GOD-03: ProgressStore persistence failed (stars=%d coins=%d)" % [reloaded.get_stars(), reloaded.get_coins()])
		return

	# GOD-03: build_srs_queue puts wrong item at index 0 and mixes libro + revisao
	var all_items := bank.get_all_items()
	var target_revisao_id := ""
	for it in all_items:
		if str(it.get("source", "")) == "revisao":
			target_revisao_id = str(it.get("id", ""))
			break
	if target_revisao_id.is_empty():
		_fail("GOD-03: no revisao item found")
		return
	store.record_result(target_revisao_id, false, t0)
	var q := bank.build_srs_queue(store, 6, t0 + 10, true)
	if q.size() != 6 or str(q[0].get("id", "")) != target_revisao_id:
		_fail("GOD-03: build_srs_queue did not prioritize wrong item at index 0")
		return
	var saw_libro := false
	var saw_revisao := false
	for q_item in q:
		if str(q_item.get("source", "")) == "libro":
			saw_libro = true
		elif str(q_item.get("source", "")) == "revisao":
			saw_revisao = true
	if not saw_libro or not saw_revisao:
		_fail("GOD-03: build_srs_queue did not mix libro and revisao")
		return

	# GOD-03: ApiClient.image_file_to_data_url
	var smoke_png_path := "user://smoke_photo.png"
	var abs_png_path := ProjectSettings.globalize_path(smoke_png_path)
	var img := Image.create(64, 48, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.2, 0.5, 0.9, 1.0))
	if img.save_png(smoke_png_path) != OK:
		_fail("GOD-03: failed to create temp smoke PNG")
		return
	var data_url := ApiClient.image_file_to_data_url(smoke_png_path)
	if FileAccess.file_exists(smoke_png_path):
		DirAccess.remove_absolute(abs_png_path)
	if not data_url.begins_with("data:image/jpeg;base64,") or data_url.length() < 40:
		_fail("GOD-03: image_file_to_data_url invalid output")
		return

	# GOD-03: PracticeController with mocked transports
	var pctrl := PracticeController.new()
	pctrl.skip_audio_wait_for_tests = true
	add_child(pctrl)
	pctrl.setup(bank, store)

	var hint_calls: Array[Dictionary] = []
	var hw_calls: Array[Dictionary] = []
	pctrl.chat_transport = func(text: String, opts: Dictionary) -> Dictionary:
		var m := str(opts.get("mode", ""))
		if m == "hint":
			hint_calls.append({"text": text, "opts": opts})
			return {"ok": true, "status": 200, "text": "Fíjate bien en las palabras de la pregunta.", "error": "", "elapsed_ms": 2}
		if m == "homework":
			hw_calls.append({"text": text, "opts": opts})
			return {"ok": true, "status": 200, "text": "Primero lee los números con calma.", "error": "", "elapsed_ms": 2}
		return {"ok": false, "status": 500, "text": "", "error": "unexpected_mode", "elapsed_ms": 1}

	pctrl.ocr_transport = func(imgs: Array) -> Dictionary:
		if imgs.is_empty():
			return {"ok": false, "status": 400, "text": "", "error": "no_imgs", "elapsed_ms": 1}
		return {"ok": true, "status": 200, "text": "Suma: 2 + 2 = 4. Capital de España: Madrid.", "error": "", "elapsed_ms": 2}

	pctrl.exam_transport = func(_text: String, _topics: String, _subj: String) -> Dictionary:
		return {
			"ok": true,
			"status": 200,
			"ejercicios": [
				{"q": "¿Cuánto es 2 + 2?", "a": "4", "opts": ["4", "5"], "dif": 1},
				{"q": "¿Cuál es la capital de España?", "a": "Madrid", "opts": ["Madrid", "Lisboa"], "dif": 1},
			],
			"error": "",
			"elapsed_ms": 2,
		}

	var presented_list: Array[Dictionary] = []
	var practice_rewards: Array[Array] = []
	pctrl.exercise_presented.connect(func(ex: Dictionary, _l1: String, _v1: String, _l2: String, _v2: String, _i: int, _t: int) -> void:
		presented_list.append(ex)
	)
	pctrl.rewards_earned.connect(func(st: int, co: int) -> void:
		practice_rewards.append([st, co])
	)

	if not pctrl.start_session(4) or presented_list.is_empty():
		_fail("GOD-03: PracticeController.start_session failed")
		return

	var first_ex := pctrl.get_current_exercise()
	var hint_txt: String = await pctrl.request_hint()
	if hint_calls.size() != 1:
		_fail("GOD-03: request_hint did not invoke chat_transport")
		return
	var h_opts: Dictionary = hint_calls[0]["opts"]
	if str(h_opts.get("mode", "")) != "hint" or not (h_opts.get("exercise", {}) is Dictionary) or int((h_opts["exercise"] as Dictionary).get("hintStep", 0)) != 1 or (h_opts["exercise"] as Dictionary).has("a"):
		_fail("GOD-03: request_hint payload invalid: " + str(h_opts))
		return
	var ans_str := str(first_ex.get("a", "")).strip_edges().to_lower()
	if ans_str.length() >= 3 and hint_txt.to_lower().contains(ans_str):
		_fail("GOD-03: request_hint leaked answer: " + hint_txt)
		return

	# Also verify local hint fallback when transport fails (never leaks ex.a)
	var saved_chat_transport := pctrl.chat_transport
	pctrl.chat_transport = func(_text: String, _opts: Dictionary) -> Dictionary:
		return {"ok": false, "status": 503, "text": "", "error": "offline", "elapsed_ms": 1}
	var fb_hint: String = await pctrl.request_hint()
	pctrl.chat_transport = saved_chat_transport
	if fb_hint.is_empty() or (ans_str.length() >= 3 and fb_hint.to_lower().contains(ans_str)):
		_fail("GOD-03: local hint fallback invalid/leaked: " + fb_hint)
		return

	var stars_before := store.get_stars()
	var coins_before := store.get_coins()
	if not pctrl.submit_answer(str(first_ex.get("a", ""))):
		_fail("GOD-03: submit_answer rejected correct answer")
		return
	if store.get_stars() <= stars_before or store.get_coins() <= coins_before or practice_rewards.is_empty():
		_fail("GOD-03: rewards not persisted on correct answer")
		return

	var hw_res: Dictionary = await pctrl.submit_photo(data_url, "homework")
	if not bool(hw_res.get("ok", false)) or hw_calls.size() != 1 or str((hw_calls[0]["opts"] as Dictionary).get("mode", "")) != "homework" or str((hw_calls[0]["opts"] as Dictionary).get("image", "")) != data_url:
		_fail("GOD-03: submit_photo homework failed: " + str(hw_res))
		return

	var exam_before := int(bank.get_counts().get("exam", 0))
	var exam_res: Dictionary = await pctrl.submit_photo(data_url, "exam")
	var exam_after := int(bank.get_counts().get("exam", 0))
	if not bool(exam_res.get("ok", false)) or int(exam_res.get("added", 0)) != 2 or exam_after != exam_before + 2:
		_fail("GOD-03: submit_photo exam failed: " + str(exam_res))
		return

	pctrl.queue_free()

	# GOD-04: ProgressStore extended fields + FamilySyncManager (with 409 retry)
	var sync_store := ProgressStore.new(smoke_prog_path)
	sync_store.load_progress()
	sync_store.set_family_code("FAM-AB12-CD34")
	sync_store.set_last_sync_updated_at(1000)
	var many_logs: Array = []
	for idx in range(35):
		many_logs.append({"ts": idx, "ok": 1, "total": 1})
	sync_store.set_session_log(many_logs)
	sync_store.record_result("test:god04:1", true, t0)

	var sync_reloaded := ProgressStore.new(smoke_prog_path)
	if not sync_reloaded.load_progress() or sync_reloaded.get_family_code() != "FAM-AB12-CD34" or sync_reloaded.get_last_sync_updated_at() != 1000 or sync_reloaded.get_session_log().size() != 30 or sync_reloaded.get_ex_done() < 1 or sync_reloaded.get_ex_right() < 1:
		_fail("GOD-04: ProgressStore extended persistence failed")
		return

	var fsm := FamilySyncManager.new()
	add_child(fsm)
	fsm.setup(sync_reloaded, bank)
	var sync_safe_keys := [
		"v", "name", "coins", "totalEarned", "totalSpent", "exDone", "exRight",
		"streakDay", "streak", "bestStreak", "lastDay", "owned", "worn", "board",
		"subjectStats", "curDif", "difStreak", "activeSession", "sessionLog", "simonBest",
		"examenMateria", "examen", "examen1", "examen2", "examSrs", "examDailyDone",
	]
	var remote_payload := fsm.build_remote_state()
	for rk in remote_payload.keys():
		if not sync_safe_keys.has(str(rk)):
			_fail("GOD-04: unsafe key in build_remote_state: " + str(rk))
			return
	for req_k in ["v", "name", "coins", "exDone", "exRight", "sessionLog", "examSrs"]:
		if not remote_payload.has(req_k):
			_fail("GOD-04: missing key in build_remote_state: " + req_k)
			return
	if fsm.normalize_code(" fam ab12 cd34 ") != "FAM-AB12-CD34":
		_fail("GOD-04: normalize_code failed")
		return
	var gen := fsm.generate_code()
	if not gen.begins_with("FAM-") or gen.length() != 13:
		_fail("GOD-04: generate_code invalid: " + gen)
		return
	if fsm.get_parent_web_url("famab12cd34") != "https://leonardocorrea-dev.github.io/app-educacional/?familia=FAM-AB12-CD34":
		_fail("GOD-04: get_parent_web_url mismatch")
		return

	var mock_push := {"calls": 0, "retry_force": false, "retry_coins": 0}
	fsm.pull_transport = func(_c: String) -> Dictionary:
		return {
			"ok": true,
			"status": 200,
			"data": {
				"ok": true,
				"updatedAt": 2000,
				"state": {"coins": 50, "exDone": 10, "exRight": 8},
				"examPlans": [
					{
						"id": "plan1",
						"subject": "nat",
						"title": "Ciencias",
						"date": "2026-12-30",
						"exercises": [
							{"q": "¿Qué parte absorbe el agua?", "a": "La raíz", "opts": ["La raíz", "La flor"]},
						],
					},
				],
			},
			"error": "",
			"elapsed_ms": 2,
		}
	fsm.push_transport = func(_c: String, st: Dictionary, _base: int, force: bool) -> Dictionary:
		mock_push["calls"] = int(mock_push["calls"]) + 1
		if int(mock_push["calls"]) == 1:
			return {
				"ok": false,
				"status": 409,
				"data": {
					"error": "conflict",
					"updatedAt": 3000,
					"state": {"coins": 80, "exDone": 12, "exRight": 9},
				},
				"error": "conflict",
				"elapsed_ms": 2,
			}
		mock_push["retry_force"] = force
		mock_push["retry_coins"] = int(st.get("coins", 0))
		return {"ok": true, "status": 200, "data": {"ok": true, "updatedAt": 4000}, "error": "", "elapsed_ms": 2}

	var sync_res: Dictionary = await fsm.sync_now("FAM-AB12-CD34")
	if not bool(sync_res.get("ok", false)) or int(mock_push["calls"]) != 2 or not bool(mock_push["retry_force"]) or int(mock_push["retry_coins"]) != 80 or int(sync_res.get("injected", 0)) != 1 or sync_reloaded.get_last_sync_updated_at() != 4000:
		_fail("GOD-04: sync_now 409 retry/merge failed: " + str(sync_res))
		return
	var found_injected := false
	for item in bank.get_all_items():
		if str(item.get("source", "")) == "exam" and str(item.get("q", "")) == "¿Qué parte absorbe el agua?":
			found_injected = true
			break
	if not found_injected:
		_fail("GOD-04: examPlans item was not injected into ExerciseBank")
		return
	fsm.queue_free()

	if FileAccess.file_exists(smoke_prog_path):
		DirAccess.remove_absolute(abs_prog_path)

	# ETAPA 2: SttBridge.encode_wav_pcm16 + VAD + /stt + Main continuous FREE_CHAT
	var sample_pcm := PackedByteArray()
	sample_pcm.resize(6)
	sample_pcm.encode_s16(0, 1000)
	sample_pcm.encode_s16(2, -1000)
	sample_pcm.encode_s16(4, 500)
	var wav_hdr_test := SttBridge.encode_wav_pcm16(sample_pcm, 16000)
	if wav_hdr_test.size() != 44 + sample_pcm.size():
		_fail("ETAPA2: encode_wav_pcm16 size mismatch: %d" % wav_hdr_test.size())
		return
	if wav_hdr_test.slice(0, 4).get_string_from_ascii() != "RIFF" or wav_hdr_test.slice(8, 12).get_string_from_ascii() != "WAVE":
		_fail("ETAPA2: encode_wav_pcm16 missing RIFF/WAVE")
		return
	if wav_hdr_test.decode_u32(24) != 16000 or wav_hdr_test.decode_u16(22) != 1:
		_fail("ETAPA2: encode_wav_pcm16 invalid sample_rate=%d channels=%d" % [wav_hdr_test.decode_u32(24), wav_hdr_test.decode_u16(22)])
		return

	var vad_stt := SttBridge.new()
	add_child(vad_stt)
	await get_tree().process_frame

	var vad_finals: Array[String] = []
	var vad_empties: Array[bool] = []
	var vad_errs: Array[String] = []
	var wav_sent_valid := {"valid": false, "calls": 0}
	vad_stt.final_result.connect(func(t: String) -> void: vad_finals.append(t))
	vad_stt.empty_speech_detected.connect(func() -> void: vad_empties.append(true))
	vad_stt.stt_error.connect(func(r: String) -> void: vad_errs.append(r))
	vad_stt.stt_transport = func(wav_bytes: PackedByteArray, _lang: String) -> Dictionary:
		wav_sent_valid["calls"] = int(wav_sent_valid["calls"]) + 1
		if wav_bytes.size() > 44 and wav_bytes.slice(0, 4).get_string_from_ascii() == "RIFF" and wav_bytes.slice(8, 12).get_string_from_ascii() == "WAVE":
			wav_sent_valid["valid"] = true
		return {"ok": true, "status": 200, "text": "Hola princesa Mía", "error": "", "elapsed_ms": 5}

	var tone_block := PackedVector2Array()
	tone_block.resize(1600)
	for s_idx in range(1600):
		var v := 0.25 * sin(2.0 * PI * 440.0 * float(s_idx) / 16000.0)
		tone_block[s_idx] = Vector2(v, v)
	var silence_block := PackedVector2Array()
	silence_block.resize(1600)
	silence_block.fill(Vector2.ZERO)

	AudioManager.stop_voice()
	if not vad_stt.start_listening("es-ES"):
		vad_stt.queue_free()
		_fail("ETAPA2: vad_stt start_listening failed")
		return
	for _b in range(5):
		vad_stt.feed_pcm_frames_for_test(tone_block, 16000.0)
	for _b in range(15):
		vad_stt.feed_pcm_frames_for_test(silence_block, 16000.0)
	await get_tree().process_frame
	await get_tree().process_frame

	if vad_stt.is_listening() or not bool(wav_sent_valid["valid"]) or vad_finals != ["Hola princesa Mía"]:
		_fail("ETAPA2: VAD+/stt pipeline failed (listening=%s valid=%s finals=%s errs=%s)" % [
			str(vad_stt.is_listening()), str(wav_sent_valid["valid"]), str(vad_finals), str(vad_errs)
		])
		return

	# Empty text from /stt -> empty_speech_detected without final_result or stt_error
	vad_finals.clear()
	vad_empties.clear()
	vad_errs.clear()
	vad_stt.stt_transport = func(_wav_bytes: PackedByteArray, _lang: String) -> Dictionary:
		return {"ok": true, "status": 200, "text": "", "error": "", "elapsed_ms": 2}
	if not vad_stt.start_listening("es-ES"):
		_fail("ETAPA2: vad_stt second start_listening failed")
		return
	for _b in range(5):
		vad_stt.feed_pcm_frames_for_test(tone_block, 16000.0)
	for _b in range(15):
		vad_stt.feed_pcm_frames_for_test(silence_block, 16000.0)
	await get_tree().process_frame
	await get_tree().process_frame

	if vad_empties.size() != 1 or not vad_finals.is_empty() or not vad_errs.is_empty():
		_fail("ETAPA2: empty /stt handling failed (empties=%s finals=%s errs=%s)" % [
			str(vad_empties), str(vad_finals), str(vad_errs)
		])
		return
	vad_stt.queue_free()

	# Main in Screen.CHAT continuous conversation
	var chat_main := packed.instantiate() as Control
	if chat_main == null:
		_fail("ETAPA2: failed to instantiate Main.tscn for FREE_CHAT test")
		return
	add_child(chat_main)
	await get_tree().process_frame

	chat_main.chat_controller.skip_audio_wait_for_tests = true
	chat_main.chat_controller.chat_transport = func(_text: String, _opts: Dictionary) -> Dictionary:
		return {"ok": true, "status": 200, "text": "¡Qué lindo gatito! ¿Cómo se llama?", "error": "", "elapsed_ms": 2}
	chat_main.chat_controller.tts_transport = func(_text: String) -> Dictionary:
		return {"ok": true, "status": 200, "bytes": PackedByteArray(), "cached": false, "error": "", "elapsed_ms": 2}

	chat_main.navigate_to(1) # Screen.CHAT
	AudioManager.stop_voice()
	await get_tree().process_frame

	chat_main.big_mic_button.pressed.emit()
	await get_tree().process_frame
	if not chat_main.is_free_chat_mic_open() or chat_main.text_input_overlay.visible or not chat_main.stt_bridge.is_listening():
		chat_main.queue_free()
		_fail("ETAPA2: BigMicButton press did not open continuous mic cleanly (open=%s overlay=%s listening=%s)" % [
			str(chat_main.is_free_chat_mic_open()), str(chat_main.text_input_overlay.visible), str(chat_main.stt_bridge.is_listening())
		])
		return

	chat_main.stt_bridge.submit_text_input("Me gusta el gato")
	var reopened := false
	var wait_deadline_ms := Time.get_ticks_msec() + 1500
	while Time.get_ticks_msec() < wait_deadline_ms:
		await get_tree().create_timer(0.1).timeout
		if chat_main.free_chat_reply_label.text.contains("¿Cómo se llama?") and chat_main.is_free_chat_mic_open() and chat_main.stt_bridge.is_listening() and chat_main.chat_controller.get_state() == ChatSessionController.TurnState.LISTENING:
			reopened = true
			break
	if not reopened:
		chat_main.queue_free()
		_fail("ETAPA2: continuous mic did not auto-reopen after Mía reply (open=%s listening=%s state=%d)" % [
			str(chat_main.is_free_chat_mic_open()), str(chat_main.stt_bridge.is_listening()), int(chat_main.chat_controller.get_state())
		])
		return

	chat_main.big_mic_button.pressed.emit()
	await get_tree().process_frame
	if chat_main.is_free_chat_mic_open() or chat_main.stt_bridge.is_listening():
		chat_main.queue_free()
		_fail("ETAPA2: second BigMicButton press did not pause continuous mic (open=%s listening=%s)" % [
			str(chat_main.is_free_chat_mic_open()), str(chat_main.stt_bridge.is_listening())
		])
		return

	# WAVE-1: ExerciseBank catalog + subject/revisao queues
	var w1_bank := ExerciseBank.new()
	if not w1_bank.load_all():
		_fail("WAVE-1: ExerciseBank.load_all failed")
		return
	var subj_cat := w1_bank.get_subject_catalog()
	var subj_sum := 0
	for entry in subj_cat:
		subj_sum += int(entry.get("count", 0))
	if subj_cat.size() != 6 or subj_sum <= 0:
		_fail("WAVE-1: get_subject_catalog invalid (size=%d sum=%d)" % [subj_cat.size(), subj_sum])
		return
	var mat_q := w1_bank.build_subject_queue("mat", null, 6)
	if mat_q.is_empty():
		_fail("WAVE-1: build_subject_queue('mat') empty")
		return
	for ex_m in mat_q:
		if str(ex_m.get("source", "")) != "libro" or str(ex_m.get("subject", "")) != "mat":
			_fail("WAVE-1: build_subject_queue('mat') invalid item: " + str(ex_m))
			return
	var rev_blocks := w1_bank.get_revisao_blocks()
	if rev_blocks.size() != 5:
		_fail("WAVE-1: get_revisao_blocks expected 5, got %d" % rev_blocks.size())
		return
	var rev_mat_q := w1_bank.build_revisao_queue("mat", null, 6)
	if rev_mat_q.is_empty():
		_fail("WAVE-1: build_revisao_queue('mat') empty")
		return
	for ex_r in rev_mat_q:
		if str(ex_r.get("source", "")) != "revisao":
			_fail("WAVE-1: build_revisao_queue('mat') non-revisao item: " + str(ex_r))
			return

	# WAVE-1: ShopCatalog + ProgressStore + FamilySyncManager
	var w1_prog_path := "user://smoke_wave1_progress.json"
	var w1_abs_path := ProjectSettings.globalize_path(w1_prog_path)
	if FileAccess.file_exists(w1_prog_path):
		DirAccess.remove_absolute(w1_abs_path)
	var w1_store := ProgressStore.new(w1_prog_path)
	var roupa1 := ShopCatalog.get_item("roupa1")
	var roupa1_price := int(roupa1.get("price", 30))
	if w1_store.buy_item("roupa1", roupa1_price):
		_fail("WAVE-1: buy_item succeeded with 0 coins")
		return
	w1_store.add_rewards(0, 50)
	if not w1_store.buy_item("roupa1", roupa1_price):
		_fail("WAVE-1: buy_item failed with 50 coins")
		return
	if w1_store.get_coins() != 50 - roupa1_price:
		_fail("WAVE-1: coins not deducted after buy_item")
		return
	w1_store.set_worn_item("mia_hat", "roupa1")
	var w1_reloaded := ProgressStore.new(w1_prog_path)
	if not w1_reloaded.load_progress() or not w1_reloaded.has_owned_item("roupa1") or w1_reloaded.get_worn_item("mia_hat") != "roupa1":
		_fail("WAVE-1: shop owned/worn persistence failed")
		return
	var w1_fsm := FamilySyncManager.new()
	add_child(w1_fsm)
	w1_fsm.setup(w1_reloaded, w1_bank)
	var w1_remote := w1_fsm.build_remote_state()
	for rk in w1_remote.keys():
		if not sync_safe_keys.has(str(rk)):
			w1_fsm.queue_free()
			_fail("WAVE-1: unsafe key in build_remote_state: " + str(rk))
			return
	if not w1_remote.has("owned") or not w1_remote.has("worn"):
		w1_fsm.queue_free()
		_fail("WAVE-1: build_remote_state missing owned or worn")
		return
	w1_fsm.queue_free()

	# WAVE-1: ExploreController full topic -> Mini-Quiz -> completion
	var exp_ctrl := ExploreController.new()
	exp_ctrl.skip_audio_wait_for_tests = true
	add_child(exp_ctrl)
	exp_ctrl.setup(w1_store)
	if not exp_ctrl.load_topics() or exp_ctrl.get_topics().size() != 6:
		exp_ctrl.queue_free()
		_fail("WAVE-1: ExploreController.load_topics expected 6 topics")
		return
	var current_quiz_q := {"q": {}}
	var exp_completed := []
	exp_ctrl.quiz_presented.connect(func(q_dict: Dictionary, _i: int, _t: int) -> void:
		current_quiz_q["q"] = q_dict
	)
	exp_ctrl.topic_completed.connect(func(tid: String, ok_cnt: int, tot: int, earned: int) -> void:
		exp_completed.append([tid, ok_cnt, tot, earned])
	)
	if not exp_ctrl.start_topic("soc-s3"):
		exp_ctrl.queue_free()
		_fail("WAVE-1: start_topic('soc-s3') failed")
		return
	var scene_steps := 0
	while not exp_ctrl.is_in_quiz() and scene_steps < 20:
		exp_ctrl.next_scene()
		scene_steps += 1
	if not exp_ctrl.is_in_quiz():
		exp_ctrl.queue_free()
		_fail("WAVE-1: ExploreController did not enter quiz after scenes")
		return
	var coins_pre_explore := w1_store.get_coins()
	for _q_i in range(3):
		var ans := str((current_quiz_q["q"] as Dictionary).get("a", ""))
		if not exp_ctrl.submit_quiz_answer(ans):
			exp_ctrl.queue_free()
			_fail("WAVE-1: ExploreController quiz answer rejected: " + ans)
			return
	if exp_completed.size() != 1 or exp_completed[0][0] != "soc-s3" or int(exp_completed[0][1]) != 3 or int(exp_completed[0][2]) != 3:
		exp_ctrl.queue_free()
		_fail("WAVE-1: ExploreController topic_completed mismatch: " + str(exp_completed))
		return
	if w1_store.get_coins() <= coins_pre_explore or not w1_store.is_intro_done("soc-s3"):
		exp_ctrl.queue_free()
		_fail("WAVE-1: ExploreController did not reward coins or mark intro_done")
		return
	exp_ctrl.queue_free()

	if FileAccess.file_exists(w1_prog_path):
		DirAccess.remove_absolute(w1_abs_path)

	# WAVE-1: Adult lock in Papás (DiagOverlay) on Main
	var prev_w1_pin: String = chat_main.progress_store.get_parent_pin()
	if not prev_w1_pin.is_empty():
		chat_main.progress_store.set_parent_pin("")
	chat_main.navigate_to(0)
	await get_tree().process_frame
	chat_main.diag_button.pressed.emit()
	await get_tree().process_frame
	if not chat_main.diag_overlay.visible or chat_main.is_parents_unlocked():
		chat_main.queue_free()
		_fail("WAVE-1: Papás modal did not start locked")
		return
	if chat_main.submit_parent_gate_answer("9999") or chat_main.is_parents_unlocked():
		chat_main.queue_free()
		_fail("WAVE-1: Papás unlocked on wrong answer")
		return
	var gate_ans := str(chat_main.get_parent_gate_answer())
	if not chat_main.submit_parent_gate_answer(gate_ans) or not chat_main.is_parents_unlocked():
		chat_main.queue_free()
		_fail("WAVE-1: Papás did not unlock on correct answer " + gate_ans)
		return
	chat_main.close_diag_button.pressed.emit()

	chat_main.navigate_to(0)
	AudioManager.stop_voice()
	chat_main.queue_free()
	await get_tree().process_frame

	# WAVE-2: Shop Juegos + ColorearView + MinigamesView + simonBest sync
	var juegos_items := ShopCatalog.get_items_by_category("Juegos")
	if juegos_items.size() != 8:
		_fail("WAVE-2: expected 8 Juegos items, got %d" % juegos_items.size())
		return
	for jitem in juegos_items:
		if bool(jitem.get("coming_soon", true)) or int(jitem.get("price", 0)) <= 0:
			_fail("WAVE-2: invalid Juegos item in ShopCatalog: " + str(jitem))
			return

	var w2_prog_path := "user://smoke_wave2_progress.json"
	var w2_abs_path := ProjectSettings.globalize_path(w2_prog_path)
	if FileAccess.file_exists(w2_prog_path):
		DirAccess.remove_absolute(w2_abs_path)
	var w2_store := ProgressStore.new(w2_prog_path)
	w2_store.add_rewards(0, 50)
	if not w2_store.buy_item("memoria", 40) or w2_store.get_coins() != 10 or not w2_store.has_owned_item("memoria"):
		_fail("WAVE-2: failed to buy 'memoria' (40 coins)")
		return

	var cv := ColorearView.new()
	add_child(cv)
	await get_tree().process_frame
	cv.open_colorear(w1_bank, w2_store)
	cv.select_art("unicornio")
	var coins_pre_colorear := w2_store.get_coins()
	for _part_i in range(6):
		var cq := cv.get_current_question()
		var cans := str(cq.get("a", ""))
		if cans.is_empty() or not cv.submit_answer(cans):
			cv.queue_free()
			_fail("WAVE-2: ColorearView submit_answer failed for: " + str(cq))
			return
	if cv.get_painted_count() != 6 or w2_store.get_coins() != coins_pre_colorear + 15 or not w2_store.has_colored_art("unicornio"):
		cv.queue_free()
		_fail("WAVE-2: ColorearView completion failed (painted=%d coins=%d art=%s)" % [
			cv.get_painted_count(), w2_store.get_coins(), str(w2_store.has_colored_art("unicornio"))
		])
		return
	cv.queue_free()

	var mv := MinigamesView.new()
	add_child(mv)
	await get_tree().process_frame
	for gid in ["memoria", "lluvia", "simon", "sumas", "tres", "aho", "p2048", "minas"]:
		if not mv.launch_game(gid, w2_store) or mv.get_active_game_id() != gid:
			mv.queue_free()
			_fail("WAVE-2: MinigamesView.launch_game failed for " + gid)
			return

	if not mv.launch_game("tres", w2_store) or not mv.play_tres_cell(4):
		mv.queue_free()
		_fail("WAVE-2: MinigamesView tres play_tres_cell(4) failed")
		return

	if not mv.launch_game("aho", w2_store):
		mv.queue_free()
		_fail("WAVE-2: MinigamesView launch aho failed")
		return
	var aho_word := mv.get_aho_word()
	if aho_word.is_empty():
		mv.queue_free()
		_fail("WAVE-2: MinigamesView get_aho_word empty")
		return
	var coins_pre_aho := w2_store.get_coins()
	var seen_letters := {}
	for i in range(aho_word.length()):
		var ch := aho_word.substr(i, 1)
		if seen_letters.has(ch):
			continue
		seen_letters[ch] = true
		if not mv.try_aho_letter(ch):
			mv.queue_free()
			_fail("WAVE-2: MinigamesView try_aho_letter('%s') failed on %s" % [ch, aho_word])
			return
	if w2_store.get_coins() != coins_pre_aho + 10:
		mv.queue_free()
		_fail("WAVE-2: MinigamesView aho did not reward +10 coins")
		return

	if not mv.launch_game("p2048", w2_store):
		mv.queue_free()
		_fail("WAVE-2: MinigamesView launch p2048 failed")
		return
	var p2048_moved := mv.slide_2048("left")
	if not p2048_moved:
		p2048_moved = mv.slide_2048("right")
	if not p2048_moved:
		mv.queue_free()
		_fail("WAVE-2: MinigamesView slide_2048 failed")
		return

	if not mv.launch_game("simon", w2_store):
		mv.queue_free()
		_fail("WAVE-2: MinigamesView launch simon failed")
		return
	var simon_wheel := mv.find_child("SimonWheelControl", true, false) as MinigamesView._SimonWheelControl
	if simon_wheel == null:
		mv.queue_free()
		_fail("SIMON: _SimonWheelControl missing in MinigamesView")
		return
	mv.start_simon_for_test()
	mv.press_simon_pad_for_test(0)

	mv.stop_active_game()
	if mv.is_processing():
		mv.queue_free()
		_fail("WAVE-2: MinigamesView stop_active_game did not stop processing")
		return
	mv.queue_free()

	w2_store.update_simon_best(5)
	var w2_fsm := FamilySyncManager.new()
	add_child(w2_fsm)
	w2_fsm.setup(w2_store, w1_bank)
	var w2_remote := w2_fsm.build_remote_state()
	if not w2_remote.has("simonBest") or int(w2_remote.get("simonBest", 0)) != 5:
		w2_fsm.queue_free()
		_fail("WAVE-2: FamilySyncManager.build_remote_state missing simonBest=5")
		return
	w2_fsm.queue_free()
	if FileAccess.file_exists(w2_prog_path):
		DirAccess.remove_absolute(w2_abs_path)

	# ETAPA 1: Icon, ApiClient methods, ProgressStore child_name/pending_video_errors, PracticeController errors, ExploreController start_custom_lesson, AndroidPhotoPicker
	if not FileAccess.file_exists("res://assets/icon.png"):
		_fail("ETAPA1: missing res://assets/icon.png")
		return
	for api_m in ["send_explain", "sync_plans"]:
		if not ApiClient.has_method(api_m):
			_fail("ETAPA1: missing ApiClient method " + api_m)
			return

	var e1_prog_path := "user://smoke_etapa1_progress.json"
	var e1_abs_path := ProjectSettings.globalize_path(e1_prog_path)
	if FileAccess.file_exists(e1_prog_path):
		DirAccess.remove_absolute(e1_abs_path)
	var e1_store := ProgressStore.new(e1_prog_path)
	if e1_store.get_child_name() != "Maitê":
		_fail("ETAPA1: ProgressStore default child_name mismatch")
		return
	e1_store.set_child_name("Sofía")
	e1_store.set_pending_video_errors([
		{"subj": "mat", "subjNm": "Matemáticas", "tema": "mat", "q": "2+2", "expected": "4", "given": "5"},
	])
	var e1_reloaded := ProgressStore.new(e1_prog_path)
	if not e1_reloaded.load_progress() or e1_reloaded.get_child_name() != "Sofía" or e1_reloaded.get_pending_video_errors().size() != 1:
		_fail("ETAPA1: ProgressStore child_name/pending_video_errors persistence failed")
		return
	e1_reloaded.clear_pending_video_errors()
	if not e1_reloaded.get_pending_video_errors().is_empty():
		_fail("ETAPA1: ProgressStore clear_pending_video_errors failed")
		return

	var e1_pctrl := PracticeController.new()
	e1_pctrl.skip_audio_wait_for_tests = true
	add_child(e1_pctrl)
	e1_pctrl.setup(w1_bank, e1_reloaded)
	var e1_q: Array[Dictionary] = [
		{"id": "e1:1", "subject": "mat", "q": "¿2+2?", "a": "4", "opts": ["4", "5"]},
	]
	if not e1_pctrl.start_custom_queue(e1_q, "Matemáticas", false):
		e1_pctrl.queue_free()
		_fail("ETAPA1: PracticeController start_custom_queue failed")
		return
	if e1_pctrl.submit_answer("5"):
		e1_pctrl.queue_free()
		_fail("ETAPA1: PracticeController accepted wrong answer")
		return
	if e1_pctrl.get_last_session_errors().size() != 1 or e1_reloaded.get_pending_video_errors().size() != 1:
		e1_pctrl.queue_free()
		_fail("ETAPA1: PracticeController did not record/persist pending_video_errors")
		return
	e1_pctrl.queue_free()

	var e1_exp := ExploreController.new()
	e1_exp.skip_audio_wait_for_tests = true
	add_child(e1_exp)
	e1_exp.setup(e1_reloaded)
	var e1_lesson := {
		"title": "Repaso de errores",
		"summary": "Repaso de sumas",
		"scenes": [
			{"kind": "explain", "badge": "Repaso", "title": "Suma", "narration": "2 más 2 son 4.", "visual": {"icon": "🎬", "highlight": "2+2=4", "beats": []}},
		],
		"quiz": [
			{"q": "¿2+2?", "opts": ["4", "5"], "a": "4"},
		],
	}
	var e1_exp_done := []
	e1_exp.topic_completed.connect(func(tid: String, ok_cnt: int, tot: int, earned: int) -> void:
		e1_exp_done.append([tid, ok_cnt, tot, earned])
	)
	if not e1_exp.start_custom_lesson(e1_lesson, "Repaso de errores", "__explain__"):
		e1_exp.queue_free()
		_fail("ETAPA1: ExploreController.start_custom_lesson failed")
		return
	e1_exp.next_scene()
	if not e1_exp.is_in_quiz() or not e1_exp.submit_quiz_answer("4"):
		e1_exp.queue_free()
		_fail("ETAPA1: ExploreController custom lesson quiz failed")
		return
	if e1_exp_done.size() != 1 or e1_exp_done[0][0] != "__explain__" or int(e1_exp_done[0][3]) != 10 or e1_reloaded.is_intro_done("__explain__"):
		e1_exp.queue_free()
		_fail("ETAPA1: ExploreController __explain__ completion invalid: " + str(e1_exp_done))
		return
	e1_exp.queue_free()

	var picker := AndroidPhotoPicker.new()
	add_child(picker)
	await get_tree().process_frame
	var picked_paths: Array[Array] = []
	picker.photos_selected.connect(func(paths: Array[String]) -> void:
		picked_paths.append(paths.duplicate())
	)
	var test_paths: Array[String] = ["user://fake_a.jpg", "user://fake_b.png"]
	picker.open_with_paths_for_test(test_paths, false)
	if not picker.visible or picker.get_listed_count() != 2 or picker.get_item_buttons().size() != 2:
		picker.queue_free()
		_fail("ETAPA1: AndroidPhotoPicker open_with_paths_for_test failed")
		return
	picker.get_item_buttons()[0].pressed.emit()
	await get_tree().process_frame
	if picker.visible or picked_paths.size() != 1 or picked_paths[0] != ["user://fake_a.jpg"]:
		picker.queue_free()
		_fail("ETAPA1: AndroidPhotoPicker photos_selected emission mismatch: " + str(picked_paths))
		return
	picker.queue_free()

	if FileAccess.file_exists(e1_prog_path):
		DirAccess.remove_absolute(e1_abs_path)

	# ETAPA 2 (Profundidade Pedagógica): ExerciseGenerators, 5 formatos, adaptive dif, subjectStats, daily plan, Relámpago timer, layouts 1280x720 + 1600x720
	for gen_subj in ["mat", "ingles", "cast", "gal", "nat", "soc"]:
		for gen_lvl in [1, 2, 3]:
			var gen_items := ExerciseGenerators.generate_for_subject(gen_subj, 5, gen_lvl)
			if gen_items.size() != 5:
				_fail("ETAPA2_PED: generate_for_subject(%s, 5, %d) returned %d" % [gen_subj, gen_lvl, gen_items.size()])
				return
			for gi in range(gen_items.size()):
				var gitem := gen_items[gi]
				if str(gitem.get("id", "")) != "gen:%s:%d" % [gen_subj, gi] or str(gitem.get("source", "")) != "gen" or str(gitem.get("subject", "")) != gen_subj or int(gitem.get("dif", 0)) != gen_lvl:
					_fail("ETAPA2_PED: invalid generated item metadata: " + str(gitem))
					return
				if str(gitem.get("q", "")).is_empty() or str(gitem.get("a", "")).is_empty():
					_fail("ETAPA2_PED: empty q/a in generated item: " + str(gitem))
					return
				if str(gitem.get("tipo", "")) == "ordenar" and (not (gitem.get("words", []) is Array) or (gitem["words"] as Array).size() < 2):
					_fail("ETAPA2_PED: ordenar item missing words: " + str(gitem))
					return

	var filled_mat := w1_bank.fill_with_generated([], "mat", 6, 2)
	if filled_mat.size() != 6:
		_fail("ETAPA2_PED: fill_with_generated expected 6, got %d" % filled_mat.size())
		return
	var mc4_opts := w1_bank.get_choice_options({"id": "opt:1", "a": "Sol", "opts": ["Sol", "Luna", "Marte", "Venus"]}, 4)
	if mc4_opts.size() != 4 or not mc4_opts.has("Sol"):
		_fail("ETAPA2_PED: get_choice_options(4) failed: " + str(mc4_opts))
		return

	var saw_ordenar := false
	var saw_parejas := false
	var saw_papel := false
	for b_item in w1_bank.get_all_items():
		match str(b_item.get("tipo", "")):
			"ordenar":
				saw_ordenar = true
			"parejas":
				saw_parejas = true
			"papel":
				saw_papel = true
	if not saw_ordenar or not saw_parejas or not saw_papel:
		_fail("ETAPA2_PED: ExerciseBank missing new tipos (ordenar=%s parejas=%s papel=%s)" % [str(saw_ordenar), str(saw_parejas), str(saw_papel)])
		return

	var e2_prog_path := "user://smoke_etapa2_ped_progress.json"
	var e2_abs_path := ProjectSettings.globalize_path(e2_prog_path)
	if FileAccess.file_exists(e2_prog_path):
		DirAccess.remove_absolute(e2_abs_path)
	var e2_store := ProgressStore.new(e2_prog_path)
	if e2_store.get_cur_dif() != 1:
		_fail("ETAPA2_PED: default cur_dif != 1")
		return
	e2_store.update_adaptive_difficulty(true)
	e2_store.update_adaptive_difficulty(true)
	if e2_store.update_adaptive_difficulty(true) != 2:
		_fail("ETAPA2_PED: 3 right did not raise cur_dif to 2")
		return
	e2_store.update_adaptive_difficulty(true)
	e2_store.update_adaptive_difficulty(true)
	if e2_store.update_adaptive_difficulty(true) != 3:
		_fail("ETAPA2_PED: 6 right did not raise cur_dif to 3")
		return
	e2_store.update_adaptive_difficulty(false)
	if e2_store.update_adaptive_difficulty(false) != 2:
		_fail("ETAPA2_PED: 2 wrong did not lower cur_dif to 2")
		return
	e2_store.update_adaptive_difficulty(false)
	if e2_store.update_adaptive_difficulty(false) != 1:
		_fail("ETAPA2_PED: 4 wrong did not lower cur_dif to 1")
		return

	e2_store.record_subject_answer("mat", true)
	e2_store.record_subject_answer("mat", false)
	e2_store.increment_exam_daily_done("2026-12-27")
	e2_store.set_exam_plans([
		{
			"id": "p_later",
			"subject": "soc",
			"title": "Sociales",
			"date": "2099-12-20",
			"exercises": [{"q": "¿Plan lejano?", "a": "Si", "opts": ["Si", "No"]}],
		},
		{
			"id": "p_soon",
			"subject": "nat",
			"title": "Naturales",
			"date": "2099-10-05",
			"exercises": [
				{"q": "¿Raíz absorbe agua?", "a": "Si", "opts": ["Si", "No"]},
				{"q": "¿Planta necesita sol?", "a": "Si", "opts": ["Si", "No"]},
			],
		},
	])
	e2_store.record_result("plan:p_soon:1", false, t0)

	var e2_reloaded := ProgressStore.new(e2_prog_path)
	if not e2_reloaded.load_progress():
		_fail("ETAPA2_PED: ProgressStore load_progress failed")
		return
	var mat_st: Dictionary = e2_reloaded.get_subject_stats().get("mat", {})
	if int(mat_st.get("done", 0)) != 2 or int(mat_st.get("right", 0)) != 1 or e2_reloaded.get_exam_daily_done_today("2026-12-27") != 1:
		_fail("ETAPA2_PED: subject_stats or exam_daily_done persistence mismatch: " + str(mat_st))
		return

	var daily_plan := w1_bank.build_daily_exam_plan_queue(e2_reloaded, 8)
	var dp_items: Array = daily_plan.get("items", [])
	if str(daily_plan.get("closest_title", "")) != "Naturales" or dp_items.is_empty() or str((dp_items[0] as Dictionary).get("id", "")) != "plan:p_soon:1":
		_fail("ETAPA2_PED: build_daily_exam_plan_queue did not prioritize closest date + SRS error: " + str(daily_plan))
		return

	var e2_fsm := FamilySyncManager.new()
	add_child(e2_fsm)
	e2_fsm.setup(e2_reloaded, w1_bank)
	var e2_rem := e2_fsm.build_remote_state()
	for req_k in ["curDif", "difStreak", "subjectStats", "examDailyDone"]:
		if not e2_rem.has(req_k):
			e2_fsm.queue_free()
			_fail("ETAPA2_PED: build_remote_state missing " + req_k)
			return
	e2_fsm.apply_remote_pull({
		"updatedAt": 9999,
		"state": {
			"curDif": 3,
			"difStreak": 1,
			"subjectStats": {"ingles": {"done": 4, "right": 3}},
			"examDailyDone": {"2026-12-27": 5},
		},
	})
	if e2_reloaded.get_cur_dif() != 3 or int((e2_reloaded.get_subject_stats().get("ingles", {}) as Dictionary).get("done", 0)) != 4 or e2_reloaded.get_exam_daily_done_today("2026-12-27") != 5:
		e2_fsm.queue_free()
		_fail("ETAPA2_PED: apply_remote_pull merge failed")
		return
	e2_fsm.queue_free()

	# PracticeController with escri, ordenar, parejas, papel + daily_exam_session
	var e2_pctrl := PracticeController.new()
	e2_pctrl.skip_audio_wait_for_tests = true
	add_child(e2_pctrl)
	e2_pctrl.setup(w1_bank, e2_reloaded)
	var fmt_queue: Array[Dictionary] = [
		{"id": "f:escri", "subject": "mat", "q": "2+3=?", "a": "5", "opts": [], "tipo": "escri", "dif": 1},
		{"id": "f:ordenar", "subject": "cast", "q": "Ordena:", "words": ["El", "sol", "brilla"], "a": "El sol brilla", "opts": [], "tipo": "ordenar", "dif": 1},
		{"id": "f:parejas", "subject": "gal", "q": "Une:", "pares": [["Alto", "Baixo"], ["Día", "Noite"]], "a": "Alto-Día", "opts": [], "tipo": "parejas", "dif": 1},
		{"id": "f:papel", "subject": "nat", "q": "Dibuja una planta", "instrucao": "En tu cuaderno", "a": "Raíz, tallo y hojas", "opts": [], "tipo": "papel", "dif": 1},
	]
	var daily_before := e2_reloaded.get_exam_daily_done_today()
	if not e2_pctrl.start_daily_exam_session(fmt_queue, "Meta Test"):
		e2_pctrl.queue_free()
		_fail("ETAPA2_PED: start_daily_exam_session failed")
		return
	if not e2_pctrl.submit_answer("5") or not e2_pctrl.submit_answer("El sol brilla") or not e2_pctrl.submit_answer("Alto-Día") or not e2_pctrl.submit_answer("Raíz, tallo y hojas"):
		e2_pctrl.queue_free()
		_fail("ETAPA2_PED: 4 format answers failed in PracticeController")
		return
	if e2_reloaded.get_exam_daily_done_today() != daily_before + 4:
		e2_pctrl.queue_free()
		_fail("ETAPA2_PED: exam_daily_done did not increment 4 times")
		return
	e2_pctrl.queue_free()

	# Main layout & UI checks for 5 formats, Relámpago timer, and Repaso meta button at 1280x720 + 1600x720
	var e2_main := packed.instantiate() as Control
	if e2_main == null:
		_fail("ETAPA2_PED: Main.tscn instantiate failed")
		return
	add_child(e2_main)
	await get_tree().process_frame

	var format_samples: Array[Dictionary] = [
		{"id": "ui:mc4", "subject": "mat", "q": "¿2+2?", "a": "4", "opts": ["4", "3", "5", "6"], "tipo": "mc", "dif": 1},
		{"id": "ui:escri", "subject": "mat", "q": "Escribe 5:", "a": "5", "opts": [], "tipo": "escri", "dif": 1},
		{"id": "ui:ordenar", "subject": "cast", "q": "Ordena:", "words": ["El", "gato", "salta"], "a": "El gato salta", "opts": [], "tipo": "ordenar", "dif": 1},
		{"id": "ui:parejas", "subject": "gal", "q": "Une:", "pares": [["A", "1"], ["B", "2"]], "a": "A-B", "opts": [], "tipo": "parejas", "dif": 1},
		{"id": "ui:papel", "subject": "nat", "q": "En papel:", "instrucao": "Dibuja un árbol", "a": "Árbol", "opts": [], "tipo": "papel", "dif": 1},
	]
	for vp_size in [Vector2i(1280, 720), Vector2i(1600, 720)]:
		for sample_ex in format_samples:
			var one_q: Array[Dictionary] = [sample_ex]
			e2_main.practice_controller.start_custom_queue(one_q, "Formato", false)
			e2_main._skip_next_default_practice_start = true
			var layout_err := await _check_screen_layout(e2_main, 3, vp_size)
			if not layout_err.is_empty():
				e2_main.queue_free()
				_fail("ETAPA2_PED layout (%s): %s" % [str(sample_ex.get("tipo", "")), layout_err])
				return

	# Relámpago timer check
	var blitz_q: Array[Dictionary] = [format_samples[0], format_samples[1]]
	e2_main.practice_controller.start_custom_queue(blitz_q, "Relámpago", true)
	e2_main._skip_next_default_practice_start = true
	e2_main.navigate_to(3)
	await get_tree().process_frame
	if not e2_main.practice_progress_label.text.begins_with("⚡ 1/2 · ⏱ "):
		e2_main.queue_free()
		_fail("ETAPA2_PED: Relámpago progress label mismatch: " + e2_main.practice_progress_label.text)
		return

	# Wave1TabsUI Repaso daily plan button check
	e2_main.progress_store.set_exam_plans([
		{"id": "p_ui", "subject": "mat", "title": "Mates", "date": "2099-11-01", "exercises": [{"q": "¿1+1?", "a": "2", "opts": ["2", "3"]}]},
	])
	e2_main.navigate_to(8) # Screen.REPASO
	await get_tree().process_frame
	var daily_sig_seen := {"fired": false}
	e2_main.wave1_ui.daily_exam_plan_requested.connect(func() -> void: daily_sig_seen["fired"] = true)
	var daily_btn := e2_main.wave1_ui.find_child("DailyExamPlanButton", true, false) as Button
	if daily_btn == null or not daily_btn.text.begins_with("▶ Empezar meta de hoy"):
		e2_main.queue_free()
		_fail("ETAPA2_PED: DailyExamPlanButton missing in Repaso")
		return
	daily_btn.pressed.emit()
	await get_tree().process_frame
	if not bool(daily_sig_seen["fired"]) or e2_main.get_current_screen() != 3:
		e2_main.queue_free()
		_fail("ETAPA2_PED: DailyExamPlanButton did not start daily exam practice")
		return

	AudioManager.stop_voice()
	e2_main.navigate_to(0)
	e2_main.queue_free()
	await get_tree().process_frame

	if FileAccess.file_exists(e2_prog_path):
		DirAccess.remove_absolute(e2_abs_path)

	# ETAPA 3: Simon animal SFX, Shoes + Mural + totalEarned/totalSpent/board sync, Colorear 8 arts/4 modes/album, FreeChat evolved, parent_pin + ParentsWizardView (3 steps), 12-screen layout 1280x720 & 1600x720
	for simon_sfx in ["simon_cat", "simon_frog", "simon_butterfly", "simon_bee"]:
		if not AudioManager.play_sfx_wav(simon_sfx):
			_fail("ETAPA3: play_sfx_wav failed for " + simon_sfx)
			return
	var pad_sfx: Array[String] = []
	for p in MinigamesView.SIMON_PADS:
		pad_sfx.append(str(p.get("sfx", "")))
	if pad_sfx != ["simon_cat", "simon_frog", "simon_butterfly", "simon_bee"]:
		_fail("ETAPA3: MinigamesView.SIMON_PADS sfx mismatch: " + str(pad_sfx))
		return

	var mia_shoes_cnt := 0
	var gatuno_shoes_cnt := 0
	for it in ShopCatalog.get_all_items():
		if str(it.get("slot", "")) == "mia_shoes":
			mia_shoes_cnt += 1
		elif str(it.get("slot", "")) == "gatuno_shoes":
			gatuno_shoes_cnt += 1
	if mia_shoes_cnt != 6 or gatuno_shoes_cnt != 3:
		_fail("ETAPA3: ShopCatalog shoe counts mismatch (mia=%d gatuno=%d)" % [mia_shoes_cnt, gatuno_shoes_cnt])
		return

	var e3_prog_path := "user://smoke_etapa3_progress.json"
	var e3_abs_path := ProjectSettings.globalize_path(e3_prog_path)
	if FileAccess.file_exists(e3_prog_path):
		DirAccess.remove_absolute(e3_abs_path)
	var e3_store := ProgressStore.new(e3_prog_path)
	e3_store.add_rewards(0, 120)
	if not e3_store.buy_item("shoe_princesa_rosa", 35) or not e3_store.buy_item("pet_shoe_tenis", 35) or not e3_store.buy_item("selva1", 15):
		_fail("ETAPA3: failed buying shoes/sticker")
		return
	e3_store.set_worn_item("mia_shoes", "shoe_princesa_rosa")
	e3_store.set_worn_item("gatuno_shoes", "pet_shoe_tenis")
	e3_store.add_board_sticker("selva1", 25.0, 35.0)
	if e3_store.set_parent_pin("12"):
		_fail("ETAPA3: set_parent_pin accepted invalid 2-digit PIN")
		return
	if not e3_store.set_parent_pin("2468") or not e3_store.has_parent_pin():
		_fail("ETAPA3: set_parent_pin('2468') failed")
		return

	var e3_reloaded := ProgressStore.new(e3_prog_path)
	if not e3_reloaded.load_progress():
		_fail("ETAPA3: ProgressStore reload failed")
		return
	if e3_reloaded.get_total_earned() != 120 or e3_reloaded.get_total_spent() != 85 or e3_reloaded.get_sticker_board().size() != 1 or e3_reloaded.get_parent_pin() != "2468":
		_fail("ETAPA3: ProgressStore fields mismatch (earned=%d spent=%d board=%d pin=%s)" % [
			e3_reloaded.get_total_earned(), e3_reloaded.get_total_spent(), e3_reloaded.get_sticker_board().size(), e3_reloaded.get_parent_pin()
		])
		return

	var e3_fsm := FamilySyncManager.new()
	add_child(e3_fsm)
	e3_fsm.setup(e3_reloaded, w1_bank)
	var e3_rem := e3_fsm.build_remote_state()
	if int(e3_rem.get("totalEarned", -1)) != 120 or int(e3_rem.get("totalSpent", -1)) != 85 or not (e3_rem.get("board", []) is Array) or (e3_rem["board"] as Array).size() != 1:
		e3_fsm.queue_free()
		_fail("ETAPA3: build_remote_state missing totalEarned/totalSpent/board: " + str(e3_rem))
		return
	e3_fsm.apply_remote_pull({
		"updatedAt": 5000,
		"state": {
			"totalEarned": 200,
			"totalSpent": 95,
			"board": [{"id": "selva1", "x": 10.0, "y": 20.0}, {"id": "selva2", "x": 50.0, "y": 40.0}],
		},
	})
	if e3_reloaded.get_total_earned() != 200 or e3_reloaded.get_total_spent() != 95 or e3_reloaded.get_sticker_board().size() != 2:
		e3_fsm.queue_free()
		_fail("ETAPA3: apply_remote_pull merge failed for totalEarned/totalSpent/board")
		return
	e3_fsm.queue_free()

	# ColorearView: 8 drawings, 4 modes, album toggle
	var e3_cv := ColorearView.new()
	add_child(e3_cv)
	await get_tree().process_frame
	if e3_cv.get_art_defs().size() != 8 or e3_cv.get_modes().size() != 4:
		e3_cv.queue_free()
		_fail("ETAPA3: ColorearView expected 8 drawings & 4 modes")
		return
	e3_cv.open_colorear(w1_bank, e3_reloaded)
	e3_cv.set_mode("revelar")
	e3_cv.select_art("gato")
	for _pi in range(6):
		var cq := e3_cv.get_current_question()
		if not e3_cv.submit_answer(str(cq.get("a", ""))):
			e3_cv.queue_free()
			_fail("ETAPA3: ColorearView revelar failed on gato")
			return
	if not e3_reloaded.has_colored_art("gato"):
		e3_cv.queue_free()
		_fail("ETAPA3: ColorearView did not mark gato in album")
		return
	e3_cv.set_mode("descubrir")
	e3_cv.select_art("estrela")
	for _pi in range(6):
		var cq := e3_cv.get_current_question()
		if not e3_cv.submit_answer(str(cq.get("a", ""))):
			e3_cv.queue_free()
			_fail("ETAPA3: ColorearView descubrir failed on estrela")
			return
	if not e3_reloaded.has_colored_art("estrela"):
		e3_cv.queue_free()
		_fail("ETAPA3: ColorearView did not mark estrela in album")
		return
	e3_cv.set_mode("sombra")
	e3_cv.select_art("bolboreta")
	if not e3_cv.submit_answer("Mariposa") or not e3_reloaded.has_colored_art("bolboreta"):
		e3_cv.queue_free()
		_fail("ETAPA3: ColorearView sombra failed on bolboreta")
		return
	e3_cv.toggle_album()
	if not e3_cv.is_album_open():
		e3_cv.queue_free()
		_fail("ETAPA3: ColorearView toggle_album failed")
		return
	e3_cv.queue_free()

	# ParentsWizardView (3 steps with mock transports)
	var wiz := ParentsWizardView.new()
	add_child(wiz)
	await get_tree().process_frame
	e3_reloaded.set_family_code("FAM-WIZ1-TEST")
	wiz.setup(e3_reloaded, w1_bank)
	var wiz_calls := {"ocr": 0, "exam": 0, "sync": 0}
	wiz.ocr_transport = func(imgs: Array) -> Dictionary:
		wiz_calls["ocr"] = int(wiz_calls["ocr"]) + 1
		return {"ok": true, "status": 200, "text": "Texto OCR foto %d (%d img)" % [int(wiz_calls["ocr"]), imgs.size()], "error": ""}
	wiz.exam_transport = func(txt: String, topics: String, subj: String) -> Dictionary:
		wiz_calls["exam"] = int(wiz_calls["exam"]) + 1
		if txt.is_empty() or subj != "nat":
			return {"ok": false, "ejercicios": [], "error": "bad_args"}
		return {
			"ok": true,
			"status": 200,
			"ejercicios": [
				{"q": "¿Qué parte absorbe el agua? (%s)" % topics, "a": "La raíz", "opts": ["La raíz", "La flor"]},
				{"q": "¿Qué necesita la planta?", "a": "Luz solar", "opts": ["Luz solar", "Piedras"]},
			],
			"error": "",
		}
	wiz.sync_plans_transport = func(code: String, plans: Array) -> Dictionary:
		wiz_calls["sync"] = int(wiz_calls["sync"]) + 1
		return {"ok": code == "FAM-WIZ1-TEST" and not plans.is_empty(), "status": 200}

	wiz.open_wizard()
	if not wiz.visible or wiz.get_current_step() != 1:
		wiz.queue_free()
		_fail("ETAPA3: ParentsWizardView step 1 init failed")
		return
	wiz.set_step1_data("nat", "Plantas T3", "2099-05-15")
	wiz.go_to_step(2)
	await wiz.process_ocr_images(["data:image/jpeg;base64,AAA"])
	await wiz.process_ocr_images(["data:image/jpeg;base64,BBB"])
	if int(wiz_calls["ocr"]) != 2 or not wiz.get_ocr_text().contains("foto 1") or not wiz.get_ocr_text().contains("foto 2"):
		wiz.queue_free()
		_fail("ETAPA3: ParentsWizardView cumulative OCR failed: " + wiz.get_ocr_text())
		return
	wiz.set_step2_text(wiz.get_ocr_text(), "fotosíntesis")
	wiz.go_to_step(3)
	var gen_res: Dictionary = await wiz.generate_step3_exercises()
	if not bool(gen_res.get("ok", false)) or wiz.get_generated_exercises().size() != 2:
		wiz.queue_free()
		_fail("ETAPA3: ParentsWizardView step 3 generate failed: " + str(gen_res))
		return
	var bank_before_wiz := int(w1_bank.get_counts().get("exam", 0))
	var save_res: Dictionary = await wiz.confirm_and_save_plan()
	if not bool(save_res.get("ok", false)) or int(save_res.get("added", 0)) != 2 or not bool(save_res.get("synced", false)) or int(wiz_calls["sync"]) != 1 or int(w1_bank.get_counts().get("exam", 0)) != bank_before_wiz + 2 or e3_reloaded.get_exam_plans().is_empty():
		wiz.queue_free()
		_fail("ETAPA3: ParentsWizardView save/inject/sync failed: " + str(save_res))
		return
	wiz.queue_free()

	# Main integration: Shop Goal + Mural, FreeChat evolved, DiagOverlay PIN + Forgot PIN, all 12 screens layout
	var e3_main := packed.instantiate() as Control
	if e3_main == null:
		_fail("ETAPA3: Main.tscn instantiate failed")
		return
	add_child(e3_main)
	await get_tree().process_frame

	# Check FreeChat controls + child name propagation + history scroll at 1280x720 and 1600x720
	var prev_e3_name: String = e3_main.progress_store.get_child_name()
	e3_main.navigate_to(1) # Screen.CHAT
	await get_tree().process_frame
	e3_main.set_child_name_from_ui("Lucía")
	if e3_main.progress_store.get_child_name() != "Lucía" or e3_main.chat_controller.get_child_name() != "Lucía":
		e3_main.progress_store.set_child_name(prev_e3_name)
		e3_main.queue_free()
		_fail("ETAPA3: child_name did not propagate to ProgressStore/ChatSessionController")
		return
	e3_main.progress_store.set_child_name(prev_e3_name)
	e3_main.chat_controller.skip_audio_wait_for_tests = true
	e3_main.chat_controller.chat_transport = func(_t: String, _o: Dictionary) -> Dictionary:
		return {"ok": true, "status": 200, "text": "¡Hola Lucía! Qué bien.", "error": ""}
	e3_main.chat_controller.tts_transport = func(_t: String) -> Dictionary:
		return {"ok": true, "status": 200, "bytes": PackedByteArray(), "cached": false, "error": ""}
	e3_main.stt_bridge.submit_text_input("Hola Mía")
	await get_tree().create_timer(0.2).timeout
	var hist_vbox := e3_main.find_child("FreeChatHistoryVBox", true, false) as VBoxContainer
	if hist_vbox == null or hist_vbox.get_child_count() < 2:
		e3_main.queue_free()
		_fail("ETAPA3: FreeChatHistoryVBox did not record conversation messages")
		return
	for vp_size in [Vector2i(1280, 720), Vector2i(1600, 720)]:
		var fc_err := await _check_screen_layout(e3_main, 1, vp_size)
		if not fc_err.is_empty():
			e3_main.queue_free()
			_fail("ETAPA3 FreeChat layout: " + fc_err)
			return
		var fcard: Control = e3_main.free_chat_card
		var bmic: Control = e3_main.big_mic_button
		var edit_btn := e3_main.find_child("FreeChatEditNameButton", true, false) as Control
		var photo_btn := e3_main.find_child("FreeChatPhotoButton", true, false) as Control
		var hist_scroll := e3_main.find_child("FreeChatHistoryScroll", true, false) as Control
		if edit_btn == null or photo_btn == null or hist_scroll == null:
			e3_main.queue_free()
			_fail("ETAPA3: missing FreeChat evolved controls")
			return
		var frect: Rect2 = fcard.get_global_rect()
		for sub_c in [edit_btn, photo_btn, hist_scroll, bmic]:
			if not frect.encloses(sub_c.get_global_rect()):
				e3_main.queue_free()
				_fail("ETAPA3: %s overflows FreeChatCard at %s" % [sub_c.name, str(vp_size)])
				return

	# Check Shop Goal Bar + 5th tab Mural at 1280x720 and 1600x720
	e3_main.navigate_to(9) # Screen.SHOP
	await get_tree().process_frame
	if e3_main.wave1_ui.find_child("ShopGoalBarCard", true, false) == null or e3_main.wave1_ui.find_child("ShopTab_Mural", true, false) == null:
		e3_main.queue_free()
		_fail("ETAPA3: missing ShopGoalBarCard or ShopTab_Mural")
		return
	e3_main.wave1_ui.show_shop(e3_main.progress_store, "Mural")
	await get_tree().process_frame
	for vp_size in [Vector2i(1280, 720), Vector2i(1600, 720)]:
		var shop_err := await _check_screen_layout(e3_main, 9, vp_size)
		if not shop_err.is_empty():
			e3_main.queue_free()
			_fail("ETAPA3 Shop Mural layout: " + shop_err)
			return

	# Check Colorear layout with 8 drawings + 4 modes at 1280x720 and 1600x720
	for vp_size in [Vector2i(1280, 720), Vector2i(1600, 720)]:
		var col_err := await _check_screen_layout(e3_main, 10, vp_size)
		if not col_err.is_empty():
			e3_main.queue_free()
			_fail("ETAPA3 Colorear layout: " + col_err)
			return

	# Check DiagOverlay PIN lock + Esqueci o PIN + unlocked DiagPanel fits 1280x720
	var prev_e3_pin: String = e3_main.progress_store.get_parent_pin()
	e3_main.progress_store.set_parent_pin("4321")
	e3_main.navigate_to(0)
	e3_main.diag_button.pressed.emit()
	await get_tree().process_frame
	if e3_main.is_parents_unlocked():
		e3_main.progress_store.set_parent_pin(prev_e3_pin)
		e3_main.queue_free()
		_fail("ETAPA3: DiagOverlay with PIN started unlocked")
		return
	if e3_main.submit_parent_gate_answer("0000") or e3_main.is_parents_unlocked():
		e3_main.progress_store.set_parent_pin(prev_e3_pin)
		e3_main.queue_free()
		_fail("ETAPA3: DiagOverlay unlocked with wrong PIN")
		return
	if not e3_main.submit_parent_gate_answer("4321") or not e3_main.is_parents_unlocked():
		e3_main.progress_store.set_parent_pin(prev_e3_pin)
		e3_main.queue_free()
		_fail("ETAPA3: DiagOverlay failed to unlock with correct PIN")
		return
	await get_tree().process_frame
	var dp_rect: Rect2 = e3_main.diag_panel.get_global_rect()
	var root_r := e3_main.get_global_rect()
	if not root_r.encloses(dp_rect):
		e3_main.progress_store.set_parent_pin(prev_e3_pin)
		e3_main.queue_free()
		_fail("ETAPA3: unlocked DiagPanel (%s) overflows root (%s)" % [str(dp_rect), str(root_r)])
		return
	# Re-open and test "Esqueci o PIN" recovery with A x B
	e3_main.close_diag_button.pressed.emit()
	e3_main.diag_button.pressed.emit()
	await get_tree().process_frame
	e3_main.open_pin_recovery()
	var rec_ans := str(e3_main.get_parent_gate_answer())
	if not e3_main.submit_parent_gate_answer(rec_ans) or not e3_main.is_parents_unlocked():
		e3_main.progress_store.set_parent_pin(prev_e3_pin)
		e3_main.queue_free()
		_fail("ETAPA3: DiagOverlay Esqueci o PIN recovery failed")
		return
	e3_main.progress_store.set_parent_pin(prev_e3_pin)
	e3_main.close_diag_button.pressed.emit()

	# Check immediate pending_video_errors, end-of-session button, HomeExplainBanner at 1280x720, and circular Simon in Main
	var prev_e3_pve: Array = e3_main.progress_store.get_pending_video_errors()
	e3_main.progress_store.clear_pending_video_errors()
	e3_main.practice_controller.skip_audio_wait_for_tests = true
	e3_main.navigate_to(3) # Screen.PRACTICE
	await get_tree().process_frame
	var smk_q: Array[Dictionary] = [
		{"id": "smk_err:1", "subject": "mat", "q": "¿4+4?", "a": "8", "opts": ["8", "9"]},
		{"id": "smk_err:2", "subject": "mat", "q": "¿1+1?", "a": "2", "opts": ["2", "3"]},
	]
	e3_main.practice_controller.start_custom_queue(smk_q, "Matemáticas", false)
	if e3_main.practice_controller.submit_answer("9"):
		e3_main.progress_store.set_pending_video_errors(prev_e3_pve)
		e3_main.queue_free()
		_fail("EXPLAIN: PracticeController accepted wrong answer")
		return
	if e3_main.progress_store.get_pending_video_errors().size() != 1:
		e3_main.progress_store.set_pending_video_errors(prev_e3_pve)
		e3_main.queue_free()
		_fail("EXPLAIN: pending_video_errors was not saved immediately after wrong answer")
		return
	e3_main.practice_controller.submit_answer("2")
	await get_tree().process_frame
	if not e3_main.choice_card_1.text.contains("🎬 Ver vídeo de repaso"):
		e3_main.progress_store.set_pending_video_errors(prev_e3_pve)
		e3_main.queue_free()
		_fail("EXPLAIN: end-of-session button missing '🎬 Ver vídeo de repaso', got: " + e3_main.choice_card_1.text)
		return
	e3_main.navigate_to(0) # Screen.HOME
	await get_tree().create_timer(0.22).timeout
	if e3_main.home_explain_banner == null or not e3_main.home_explain_banner.visible:
		e3_main.progress_store.set_pending_video_errors(prev_e3_pve)
		e3_main.queue_free()
		_fail("EXPLAIN: HomeExplainBanner not visible on Screen.HOME with pending error")
		return
	var banner_err := await _check_screen_layout(e3_main, 0, Vector2i(1280, 720))
	if not banner_err.is_empty():
		e3_main.progress_store.set_pending_video_errors(prev_e3_pve)
		e3_main.queue_free()
		_fail("EXPLAIN HomeExplainBanner layout 1280x720: " + banner_err)
		return
	e3_main.progress_store.set_pending_video_errors(prev_e3_pve)

	e3_main.launch_minigame("simon")
	await get_tree().process_frame
	var main_simon_wheel := e3_main.minigames_view.find_child("SimonWheelControl", true, false) as MinigamesView._SimonWheelControl
	if main_simon_wheel == null:
		e3_main.queue_free()
		_fail("SIMON: Main MinigamesView missing _SimonWheelControl")
		return
	var simon_err := await _check_screen_layout(e3_main, 11, Vector2i(1280, 720))
	if not simon_err.is_empty():
		e3_main.queue_free()
		_fail("SIMON Main layout 1280x720: " + simon_err)
		return

	AudioManager.stop_voice()
	e3_main.navigate_to(0)
	e3_main.queue_free()
	await get_tree().process_frame

	if FileAccess.file_exists(e3_prog_path):
		DirAccess.remove_absolute(e3_abs_path)

	# EXPLORE-VIDEO: mat-mult video_id/quiz, mock video success -> Mini-Quiz, mock video error -> fallback scene 0
	var vid_cache_path := "user://videos/mat-mult.ogv"
	var vid_cache_abs := ProjectSettings.globalize_path(vid_cache_path)
	var vid_had_existing := FileAccess.file_exists(vid_cache_path)
	if vid_had_existing:
		DirAccess.remove_absolute(vid_cache_abs)

	var ev_ctrl := ExploreController.new()
	ev_ctrl.skip_audio_wait_for_tests = true
	add_child(ev_ctrl)
	if not ev_ctrl.load_topics():
		ev_ctrl.queue_free()
		_fail("EXPLORE-VIDEO: load_topics failed")
		return
	var mat_topic: Dictionary = {}
	for t in ev_ctrl.get_topics():
		if str(t.get("id", "")) == "mat-mult":
			mat_topic = t
			break
	var mat_quiz: Array = ((mat_topic.get("lesson", {}) as Dictionary).get("quiz", []) as Array)
	if str(mat_topic.get("video_id", "")) != "mat-mult" or mat_quiz.size() != 4:
		ev_ctrl.queue_free()
		_fail("EXPLORE-VIDEO: mat-mult video_id or quiz.size() mismatch")
		return

	var ev_events := {"loading": 0, "ready": "", "fallback": 0, "scene_idx": -1, "quiz_cnt": 0}
	ev_ctrl.video_loading.connect(func(_t: Dictionary) -> void: ev_events["loading"] = int(ev_events["loading"]) + 1)
	ev_ctrl.video_ready.connect(func(_t: Dictionary, p: String) -> void: ev_events["ready"] = p)
	ev_ctrl.video_fallback_to_scenes.connect(func(_t: Dictionary) -> void: ev_events["fallback"] = int(ev_events["fallback"]) + 1)
	ev_ctrl.scene_presented.connect(func(_s: Dictionary, idx: int, _tot: int) -> void: ev_events["scene_idx"] = idx)
	ev_ctrl.quiz_presented.connect(func(_q: Dictionary, _idx: int, _tot: int) -> void: ev_events["quiz_cnt"] = int(ev_events["quiz_cnt"]) + 1)

	ev_ctrl.video_downloader = func(_vid: String, dest: String) -> Dictionary:
		return {"ok": true, "status": 200, "path": dest, "error": ""}
	if not ev_ctrl.start_topic("mat-mult"):
		ev_ctrl.queue_free()
		_fail("EXPLORE-VIDEO: start_topic('mat-mult') failed on success test")
		return
	await get_tree().process_frame
	if int(ev_events["loading"]) != 1 or str(ev_events["ready"]) != vid_cache_path:
		ev_ctrl.queue_free()
		_fail("EXPLORE-VIDEO: expected video_loading & video_ready, got " + str(ev_events))
		return
	ev_ctrl.finish_video_to_quiz()
	if not ev_ctrl.is_in_quiz() or int(ev_events["quiz_cnt"]) != 1:
		ev_ctrl.queue_free()
		_fail("EXPLORE-VIDEO: finish_video_to_quiz did not enter Mini-Quiz")
		return

	ev_ctrl.video_downloader = func(_vid: String, _dest: String) -> Dictionary:
		return {"ok": false, "status": 404, "path": "", "error": "not_found"}
	if not ev_ctrl.start_topic("mat-mult"):
		ev_ctrl.queue_free()
		_fail("EXPLORE-VIDEO: start_topic('mat-mult') failed on fallback test")
		return
	await get_tree().process_frame
	if int(ev_events["fallback"]) != 1 or int(ev_events["scene_idx"]) != 0 or ev_ctrl.is_in_quiz():
		ev_ctrl.queue_free()
		_fail("EXPLORE-VIDEO: expected video_fallback_to_scenes & scene 0, got " + str(ev_events))
		return

	ev_ctrl.queue_free()
	if FileAccess.file_exists(vid_cache_path):
		DirAccess.remove_absolute(vid_cache_abs)

	# GOD-10: Real 3D clothes/accessories attached to Mia & Gatuno bones + 2D labels hidden + 12 screens 16:9 & 20:9
	var g10_main := packed.instantiate() as Control
	if g10_main == null:
		_fail("GOD-10: Main.tscn instantiate failed")
		return
	add_child(g10_main)
	await get_tree().process_frame

	var prev_g10_worn: Dictionary = g10_main.progress_store.get_worn_items()
	var combo_worn := {
		"mia_hat": "acc5",
		"mia_eyes": "acc2",
		"mia_dress": "dress_azul",
		"mia_shoes": "shoe_princesa_rosa",
		"mia_mouth": "acc12",
		"gatuno_outfit": "pet_principe",
		"gatuno_acc": "acc11",
		"gatuno_shoes": "pet_shoe_tenis",
	}
	for slot in combo_worn.keys():
		g10_main.progress_store.set_worn_item(str(slot), str(combo_worn[slot]))
	g10_main._refresh_wear_overlays()
	await get_tree().process_frame
	await get_tree().process_frame

	var mia_acc: Dictionary = g10_main.mia.get_active_3d_accessories()
	var gatuno_acc: Dictionary = g10_main.gatuno.get_active_3d_accessories()
	if mia_acc.size() != 5 or str(mia_acc.get("mia_hat", "")) != "acc5" or str(mia_acc.get("mia_eyes", "")) != "acc2" or str(mia_acc.get("mia_dress", "")) != "dress_azul" or str(mia_acc.get("mia_shoes", "")) != "shoe_princesa_rosa" or str(mia_acc.get("mia_mouth", "")) != "acc12":
		g10_main.queue_free()
		_fail("GOD-10: Mia get_active_3d_accessories mismatch: " + str(mia_acc))
		return
	if gatuno_acc.size() != 3 or str(gatuno_acc.get("gatuno_outfit", "")) != "pet_principe" or str(gatuno_acc.get("gatuno_acc", "")) != "acc11" or str(gatuno_acc.get("gatuno_shoes", "")) != "pet_shoe_tenis":
		g10_main.queue_free()
		_fail("GOD-10: Gatuno get_active_3d_accessories mismatch: " + str(gatuno_acc))
		return

	for lbl_name in ["WearMiaHat", "WearMiaEyes", "WearMiaMouth", "WearMiaDress", "WearMiaShoes"]:
		var lbl := g10_main.mia.get_node_or_null(lbl_name) as Label
		if lbl != null and lbl.visible:
			g10_main.queue_free()
			_fail("GOD-10: 2D fallback label still visible on Mia: " + lbl_name)
			return
	for lbl_name in ["WearGatunoOutfit", "WearGatunoAcc", "WearGatunoShoes"]:
		var lbl := g10_main.gatuno.get_node_or_null(lbl_name) as Label
		if lbl != null and lbl.visible:
			g10_main.queue_free()
			_fail("GOD-10: 2D fallback label still visible on Gatuno: " + lbl_name)
			return

	for vp_size in [Vector2i(1280, 720), Vector2i(1600, 720)]:
		for scr in [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11]:
			var g10_err := await _check_screen_layout(g10_main, scr, vp_size)
			if not g10_err.is_empty():
				g10_main.queue_free()
				_fail("GOD-10 layout: " + g10_err)
				return

	for slot in combo_worn.keys():
		g10_main.progress_store.set_worn_item(str(slot), "")
	g10_main._refresh_wear_overlays()
	await get_tree().process_frame
	await get_tree().process_frame

	if not g10_main.mia.get_active_3d_accessories().is_empty() or not g10_main.gatuno.get_active_3d_accessories().is_empty():
		g10_main.queue_free()
		_fail("GOD-10: accessories not cleared on unequip (mia=%s gatuno=%s)" % [
			str(g10_main.mia.get_active_3d_accessories()), str(g10_main.gatuno.get_active_3d_accessories())
		])
		return

	for slot in combo_worn.keys():
		g10_main.progress_store.set_worn_item(str(slot), str(prev_g10_worn.get(slot, "")))
	g10_main.queue_free()
	await get_tree().process_frame

	print("SMOKE GOD-04: PASS")
	get_tree().quit(0)
