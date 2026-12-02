extends Node

enum Phase {
	DAY,
	TRANSITION_TRIAL,
	TRIAL,
	TRANSITION_NIGHT,
	NIGHT
}

const DEFAULT_DURATION_DAY := 210.0
const DEFAULT_DURATION_TRIAL := 120.0
const DEFAULT_DURATION_NIGHT := 75.0
const DURATION_TRANSITION := 1.6
const DURATION_SENTENCE_RITUAL := 3.0
const SUNRISE_WINDOW := 12.0

# Durées configurables par l'hôte lors de la création du salon
@export var duration_day: float = DEFAULT_DURATION_DAY
@export var duration_trial: float = DEFAULT_DURATION_TRIAL
@export var duration_night: float = DEFAULT_DURATION_NIGHT

@export var current_phase: Phase = Phase.DAY
@export var phase_timer: float = 0.0
@export var day_number: int = 1

@export var sun_light: DirectionalLight3D
@export var world_env: WorldEnvironment
@export var trial_spawn_points: Array[Marker3D] = []
@export var house_doors: Dictionary = {} # { peer_id: DoorNode }
@export var house_spawns: Dictionary = {} # { peer_id: Marker3D }

var nocturnal_peer_ids: Array[int] = []
var match_active: bool = false
var _night_fade_sent: bool = false
var _clock_heartbeat_accum: float = 0.0

signal phase_changed(new_phase: Phase)
signal day_number_changed(day_num: int)
signal fade_requested(fade_in: bool, duration: float)
signal dawn_report(victim_id: int, day_num: int)
signal durations_updated(day_s: float, trial_s: float, night_s: float)

func _ready() -> void:
	phase_timer = duration_day

func configure_durations(day_s: float, trial_s: float, night_s: float) -> void:
	duration_day = clampf(day_s, 30.0, 600.0)
	duration_trial = clampf(trial_s, 20.0, 360.0)
	duration_night = clampf(night_s, 20.0, 300.0)
	if multiplayer.has_multiplayer_peer() and multiplayer.is_server():
		_rpc_sync_durations.rpc(duration_day, duration_trial, duration_night)
	else:
		durations_updated.emit(duration_day, duration_trial, duration_night)

@rpc("authority", "call_local", "reliable")
func _rpc_sync_durations(day_s: float, trial_s: float, night_s: float) -> void:
	duration_day = day_s
	duration_trial = trial_s
	duration_night = night_s
	durations_updated.emit(duration_day, duration_trial, duration_night)

func start_match_loop() -> void:
	if not multiplayer.is_server():
		return
	day_number = 1
	match_active = true
	_enter_phase(Phase.DAY)

func stop_match_loop() -> void:
	match_active = false

func skip_current_phase_server() -> void:
	if not multiplayer.is_server() or not match_active:
		return
	if current_phase in [Phase.DAY, Phase.TRIAL, Phase.NIGHT]:
		phase_timer = 0.2

func _physics_process(delta: float) -> void:
	if not match_active:
		return

	if not multiplayer.is_server():
		phase_timer = maxf(0.0, phase_timer - delta)
		return

	phase_timer -= delta
	_clock_heartbeat_accum += delta
	if _clock_heartbeat_accum >= 2.0:
		_clock_heartbeat_accum = 0.0
		_rpc_sync_phase_clock.rpc(int(current_phase), phase_timer, day_number)

	if current_phase == Phase.TRANSITION_NIGHT and not _night_fade_sent and phase_timer <= 1.1:
		_night_fade_sent = true
		_rpc_trigger_fade.rpc(true, 1.0)

	var sunrise_len := minf(SUNRISE_WINDOW, duration_night * 0.4)
	if current_phase == Phase.NIGHT and phase_timer <= sunrise_len and sunrise_len > 0.1:
		var progress := 1.0 - (phase_timer / sunrise_len)
		_rpc_update_sunrise.rpc(clampf(progress, 0.0, 1.0))

	if phase_timer <= 0.0:
		_advance_phase()

func _advance_phase() -> void:
	match current_phase:
		Phase.DAY:
			_enter_phase(Phase.TRANSITION_TRIAL)
		Phase.TRANSITION_TRIAL:
			_enter_phase(Phase.TRIAL)
		Phase.TRIAL:
			_enter_phase(Phase.TRANSITION_NIGHT)
		Phase.TRANSITION_NIGHT:
			if match_active:
				_enter_phase(Phase.NIGHT)
		Phase.NIGHT:
			day_number += 1
			var win_str := VeladorDirector.check_victory_conditions(false, false)
			if not win_str.is_empty():
				var trial_mgr := get_tree().get_first_node_in_group("trial_manager") as TrialManager
				if trial_mgr:
					trial_mgr._trigger_victory(win_str)
				return
			_enter_phase(Phase.DAY)

func _enter_phase(new_phase: Phase) -> void:
	current_phase = new_phase
	var trial_mgr := get_tree().get_first_node_in_group("trial_manager") as TrialManager

	match new_phase:
		Phase.DAY:
			phase_timer = duration_day
			_unlock_all_doors()
			_rpc_on_day_started.rpc(day_number, RoleActionsManager.last_night_victim_id)

		Phase.TRANSITION_TRIAL:
			phase_timer = DURATION_TRANSITION
			_rpc_trigger_fade.rpc(true, DURATION_TRANSITION)

		Phase.TRIAL:
			phase_timer = duration_trial
			_teleport_all_actors_to_trial()
			if trial_mgr:
				trial_mgr.start_trial()
			_rpc_trigger_fade.rpc(false, 1.0)

		Phase.TRANSITION_NIGHT:
			phase_timer = DURATION_SENTENCE_RITUAL
			_night_fade_sent = false
			if trial_mgr:
				var ended := trial_mgr.resolve_end_of_trial()
				if ended:
					return

		Phase.NIGHT:
			phase_timer = duration_night
			_teleport_all_actors_home()
			_lock_doors_for_night()
			_rpc_on_night_started.rpc()
			_rpc_trigger_fade.rpc(false, 1.0)

	_rpc_sync_phase.rpc(int(new_phase), phase_timer, match_active, day_number)

func _unlock_all_doors() -> void:
	for peer_id in house_doors:
		var door: DoorNode = house_doors[peer_id]
		if is_instance_valid(door):
			door.set_locked_server(false)

func _lock_doors_for_night() -> void:
	for peer_id in house_doors:
		var door: DoorNode = house_doors[peer_id]
		if is_instance_valid(door):
			door.server_set_open(false)
			var can_open: bool = peer_id in nocturnal_peer_ids
			door.set_locked_server(not can_open)

func _teleport_all_actors_to_trial() -> void:
	var players := get_tree().get_nodes_in_group("players")
	var count := maxi(1, players.size())
	for i in range(players.size()):
		var node := players[i]
		var pid := str(node.name).to_int()
		var target_xf: Transform3D
		if i < trial_spawn_points.size() and is_instance_valid(trial_spawn_points[i]):
			target_xf = trial_spawn_points[i].global_transform
		else:
			# Support dynamique si > 8 joueurs : tous sur le plateau praticable du Kiosco autour de La Gran Ofrenda !
			var ang := TAU * float(i) / float(count)
			var pos := Vector3(cos(ang) * 2.95, 1.22, sin(ang) * 2.95)
			target_xf = Transform3D.IDENTITY.translated(pos).looking_at(Vector3(0, 1.22, 0), Vector3.UP)
		if node is CharacterBody3D:
			node.global_transform = target_xf
			node.velocity = Vector3.ZERO
		if pid == 1 or not VeladorDirector._is_bot_peer(pid):
			_rpc_teleport_player.rpc_id(pid, target_xf)

func _teleport_all_actors_home() -> void:
	for node in get_tree().get_nodes_in_group("players"):
		var pid := str(node.name).to_int()
		if not house_spawns.has(pid):
			continue
		var spawn: Marker3D = house_spawns[pid]
		if not is_instance_valid(spawn):
			continue
		if node is CharacterBody3D:
			node.global_transform = spawn.global_transform
			node.velocity = Vector3.ZERO
		if pid == 1 or not VeladorDirector._is_bot_peer(pid):
			_rpc_teleport_player.rpc_id(pid, spawn.global_transform)

@rpc("authority", "call_local", "reliable")
func _rpc_sync_phase(phase_idx: int, timer_val: float, active: bool, p_day: int) -> void:
	current_phase = phase_idx as Phase
	phase_timer = timer_val
	match_active = active
	day_number = p_day
	if current_phase == Phase.TRIAL:
		_apply_sky_and_light_preset("dusk")
	day_number_changed.emit(day_number)
	phase_changed.emit(current_phase)

@rpc("authority", "call_remote", "unreliable_ordered")
func _rpc_sync_phase_clock(phase_idx: int, timer_val: float, p_day: int) -> void:
	if current_phase == (phase_idx as Phase) and day_number == p_day:
		if absf(phase_timer - timer_val) > 0.35:
			phase_timer = timer_val
	else:
		current_phase = (phase_idx as Phase)
		phase_timer = timer_val
		day_number = p_day

@rpc("authority", "call_local", "reliable")
func _rpc_trigger_fade(to_black: bool, duration: float) -> void:
	fade_requested.emit(to_black, duration)

@rpc("authority", "call_local", "reliable")
func _rpc_teleport_player(target_transform: Transform3D) -> void:
	var local_player := get_tree().get_first_node_in_group("local_player") as Node3D
	if local_player:
		local_player.global_transform = target_transform
		if local_player is CharacterBody3D:
			local_player.velocity = Vector3.ZERO
		if local_player is PlayerController:
			var pc := local_player as PlayerController
			pc.sync_net_pos = target_transform.origin
			pc.sync_net_yaw = target_transform.basis.get_euler().y

func _apply_sky_and_light_preset(preset: String) -> void:
	var sky_mat: ProceduralSkyMaterial = null
	if world_env and world_env.environment and world_env.environment.sky:
		sky_mat = world_env.environment.sky.sky_material as ProceduralSkyMaterial
	var rim := get_tree().get_first_node_in_group("rim_fill_light") as DirectionalLight3D

	match preset:
		"day":
			if sun_light:
				sun_light.light_energy = 1.35
				sun_light.light_color = Color(1.0, 0.85, 0.66)
			if rim:
				rim.light_energy = 0.12
			if world_env and world_env.environment:
				world_env.environment.volumetric_fog_density = 0.005
				world_env.environment.ambient_light_energy = 0.24
				world_env.environment.ambient_light_sky_contribution = 0.26
			if sky_mat:
				sky_mat.sky_top_color = Color(0.18, 0.42, 0.76)
				sky_mat.sky_horizon_color = Color(0.92, 0.68, 0.44)
		"dusk":
			if sun_light:
				sun_light.light_energy = 0.54
				sun_light.light_color = Color(1.0, 0.48, 0.20)
			if rim:
				rim.light_energy = 0.07
			if world_env and world_env.environment:
				world_env.environment.volumetric_fog_density = 0.012
				world_env.environment.ambient_light_energy = 0.13
				world_env.environment.ambient_light_sky_contribution = 0.18
			if sky_mat:
				sky_mat.sky_top_color = Color(0.12, 0.15, 0.36)
				sky_mat.sky_horizon_color = Color(0.95, 0.46, 0.22)
		"night":
			if sun_light:
				sun_light.light_energy = 0.08
				sun_light.light_color = Color(0.42, 0.56, 0.88)
			if rim:
				rim.light_energy = 0.03
			if world_env and world_env.environment:
				world_env.environment.volumetric_fog_density = 0.028
				world_env.environment.ambient_light_energy = 0.05
				world_env.environment.ambient_light_sky_contribution = 0.10
			if sky_mat:
				sky_mat.sky_top_color = Color(0.02, 0.03, 0.08)
				sky_mat.sky_horizon_color = Color(0.08, 0.11, 0.22)

@rpc("authority", "call_local", "reliable")
func _rpc_on_night_started() -> void:
	_apply_sky_and_light_preset("night")

@rpc("authority", "call_local", "reliable")
func _rpc_on_day_started(p_day: int, victim_id: int) -> void:
	day_number = p_day
	_apply_sky_and_light_preset("day")
	if p_day > 1:
		dawn_report.emit(victim_id, p_day)

@rpc("authority", "call_local", "unreliable_ordered")
func _rpc_update_sunrise(progress: float) -> void:
	if sun_light:
		sun_light.light_energy = lerpf(0.08, 1.35, progress)
		sun_light.light_color = Color(0.42, 0.56, 0.88).lerp(Color(1.0, 0.85, 0.66), progress)
	if world_env and world_env.environment:
		world_env.environment.volumetric_fog_density = lerpf(0.028, 0.005, progress)
		world_env.environment.ambient_light_energy = lerpf(0.05, 0.24, progress)
