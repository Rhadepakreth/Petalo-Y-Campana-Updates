extends Node

@export_group("Audio Global (2D)")
@export var sfx_campana_trial: AudioStream
@export var sfx_campana_night: AudioStream
@export var sfx_campana_dawn: AudioStream
@export var sfx_execution: AudioStream
@export var sfx_traspaso: AudioStream

@export_group("Audio Diégétique (3D / Outils)")
@export var sfx_medaillon: AudioStream
@export var sfx_astrolabe: AudioStream
@export var sfx_curandero_petals: AudioStream
@export var sfx_nahual_repelled: AudioStream
@export var sfx_night_kill: AudioStream
@export var sfx_charro_shot: AudioStream

const FOOTSTEP_SURF_CONFIG := {
	"dirt":   {"dir": "Dirt",   "prefix": "Steps_dirt-",   "count": 21, "max_dist": 11.0, "cutoff": 3100.0},
	"floor":  {"dir": "Floor",  "prefix": "Steps_floor-",  "count": 21, "max_dist": 12.5, "cutoff": 3400.0},
	"gravel": {"dir": "Gravel", "prefix": "Steps_gravel-", "count": 21, "max_dist": 12.5, "cutoff": 4200.0},
	"tiles":  {"dir": "Tiles",  "prefix": "Steps_tiles-",  "count": 22, "max_dist": 13.5, "cutoff": 4300.0},
	"water":  {"dir": "Water",  "prefix": "Steps_water-",  "count": 21, "max_dist": 13.0, "cutoff": 3800.0},
	"wood":   {"dir": "Wood",   "prefix": "Steps_wood-",   "count": 21, "max_dist": 13.0, "cutoff": 3200.0}
}

const MORPHOLOGY_PROFILE := {
	"heavy":       {"pitch_min": 0.84, "pitch_max": 0.92, "db":  1.5, "cutoff_mul": 0.78},
	"medium_boot": {"pitch_min": 0.97, "pitch_max": 1.05, "db":  0.0, "cutoff_mul": 1.00},
	"medium_soft": {"pitch_min": 1.06, "pitch_max": 1.14, "db": -2.0, "cutoff_mul": 0.86},
	"child_light": {"pitch_min": 1.24, "pitch_max": 1.35, "db": -3.8, "cutoff_mul": 1.12}
}

enum AcousticZone {
	OUTDOOR = 0,
	SMALL_ROOM_HOUSE = 1,
	SMALL_CHURCH = 2
}

const ACOUSTIC_BUS_SFX := {
	AcousticZone.OUTDOOR: "SFX_Outdoor",
	AcousticZone.SMALL_ROOM_HOUSE: "SFX_House",
	AcousticZone.SMALL_CHURCH: "SFX_Church"
}

const ACOUSTIC_BUS_VOICE := {
	AcousticZone.OUTDOOR: "Voice_Outdoor",
	AcousticZone.SMALL_ROOM_HOUSE: "Voice_House",
	AcousticZone.SMALL_CHURCH: "Voice_Church"
}

var _global_player: AudioStreamPlayer
var _footstep_banks: Dictionary = {} # { surface: Array[AudioStream] }
var _custom_sfx_cache: Dictionary = {} # { sfx_id: AudioStream ou null }
var _last_step_idx_by_peer: Dictionary = {}
var last_spatial_event_kind: String = ""
var last_spatial_acoustic_zone: int = AcousticZone.OUTDOOR
var spatial_door_events_played: int = 0
var spatial_footstep_events_played: int = 0

func _ready() -> void:
	_ensure_audio_buses()
	_load_footstep_banks()
	_global_player = AudioStreamPlayer.new()
	_global_player.bus = "SFX"
	add_child(_global_player)
	GameStateMachine.phase_changed.connect(_on_phase_changed)
	RoleActionsManager.medaillon_feedback.connect(_on_medaillon_feedback)
	RoleActionsManager.astrolabe_feedback.connect(_on_astrolabe_feedback)
	RoleActionsManager.curandero_ward_placed.connect(_on_curandero_ward_placed)
	RoleActionsManager.nahual_repelled.connect(_on_nahual_repelled)
	RoleActionsManager.player_killed_at_night.connect(_on_night_kill)
	RoleActionsManager.charro_fired.connect(_on_charro_fired)
	RoleActionsManager.traspaso_triggered.connect(_on_traspaso_triggered)
	call_deferred("_connect_trial_manager")

func _connect_trial_manager() -> void:
	var trial_mgr := get_tree().get_first_node_in_group("trial_manager") as TrialManager
	if trial_mgr:
		trial_mgr.execution_resolved.connect(_on_execution_resolved)
		trial_mgr.vote_updated.connect(_on_vote_petal_updated)
		trial_mgr.match_ended.connect(_on_match_ended)
	if VoiceChatSystem:
		VoiceChatSystem.hud_voice_notification.connect(_on_voice_notification)

func _on_vote_petal_updated(accused_id: int, count: int, _req: int, _lid: int, _lv: int) -> void:
	if accused_id != -1 and count > 0:
		_play_3d(null, Vector3(0, 1.4, 0), 640.0, 0.18, "noise", 16.0, -12.0, "vote_petal_drop")

func _on_voice_notification(entry: Dictionary) -> void:
	var mode := str(entry.get("mode", "normal"))
	if mode == "whisper":
		_play_global(null, 520.0, 0.14, "noise", -20.0, "voice_notif_whisper")
	elif mode in ["normal", "eavesdrop", "trial"]:
		_play_global(null, 392.0, 0.10, "chime", -22.0, "voice_notif_speech")

func _on_phase_changed(new_phase: GameStateMachine.Phase) -> void:
	match new_phase:
		GameStateMachine.Phase.TRIAL:
			_play_global(sfx_campana_trial, 196.0, 2.2, "bell", -4.0, "campana_trial")
		GameStateMachine.Phase.NIGHT:
			_play_global(sfx_campana_night, 130.8, 3.0, "bell", -2.0, "campana_night")
		GameStateMachine.Phase.DAY:
			_play_global(sfx_campana_dawn, 293.6, 1.8, "bell", -6.0, "campana_dawn")

func _on_execution_resolved(executed_id: int, _reason: String = "") -> void:
	if executed_id != -1:
		# Coup solennel de la Campana suivi du souffle d'extinction du cierge dans le copal
		_play_global(sfx_execution, 110.0, 2.8, "bell", 0.0, "campana_execution")
		var timer := get_tree().create_timer(0.28)
		timer.timeout.connect(func() -> void:
			_play_3d(null, Vector3(0, 1.5, 0), 260.0, 0.95, "noise", 24.0, -3.0, "execution_candle_snuff")
		)

func _on_match_ended(_winner_camp: String, _reason: String = "") -> void:
	_play_global(sfx_campana_dawn, 220.0, 3.5, "bell", -2.0, "campana_match_end")

func _on_medaillon_feedback(count: int) -> void:
	var freq := 440.0 if count == 0 else (311.0 if count == 1 else 233.0)
	var sfx_id := "medaillon_clear" if count == 0 else ("medaillon_one" if count == 1 else "medaillon_two")
	_play_global(sfx_medaillon, freq, 0.9, "chime", -8.0, sfx_id)

func _on_astrolabe_feedback(is_positive: bool, _target_a: int = -1, _target_b: int = -1) -> void:
	var freq := 587.0 if is_positive else 349.0
	_play_global(sfx_astrolabe, freq, 1.2, "chime", -8.0, "astrolabe_positive" if is_positive else "astrolabe_negative")

func _on_traspaso_triggered(_new_nahual_id: int) -> void:
	_play_global(sfx_traspaso, 110.0, 2.0, "bell", -4.0, "traspaso_nahual")

func _on_curandero_ward_placed(pos: Vector3) -> void:
	_play_3d(sfx_curandero_petals, pos, 520.0, 0.45, "noise", 10.0, -10.0, "curandero_petals")

func _on_nahual_repelled(pos: Vector3) -> void:
	_play_3d(sfx_nahual_repelled, pos, 180.0, 0.8, "noise", 25.0, -2.0, "nahual_repelled")

func _on_night_kill(_victim_id: int, pos: Vector3) -> void:
	_play_3d(sfx_night_kill, pos, 85.0, 0.7, "thud", 20.0, -3.0, "night_kill")

func _on_charro_fired(shooter_id: int, _target_id: int, _killed: bool) -> void:
	var pos := Vector3.ZERO
	for node in get_tree().get_nodes_in_group("players"):
		if str(node.name).to_int() == shooter_id:
			pos = node.global_position
			break
	_play_3d(sfx_charro_shot, pos, 140.0, 0.35, "shot", 60.0, 2.0, "charro_shot")

func load_custom_sfx_if_present(sfx_id: String) -> AudioStream:
	if sfx_id.is_empty():
		return null
	if _custom_sfx_cache.has(sfx_id):
		return _custom_sfx_cache[sfx_id] as AudioStream
	var resolved: AudioStream = null
	for ext in ["ogg", "wav", "mp3"]:
		var p := "res://assets/SFX/CUSTOM/%s.%s" % [sfx_id, ext]
		if ResourceLoader.exists(p):
			var st := load(p) as AudioStream
			if st:
				if st is AudioStreamOggVorbis:
					(st as AudioStreamOggVorbis).loop = false
				resolved = st
				break
	_custom_sfx_cache[sfx_id] = resolved
	return resolved

func _play_global(stream: AudioStream, freq: float, duration: float, kind: String, vol_db: float, sfx_id: String = "") -> void:
	var custom := load_custom_sfx_if_present(sfx_id)
	var chosen := custom if custom else stream
	_global_player.volume_db = vol_db
	if chosen:
		_global_player.stream = chosen
		_global_player.play()
	else:
		_play_procedural(_global_player, freq, duration, kind)

func classify_acoustic_zone(pos: Vector3) -> int:
	# 1. Église paroissiale de départ (SanLutoChurchLobby en (0, 0, -95.0))
	if absf(pos.x) <= 8.85 and pos.z >= -107.2 and pos.z <= -83.2 and pos.y >= -0.4 and pos.y <= 9.2:
		return AcousticZone.SMALL_CHURCH

	# 2. Intérieur de l'une des 14 maisons coloniales (petite pièce adobe & bois)
	for lot in SanLutoBootstrap.VILLAGE_LOTS:
		var lot_pos: Vector3 = lot["pos"] as Vector3
		var dx := pos.x - lot_pos.x
		var dz := pos.z - lot_pos.z
		if absf(dx) > 5.0 or absf(dz) > 5.0:
			continue
		var yaw_rad := deg_to_rad(float(lot["yaw"]))
		var c := cos(-yaw_rad)
		var s := sin(-yaw_rad)
		var lx := dx * c + dz * s
		var lz := -dx * s + dz * c
		if absf(lx) <= 2.90 and lz >= -3.60 and lz <= 3.55 and pos.y >= 0.05 and pos.y <= 3.60:
			return AcousticZone.SMALL_ROOM_HOUSE

	return AcousticZone.OUTDOOR

func get_sfx_bus_for_position(pos: Vector3) -> String:
	var zone := classify_acoustic_zone(pos)
	last_spatial_acoustic_zone = zone
	return str(ACOUSTIC_BUS_SFX.get(zone, "SFX"))

func get_voice_bus_for_position(pos: Vector3) -> String:
	var zone := classify_acoustic_zone(pos)
	return str(ACOUSTIC_BUS_VOICE.get(zone, "VoiceChat"))

func _ensure_audio_buses() -> void:
	for bus_name in ["VoiceChat", "SFX"]:
		if AudioServer.get_bus_index(bus_name) == -1:
			AudioServer.add_bus()
			var idx := AudioServer.bus_count - 1
			AudioServer.set_bus_name(idx, bus_name)
			AudioServer.set_bus_send(idx, "Master")

	# Sous-bus SFX environnementaux -> routés vers "SFX" (pilotés par le curseur Effets [M])
	_ensure_acoustic_subbus("SFX_Outdoor", "SFX", 0.30, 0.86, 0.45, 0.25, 10.0, 0.08, 0.04, 0.98, 0.0, 0.0, 0.0)
	_ensure_acoustic_subbus("SFX_House",   "SFX", 0.22, 0.68, 0.60, 0.12,  7.0, 0.22, 0.28, 0.89, 1.8, 0.0, -1.5)
	_ensure_acoustic_subbus("SFX_Church",  "SFX", 0.66, 0.28, 0.92, 0.16, 25.0, 0.38, 0.42, 0.84, 1.5, 1.0, -2.0)

	# Sous-bus Chat Vocal spatialisé -> routés vers "VoiceChat" (pilotés par le curseur Voix [M])
	_ensure_acoustic_subbus("Voice_Outdoor", "VoiceChat", 0.30, 0.85, 0.45, 0.22, 10.0, 0.08, 0.04, 0.98, 0.0, 0.0, 0.0)
	_ensure_acoustic_subbus("Voice_House",   "VoiceChat", 0.23, 0.66, 0.62, 0.14,  8.0, 0.20, 0.27, 0.90, 1.4, 0.4, -1.2)
	_ensure_acoustic_subbus("Voice_Church",  "VoiceChat", 0.66, 0.28, 0.92, 0.18, 26.0, 0.36, 0.40, 0.85, 1.4, 1.2, -1.6)

func _ensure_acoustic_subbus(
	bus_name: String,
	send_target: String,
	room_size: float,
	damping: float,
	spread: float,
	hipass: float,
	predelay_ms: float,
	predelay_fb: float,
	wet: float,
	dry: float,
	eq_low_db: float,
	eq_mid_db: float,
	eq_high_db: float
) -> void:
	var idx := AudioServer.get_bus_index(bus_name)
	if idx == -1:
		AudioServer.add_bus()
		idx = AudioServer.bus_count - 1
		AudioServer.set_bus_name(idx, bus_name)
	AudioServer.set_bus_send(idx, send_target)
	if AudioServer.get_bus_effect_count(idx) > 0:
		return

	if absf(eq_low_db) > 0.01 or absf(eq_mid_db) > 0.01 or absf(eq_high_db) > 0.01:
		var eq := AudioEffectEQ6.new()
		eq.set_band_gain_db(2, eq_low_db)  # 320 Hz chaleur pièce/église
		eq.set_band_gain_db(3, eq_mid_db)  # 1000 Hz présence pierre
		eq.set_band_gain_db(5, eq_high_db) # 10000 Hz absorption mur/stuc
		AudioServer.add_bus_effect(idx, eq)

	var rev := AudioEffectReverb.new()
	rev.room_size = room_size
	rev.damping = damping
	rev.spread = spread
	rev.hipass = hipass
	rev.predelay_msec = predelay_ms
	rev.predelay_feedback = predelay_fb
	rev.wet = wet
	rev.dry = dry
	AudioServer.add_bus_effect(idx, rev)

func set_bus_linear_volume(bus_name: String, linear_val: float) -> void:
	var idx := AudioServer.get_bus_index(bus_name)
	if idx != -1:
		AudioServer.set_bus_volume_db(idx, linear_to_db(clampf(linear_val, 0.0001, 1.5)))
		AudioServer.set_bus_mute(idx, linear_val <= 0.001)

func play_door_event_3d(pos: Vector3, action: String) -> void:
	# Feedback acoustique spatialisé des portes : audible depuis la maison voisine, la rue ou derrière le Judas !
	var cam := get_viewport().get_camera_3d()
	if cam and cam.global_position.distance_to(pos) > 24.0:
		return
	spatial_door_events_played += 1
	match action:
		"open":
			last_spatial_event_kind = "door_creak_open"
			_play_occluded_3d(pos, 360.0, 0.50, "door_creak_open", 20.0, -3.0)
		"close":
			last_spatial_event_kind = "door_close"
			_play_occluded_3d(pos, 118.0, 0.34, "door_close", 18.0, -3.5)
		"lock":
			last_spatial_event_kind = "door_lock_clunk"
			_play_occluded_3d(pos, 76.0, 0.40, "door_lock_clunk", 22.0, -1.5)
		"locked_rattle":
			last_spatial_event_kind = "door_locked_rattle"
			_play_occluded_3d(pos, 240.0, 0.25, "door_locked_rattle", 15.0, -4.5)

func _load_footstep_banks() -> void:
	_footstep_banks.clear()
	for surf in FOOTSTEP_SURF_CONFIG.keys():
		var cfg: Dictionary = FOOTSTEP_SURF_CONFIG[surf]
		var arr: Array[AudioStream] = []
		var base := "res://assets/SFX/FOOTSTEPS/%s/%s" % [str(cfg["dir"]), str(cfg["prefix"])]
		var total := int(cfg["count"])
		for i in range(1, total + 1):
			var path := "%s%03d.ogg" % [base, i]
			var st := load(path) as AudioStream
			if st:
				if st is AudioStreamOggVorbis:
					(st as AudioStreamOggVorbis).loop = false
				arr.append(st)
		_footstep_banks[surf] = arr

func get_footstep_bank_counts() -> Dictionary:
	var out: Dictionary = {}
	for k in _footstep_banks.keys():
		out[k] = (_footstep_banks[k] as Array).size()
	return out

func play_footstep_3d(
	pos: Vector3,
	surface_or_wood: Variant = "dirt",
	sprinting: bool = false,
	is_local_self: bool = false,
	morphology: String = "medium_boot",
	peer_key: int = 0
) -> void:
	var surface := "dirt"
	if surface_or_wood is bool:
		surface = "wood" if bool(surface_or_wood) else "dirt"
	else:
		var s_str := str(surface_or_wood).to_lower()
		surface = s_str if FOOTSTEP_SURF_CONFIG.has(s_str) else "dirt"

	var scfg: Dictionary = FOOTSTEP_SURF_CONFIG[surface]
	var max_d := float(scfg["max_dist"])
	var cam := get_viewport().get_camera_3d()
	if cam and cam.global_position.distance_to(pos) > max_d + 1.5:
		return

	var morph := morphology if MORPHOLOGY_PROFILE.has(morphology) else "medium_boot"
	var mprof: Dictionary = MORPHOLOGY_PROFILE[morph]

	spatial_footstep_events_played += 1
	last_spatial_event_kind = "step_%s_%s" % [surface, morph]

	var base_db := (-17.5 if sprinting else -21.2) if is_local_self else (-10.5 if sprinting else -14.2)
	var final_db := base_db + float(mprof["db"])
	var pitch := randf_range(float(mprof["pitch_min"]), float(mprof["pitch_max"])) + (0.045 if sprinting else 0.0)
	var cutoff := float(scfg["cutoff"]) * float(mprof["cutoff_mul"])

	var chosen_stream: AudioStream = null
	var pool: Array = _footstep_banks.get(surface, [])
	if not pool.is_empty():
		var idx := _pick_non_repeating_step_index(pool.size(), morph, peer_key)
		chosen_stream = pool[idx] as AudioStream

	var fallback_kind := "step_wood" if (surface in ["wood", "floor"]) else "step_stone"
	var dur := chosen_stream.get_length() / maxf(pitch, 0.5) if chosen_stream else (0.095 if surface in ["wood", "floor"] else 0.080)
	_play_occluded_3d(
		pos,
		72.0,
		dur,
		fallback_kind,
		max_d,
		final_db,
		1.2 if is_local_self else 2.5,
		cutoff,
		chosen_stream,
		pitch
	)

func _pick_non_repeating_step_index(pool_size: int, morph: String, peer_key: int) -> int:
	if pool_size <= 1:
		return 0
	var start_i := 0
	var end_i := pool_size - 1
	if pool_size >= 14:
		match morph:
			"heavy":
				end_i = int(pool_size * 0.65)
			"child_light":
				start_i = int(pool_size * 0.35)
	var last_key := "%d_%s" % [peer_key, morph]
	var prev_idx := int(_last_step_idx_by_peer.get(last_key, -1))
	var chosen := randi_range(start_i, end_i)
	if chosen == prev_idx and end_i > start_i:
		chosen = start_i + ((chosen - start_i + 1) % (end_i - start_i + 1))
	_last_step_idx_by_peer[last_key] = chosen
	return chosen

func _play_occluded_3d(
	pos: Vector3,
	freq: float,
	duration: float,
	kind: String,
	max_dist: float,
	vol_db: float,
	unit_sz: float = 6.5,
	base_cutoff_hz: float = 5000.0,
	stream: AudioStream = null,
	pitch_scale: float = 1.0
) -> void:
	var custom_stream := load_custom_sfx_if_present(kind)
	var chosen_stream := custom_stream if custom_stream else stream
	if not get_tree() or not get_tree().current_scene:
		return
	var p3d := AudioStreamPlayer3D.new()
	p3d.bus = get_sfx_bus_for_position(pos)
	p3d.max_distance = max_dist
	p3d.unit_size = unit_sz
	p3d.pitch_scale = pitch_scale

	# Occlusion physique à travers les murs + amplification si le joueur colle l'oreille [Clic Droit] ou regarde au Judas !
	var lp := get_tree().get_first_node_in_group("local_player") as PlayerController
	var final_db := vol_db
	var filter_hz := base_cutoff_hz
	if lp and lp.camera:
		var listener_pos := lp.camera.global_position
		var space := lp.get_world_3d().direct_space_state if lp.get_world_3d() else null
		if space and listener_pos.distance_to(pos) > 0.65:
			var q := PhysicsRayQueryParameters3D.create(listener_pos, pos + Vector3(0, 0.8, 0), 1)
			var hit := space.intersect_ray(q)
			if not hit.is_empty():
				if lp.is_currently_eavesdropping() or lp.is_peeking:
					final_db += 3.5
					filter_hz = minf(base_cutoff_hz * 1.35, 4800.0)
				else:
					final_db -= 5.5
					filter_hz = minf(base_cutoff_hz, 920.0)

	p3d.volume_db = final_db
	p3d.attenuation_filter_cutoff_hz = filter_hz
	get_tree().current_scene.add_child(p3d)
	p3d.global_position = pos
	if chosen_stream:
		p3d.stream = chosen_stream
		p3d.play()
	else:
		_play_procedural(p3d, freq, duration, kind)
	var eff_dur := chosen_stream.get_length() / maxf(pitch_scale, 0.5) if chosen_stream else duration
	var timer := get_tree().create_timer(eff_dur + 0.22)
	timer.timeout.connect(p3d.queue_free)

func play_item_pickup_3d(pos: Vector3) -> void:
	_play_occluded_3d(pos, 320.0, 0.16, "item_pickup", 10.0, -13.0, 2.5, 2800.0)

func play_ofrenda_deposit_3d(pos: Vector3) -> void:
	_play_3d(null, pos, 330.0, 0.42, "chime", 24.0, -8.0, "ofrenda_deposit")

func play_alibi_clue_2d(is_stolen: bool) -> void:
	_play_global(null, 220.0 if is_stolen else 294.0, 0.28, "chime", -11.0, "alibi_stolen" if is_stolen else "alibi_examined")

func play_paper_notebook_2d(open_state: bool) -> void:
	_play_global(null, 480.0 if open_state else 360.0, 0.11, "paper_rustle", -16.0, "notebook_open" if open_state else "notebook_close")

func play_judas_shutter_2d(open_state: bool) -> void:
	_play_global(null, 210.0 if open_state else 165.0, 0.10, "judas_shutter", -15.5, "judas_open" if open_state else "judas_close")

func _play_3d(stream: AudioStream, pos: Vector3, freq: float, duration: float, kind: String, max_dist: float, vol_db: float, sfx_id: String = "") -> void:
	var custom_stream := load_custom_sfx_if_present(sfx_id if not sfx_id.is_empty() else kind)
	var chosen_stream := custom_stream if custom_stream else stream
	var p3d := AudioStreamPlayer3D.new()
	p3d.bus = get_sfx_bus_for_position(pos)
	p3d.max_distance = max_dist
	p3d.volume_db = vol_db
	p3d.unit_size = 6.0
	get_tree().current_scene.add_child(p3d)
	p3d.global_position = pos
	if chosen_stream:
		p3d.stream = chosen_stream
		p3d.play()
	else:
		_play_procedural(p3d, freq, duration, kind)
	var eff_dur := chosen_stream.get_length() if chosen_stream else duration
	var timer := get_tree().create_timer(eff_dur + 0.25)
	timer.timeout.connect(p3d.queue_free)

func _play_procedural(player: Node, freq: float, duration: float, kind: String) -> void:
	var gen := AudioStreamGenerator.new()
	gen.mix_rate = 22050.0
	gen.buffer_length = duration + 0.1
	player.stream = gen
	player.play()
	var playback := player.get_stream_playback() as AudioStreamGeneratorPlayback
	if not playback:
		return
	var total_frames := int(gen.mix_rate * duration)
	var sample_rate := gen.mix_rate
	var lp1 := 0.0
	var lp2 := 0.0
	var step_phase := 0.0
	for i in range(total_frames):
		var t := float(i) / sample_rate
		var env := exp(-t * (4.0 / duration))
		var sample := 0.0
		match kind:
			"bell":
				sample = (sin(TAU * freq * t) * 0.6 + sin(TAU * freq * 2.01 * t) * 0.25 + sin(TAU * freq * 2.76 * t) * 0.15) * env
			"chime":
				sample = (sin(TAU * freq * t) + sin(TAU * freq * 1.5 * t) * 0.3) * env * 0.5
			"shot":
				var burst := exp(-t * 28.0)
				sample = (randf_range(-1.0, 1.0) * 0.8 + sin(TAU * freq * t) * 0.4) * burst
			"thud":
				var drop_freq := freq * exp(-t * 6.0)
				sample = sin(TAU * drop_freq * t) * exp(-t * 8.0) * 0.9
			"door_creak_open":
				# Grincement métallique de gonds forgés + friction sourde du bois de cèdre
				var creak_f := freq * (0.86 + 0.28 * sin(t * 17.0) + 0.16 * cos(t * 31.0))
				var metal := sin(TAU * creak_f * t + sin(TAU * 42.0 * t) * 1.4) * 0.42
				var wood := sin(TAU * (freq * 0.34) * t) * 0.30 + randf_range(-1.0, 1.0) * 0.08
				var creak_env := sin(clampf(t / duration, 0.0, 1.0) * PI)
				sample = (metal + wood) * creak_env
			"door_close":
				# Bref frottement de gond suivi du claquement franc du battant dans l'huisserie (t >= 0.14s)
				if t < 0.14:
					sample = sin(TAU * (freq * 2.4) * t) * 0.22 * (1.0 - t / 0.14)
				else:
					var tc := t - 0.14
					var latch_f := freq * exp(-tc * 9.0)
					sample = (sin(TAU * latch_f * tc) * 0.85 + randf_range(-1.0, 1.0) * exp(-tc * 34.0) * 0.45) * exp(-tc * 11.0)
			"door_lock_clunk":
				# Claquement sourd du pêne de fer forgé coulissant dans la pierre (très reconnaissable la nuit !)
				var bolt_hit := exp(-t * 16.0) * sin(TAU * freq * t) * 0.92
				var second_clunk := 0.0
				if t >= 0.11:
					var t2 := t - 0.11
					second_clunk = (sin(TAU * (freq * 1.85) * t2) * 0.72 + sin(TAU * 420.0 * t2) * 0.28) * exp(-t2 * 18.0)
				sample = bolt_hit + second_clunk
			"door_locked_rattle":
				var pulse := exp(-fmod(t, 0.11) * 28.0)
				sample = (sin(TAU * freq * t) * 0.55 + sin(TAU * (freq * 2.3) * t) * 0.35) * pulse
			"step_wood":
				# Effleurement sourd et feutré de semelle en cuir sur terre cuite / bois (zéro bip aigu ni souffle blanc)
				var raw_w := randf_range(-1.0, 1.0)
				lp1 += 0.075 * (raw_w - lp1)
				lp2 += 0.075 * (lp1 - lp2)
				var inst_fw := lerpf(freq * 0.55, freq, exp(-t * 28.0))
				step_phase += TAU * inst_fw / sample_rate
				var atk_w := smoothstep(0.0, 0.006, t)
				sample = (sin(step_phase) * 0.36 * exp(-t * 26.0) + lp2 * 0.44 * exp(-t * 34.0)) * atk_w
			"step_stone":
				# Pas doux et mat sur terre battue / poussière du village (bruit brun filtré 2 pôles, sans clic)
				var raw_s := randf_range(-1.0, 1.0)
				lp1 += 0.115 * (raw_s - lp1)
				lp2 += 0.115 * (lp1 - lp2)
				var inst_fs := lerpf(freq * 0.52, freq, exp(-t * 32.0))
				step_phase += TAU * inst_fs / sample_rate
				var atk_s := smoothstep(0.0, 0.0055, t)
				sample = (lp2 * 0.52 * exp(-t * 38.0) + sin(step_phase) * 0.22 * exp(-t * 32.0)) * atk_s
			"item_pickup":
				var atk_p := smoothstep(0.0, 0.008, t)
				sample = (sin(TAU * freq * (1.0 + t * 1.4) * t) * 0.45 + randf_range(-1.0, 1.0) * 0.12) * exp(-t * 16.0) * atk_p
			"paper_rustle":
				var raw_n := randf_range(-1.0, 1.0)
				lp1 += 0.18 * (raw_n - lp1)
				sample = lp1 * sin(clampf(t / duration, 0.0, 1.0) * PI) * 0.48
			"judas_shutter":
				var atk_j := smoothstep(0.0, 0.004, t)
				sample = (sin(TAU * freq * t) * 0.55 + sin(TAU * (freq * 2.4) * t) * 0.25) * exp(-t * 24.0) * atk_j
			"slap_swing":
				var raw_sw := randf_range(-1.0, 1.0)
				lp1 += 0.24 * (raw_sw - lp1)
				sample = lp1 * sin(clampf(t / duration, 0.0, 1.0) * PI) * 0.42
			"slap_impact":
				var raw_sl := randf_range(-1.0, 1.0)
				lp1 += 0.35 * (raw_sl - lp1)
				var crack := raw_sl * exp(-t * 48.0) * 0.72
				var smack := sin(TAU * lerpf(240.0, 72.0, minf(t * 22.0, 1.0)) * t) * exp(-t * 20.0) * 0.65
				sample = (crack + smack + lp1 * exp(-t * 28.0) * 0.32) * smoothstep(0.0, 0.002, t)
			"ragdoll_thud":
				var raw_th := randf_range(-1.0, 1.0)
				lp1 += 0.14 * (raw_th - lp1)
				lp2 += 0.14 * (lp1 - lp2)
				var body_hit := sin(TAU * lerpf(115.0, 42.0, minf(t * 14.0, 1.0)) * t) * exp(-t * 16.0) * 0.75
				sample = (body_hit + lp2 * exp(-t * 22.0) * 0.48) * smoothstep(0.0, 0.004, t)
			"emote_boing":
				var f_boing := freq * (1.0 + 0.55 * sin(TAU * 7.5 * t))
				sample = sin(TAU * f_boing * t) * exp(-t * 4.5) * 0.55
			"emote_chicken":
				var cluck := exp(-fmod(t, 0.19) * 18.0)
				var f_chk := lerpf(420.0, 740.0, fmod(t, 0.19) / 0.19)
				sample = (sin(TAU * f_chk * t) * 0.45 + sin(TAU * f_chk * 2.0 * t) * 0.25) * cluck
			"emote_spit":
				var raw_sp := randf_range(-1.0, 1.0)
				lp1 += 0.30 * (raw_sp - lp1)
				sample = (lp1 * exp(-t * 28.0) * 0.7 + sin(TAU * lerpf(580.0, 180.0, t / duration) * t) * exp(-t * 20.0) * 0.35)
			"noise":
				sample = randf_range(-1.0, 1.0) * env * 0.35
		playback.push_frame(Vector2(sample, sample))

func play_slap_swing_3d(pos: Vector3) -> void:
	_play_occluded_3d(pos, 260.0, 0.15, "slap_swing", 10.0, -9.0, 3.0, 3200.0)

func play_slap_impact_3d(pos: Vector3) -> void:
	_play_occluded_3d(pos, 180.0, 0.24, "slap_impact", 18.0, -3.5, 4.5, 6500.0)

func play_ragdoll_thud_3d(pos: Vector3) -> void:
	_play_occluded_3d(pos, 85.0, 0.22, "ragdoll_thud", 16.0, -5.0, 4.0, 2200.0)

func play_emote_sfx_3d(pos: Vector3, sfx_kind: String) -> void:
	var custom := load_custom_sfx_if_present(sfx_kind)
	if custom:
		_play_occluded_3d(pos, 240.0, custom.get_length(), sfx_kind, 14.0, -7.0, 3.5, 4800.0, custom)
		return
	match sfx_kind:
		"arm_slap":
			play_slap_impact_3d(pos)
		"chicken_cluck":
			_play_occluded_3d(pos, 460.0, 0.65, "emote_chicken", 14.0, -7.0, 3.5, 4200.0)
		"spit_ptui":
			_play_occluded_3d(pos, 320.0, 0.18, "emote_spit", 12.0, -6.5, 3.5, 4800.0)
		"drama_thud":
			play_ragdoll_thud_3d(pos)
		_:
			_play_occluded_3d(pos, 240.0, 0.42, "emote_boing", 13.0, -8.5, 3.5, 3600.0)
