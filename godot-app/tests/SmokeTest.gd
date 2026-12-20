extends Node


func _ready() -> void:
	var failsafe := get_tree().create_timer(25.0)
	failsafe.timeout.connect(_on_timeout)
	call_deferred("_run_smoke")


func _on_timeout() -> void:
	push_error("SMOKE GOD-00: FAIL (timeout 25s)")
	get_tree().quit(1)


func _fail(reason: String) -> void:
	push_error("SMOKE GOD-00: FAIL - " + reason)
	get_tree().quit(1)


func _run_smoke() -> void:
	# Passo A: carrega e instancia res://scenes/Main.tscn
	var packed := load("res://scenes/Main.tscn") as PackedScene
	if packed == null:
		_fail("Passo A: Main.tscn load null")
		return
	var main_inst := packed.instantiate()
	if main_inst == null:
		_fail("Passo A: Main.tscn instantiate null")
		return
	main_inst.queue_free()

	# Passo B: check_health()
	var h: Dictionary = await ApiClient.check_health()
	if not (bool(h.get("ok", false)) and int(h.get("status", 0)) == 200):
		_fail("Passo B: check_health %s" % str(h))
		return

	# Passo C: play_local_fx("saudacao_maite")
	var fx_ok := AudioManager.play_local_fx("saudacao_maite")
	var fx_len := AudioManager.get_current_length()
	AudioManager.stop_voice()
	if not (fx_ok and fx_len > 0.5):
		_fail("Passo C: fx_ok=%s fx_len=%f" % [str(fx_ok), fx_len])
		return

	# Passo D: fetch_tts_mp3 + play_mp3_bytes + cache hit
	var phrase := "¡Hola! Soy Mía, la princesa."
	var tts: Dictionary = await ApiClient.fetch_tts_mp3(phrase)
	var tts_bytes: PackedByteArray = tts.get("bytes", PackedByteArray())
	if not (bool(tts.get("ok", false)) and int(tts.get("status", 0)) == 200 and tts_bytes.size() > 1000):
		_fail("Passo D1: ok=%s status=%s bytes=%d err=%s" % [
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
		_fail("Passo D2: play_ok=%s tts_len=%f" % [str(play_ok), tts_len])
		return

	var tts2: Dictionary = await ApiClient.fetch_tts_mp3(phrase)
	if not (bool(tts2.get("ok", false)) and bool(tts2.get("cached", false))):
		_fail("Passo D3: cache miss on 2nd call: %s" % str(tts2))
		return

	print("SMOKE GOD-00: PASS")
	get_tree().quit(0)
