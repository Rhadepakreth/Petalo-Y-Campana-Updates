extends Node

@export var state_machine: GameStateMachine
@export var velador: VeladorDirector

# Suivi des actions uniques (1 action par nuit ou par jour selon le rôle)
var used_night_action: Dictionary = {}
var used_day_padre_check: Dictionary = {}
var local_night_action_used: bool = false
var local_day_padre_used: bool = false
var last_night_victim_id: int = -1

# Signaux diégétiques côté client
signal medaillon_feedback(corruption_count: int)
signal astrolabe_feedback(is_positive: bool, target_a: int, target_b: int)
signal curandero_ward_placed(house_pos: Vector3)
signal nahual_repelled(house_pos: Vector3)
signal player_killed_at_night(victim_id: int, pos: Vector3)
signal charro_fired(shooter_id: int, target_id: int, killed_nahual: bool)
signal traspaso_triggered(new_nahual_id: int)

func _ready() -> void:
	add_to_group("role_actions")
	if not state_machine:
		state_machine = GameStateMachine
	if not velador:
		velador = VeladorDirector
	if state_machine and not state_machine.phase_changed.is_connected(_on_phase_changed):
		state_machine.phase_changed.connect(_on_phase_changed)

func _on_phase_changed(new_phase: GameStateMachine.Phase) -> void:
	if new_phase == GameStateMachine.Phase.NIGHT:
		local_night_action_used = false
	elif new_phase == GameStateMachine.Phase.DAY:
		local_day_padre_used = false

	if not multiplayer.is_server():
		return
	if new_phase == GameStateMachine.Phase.NIGHT:
		used_night_action.clear()
		last_night_victim_id = -1
		if velador:
			velador.reset_nightly_statuses()
	elif new_phase == GameStateMachine.Phase.DAY:
		used_day_padre_check.clear()

# === ACTIONS DE JOUR (JOUEUR RPC + BOTS SERVEUR) ===

@rpc("any_peer", "call_local", "reliable")
func request_padre_check() -> void:
	if not multiplayer.is_server():
		return
	server_padre_check(_get_sender_id())

func server_padre_check(actor_id: int) -> int:
	if state_machine.current_phase != GameStateMachine.Phase.DAY:
		return -1
	if not _can_act(actor_id, VeladorDirector.Role.PADRE):
		return -1
	if used_day_padre_check.get(actor_id, false):
		return -1
	used_day_padre_check[actor_id] = true
	var count := velador.resolve_padre_reading(actor_id)
	if actor_id == 1 or not velador._is_bot_peer(actor_id):
		_rpc_padre_result.rpc_id(actor_id, count)
	return count

@rpc("any_peer", "call_local", "reliable")
func request_charro_shot(target_peer_id: int) -> void:
	if not multiplayer.is_server():
		return
	server_charro_shot(_get_sender_id(), target_peer_id)

func server_charro_shot(actor_id: int, target_peer_id: int) -> bool:
	if state_machine.current_phase not in [GameStateMachine.Phase.DAY, GameStateMachine.Phase.TRIAL]:
		return false
	if not _is_alive(actor_id) or not _is_alive(target_peer_id):
		return false
	var killed_nahual := velador.resolve_charro_shot(actor_id, target_peer_id)
	_rpc_on_charro_shot.rpc(actor_id, target_peer_id, killed_nahual)
	VoiceChatSystem.emit_speech(
		actor_id,
		"Que l'argent pur juge %s !" % velador.get_villager_name(target_peer_id),
		false,
		{"tag": "charro_shot", "target_id": target_peer_id}
	)
	if killed_nahual:
		var victim := _get_player_node(target_peer_id)
		if victim:
			victim.set_ghost_state.rpc(true)
		var trial_mgr := get_tree().get_first_node_in_group("trial_manager") as TrialManager
		var win_str := velador.check_victory_conditions(false, false)
		if trial_mgr and not win_str.is_empty():
			trial_mgr._trigger_victory(win_str)
		elif trial_mgr and not velador.is_ofrenda_complete():
			trial_mgr._rpc_announce_nomination_outcome.rpc(
				"La balle d'argent d'El Charro a frappé juste, mais La Gran Ofrenda est encore inachevée (%d/%d offrandes) ! Achevez-la avant le Jour %d (Día de los Muertos) pour gagner !" % [
					velador.ofrenda_prep_delivered, velador.ofrenda_prep_required, velador.dia_de_muertos_day
				]
			)
	return killed_nahual

# === ACTIONS DE NUIT (JOUEUR RPC + BOTS SERVEUR) ===

@rpc("any_peer", "call_local", "reliable")
func request_yerbera_poison(target_peer_id: int) -> void:
	if not multiplayer.is_server():
		return
	server_yerbera_poison(_get_sender_id(), target_peer_id)

func server_yerbera_poison(actor_id: int, target_peer_id: int) -> bool:
	if not _can_do_night_action(actor_id, VeladorDirector.Role.YERBERA):
		return false
	if not _is_alive(target_peer_id):
		return false
	used_night_action[actor_id] = true
	velador.apply_yerbera_poison(actor_id, target_peer_id)
	if actor_id == 1 or not velador._is_bot_peer(actor_id):
		_rpc_confirm_night_used.rpc_id(actor_id)
	return true

@rpc("any_peer", "call_local", "reliable")
func request_curandero_protect(target_peer_id: int, door_pos: Vector3) -> void:
	if not multiplayer.is_server():
		return
	server_curandero_protect(_get_sender_id(), target_peer_id, door_pos)

func server_curandero_protect(actor_id: int, target_peer_id: int, door_pos: Vector3) -> bool:
	if not _can_do_night_action(actor_id, VeladorDirector.Role.CURANDERO):
		return false
	if target_peer_id == actor_id or not _is_alive(target_peer_id):
		return false
	used_night_action[actor_id] = true
	velador.apply_curandero_protection(actor_id, target_peer_id)
	_rpc_spawn_curandero_ward.rpc(door_pos)
	if actor_id == 1 or not velador._is_bot_peer(actor_id):
		_rpc_confirm_night_used.rpc_id(actor_id)
	return true

@rpc("any_peer", "call_local", "reliable")
func request_adivina_check(target_a: int, target_b: int) -> void:
	if not multiplayer.is_server():
		return
	server_adivina_check(_get_sender_id(), target_a, target_b)

func server_adivina_check(actor_id: int, target_a: int, target_b: int) -> bool:
	if not _can_do_night_action(actor_id, VeladorDirector.Role.ADIVINA):
		return false
	if target_a == target_b:
		return false
	used_night_action[actor_id] = true
	var result := velador.resolve_adivina_reading(actor_id, target_a, target_b)
	if actor_id == 1 or not velador._is_bot_peer(actor_id):
		_rpc_confirm_night_used.rpc_id(actor_id)
		_rpc_adivina_result.rpc_id(actor_id, result, target_a, target_b)
	return result

@rpc("any_peer", "call_local", "reliable")
func request_nahual_attack(target_peer_id: int, target_pos: Vector3) -> void:
	if not multiplayer.is_server():
		return
	server_nahual_attack(_get_sender_id(), target_peer_id, target_pos)

func server_nahual_attack(actor_id: int, target_peer_id: int, target_pos: Vector3) -> int:
	if not _can_do_night_action(actor_id, VeladorDirector.Role.NAHUAL):
		return -1
	used_night_action[actor_id] = true
	if actor_id == 1 or not velador._is_bot_peer(actor_id):
		_rpc_confirm_night_used.rpc_id(actor_id)
	if target_peer_id == actor_id:
		_handle_traspaso(actor_id, target_pos)
		return actor_id
	var killed_id := velador.resolve_nahual_attack(target_peer_id)
	if killed_id == -1:
		_rpc_on_nahual_repelled.rpc(target_pos)
		return -1
	var victim_node := _get_player_node(killed_id)
	var death_pos := victim_node.global_position if victim_node else target_pos
	_kill_victim_at_night(killed_id, death_pos)
	return killed_id

func _handle_traspaso(old_nahual_id: int, pos: Vector3) -> void:
	_kill_victim_at_night(old_nahual_id, pos)
	var successor_found := false
	for pid in velador.libro_de_almas:
		var p: Dictionary = velador.libro_de_almas[pid]
		if p["vivant"] and p["vrai_role"] in VeladorDirector.ROLES_PROFANOS:
			p["vrai_role"] = VeladorDirector.Role.NAHUAL
			p["role_apparent"] = VeladorDirector.Role.NAHUAL
			if pid not in state_machine.nocturnal_peer_ids:
				state_machine.nocturnal_peer_ids.append(pid)
			if pid == 1 or not velador._is_bot_peer(pid):
				_rpc_notify_traspaso.rpc_id(pid, pid)
			successor_found = true
			break
	if not successor_found:
		var trial_mgr := get_tree().get_first_node_in_group("trial_manager") as TrialManager
		var win_str := velador.check_victory_conditions(false, false)
		if trial_mgr and not win_str.is_empty():
			trial_mgr._trigger_victory(win_str)

func _kill_victim_at_night(victim_id: int, pos: Vector3) -> void:
	last_night_victim_id = victim_id
	var victim := _get_player_node(victim_id)
	if victim:
		victim.set_ghost_state.rpc(true)
		if victim.notebook:
			victim.notebook.drop_notebook_on_death(pos, velador.get_villager_name(victim_id))
	_rpc_on_night_kill.rpc(victim_id, pos)

# === UTILITAIRES & RPC CLIENTS ===

func _get_sender_id() -> int:
	var id := multiplayer.get_remote_sender_id()
	return 1 if id == 0 else id

func _is_alive(peer_id: int) -> bool:
	return velador != null and velador.libro_de_almas.has(peer_id) and bool(velador.libro_de_almas[peer_id]["vivant"])

func _can_act(peer_id: int, required_apparent_role: VeladorDirector.Role) -> bool:
	if not _is_alive(peer_id):
		return false
	return velador.libro_de_almas[peer_id]["role_apparent"] == required_apparent_role

func _can_do_night_action(peer_id: int, required_apparent_role: VeladorDirector.Role) -> bool:
	if state_machine.current_phase != GameStateMachine.Phase.NIGHT:
		return false
	if used_night_action.get(peer_id, false):
		return false
	return _can_act(peer_id, required_apparent_role)

func _get_player_node(peer_id: int) -> PlayerController:
	for node in get_tree().get_nodes_in_group("players"):
		if str(node.name).to_int() == peer_id:
			return node as PlayerController
	return null

@rpc("authority", "call_local", "reliable")
func _rpc_confirm_night_used() -> void:
	local_night_action_used = true

@rpc("authority", "call_local", "reliable")
func _rpc_padre_result(count: int) -> void:
	local_day_padre_used = true
	medaillon_feedback.emit(count)

@rpc("authority", "call_local", "reliable")
func _rpc_adivina_result(is_positive: bool, target_a: int = -1, target_b: int = -1) -> void:
	astrolabe_feedback.emit(is_positive, target_a, target_b)

@rpc("authority", "call_local", "reliable")
func _rpc_spawn_curandero_ward(pos: Vector3) -> void:
	curandero_ward_placed.emit(pos)

@rpc("authority", "call_local", "reliable")
func _rpc_on_nahual_repelled(pos: Vector3) -> void:
	nahual_repelled.emit(pos)

@rpc("authority", "call_local", "reliable")
func _rpc_on_night_kill(victim_id: int, pos: Vector3) -> void:
	player_killed_at_night.emit(victim_id, pos)

@rpc("authority", "call_local", "reliable")
func _rpc_on_charro_shot(shooter_id: int, target_id: int, killed_nahual: bool) -> void:
	charro_fired.emit(shooter_id, target_id, killed_nahual)

@rpc("authority", "call_local", "reliable")
func _rpc_notify_traspaso(new_nahual_id: int) -> void:
	traspaso_triggered.emit(new_nahual_id)
