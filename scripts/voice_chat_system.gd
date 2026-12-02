extends Node

const DIST_NORMAL := 12.5
const DIST_TRIAL_PUBLIC := 24.0
const DIST_WHISPER := 3.0
const DIST_WHISPER_VISUAL_HINT := 6.0
const DIST_OCCLUDED_MUFFLED := 8.0
const DIST_EAVESDROP_NORMAL := 9.5
const DIST_EAVESDROP_WHISPER := 2.4

const VOIP_SAMPLE_RATE := 16000
const VOIP_FRAME_SAMPLES := 320     # 20 ms à 16 kHz (640 octets PCM S16)
const VAD_GATE_THRESHOLD := 0.0075
const VAD_HANGOVER_SEC := 0.30      # Maintien 300 ms pour ne jamais hacher les fins de mots
const PRE_ROLL_FRAMES := 2          # 40 ms de pré-roll avant le seuil d'attaque

enum MicMode {
	OPEN_MIC = 0,
	PUSH_TO_TALK = 1,
	MUTED = 2
}

# Notification reçue par le joueur local pour affichage dans le HUD
# mode: "normal" | "whisper" | "eavesdrop" | "muffled" | "hint" | "trial" | "ghost"
signal hud_voice_notification(entry: Dictionary)

# Signal interne destiné aux cerveaux des bots à portée physique
signal utterance_broadcast(payload: Dictionary)

# Pour afficher une petite icône fugace au-dessus du personnage qui parle
signal speaker_bubble_triggered(speaker_id: int, is_whisper: bool, duration: float)
signal speech_started(speaker_id: int, text: String, is_whisper: bool, duration: float)
signal local_voip_state_changed(is_transmitting: bool, level: float)

var _last_hint_timestamps: Dictionary = {} # Anti-spam des indices "X murmure..."
var active_speech_states: Dictionary = {}  # { speaker_id: { "text", "start_time", "end_time", "is_whisper" } }

# --- CAPTURE & TRANSPORT VOIP TEMPS RÉEL ---
var mic_mode: MicMode = MicMode.OPEN_MIC
var mic_loopback_test: bool = false
var mic_input_gain: float = 1.0

var _mic_bus_name: String = "MicCapture"
var _mic_bus_idx: int = -1
var _mic_capture: AudioEffectCapture
var _mic_player: AudioStreamPlayer
var _mic_ready: bool = false

var _resample_src_pos: float = 0.0
var _resample_accum: float = 0.0
var _resample_weight: float = 0.0
var _mono_ring: PackedFloat32Array = PackedFloat32Array()
var _mono_ring_count: int = 0
var _pre_roll_queue: Array[PackedByteArray] = []

var _tx_seq: int = 1
var _vad_hangover_left: float = 0.0
var _was_transmitting: bool = false
var _local_mic_rms: float = 0.0
var _loopback_voice_node: VoiceOcclusion

# Diagnostics observables pour tests réseau & audio
var diag_tx_voip_packets: int = 0
var diag_rx_voip_packets: int = 0

func _ready() -> void:
	_mono_ring.resize(VOIP_FRAME_SAMPLES * 4)
	_setup_live_microphone_capture()

func _exit_tree() -> void:
	if _mic_bus_idx != -1:
		var idx := AudioServer.get_bus_index(_mic_bus_name)
		if idx != -1:
			AudioServer.remove_bus(idx)
		_mic_bus_idx = -1

func _setup_live_microphone_capture() -> void:
	if AudioServer.get_driver_name() == "Dummy":
		return
	var is_headless := ("--headless" in OS.get_cmdline_args()) or DisplayServer.get_name() == "headless"
	if is_headless:
		return

	var existing_idx := AudioServer.get_bus_index(_mic_bus_name)
	if existing_idx != -1:
		AudioServer.remove_bus(existing_idx)

	AudioServer.add_bus()
	_mic_bus_idx = AudioServer.bus_count - 1
	AudioServer.set_bus_name(_mic_bus_idx, _mic_bus_name)
	AudioServer.set_bus_send(_mic_bus_idx, "Master")
	AudioServer.set_bus_mute(_mic_bus_idx, false) # Reste actif pour AudioEffectCapture ; silencieux via Amplify -80 dB

	_mic_capture = AudioEffectCapture.new()
	_mic_capture.buffer_length = 0.25
	AudioServer.add_bus_effect(_mic_bus_idx, _mic_capture, 0)

	var silence_amp := AudioEffectAmplify.new()
	silence_amp.volume_db = -80.0
	AudioServer.add_bus_effect(_mic_bus_idx, silence_amp, 1)

	_mic_player = AudioStreamPlayer.new()
	_mic_player.name = "LiveMicrophoneInput"
	_mic_player.bus = _mic_bus_name
	_mic_player.stream = AudioStreamMicrophone.new()
	add_child(_mic_player)
	_mic_player.play()
	_mic_ready = true

func set_mic_mode(mode: MicMode) -> void:
	mic_mode = mode
	if mic_mode == MicMode.MUTED and _was_transmitting:
		_send_silence_end_packet(false)

func set_mic_loopback_test(enabled: bool) -> void:
	mic_loopback_test = enabled
	if enabled and (not _loopback_voice_node or not is_instance_valid(_loopback_voice_node)):
		_loopback_voice_node = VoiceOcclusion.new()
		_loopback_voice_node.name = "MicLoopbackMonitor"
		_loopback_voice_node.attenuation_model = AudioStreamPlayer3D.ATTENUATION_DISABLED
		_loopback_voice_node.volume_db = 0.0
		add_child(_loopback_voice_node)
	elif not enabled and _loopback_voice_node and is_instance_valid(_loopback_voice_node):
		_loopback_voice_node.reset_jitter_buffer()

func _process(delta: float) -> void:
	if _mic_ready and _mic_capture:
		_capture_and_process_mic_frames(delta)

	if _loopback_voice_node and is_instance_valid(_loopback_voice_node):
		var cam := get_viewport().get_camera_3d()
		if cam:
			_loopback_voice_node.global_position = cam.global_position + (-cam.global_transform.basis.z * 0.6)
			_loopback_voice_node.force_refresh_acoustics()

func _capture_and_process_mic_frames(delta: float) -> void:
	if mic_mode == MicMode.MUTED:
		var avail_drop := _mic_capture.get_frames_available()
		if avail_drop > 0:
			_mic_capture.clear_buffer()
		_local_mic_rms = move_toward(_local_mic_rms, 0.0, delta * 12.0)
		local_voip_state_changed.emit(false, _local_mic_rms)
		return

	var avail := _mic_capture.get_frames_available()
	if avail <= 0:
		return
	var stereo_frames := _mic_capture.get_buffer(avail)
	if stereo_frames.is_empty():
		return

	var mix_rate := maxf(8000.0, AudioServer.get_mix_rate())
	var step := float(VOIP_SAMPLE_RATE) / mix_rate # <= 1.0 pour sous-échantillonnage anti-repliement

	for frame in stereo_frames:
		var mono := (frame.x + frame.y) * 0.5 * mic_input_gain
		mono = clampf(tanh(mono * 1.15), -1.0, 1.0)
		_resample_accum += mono
		_resample_weight += 1.0
		_resample_src_pos += step
		if _resample_src_pos >= 1.0:
			_resample_src_pos -= 1.0
			var avg := _resample_accum / maxf(1.0, _resample_weight)
			_resample_accum = 0.0
			_resample_weight = 0.0
			_push_resampled_sample(avg, delta)

func _push_resampled_sample(sample: float, _delta: float) -> void:
	if _mono_ring_count >= _mono_ring.size():
		_mono_ring.resize(_mono_ring.size() * 2)
	_mono_ring[_mono_ring_count] = sample
	_mono_ring_count += 1

	if _mono_ring_count < VOIP_FRAME_SAMPLES:
		return

	var pcm_bytes := PackedByteArray()
	pcm_bytes.resize(VOIP_FRAME_SAMPLES * 2)
	var sum_sq := 0.0
	for i in range(VOIP_FRAME_SAMPLES):
		var s := _mono_ring[i]
		sum_sq += s * s
		pcm_bytes.encode_s16(i * 2, clampi(int(round(s * 32767.0)), -32767, 32767))

	# Décaler le reste du tampon
	var remaining := _mono_ring_count - VOIP_FRAME_SAMPLES
	for k in range(remaining):
		_mono_ring[k] = _mono_ring[VOIP_FRAME_SAMPLES + k]
	_mono_ring_count = remaining

	var rms := sqrt(sum_sq / float(VOIP_FRAME_SAMPLES))
	_local_mic_rms = lerpf(_local_mic_rms, clampf(rms * 3.8, 0.0, 1.0), 0.5)

	var frame_dur := float(VOIP_FRAME_SAMPLES) / float(VOIP_SAMPLE_RATE)
	var is_whisper := Input.is_action_pressed("whisper")
	var should_tx := false

	if mic_mode == MicMode.PUSH_TO_TALK:
		should_tx = is_whisper
	elif mic_mode == MicMode.OPEN_MIC:
		if rms >= VAD_GATE_THRESHOLD:
			_vad_hangover_left = VAD_HANGOVER_SEC
		elif _vad_hangover_left > 0.0:
			_vad_hangover_left = maxf(0.0, _vad_hangover_left - frame_dur)
		should_tx = (_vad_hangover_left > 0.0)

	if should_tx:
		if not _was_transmitting:
			for pr in _pre_roll_queue:
				transmit_pcm_frame(pr, is_whisper, false)
			_pre_roll_queue.clear()
		_was_transmitting = true
		transmit_pcm_frame(pcm_bytes, is_whisper, false)
	else:
		if _was_transmitting:
			_was_transmitting = false
			transmit_pcm_frame(pcm_bytes, is_whisper, true)
		else:
			_pre_roll_queue.append(pcm_bytes)
			if _pre_roll_queue.size() > PRE_ROLL_FRAMES:
				_pre_roll_queue.pop_front()

	local_voip_state_changed.emit(_was_transmitting, _local_mic_rms)

func _send_silence_end_packet(is_whisper: bool) -> void:
	_was_transmitting = false
	var silent_pcm := PackedByteArray()
	silent_pcm.resize(VOIP_FRAME_SAMPLES * 2)
	silent_pcm.fill(0)
	transmit_pcm_frame(silent_pcm, is_whisper, true)

func transmit_pcm_frame(pcm_s16: PackedByteArray, is_whisper: bool = false, spurt_end: bool = false) -> void:
	if pcm_s16.size() != VOIP_FRAME_SAMPLES * 2:
		return

	var seq := _tx_seq
	_tx_seq = (_tx_seq + 1) & 0xFFFF
	diag_tx_voip_packets += 1

	if mic_loopback_test and _loopback_voice_node and is_instance_valid(_loopback_voice_node):
		_loopback_voice_node.push_network_voice_packet(seq, pcm_s16, is_whisper, false, spurt_end)

	if not multiplayer.has_multiplayer_peer():
		return
	if multiplayer.multiplayer_peer is OfflineMultiplayerPeer:
		return

	if multiplayer.is_server():
		_server_relay_voice_frame(1, seq, pcm_s16, is_whisper, spurt_end)
	else:
		_rpc_submit_voice_frame.rpc_id(1, seq, pcm_s16, is_whisper, spurt_end)

@rpc("any_peer", "call_remote", "unreliable_ordered", 2)
func _rpc_submit_voice_frame(seq: int, pcm_s16: PackedByteArray, is_whisper: bool, spurt_end: bool) -> void:
	if not multiplayer.is_server():
		return
	var sender := multiplayer.get_remote_sender_id()
	if sender <= 1 or not LanLobby.is_peer_authenticated(sender):
		return
	if pcm_s16.size() != VOIP_FRAME_SAMPLES * 2:
		return
	_server_relay_voice_frame(sender, seq, pcm_s16, is_whisper, spurt_end)

func _server_relay_voice_frame(sender_id: int, seq: int, pcm_s16: PackedByteArray, is_whisper: bool, spurt_end: bool) -> void:
	if not _can_actor_speak_now(sender_id):
		return
	var is_alive := true if not GameStateMachine.match_active else VeladorDirector.is_player_alive(sender_id)
	var muted_ghost := not is_alive and GameStateMachine.current_phase == GameStateMachine.Phase.NIGHT

	# L'hôte entend l'émetteur distant
	if sender_id != 1:
		_deliver_voice_frame_local(sender_id, seq, pcm_s16, is_whisper, muted_ghost, spurt_end)

	# Relais vers tous les pairs humains authentifiés sauf l'émetteur
	for raw_pid in multiplayer.get_peers():
		var target_pid := int(raw_pid)
		if target_pid == sender_id or not LanLobby.is_peer_authenticated(target_pid):
			continue
		_rpc_deliver_voice_frame.rpc_id(target_pid, sender_id, seq, pcm_s16, is_whisper, muted_ghost, spurt_end)

@rpc("authority", "call_remote", "unreliable_ordered", 2)
func _rpc_deliver_voice_frame(
	speaker_id: int,
	seq: int,
	pcm_s16: PackedByteArray,
	is_whisper: bool,
	muted_ghost: bool,
	spurt_end: bool
) -> void:
	_deliver_voice_frame_local(speaker_id, seq, pcm_s16, is_whisper, muted_ghost, spurt_end)

func _deliver_voice_frame_local(
	speaker_id: int,
	seq: int,
	pcm_s16: PackedByteArray,
	is_whisper: bool,
	muted_ghost: bool,
	spurt_end: bool
) -> void:
	diag_rx_voip_packets += 1
	var actor := _find_actor_node(speaker_id)
	if not actor:
		return
	var voice_occ := actor.get_node_or_null("VoiceOcclusion") as VoiceOcclusion
	if voice_occ and is_instance_valid(voice_occ):
		voice_occ.push_network_voice_packet(seq, pcm_s16, is_whisper, muted_ghost, spurt_end)

# --- CHAT TEXTUEL DIÉGÉTIQUE & BOTS ---

func _can_actor_speak_now(speaker_id: int) -> bool:
	var is_alive := true if not GameStateMachine.match_active else VeladorDirector.is_player_alive(speaker_id)
	if not is_alive:
		if VeladorDirector.has_used_ultima_vela(speaker_id):
			return false
		if GameStateMachine.current_phase == GameStateMachine.Phase.NIGHT:
			return false
	return true

func emit_speech(
	speaker_id: int,
	text: String,
	is_whisper: bool = false,
	meta: Dictionary = {}
) -> void:
	if not multiplayer.has_multiplayer_peer() or multiplayer.is_server():
		_server_process_speech(speaker_id, text, is_whisper, meta)
	else:
		_rpc_request_speech.rpc_id(1, speaker_id, text, is_whisper, meta)

@rpc("any_peer", "call_local", "reliable")
func _rpc_request_speech(speaker_id: int, text: String, is_whisper: bool, meta: Dictionary) -> void:
	if not multiplayer.is_server():
		return
	var sender := multiplayer.get_remote_sender_id()
	if sender != 0 and not LanLobby.is_peer_authenticated(sender):
		return
	var auth_speaker := speaker_id if sender == 0 else sender
	_server_process_speech(auth_speaker, text, is_whisper, meta)

func _server_process_speech(speaker_id: int, text: String, is_whisper: bool, meta: Dictionary) -> void:
	if text.strip_edges().is_empty():
		return
	if not _can_actor_speak_now(speaker_id):
		return

	var is_alive := true if not GameStateMachine.match_active else VeladorDirector.is_player_alive(speaker_id)
	var speaker_node := _find_actor_node(speaker_id)
	if not speaker_node:
		return

	var speaker_pos := speaker_node.global_position + Vector3(0, 1.55, 0)
	var speaker_name := VeladorDirector.get_villager_name(speaker_id)
	var speaker_color := VeladorDirector.get_villager_color(speaker_id)

	var payload := {
		"speaker_id": speaker_id,
		"speaker_name": speaker_name,
		"speaker_pos": speaker_pos,
		"text": text,
		"is_whisper": is_whisper,
		"is_ghost": not is_alive,
		"meta": meta
	}
	utterance_broadcast.emit(payload)

	_rpc_deliver_speech.rpc(
		speaker_id,
		speaker_name,
		speaker_color,
		speaker_pos,
		text,
		is_whisper,
		not is_alive
	)

@rpc("authority", "call_local", "reliable")
func _rpc_deliver_speech(
	speaker_id: int,
	speaker_name: String,
	speaker_color: Color,
	speaker_pos: Vector3,
	text: String,
	is_whisper: bool,
	is_ghost: bool
) -> void:
	var speech_dur := clampf(1.25 + float(text.length()) * 0.048, 1.4, 4.8)
	var now_sec := Time.get_ticks_msec() / 1000.0
	active_speech_states[speaker_id] = {
		"text": text,
		"start_time": now_sec,
		"end_time": now_sec + speech_dur,
		"is_whisper": is_whisper
	}
	speaker_bubble_triggered.emit(speaker_id, is_whisper, speech_dur)
	speech_started.emit(speaker_id, text, is_whisper, speech_dur)

	var local_player := get_tree().get_first_node_in_group("local_player") as Node3D
	if not local_player:
		return

	var local_id := str(local_player.name).to_int()
	if local_id == speaker_id:
		hud_voice_notification.emit({
			"speaker_id": speaker_id,
			"speaker_name": speaker_name + " (Vous)",
			"color": speaker_color,
			"text": text,
			"distance": 0.0,
			"mode": "whisper" if is_whisper else "normal"
		})
		return

	var listener_pos := local_player.global_position + Vector3(0, 1.55, 0)
	var cam := get_viewport().get_camera_3d()
	if cam and local_player.get("is_peeking"):
		listener_pos = cam.global_position

	var dist := listener_pos.distance_to(speaker_pos)
	var is_eavesdropping := false
	if local_player.has_method("is_currently_eavesdropping"):
		is_eavesdropping = bool(local_player.call("is_currently_eavesdropping"))

	var is_trial := (GameStateMachine.current_phase == GameStateMachine.Phase.TRIAL)
	var max_normal := DIST_TRIAL_PUBLIC if (is_trial and not is_whisper) else DIST_NORMAL

	if dist > maxf(max_normal, DIST_WHISPER_VISUAL_HINT):
		return

	var occluded := _is_line_occluded(local_player.get_world_3d(), listener_pos, speaker_pos)

	if is_whisper:
		if not occluded and dist <= DIST_WHISPER:
			hud_voice_notification.emit({
				"speaker_id": speaker_id,
				"speaker_name": speaker_name,
				"color": speaker_color,
				"text": text,
				"distance": dist,
				"mode": "whisper"
			})
		elif occluded and is_eavesdropping and dist <= DIST_EAVESDROP_WHISPER:
			hud_voice_notification.emit({
				"speaker_id": speaker_id,
				"speaker_name": speaker_name,
				"color": speaker_color,
				"text": text,
				"distance": dist,
				"mode": "eavesdrop"
			})
		elif not occluded and dist <= DIST_WHISPER_VISUAL_HINT:
			var now := Time.get_ticks_msec() / 1000.0
			if now - float(_last_hint_timestamps.get(speaker_id, 0.0)) >= 5.0:
				_last_hint_timestamps[speaker_id] = now
				hud_voice_notification.emit({
					"speaker_id": speaker_id,
					"speaker_name": speaker_name,
					"color": speaker_color,
					"text": "chuchote à voix basse un peu plus loin...",
					"distance": dist,
					"mode": "hint"
				})
		return

	if not occluded and dist <= max_normal:
		var mode_str := "ghost" if is_ghost else ("trial" if is_trial else "normal")
		hud_voice_notification.emit({
			"speaker_id": speaker_id,
			"speaker_name": speaker_name,
			"color": speaker_color,
			"text": text,
			"distance": dist,
			"mode": mode_str
		})
	elif occluded:
		if is_eavesdropping and dist <= DIST_EAVESDROP_NORMAL:
			hud_voice_notification.emit({
				"speaker_id": speaker_id,
				"speaker_name": speaker_name,
				"color": speaker_color,
				"text": text,
				"distance": dist,
				"mode": "eavesdrop"
			})
		elif dist <= DIST_OCCLUDED_MUFFLED:
			hud_voice_notification.emit({
				"speaker_id": speaker_id,
				"speaker_name": speaker_name,
				"color": speaker_color,
				"text": _muffle_text(text),
				"distance": dist,
				"mode": "muffled"
			})

func can_bot_hear(listener_pos: Vector3, world: World3D, payload: Dictionary) -> bool:
	var speaker_pos: Vector3 = payload["speaker_pos"]
	var is_whisper: bool = payload["is_whisper"]
	var dist := listener_pos.distance_to(speaker_pos)
	var is_trial := (GameStateMachine.current_phase == GameStateMachine.Phase.TRIAL)
	var max_dist := DIST_WHISPER if is_whisper else (DIST_TRIAL_PUBLIC if is_trial else DIST_NORMAL)
	if dist > max_dist:
		return false
	if is_trial and not is_whisper:
		return true
	return not _is_line_occluded(world, listener_pos, speaker_pos)

func _is_line_occluded(world: World3D, from_pos: Vector3, to_pos: Vector3) -> bool:
	if not world:
		return false
	var space := world.direct_space_state
	if not space:
		return false
	var query := PhysicsRayQueryParameters3D.create(from_pos, to_pos, 1)
	query.collide_with_areas = false
	var hit := space.intersect_ray(query)
	return not hit.is_empty()

func _muffle_text(text: String) -> String:
	var words := text.split(" ", false)
	var out: PackedStringArray = []
	for i in range(words.size()):
		if i % 3 == 1 and words[i].length() > 3:
			out.append(words[i])
		else:
			out.append("···")
	return " ".join(out)

func _find_actor_node(peer_id: int) -> Node3D:
	for node in get_tree().get_nodes_in_group("players"):
		if str(node.name).to_int() == peer_id and node is Node3D:
			return node as Node3D
	return null

func get_local_mic_amplitude() -> float:
	if _local_mic_rms > 0.005:
		return _local_mic_rms
	for bus_name in ["MicCapture", "Microphone", "Mic"]:
		var bus_idx := AudioServer.get_bus_index(bus_name)
		if bus_idx != -1:
			var peak_db := maxf(AudioServer.get_bus_peak_volume_left_db(bus_idx, 0), AudioServer.get_bus_peak_volume_right_db(bus_idx, 0))
			if peak_db > -50.0:
				return clampf(inverse_lerp(-42.0, -6.0, peak_db), 0.0, 1.0)
	return 0.0

func get_speaker_mouth_open(speaker_id: int, voice_occ: VoiceOcclusion = null, is_local_speaker: bool = false) -> Dictionary:
	var voip_amp := 0.0
	if voice_occ and is_instance_valid(voice_occ):
		voip_amp = maxf(voip_amp, voice_occ.get_voice_amplitude())
	if is_local_speaker:
		voip_amp = maxf(voip_amp, get_local_mic_amplitude())

	var text_open := 0.0
	var tilt_sign := 1.0 if int(Time.get_ticks_msec() / 210) % 2 == 0 else -1.0

	if active_speech_states.has(speaker_id):
		var st: Dictionary = active_speech_states[speaker_id]
		var now_sec := Time.get_ticks_msec() / 1000.0
		var start_t := float(st.get("start_time", 0.0))
		var end_t := float(st.get("end_time", 0.0))
		if now_sec <= end_t:
			var text := str(st.get("text", ""))
			var is_wh := bool(st.get("is_whisper", false))
			var elapsed := maxf(0.0, now_sec - start_t)
			var dur := maxf(0.4, end_t - start_t)
			var chars_per_sec := maxf(13.5, float(text.length()) / dur)
			var char_f := elapsed * chars_per_sec
			var char_idx := clampi(int(floor(char_f)), 0, maxi(0, text.length() - 1))
			var sub_phase := fmod(char_f, 1.0)
			var ch := text.substr(char_idx, 1).to_lower() if not text.is_empty() else "a"

			tilt_sign = 1.0 if int(elapsed * 5.2) % 2 == 0 else -1.0
			if ch in [" ", ",", ".", ";", ":", "!", "?", "·", "-", "'"]:
				text_open = 0.04
			else:
				var is_vowel := ch in ["a", "e", "é", "è", "ê", "i", "o", "u", "y", "à", "ù", "î", "ô"]
				var pulse := sin(sub_phase * PI)
				var base_amp := 0.96 if is_vowel else 0.72
				if is_wh:
					base_amp *= 0.46
				text_open = clampf(base_amp * (0.35 + 0.65 * pulse), 0.12, 1.0)
		else:
			active_speech_states.erase(speaker_id)

	var combined_open := maxf(voip_amp, text_open)
	return {"open": combined_open, "tilt_sign": tilt_sign}
