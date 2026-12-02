class_name VoiceOcclusion
extends AudioStreamPlayer3D

# --- PARAMÈTRES AUDIO SPATIALISÉ & VOIP SANS HACHAGE ---
const DIST_NORMAL := 12.5
const DIST_TRIAL_PUBLIC := 24.0
const DIST_WHISPER := 2.8

const CUTOFF_CLEAR := 20500.0      # Son clair (aucun obstacle)
const CUTOFF_OCCLUDED := 620.0     # Son étouffé derrière un mur/porte
const CUTOFF_LISTENING := 3500.0   # Écoute à la porte (étouffé mais intelligible)

const DB_NORMAL := 0.0
const DB_WHISPER := -6.0
const DB_OCCLUDED_PENALTY := -12.0
const DB_LISTENING_BOOST := 6.0

const VOIP_SAMPLE_RATE := 16000
const FRAME_SAMPLES := 320         # 20 ms par paquet à 16 kHz
const PREBUFFER_PACKETS := 4       # 80 ms de réserve anti-gigue avant démarrage de phrase
const MAX_JITTER_PACKETS := 10     # Plafond 200 ms avant compression douce de dérive
const MAX_PLC_FRAMES := 3          # 60 ms max de dissimulation de perte (PLC) avec décroissance douce
const RAMP_SAMPLES := 64           # 4 ms de fondu cosinus entrée/sortie

# Couche de collision des murs et portes (Layer 1 = Environnement)
@export_flags_3d_physics var occlusion_mask: int = 1
@export var update_interval: float = 0.2 # 5 Hz (léger pour le CPU)

# États synchronisés (via MultiplayerSynchronizer ou RPC)
@export var is_whispering: bool = false
@export var is_muted_ghost: bool = false # Vrai pour les fantômes la nuit

# État local du joueur qui écoute (mis à jour par le PlayerController local)
var listener_is_eavesdropping: bool = false

var _bus_name: String = ""
var current_acoustic_bus: String = "Voice_Outdoor"
var _low_pass_filter: AudioEffectLowPassFilter
var _timer: float = 0.0

var _target_cutoff: float = CUTOFF_CLEAR
var _target_db: float = DB_NORMAL

# --- TAMPON DE GIGUE ADAPTATIF VOIP ---
var _voip_gen: AudioStreamGenerator
var _voip_playback: AudioStreamGeneratorPlayback
var _jitter_queue: Array[PackedFloat32Array] = []
var _last_rx_seq: int = -1
var _is_primed: bool = false
var _was_silent: bool = true
var _spurt_end_received: bool = false
var _plc_count: int = 0
var _last_played_frame := PackedFloat32Array()
var _last_sample: float = 0.0
var _smoothed_voip_amp: float = 0.0
var _headless_sample_budget: float = 0.0

# Métriques observables pour tests & diagnostics
var diag_frames_played: int = 0
var diag_plc_frames: int = 0
var diag_underruns_mid_spurt: int = 0
var diag_last_frame_rms: float = 0.0
var diag_min_spurt_rms: float = 1.0

func _ready() -> void:
	attenuation_model = AudioStreamPlayer3D.ATTENUATION_LOGARITHMIC
	max_distance = DIST_NORMAL
	unit_size = 2.2
	_last_played_frame.resize(FRAME_SAMPLES)
	_last_played_frame.fill(0.0)

	_setup_dedicated_bus()
	_setup_voip_generator()

func _exit_tree() -> void:
	var bus_idx := AudioServer.get_bus_index(_bus_name)
	if bus_idx != -1:
		AudioServer.remove_bus(bus_idx)

func _setup_dedicated_bus() -> void:
	_bus_name = "Voice_" + str(get_instance_id())
	AudioServer.add_bus()
	var bus_idx := AudioServer.bus_count - 1
	AudioServer.set_bus_name(bus_idx, _bus_name)

	_low_pass_filter = AudioEffectLowPassFilter.new()
	_low_pass_filter.cutoff_hz = CUTOFF_CLEAR
	AudioServer.add_bus_effect(bus_idx, _low_pass_filter)

	bus = _bus_name
	_update_acoustic_zone_send()

func force_refresh_acoustics() -> void:
	_update_acoustic_zone_send()

func _update_acoustic_zone_send() -> void:
	if _bus_name.is_empty():
		return
	var bus_idx := AudioServer.get_bus_index(_bus_name)
	if bus_idx == -1:
		return
	var target_bus := "VoiceChat"
	if SanLutoAudio and is_inside_tree():
		target_bus = SanLutoAudio.get_voice_bus_for_position(global_position)
	elif SanLutoAudio:
		target_bus = "Voice_Outdoor"
	if AudioServer.get_bus_index(target_bus) == -1:
		target_bus = "VoiceChat" if AudioServer.get_bus_index("VoiceChat") != -1 else "Master"
	if current_acoustic_bus != target_bus or AudioServer.get_bus_send(bus_idx) != target_bus:
		current_acoustic_bus = target_bus
		AudioServer.set_bus_send(bus_idx, target_bus)

func _setup_voip_generator() -> void:
	_voip_gen = AudioStreamGenerator.new()
	_voip_gen.mix_rate = float(VOIP_SAMPLE_RATE)
	_voip_gen.buffer_length = 0.36
	stream = _voip_gen
	if AudioServer.get_driver_name() != "Dummy" and is_inside_tree():
		play()
		_voip_playback = get_stream_playback() as AudioStreamGeneratorPlayback

func reset_jitter_buffer() -> void:
	_jitter_queue.clear()
	_last_rx_seq = -1
	_is_primed = false
	_was_silent = true
	_spurt_end_received = false
	_plc_count = 0
	_last_sample = 0.0
	_smoothed_voip_amp = 0.0
	diag_frames_played = 0
	diag_plc_frames = 0
	diag_underruns_mid_spurt = 0
	diag_last_frame_rms = 0.0
	diag_min_spurt_rms = 1.0

func push_network_voice_packet(
	seq: int,
	pcm_s16: PackedByteArray,
	whisper: bool,
	muted_ghost: bool,
	spurt_end: bool = false
) -> void:
	is_whispering = whisper
	is_muted_ghost = muted_ghost
	if is_muted_ghost:
		reset_jitter_buffer()
		return

	var expected_bytes := FRAME_SAMPLES * 2
	if pcm_s16.size() != expected_bytes:
		return

	# Filtrage de paquets dupliqués ou désordonnés trop anciens (wrap 16 bits)
	if _last_rx_seq != -1:
		var seq_diff := (seq - _last_rx_seq) & 0xFFFF
		if seq_diff == 0 or seq_diff > 32768:
			return
	_last_rx_seq = seq

	var samples := PackedFloat32Array()
	samples.resize(FRAME_SAMPLES)
	for i in range(FRAME_SAMPLES):
		samples[i] = clampf(float(pcm_s16.decode_s16(i * 2)) / 32767.0, -1.0, 1.0)

	if _jitter_queue.size() >= MAX_JITTER_PACKETS:
		# Fusionner les 2 premières trames en 1 pour éviter de grandir sans fin tout en évitant un clic
		var f0: PackedFloat32Array = _jitter_queue.pop_front()
		var f1: PackedFloat32Array = _jitter_queue[0]
		_jitter_queue[0] = _crossfade_merge_frames(f0, f1)

	_jitter_queue.append(samples)
	if spurt_end:
		_spurt_end_received = true

	if not _is_primed and (_jitter_queue.size() >= PREBUFFER_PACKETS or _spurt_end_received):
		_is_primed = true
		_plc_count = 0

func _process(delta: float) -> void:
	_drain_jitter_buffer(delta)

func _physics_process(delta: float) -> void:
	if is_muted_ghost:
		volume_db = -80.0
		return

	if _low_pass_filter:
		_low_pass_filter.cutoff_hz = lerpf(_low_pass_filter.cutoff_hz, _target_cutoff, minf(1.0, delta * 10.0))
	volume_db = lerpf(volume_db, _target_db, minf(1.0, delta * 10.0))

	var is_trial := (GameStateMachine.current_phase == GameStateMachine.Phase.TRIAL)
	var desired_dist := DIST_WHISPER if is_whispering else (DIST_TRIAL_PUBLIC if is_trial else DIST_NORMAL)
	if max_distance != desired_dist:
		max_distance = desired_dist

	_timer += delta
	if _timer >= update_interval:
		_timer = 0.0
		_evaluate_occlusion()

func _drain_jitter_buffer(delta: float) -> void:
	if is_muted_ghost:
		_smoothed_voip_amp = move_toward(_smoothed_voip_amp, 0.0, delta * 14.0)
		return

	if _voip_playback == null and AudioServer.get_driver_name() != "Dummy" and is_inside_tree():
		if not playing:
			play()
		_voip_playback = get_stream_playback() as AudioStreamGeneratorPlayback

	if _voip_playback != null and is_instance_valid(_voip_playback):
		if not playing and _is_primed:
			play()
			_voip_playback = get_stream_playback() as AudioStreamGeneratorPlayback

		# Si la file a trop d'avance (> 160 ms), compresser 2 trames en douceur
		while _jitter_queue.size() > 8:
			var a: PackedFloat32Array = _jitter_queue.pop_front()
			var b: PackedFloat32Array = _jitter_queue[0]
			_jitter_queue[0] = _crossfade_merge_frames(a, b)

		var safety := 0
		while _voip_playback.get_frames_available() >= FRAME_SAMPLES and safety < 8:
			safety += 1
			if not _is_primed:
				# Garder seulement un léger silence si le tampon hardware est presque vide
				var cap := int(_voip_gen.buffer_length * float(VOIP_SAMPLE_RATE))
				if _voip_playback.get_frames_available() > cap - (FRAME_SAMPLES * 2):
					var silent_buf := PackedVector2Array()
					silent_buf.resize(FRAME_SAMPLES)
					silent_buf.fill(Vector2.ZERO)
					_voip_playback.push_buffer(silent_buf)
					_smoothed_voip_amp = move_toward(_smoothed_voip_amp, 0.0, 0.25)
				break

			var out_samples := _pop_next_render_frame()
			var stereo_buf := PackedVector2Array()
			stereo_buf.resize(FRAME_SAMPLES)
			for i in range(FRAME_SAMPLES):
				var s := out_samples[i]
				stereo_buf[i] = Vector2(s, s)
			_voip_playback.push_buffer(stereo_buf)
	else:
		# Fallback temporel déterministe en mode audio Dummy / tests headless
		_headless_sample_budget += delta * float(VOIP_SAMPLE_RATE)
		while _headless_sample_budget >= float(FRAME_SAMPLES):
			_headless_sample_budget -= float(FRAME_SAMPLES)
			if _is_primed:
				_pop_next_render_frame()
			else:
				_smoothed_voip_amp = move_toward(_smoothed_voip_amp, 0.0, 0.18)

func _pop_next_render_frame() -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(FRAME_SAMPLES)

	if not _jitter_queue.is_empty():
		var frame: PackedFloat32Array = _jitter_queue.pop_front()
		for i in range(FRAME_SAMPLES):
			out[i] = frame[i]

		if _was_silent:
			# Rampe cosinus 4 ms au démarrage pour éliminer tout clic initial
			for i in range(mini(RAMP_SAMPLES, FRAME_SAMPLES)):
				var t := float(i) / float(RAMP_SAMPLES)
				var gain := 0.5 - 0.5 * cos(t * PI)
				out[i] = lerpf(_last_sample, out[i], gain)
			_was_silent = false
		else:
			# Continuité douce de frontière sur 16 échantillons (1 ms) après une perte PLC
			if _plc_count > 0:
				for i in range(16):
					var w := float(i) / 16.0
					out[i] = lerpf(_last_sample, out[i], w)

		_plc_count = 0
		_last_played_frame = out.duplicate()
		_last_sample = out[FRAME_SAMPLES - 1]
	else:
		if _spurt_end_received or _plc_count >= MAX_PLC_FRAMES:
			if not _spurt_end_received and _plc_count >= MAX_PLC_FRAMES:
				diag_underruns_mid_spurt += 1
			# Fermeture douce de la prise de parole sans saut vers zéro
			out.fill(0.0)
			for i in range(mini(RAMP_SAMPLES, FRAME_SAMPLES)):
				var t := float(i) / float(RAMP_SAMPLES)
				var decay := 0.5 + 0.5 * cos(t * PI)
				out[i] = _last_sample * decay
			_is_primed = false
			_was_silent = true
			_spurt_end_received = false
			_plc_count = 0
			_last_sample = 0.0
		else:
			# Packet Loss Concealment (PLC) : prolonge la forme d'onde précédente avec décroissance douce
			_plc_count += 1
			diag_plc_frames += 1
			var atten := pow(0.76, float(_plc_count))
			for i in range(FRAME_SAMPLES):
				var sample_plc := _last_played_frame[i] * atten
				if i < 32:
					sample_plc = lerpf(_last_sample, sample_plc, float(i) / 32.0)
				out[i] = sample_plc
			_last_sample = out[FRAME_SAMPLES - 1]

	var sum_sq := 0.0
	for i in range(FRAME_SAMPLES):
		var v := out[i]
		sum_sq += v * v
	var rms := sqrt(sum_sq / float(FRAME_SAMPLES))
	diag_frames_played += 1
	diag_last_frame_rms = rms
	if _is_primed and not _was_silent and rms > 0.0001:
		diag_min_spurt_rms = minf(diag_min_spurt_rms, rms)

	var amp := clampf(rms * 3.8, 0.0, 1.0)
	_smoothed_voip_amp = lerpf(_smoothed_voip_amp, amp, 0.55)
	return out

func _crossfade_merge_frames(a: PackedFloat32Array, b: PackedFloat32Array) -> PackedFloat32Array:
	var merged := PackedFloat32Array()
	merged.resize(FRAME_SAMPLES)
	for i in range(FRAME_SAMPLES):
		var w := float(i) / float(FRAME_SAMPLES)
		merged[i] = lerpf(a[i], b[i], w)
	return merged

func _evaluate_occlusion() -> void:
	_update_acoustic_zone_send()
	var camera := get_viewport().get_camera_3d()
	if not camera:
		return

	var listener_pos := camera.global_position
	var speaker_pos := global_position

	if listener_pos.distance_to(speaker_pos) > max_distance:
		return

	var space_state := get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(listener_pos, speaker_pos, occlusion_mask)
	query.collide_with_areas = false

	var result := space_state.intersect_ray(query)
	var base_db := DB_WHISPER if is_whispering else DB_NORMAL

	if result.is_empty():
		_target_cutoff = CUTOFF_CLEAR
		_target_db = base_db
	else:
		if listener_is_eavesdropping:
			_target_cutoff = CUTOFF_LISTENING
			_target_db = base_db + DB_LISTENING_BOOST
		else:
			_target_cutoff = CUTOFF_OCCLUDED
			_target_db = base_db + DB_OCCLUDED_PENALTY

func get_voice_amplitude() -> float:
	if is_muted_ghost:
		return 0.0
	var amp := _smoothed_voip_amp
	if playing:
		var bus_idx := AudioServer.get_bus_index(_bus_name)
		if bus_idx != -1:
			var peak_l := AudioServer.get_bus_peak_volume_left_db(bus_idx, 0)
			var peak_r := AudioServer.get_bus_peak_volume_right_db(bus_idx, 0)
			var peak_db := maxf(peak_l, peak_r)
			if peak_db > -50.0:
				amp = maxf(amp, clampf(inverse_lerp(-42.0, -6.0, peak_db), 0.0, 1.0))
	return amp
