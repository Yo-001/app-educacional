class_name ChatSessionController
extends Node

enum TurnState { IDLE, LISTENING, BRIDGING_HTTP, MIA_SPEAKING, GATUNO_REACT, RESTING }
enum SessionMode { STORY, FREE_CHAT }

signal state_changed(new_state: TurnState)
signal subtitle_updated(text: String)
signal prompt_updated(title: String, prompt_text: String)
signal choices_updated(opt1_label: String, opt1_value: String, opt2_label: String, opt2_value: String)
signal energy_changed(energy: int, max_energy: int)
signal rewards_earned(stars_delta: int, coins_delta: int)
signal gatuno_reaction_requested(bubble_text: String)
signal high_five_requested(reason: String)
signal rest_requested(summary_text: String)

const ENERGY_MAX := 6
const BRIDGE_KEYS := ["chat_claro", "chat_idea", "chat_divertido", "chat_pensar", "chat_buena"]
const STALL_STAGE1_SEC := 5
const STALL_STAGE2_SEC := 11

const SOFT_CLOSE_DIRECTIVE := "Último turno de energía: cierra el cuento con cariño y propone descansar un poquito, sin cortar de golpe."
const FREE_CHAT_SOFT_CLOSE_DIRECTIVE := "Último turno de energía: despídete con cariño en 1-2 frases y propone descansar un poquito."
const CLOZE_DIRECTIVE := "Cuento guiado: 1 frase muy corta (máx 14 palabras) y termina con '¿X o Y?' (ej: ¿un oso o un gato?)."
const FREE_CHAT_DIRECTIVE := "Conversación libre por voz con Maitê: escucha lo que cuenta, responde con cariño en 1-2 frases cortas y haz una pregunta natural, sin forzar opciones A o B."
const STORY_PROMPT_TITLE := "📖 Creamos un cuento juntas"
const FREE_CHAT_PROMPT_TITLE := "💬 Conversación libre por voz"

var chat_transport: Callable
var tts_transport: Callable
var skip_audio_wait_for_tests: bool = false
var stt_bridge: SttBridge

var _session_mode: SessionMode = SessionMode.STORY
var _state: TurnState = TurnState.IDLE
var _turn_epoch: int = 0
var _energy: int = ENERGY_MAX
var _turns_completed: int = 0
var _bridge_idx: int = 0
var _stall_sec: int = 0
var _stall_stage: int = 0
var _history: Array[Dictionary] = []
var _child_name: String = "Maitê"
var _base_context: String = "Castillo mágico de Mía y Gatuno. Maitê (7 años) practica español."


func _set_state(new_state: TurnState) -> int:
	_turn_epoch += 1
	if _state != new_state:
		_state = new_state
		state_changed.emit(_state)
	return _turn_epoch


func get_state() -> TurnState:
	return _state


func set_session_mode(mode: SessionMode) -> void:
	_session_mode = mode


func get_session_mode() -> SessionMode:
	return _session_mode


func get_energy() -> int:
	return _energy


func set_child_name(nm: String) -> void:
	var clean := nm.strip_edges()
	_child_name = clean if not clean.is_empty() else "Maitê"
	_base_context = "Castillo mágico de Mía y Gatuno. %s (7 años) practica español." % _child_name


func get_child_name() -> String:
	return _child_name


func set_listening_state(active: bool) -> void:
	if active:
		if _state == TurnState.IDLE:
			_stall_sec = 0
			_stall_stage = 0
			_set_state(TurnState.LISTENING)
	else:
		if _state == TurnState.LISTENING:
			_set_state(TurnState.IDLE)


func build_buddy_context(base_ctx: String, cur_energy: int) -> String:
	var base := base_ctx.strip_edges()
	var directive := ""
	if _session_mode == SessionMode.FREE_CHAT:
		directive = FREE_CHAT_SOFT_CLOSE_DIRECTIVE if cur_energy <= 1 else FREE_CHAT_DIRECTIVE
	else:
		directive = SOFT_CLOSE_DIRECTIVE if cur_energy <= 1 else CLOZE_DIRECTIVE
	var rem := 195 - directive.length()
	if not base.is_empty() and rem > 4:
		return (base.substr(0, rem - 1) + " " + directive).substr(0, 195)
	return directive.substr(0, 195)


func _clean_opt_text(s: String) -> String:
	var trim_re := RegEx.create_from_string("^[¿¡\"'«\\s]+|[?!.\"'»\\s]+$")
	var space_re := RegEx.create_from_string("\\s+")
	var cleaned := s
	if trim_re != null:
		cleaned = trim_re.sub(cleaned, "", true)
	if space_re != null:
		cleaned = space_re.sub(cleaned, " ", true)
	return cleaned.strip_edges()


func extract_cloze_options(reply_text: String) -> Array[String]:
	var re := RegEx.create_from_string("(?i)¿([^?¿]{1,42}?)\\s+o\\s+([^?¿]{1,42}?)\\?")
	if re != null:
		var matches := re.search_all(reply_text)
		if matches.size() > 0:
			var last_match: RegExMatch = matches[matches.size() - 1]
			var o1 := _clean_opt_text(last_match.get_string(1))
			var o2 := _clean_opt_text(last_match.get_string(2))
			if not o1.is_empty() and not o2.is_empty() and o1.length() <= 40 and o2.length() <= 40:
				return [o1, o2]

	var low := reply_text.to_lower()
	if _contains_any(low, ["bosque", "árbol", "arbol", "flor", "planta"]):
		return ["Un árbol mágico", "Una flor brillante"]
	if _contains_any(low, ["estrella", "luna", "espacio", "cohete", "planeta"]):
		return ["La luna", "Una estrella"]
	if _contains_any(low, ["mar", "agua", "pez", "barco", "playa"]):
		return ["Un pez azul", "Un barco"]
	if _contains_any(low, ["número", "numero", "contar", "suma"]):
		return ["Contar juntas", "Otro acertijo"]
	return ["Un oso", "Un gato"]


func _contains_any(haystack: String, needles: Array[String]) -> bool:
	for n in needles:
		if haystack.contains(n):
			return true
	return false


func pick_emoji_for_opt(opt_text: String, idx: int) -> String:
	var t := opt_text.to_lower()
	if t.contains("oso"):
		return "🐻"
	if t.contains("gato") or t.contains("gatuno"):
		return "🐱"
	if t.contains("perro"):
		return "🐶"
	if t.contains("luna"):
		return "🌙"
	if t.contains("estrella"):
		return "⭐"
	if t.contains("sol"):
		return "☀️"
	if t.contains("árbol") or t.contains("arbol") or t.contains("bosque"):
		return "🌳"
	if t.contains("flor"):
		return "🌸"
	if t.contains("pez"):
		return "🐟"
	if t.contains("barco"):
		return "⛵"
	if t.contains("mapa"):
		return "🗺️"
	if t.contains("tesoro"):
		return "💎"
	if t.contains("castillo"):
		return "🏰"
	return "🌟" if idx == 0 else "🎈"


func split_into_tts_chunks(text: String) -> Array[String]:
	var clean := text.strip_edges()
	if clean.is_empty():
		return []
	if clean.length() <= 45:
		return [clean]

	var parts: Array[String] = []
	var re := RegEx.create_from_string("[^.!?]+[.!?]+")
	if re != null:
		var last_end := 0
		for m in re.search_all(clean):
			var seg := m.get_string().strip_edges()
			if not seg.is_empty():
				parts.append(seg)
			last_end = m.get_end()
		if last_end < clean.length():
			var tail_rem := clean.substr(last_end).strip_edges()
			if not tail_rem.is_empty():
				parts.append(tail_rem)

	if parts.size() <= 1:
		return [clean]
	if parts.size() == 2:
		return [parts[0], parts[1]]

	var head := " ".join(parts.slice(0, parts.size() - 1))
	var tail := parts[parts.size() - 1]
	return [head, tail]


func _fetch_tts_chunk(chunk_text: String) -> Variant:
	if tts_transport.is_valid():
		return await tts_transport.call(chunk_text)
	elif has_node("/root/ApiClient"):
		return await ApiClient.fetch_tts_mp3(chunk_text)
	return {}


func _play_tts_chunk_and_wait(tts_res: Variant, label: String, epoch: int) -> void:
	if tts_res is Dictionary and bool(tts_res.get("ok", false)):
		var bytes: PackedByteArray = tts_res.get("bytes", PackedByteArray())
		if bytes.size() > 64 and has_node("/root/AudioManager"):
			var played := AudioManager.play_mp3_bytes(bytes, label)
			if played and not skip_audio_wait_for_tests:
				while AudioManager.is_voice_busy():
					await AudioManager.voice_finished
					if epoch != _turn_epoch or not is_inside_tree():
						return
			elif skip_audio_wait_for_tests and AudioManager.is_voice_busy():
				AudioManager.stop_voice()
		elif has_node("/root/AudioManager") and AudioManager.is_bridge_playing():
			AudioManager.stop_voice()
	elif has_node("/root/AudioManager") and AudioManager.is_bridge_playing():
		AudioManager.stop_voice()


func send_turn(user_text: String) -> void:
	var clean_text := user_text.strip_edges()
	if clean_text.is_empty():
		return
	if _state == TurnState.BRIDGING_HTTP or _state == TurnState.RESTING or _state == TurnState.MIA_SPEAKING or _state == TurnState.GATUNO_REACT:
		return

	if stt_bridge != null:
		stt_bridge.set_echo_blocked(true)

	_stall_sec = 0
	_stall_stage = 0
	var epoch := _set_state(TurnState.BRIDGING_HTTP)

	var bridge_key: String = BRIDGE_KEYS[_bridge_idx % BRIDGE_KEYS.size()]
	_bridge_idx += 1
	if has_node("/root/AudioManager"):
		AudioManager.play_bridge_fx(bridge_key)
	subtitle_updated.emit("✨ Mía está pensando..." if _session_mode == SessionMode.FREE_CHAT else "✨ Mía está pensando el cuento...")

	var opts := {
		"name": _child_name,
		"context": build_buddy_context(_base_context, _energy),
		"mode": "",
		"messages": _history.duplicate(),
	}

	var chat_res: Variant = {}
	if chat_transport.is_valid():
		chat_res = await chat_transport.call(clean_text, opts)
	elif has_node("/root/ApiClient"):
		chat_res = await ApiClient.send_chat(clean_text, opts)

	if epoch != _turn_epoch or not is_inside_tree():
		return

	var ok := chat_res is Dictionary and bool(chat_res.get("ok", false))
	var reply_text := str(chat_res.get("text", "")).strip_edges() if chat_res is Dictionary else ""
	if not ok or reply_text.is_empty():
		if has_node("/root/AudioManager"):
			AudioManager.play_local_fx("animar_2")
		if _session_mode == SessionMode.STORY:
			subtitle_updated.emit("¡Uy! Me distraje un segundito. ¿Seguimos jugando?")
			choices_updated.emit("📖 Un cuento corto", "Cuéntame un cuento cortito", "🎲 Un juego rápido", "Juguemos a un juego rápido")
		else:
			subtitle_updated.emit("¡Uy! Me distraje un segundito. ¿Me lo cuentas otra vez?")
		_set_state(TurnState.IDLE)
		if stt_bridge != null:
			stt_bridge.set_echo_blocked(false, 400)
		return

	_history.append({"role": "user", "content": clean_text})
	_history.append({"role": "assistant", "content": reply_text})
	while _history.size() > 6:
		_history.remove_at(0)

	var opt1 := ""
	var opt2 := ""
	var label1 := ""
	var label2 := ""
	if _session_mode == SessionMode.STORY:
		var cloze_opts := extract_cloze_options(reply_text)
		opt1 = cloze_opts[0]
		opt2 = cloze_opts[1]
		label1 = "%s %s" % [pick_emoji_for_opt(opt1, 0), opt1]
		label2 = "%s %s" % [pick_emoji_for_opt(opt2, 1), opt2]

	epoch = _set_state(TurnState.MIA_SPEAKING)

	var chunks := split_into_tts_chunks(reply_text)
	if chunks.is_empty():
		chunks = [reply_text]
	if chunks.size() > 1 and not tts_transport.is_valid() and has_node("/root/ApiClient"):
		ApiClient.prefetch_tts(chunks[1])

	var first_tts: Variant = await _fetch_tts_chunk(chunks[0])
	if epoch != _turn_epoch or not is_inside_tree():
		return

	subtitle_updated.emit(reply_text)
	if _session_mode == SessionMode.STORY:
		prompt_updated.emit(STORY_PROMPT_TITLE, reply_text)
		choices_updated.emit(label1, opt1, label2, opt2)
	else:
		prompt_updated.emit(FREE_CHAT_PROMPT_TITLE, reply_text)

	await _play_tts_chunk_and_wait(first_tts, "tts:chat:0", epoch)
	if epoch != _turn_epoch or not is_inside_tree():
		return

	for i in range(1, chunks.size()):
		var next_tts: Variant = await _fetch_tts_chunk(chunks[i])
		if epoch != _turn_epoch or not is_inside_tree():
			return
		await _play_tts_chunk_and_wait(next_tts, "tts:chat:%d" % i, epoch)
		if epoch != _turn_epoch or not is_inside_tree():
			return

	if epoch != _turn_epoch or not is_inside_tree():
		return

	_energy = maxi(0, _energy - 1)
	_turns_completed += 1
	energy_changed.emit(_energy, ENERGY_MAX)
	rewards_earned.emit(1 if _turns_completed % 2 == 1 else 0, 10)

	epoch = _set_state(TurnState.GATUNO_REACT)
	if has_node("/root/AudioManager"):
		AudioManager.play_sfx_wav_if_quiet("meow_soft")
	gatuno_reaction_requested.emit("🐱 ¡Miau! ♥")

	if not skip_audio_wait_for_tests:
		await get_tree().create_timer(0.35).timeout
		if epoch != _turn_epoch or not is_inside_tree():
			return

	if _energy <= 0:
		_set_state(TurnState.RESTING)
		var rest_msg := "⚡ ¡Qué charla tan bonita! Mía y Gatuno están recargando energía." if _session_mode == SessionMode.FREE_CHAT else "⚡ ¡Qué aventura! Mía y Gatuno están recargando energía."
		rest_requested.emit(rest_msg)
	elif _session_mode == SessionMode.STORY and _turns_completed % 3 == 0:
		_set_state(TurnState.IDLE)
		if stt_bridge != null:
			stt_bridge.set_echo_blocked(false, 400)
		high_five_requested.emit("streak")
	else:
		_set_state(TurnState.IDLE)
		if stt_bridge != null:
			stt_bridge.set_echo_blocked(false, 400)


func advance_stall_second() -> void:
	if _session_mode != SessionMode.STORY:
		return
	if _state != TurnState.LISTENING and _state != TurnState.IDLE:
		return
	_stall_sec += 1
	if _stall_sec >= STALL_STAGE1_SEC and _stall_stage < 1:
		_stall_stage = 1
		if has_node("/root/AudioManager"):
			AudioManager.play_local_fx("animar_2")
		subtitle_updated.emit("💛 Tómate tu tiempo o elige una idea:")
		choices_updated.emit("🎲 Un juego rápido", "Un juego rápido", "📖 Un cuento corto", "Un cuento corto")
	elif _stall_sec >= STALL_STAGE2_SEC and _stall_stage < 2:
		_stall_stage = 2
		if has_node("/root/AudioManager"):
			AudioManager.play_local_fx("animar_2")
		subtitle_updated.emit("¡Aquí estoy contigo! Si quieres, elige una de estas ideas:")
		choices_updated.emit("📖 Cuéntame un cuento", "Cuéntame un cuento", "💡 Dame una adivinanza", "Dame una adivinanza")


func handle_stt_error(reason: String) -> void:
	_stall_sec = 0
	_stall_stage = 0
	if _state == TurnState.LISTENING:
		_set_state(TurnState.IDLE)
	if has_node("/root/AudioManager"):
		AudioManager.play_local_fx("animar_2")
	var low := reason.to_lower()
	if _session_mode == SessionMode.STORY:
		if low.contains("not-allowed") or low.contains("permission") or low.contains("denied"):
			subtitle_updated.emit("No pude usar el micrófono. ¡Toca una carta o escribe!")
		else:
			subtitle_updated.emit("No te escuché bien. ¡Toca una carta o inténtalo otra vez!")
		choices_updated.emit("📖 Un cuento corto", "Cuéntame un cuento", "🎲 Un juego rápido", "Un juego rápido")
	else:
		if low.contains("not-allowed") or low.contains("permission") or low.contains("denied"):
			subtitle_updated.emit("No pude usar el micrófono. ¡Toca el botón de escribir!")
		else:
			subtitle_updated.emit("No te escuché bien. ¡Toca el micrófono e inténtalo otra vez!")


func complete_high_five() -> void:
	if has_node("/root/AudioManager"):
		AudioManager.play_sfx_wav("clap_highfive")
		AudioManager.play_local_fx("acerto_1")
	rewards_earned.emit(1, 15)


func reset_session() -> void:
	_energy = ENERGY_MAX
	_turns_completed = 0
	_stall_sec = 0
	_stall_stage = 0
	_history.clear()
	if has_node("/root/AudioManager"):
		AudioManager.stop_voice()
	_set_state(TurnState.IDLE)
	if stt_bridge != null:
		stt_bridge.set_echo_blocked(false, 0)
	energy_changed.emit(_energy, ENERGY_MAX)
	if _session_mode == SessionMode.STORY:
		prompt_updated.emit(STORY_PROMPT_TITLE, "¿Qué encontramos en el castillo? Elige una opción o habla:")
		subtitle_updated.emit("¡Hola! Soy Mía. ¿Qué encontramos en el castillo?")
		choices_updated.emit("🗺️ Un mapa", "Un mapa", "⭐ Una estrella", "Una estrella")
	else:
		prompt_updated.emit(FREE_CHAT_PROMPT_TITLE, "Toca el micrófono y cuéntame lo que quieras.")
		subtitle_updated.emit("¡Hola %s! Toca el micrófono y cuéntame lo que quieras." % _child_name)
