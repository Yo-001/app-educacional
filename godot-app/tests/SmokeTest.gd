extends Node


func _ready() -> void:
	var failsafe := get_tree().create_timer(25.0)
	failsafe.timeout.connect(_on_timeout)
	call_deferred("_run_smoke")


func _on_timeout() -> void:
	push_error("SMOKE GOD-01: FAIL (timeout 25s)")
	get_tree().quit(1)


func _fail(reason: String) -> void:
	push_error("SMOKE GOD-01: FAIL - " + reason)
	get_tree().quit(1)


func _check_no_overlaps(main_inst: Control, target_size: Vector2i) -> String:
	var win := get_tree().root
	win.size = target_size
	await get_tree().process_frame
	await get_tree().process_frame

	var root_rect := main_inst.get_global_rect()
	if root_rect.size.x < float(target_size.x) - 2.0 or root_rect.size.y < float(target_size.y) - 2.0:
		return "viewport did not resize to %s (got %s)" % [str(target_size), str(root_rect.size)]

	var entries := [
		["TopHUD", main_inst.get_node_or_null("Center/SafeZone/SafeMargin/LayoutVBox/TopHUD") as Control],
		["MiaCharacter", main_inst.get_node_or_null("Center/SafeZone/SafeMargin/LayoutVBox/Stage/MiaCharacter") as Control],
		["GatunoCharacter", main_inst.get_node_or_null("Center/SafeZone/SafeMargin/LayoutVBox/Stage/GatunoCharacter") as Control],
		["ChoiceCard1", main_inst.get_node_or_null("Center/SafeZone/SafeMargin/LayoutVBox/Stage/ChoiceCards/ChoiceCard1") as Control],
		["ChoiceCard2", main_inst.get_node_or_null("Center/SafeZone/SafeMargin/LayoutVBox/Stage/ChoiceCards/ChoiceCard2") as Control],
		["BottomHUD", main_inst.get_node_or_null("Center/SafeZone/SafeMargin/LayoutVBox/BottomHUD") as Control],
	]

	var rects: Array[Rect2] = []
	var names: Array[String] = []
	for entry in entries:
		var node_name: String = entry[0]
		var ctrl: Control = entry[1]
		if ctrl == null:
			return "missing node %s" % node_name
		var r := ctrl.get_global_rect()
		if r.size.x <= 1.0 or r.size.y <= 1.0:
			return "degenerate rect for %s at %s: %s" % [node_name, str(target_size), str(r)]
		if not root_rect.encloses(r):
			return "%s (%s) outside root (%s) at %s" % [node_name, str(r), str(root_rect), str(target_size)]
		rects.append(r)
		names.append(node_name)

	for i in range(rects.size()):
		for j in range(i + 1, rects.size()):
			if rects[i].intersects(rects[j]):
				return "overlap at %s between %s %s and %s %s" % [
					str(target_size), names[i], str(rects[i]), names[j], str(rects[j])
				]
	return ""


func _run_smoke() -> void:
	# GOD-00: autoloads + AudioManager contract
	if not has_node("/root/ApiClient") or not has_node("/root/AudioManager"):
		_fail("GOD-00: missing autoloads")
		return
	for sig_name in ["voice_started", "voice_finished"]:
		if not AudioManager.has_signal(sig_name):
			_fail("GOD-00: missing AudioManager signal " + sig_name)
			return
	for m_name in ["play_local_fx", "play_mp3_bytes", "stop_voice", "is_speaking", "get_current_length", "play_sfx_wav", "get_voice_amplitude", "get_mouth_level"]:
		if not AudioManager.has_method(m_name):
			_fail("GOD-00: missing AudioManager method " + m_name)
			return

	# GOD-00 + GOD-01: load and instantiate Main.tscn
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

	# Verify GOD-01 nodes exist
	var required_paths := [
		"Background",
		"Center/SafeZone/SafeMargin/LayoutVBox/TopHUD/DiagButton",
		"Center/SafeZone/SafeMargin/LayoutVBox/TopHUD/StarsBar",
		"Center/SafeZone/SafeMargin/LayoutVBox/TopHUD/CoinsPill",
		"Center/SafeZone/SafeMargin/LayoutVBox/Stage/MiaCharacter",
		"Center/SafeZone/SafeMargin/LayoutVBox/Stage/GatunoCharacter",
		"Center/SafeZone/SafeMargin/LayoutVBox/Stage/ChoiceCards/ChoiceCard1",
		"Center/SafeZone/SafeMargin/LayoutVBox/Stage/ChoiceCards/ChoiceCard2",
		"Center/SafeZone/SafeMargin/LayoutVBox/BottomHUD/SubtitleBar",
		"Center/SafeZone/SafeMargin/LayoutVBox/BottomHUD/ControlsRow/EnergyBar",
		"Center/SafeZone/SafeMargin/LayoutVBox/BottomHUD/ControlsRow/MicButton",
		"DiagOverlay",
	]
	for p in required_paths:
		if main_inst.get_node_or_null(p) == null:
			main_inst.queue_free()
			_fail("GOD-01: missing node " + p)
			return

	# Verify state transitions on MiaCharacter & GatunoCharacter
	var mia := main_inst.get_node("Center/SafeZone/SafeMargin/LayoutVBox/Stage/MiaCharacter") as MiaCharacter
	var gatuno := main_inst.get_node("Center/SafeZone/SafeMargin/LayoutVBox/Stage/GatunoCharacter") as GatunoCharacter
	if mia == null or gatuno == null:
		main_inst.queue_free()
		_fail("GOD-01: MiaCharacter/GatunoCharacter script type mismatch")
		return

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

	# Verify layout at 1280x720 and 1600x720
	var err_16_9 := await _check_no_overlaps(main_inst, Vector2i(1280, 720))
	if not err_16_9.is_empty():
		main_inst.queue_free()
		_fail("GOD-01 layout 1280x720: " + err_16_9)
		return
	var err_20_9 := await _check_no_overlaps(main_inst, Vector2i(1600, 720))
	if not err_20_9.is_empty():
		main_inst.queue_free()
		_fail("GOD-01 layout 1600x720: " + err_20_9)
		return

	main_inst.queue_free()

	# Verify AudioManager SFX wav + amplitude/mouth safety under Dummy driver
	for sfx_name in ["btn_pop", "star_chime", "coin_bling", "meow_soft"]:
		if not AudioManager.play_sfx_wav(sfx_name):
			_fail("GOD-01: play_sfx_wav failed for " + sfx_name)
			return

	var amp_idle := AudioManager.get_voice_amplitude()
	var mouth_idle := AudioManager.get_mouth_level()
	if is_nan(amp_idle) or is_inf(amp_idle) or amp_idle < 0.0 or amp_idle > 1.0:
		_fail("GOD-01: invalid idle amplitude %f" % amp_idle)
		return
	if mouth_idle < 0 or mouth_idle > 3:
		_fail("GOD-01: invalid idle mouth_level %d" % mouth_idle)
		return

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

	print("SMOKE GOD-01: PASS")
	get_tree().quit(0)
