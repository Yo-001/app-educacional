extends Node


func _ready() -> void:
	var failsafe := get_tree().create_timer(30.0)
	failsafe.timeout.connect(_on_timeout)
	call_deferred("_run_smoke")


func _on_timeout() -> void:
	push_error("SMOKE GOD-02: FAIL (timeout 30s)")
	get_tree().quit(1)


func _fail(reason: String) -> void:
	push_error("SMOKE GOD-02: FAIL - " + reason)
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
		["QuickActions", main_inst.get_node_or_null("Center/SafeZone/SafeMargin/LayoutVBox/BottomHUD/ControlsRow/QuickActions") as Control],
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
		if node_name != "QuickActions":
			rects.append(r)
			names.append(node_name)

	var qa := main_inst.get_node_or_null("Center/SafeZone/SafeMargin/LayoutVBox/BottomHUD/ControlsRow/QuickActions") as Control
	var mic := main_inst.get_node_or_null("Center/SafeZone/SafeMargin/LayoutVBox/BottomHUD/ControlsRow/MicButton") as Control
	var sub := main_inst.get_node_or_null("Center/SafeZone/SafeMargin/LayoutVBox/BottomHUD/ControlsRow/SubtitleBar") as Control
	var energy := main_inst.get_node_or_null("Center/SafeZone/SafeMargin/LayoutVBox/BottomHUD/ControlsRow/EnergyBar") as Control
	var row_ctrls := [energy, sub, mic, qa]
	for i in range(row_ctrls.size()):
		for j in range(i + 1, row_ctrls.size()):
			if row_ctrls[i].get_global_rect().intersects(row_ctrls[j].get_global_rect()):
				return "overlap in ControlsRow at %s" % str(target_size)

	for i in range(rects.size()):
		for j in range(i + 1, rects.size()):
			if rects[i].intersects(rects[j]):
				return "overlap at %s between %s %s and %s %s" % [
					str(target_size), names[i], str(rects[i]), names[j], str(rects[j])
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

	# GOD-00 + GOD-01 + GOD-02: load and instantiate Main.tscn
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
		"Center/SafeZone/SafeMargin/LayoutVBox/TopHUD/DiagButton",
		"Center/SafeZone/SafeMargin/LayoutVBox/TopHUD/StarsBar",
		"Center/SafeZone/SafeMargin/LayoutVBox/TopHUD/CoinsPill",
		"Center/SafeZone/SafeMargin/LayoutVBox/Stage/MiaCharacter",
		"Center/SafeZone/SafeMargin/LayoutVBox/Stage/GatunoCharacter",
		"Center/SafeZone/SafeMargin/LayoutVBox/Stage/GatunoBubble",
		"Center/SafeZone/SafeMargin/LayoutVBox/Stage/ChoiceCards/ChoiceCard1",
		"Center/SafeZone/SafeMargin/LayoutVBox/Stage/ChoiceCards/ChoiceCard2",
		"Center/SafeZone/SafeMargin/LayoutVBox/BottomHUD/ControlsRow/SubtitleBar",
		"Center/SafeZone/SafeMargin/LayoutVBox/BottomHUD/ControlsRow/EnergyBar",
		"Center/SafeZone/SafeMargin/LayoutVBox/BottomHUD/ControlsRow/MicButton",
		"Center/SafeZone/SafeMargin/LayoutVBox/BottomHUD/ControlsRow/QuickActions/HighFiveButton",
		"Center/SafeZone/SafeMargin/LayoutVBox/BottomHUD/ControlsRow/QuickActions/TypeButton",
		"DiagOverlay",
		"HighFiveOverlay",
		"RestOverlay",
		"TextInputOverlay",
	]
	for p in required_paths:
		if main_inst.get_node_or_null(p) == null:
			main_inst.queue_free()
			_fail("missing Main.tscn node " + p)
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
		_fail("layout 1280x720: " + err_16_9)
		return
	var mia_rect := mia.get_global_rect()
	var gatuno_rect := gatuno.get_global_rect()
	var mia_bottom := mia_rect.position.y + mia_rect.size.y
	var gatuno_bottom := gatuno_rect.position.y + gatuno_rect.size.y
	if mia_bottom < 590.0 or gatuno_bottom < 590.0:
		main_inst.queue_free()
		_fail("floor-grounding 1280x720: mia_bottom=%.1f gatuno_bottom=%.1f (< 590.0)" % [mia_bottom, gatuno_bottom])
		return
	if absf(mia_bottom - gatuno_bottom) > 6.0:
		main_inst.queue_free()
		_fail("floor-grounding 1280x720: mia_bottom=%.1f vs gatuno_bottom=%.1f (diff > 6.0)" % [mia_bottom, gatuno_bottom])
		return
	var err_20_9 := await _check_no_overlaps(main_inst, Vector2i(1600, 720))
	if not err_20_9.is_empty():
		main_inst.queue_free()
		_fail("layout 1600x720: " + err_20_9)
		return

	main_inst.queue_free()

	# Verify AudioManager SFX wav (GOD-01 + GOD-02 clap_highfive) + quiet gate
	for sfx_name in ["btn_pop", "star_chime", "coin_bling", "meow_soft", "clap_highfive"]:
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

	# GOD-02: ChatSessionController pure helpers + anti-stall + 6-block mock session
	var ctrl := ChatSessionController.new()
	ctrl.stt_bridge = stt
	ctrl.skip_audio_wait_for_tests = true
	add_child(ctrl)
	await get_tree().process_frame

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

	# Full 6-block mock session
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
	ctrl.gatuno_reaction_requested.connect(func(b: String) -> void: gatuno_bubbles.append(b))
	ctrl.high_five_requested.connect(func(r: String) -> void: high_fives.append(r))
	ctrl.rest_requested.connect(func(s: String) -> void: rests.append(s))
	ctrl.rewards_earned.connect(func(st: int, co: int) -> void: reward_events.append([st, co]))
	ctrl.state_changed.connect(func(st: ChatSessionController.TurnState) -> void: states_seen.append(int(st)))

	ctrl.chat_transport = func(text: String, _opts: Dictionary) -> Dictionary:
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

	print("SMOKE GOD-02: PASS")
	get_tree().quit(0)
