class_name TrialManager
extends Node

const NOMINATION_VOTE_DURATION := 22.0

signal nomination_started(accuser_id: int, accused_id: int, required: int)
signal vote_updated(accused_id: int, count: int, required: int, leader_id: int, leader_votes: int)
signal execution_resolved(executed_id: int, reason: String)
signal match_ended(winner_camp: String, reason: String)

var state_machine: GameStateMachine
var velador: VeladorDirector
var gallows_marker: Marker3D

var is_trial_active: bool = false
var accused_peer_id: int = -1
var nomination_timer: float = 0.0
var voters: Dictionary = {} # { voter_peer_id: true }
var client_voter_ids: Array[int] = []
var vote_count: int = 0
var votes_required: int = 1

var accusers_today: Dictionary = {}
var nominated_today: Dictionary = {}
var leading_accused_id: int = -1
var leading_votes: int = 0
var is_tied_leader: bool = false
var _saved_accused_transform: Transform3D
var _has_saved_accused_transform: bool = false

func _ready() -> void:
	add_to_group("trial_manager")
	if not state_machine:
		state_machine = GameStateMachine
	if not velador:
		velador = VeladorDirector

func _physics_process(delta: float) -> void:
	if not is_trial_active or accused_peer_id == -1:
		return
	nomination_timer = maxf(0.0, nomination_timer - delta)
	if multiplayer.is_server() and nomination_timer <= 0.0:
		_close_current_nomination(true)

@rpc("any_peer", "call_local", "reliable")
func request_nominate(target_id: int) -> void:
	if multiplayer.has_multiplayer_peer() and not multiplayer.is_server():
		return
	var sender_id := multiplayer.get_remote_sender_id()
	if sender_id == 0:
		sender_id = 1
	server_nominate(sender_id, target_id)

func server_nominate(accuser_id: int, target_id: int) -> bool:
	if not multiplayer.is_server() or not is_trial_active:
		return false
	# Interdire d'écraser un vote déjà en cours tant que son décompte de 22s n'est pas terminé !
	if accused_peer_id != -1 and nomination_timer > 0.5:
		_notify_peer_toast(accuser_id, "Un vote est déjà en cours sur le cierge de %s (attendez la fin du décompte)." % velador.get_villager_name(accused_peer_id))
		return false
	if accuser_id == target_id:
		return false
	if not velador.is_player_alive(accuser_id) or not velador.is_player_alive(target_id):
		return false
	if accusers_today.has(accuser_id):
		_notify_peer_toast(accuser_id, "Vous avez déjà désigné un suspect aujourd'hui (1 accusation max par jour).")
		return false
	if nominated_today.has(target_id):
		_notify_peer_toast(accuser_id, "%s a déjà été jugé aujourd'hui." % velador.get_villager_name(target_id))
		return false

	if accused_peer_id != -1:
		_close_current_nomination(true)

	accusers_today[accuser_id] = true
	nominated_today[target_id] = true

	# Effet spécial Bible : La Novicia accusée par un Vecino pur non altéré
	if not velador.novicia_triggered and velador.get_player_role(target_id) == VeladorDirector.Role.NOVICIA and not velador.is_player_altere(target_id):
		var accuser_role := velador.get_player_role(accuser_id)
		if accuser_role not in VeladorDirector.CAMP_NAHUAL and accuser_role not in VeladorDirector.ROLES_PERDIDOS and not velador.is_player_altere(accuser_id):
			velador.novicia_triggered = true
			VoiceChatSystem.emit_speech(
				target_id,
				"La flamme pure de mon cierge repousse la fausse accusation sur %s !" % velador.get_villager_name(accuser_id),
				false,
				{"tag": "novicia_miracle"}
			)
			_banish_to_mictlan(accuser_id, "Son propre cierge s'est éteint en accusant à tort La Novicia !")
			return true

	accused_peer_id = target_id
	nomination_timer = minf(NOMINATION_VOTE_DURATION, maxf(10.0, state_machine.phase_timer - 2.0))
	voters.clear()
	voters[accuser_id] = true # L'accusateur dépose le premier pétale
	vote_count = 1

	# S'assurer qu'il reste assez de temps au Procès pour voter sereinement
	if state_machine and state_machine.phase_timer < 24.0:
		state_machine.phase_timer = 24.0

	var accused_node := _find_player(target_id)
	if accused_node and gallows_marker:
		_saved_accused_transform = accused_node.global_transform
		_has_saved_accused_transform = true
		accused_node.global_position = gallows_marker.global_position
		if state_machine and (target_id == 1 or not velador._is_bot_peer(target_id)):
			state_machine._rpc_teleport_player.rpc_id(target_id, gallows_marker.global_transform)

	_rpc_nomination_started.rpc(accuser_id, accused_peer_id, votes_required, nomination_timer)
	_broadcast_vote_and_petals()
	return true

func toggle_vote(sender_id: int) -> void:
	if not multiplayer.is_server() or not is_trial_active:
		return
	var voter_id := 1 if sender_id == 0 else sender_id
	var alive := velador.is_player_alive(voter_id)
	if not alive and velador.has_used_ultima_vela(voter_id):
		_notify_peer_toast(voter_id, "Vous avez déjà utilisé votre ultime pétale d'esprit (La Última Vela).")
		return
	if accused_peer_id == -1:
		_notify_peer_toast(voter_id, "Aucun habitant n'est encore accusé : visez un cierge [E] ou appuyez sur [R] pour désigner un suspect.")
		return

	if voters.has(voter_id):
		voters.erase(voter_id)
		_notify_peer_toast(voter_id, "Vous avez retiré votre pétale devant le cierge de %s." % velador.get_villager_name(accused_peer_id))
	else:
		voters[voter_id] = true
		_notify_peer_toast(voter_id, "Vous avez déposé un pétale de vote contre %s !" % velador.get_villager_name(accused_peer_id))

	vote_count = voters.size()
	_broadcast_vote_and_petals()

func set_bot_vote(bot_id: int, should_vote: bool) -> void:
	if not multiplayer.is_server() or not is_trial_active or accused_peer_id == -1:
		return
	if not velador.is_player_alive(bot_id) and velador.has_used_ultima_vela(bot_id):
		return
	if should_vote:
		voters[bot_id] = true
	else:
		voters.erase(bot_id)
	vote_count = voters.size()
	_broadcast_vote_and_petals()

func _broadcast_vote_and_petals() -> void:
	_rpc_sync_ofrenda_petals.rpc(accused_peer_id, voters.keys())
	_rpc_vote_updated.rpc(accused_peer_id, vote_count, votes_required, leading_accused_id, leading_votes)

func get_current_voters_names() -> String:
	if client_voter_ids.is_empty():
		return "Aucun pétale déposé"
	var names: PackedStringArray = []
	for vid in client_voter_ids:
		names.append(velador.get_villager_name(int(vid)))
	return ", ".join(names)

func has_local_player_voted() -> bool:
	var lp := get_tree().get_first_node_in_group("local_player") as Node3D
	var my_id := str(lp.name).to_int() if lp else 1
	return my_id in client_voter_ids

func _close_current_nomination(announce_result: bool = false) -> void:
	if accused_peer_id == -1:
		return

	var closed_accused := accused_peer_id
	var final_votes := vote_count

	for vid in voters.keys():
		if not velador.is_player_alive(vid):
			velador.consume_ultima_vela(vid)

	if _has_saved_accused_transform:
		var accused_node := _find_player(accused_peer_id)
		if accused_node:
			accused_node.global_transform = _saved_accused_transform
		if state_machine and (accused_peer_id == 1 or not velador._is_bot_peer(accused_peer_id)):
			state_machine._rpc_teleport_player.rpc_id(accused_peer_id, _saved_accused_transform)
		_has_saved_accused_transform = false

	var outcome_msg := ""
	if final_votes >= votes_required:
		if final_votes > leading_votes:
			leading_accused_id = closed_accused
			leading_votes = final_votes
			is_tied_leader = false
			outcome_msg = "Majorité atteinte (%d/%d pétales) : le cierge de %s sera soufflé à la fin du Procès sauf si un autre reçoit plus de pétales !" % [
				final_votes, votes_required, velador.get_villager_name(closed_accused)
			]
		elif final_votes == leading_votes:
			leading_accused_id = -1
			is_tied_leader = true
			outcome_msg = "Égalité à %d pétales : les accusations s'annulent, plus aucun cierge n'est menacé !" % final_votes
	else:
		outcome_msg = "Vote terminé pour %s (%d/%d pétales, majorité non atteinte) : son cierge est épargné." % [
			velador.get_villager_name(closed_accused), final_votes, votes_required
		]

	accused_peer_id = -1
	nomination_timer = 0.0
	voters.clear()
	vote_count = 0
	_rpc_sync_ofrenda_petals.rpc(-1, [])
	_rpc_vote_updated.rpc(-1, 0, votes_required, leading_accused_id, leading_votes)
	if announce_result and not outcome_msg.is_empty():
		_rpc_announce_nomination_outcome.rpc(outcome_msg)

func _notify_peer_toast(peer_id: int, msg: String) -> void:
	if peer_id == 1:
		GreyboxHUD.push_system_toast(msg)
	elif peer_id > 1 and not velador._is_bot_peer(peer_id):
		_rpc_client_toast.rpc_id(peer_id, msg)

@rpc("authority", "call_local", "reliable")
func _rpc_client_toast(msg: String) -> void:
	GreyboxHUD.push_system_toast(msg)

@rpc("authority", "call_local", "reliable")
func _rpc_announce_nomination_outcome(msg: String) -> void:
	GreyboxHUD.push_system_toast(msg)

func resolve_end_of_trial() -> bool:
	if not multiplayer.is_server():
		return false
	if not is_trial_active:
		return not state_machine.match_active

	if accused_peer_id != -1:
		_close_current_nomination(false)

	is_trial_active = false

	if leading_accused_id != -1 and not is_tied_leader:
		return _banish_to_mictlan(
			leading_accused_id,
			"Au coup de la Campana, le cierge de %s est soufflé (%d pétales sur %d requis) : son âme rejoint le Mictlán." % [
				velador.get_villager_name(leading_accused_id), leading_votes, votes_required
			]
		)
	else:
		var msg := "Égalité des pétales sur La Ofrenda : aucun cierge n'est soufflé ce soir." if is_tied_leader else "Aucun suspect n'a réuni la majorité de pétales : tous les cierges restent allumés ce soir."
		_rpc_execution_resolved.rpc(-1, msg)
		var win_str := velador.check_victory_conditions(true, true)
		if not win_str.is_empty():
			_trigger_victory(win_str)
			return true
		return false

func _banish_to_mictlan(condemned_id: int, reason_text: String) -> bool:
	is_trial_active = false
	var living_before := velador.get_living_count()
	var condemned_role := velador.get_player_role(condemned_id)
	var condemned_altere := velador.is_player_altere(condemned_id)

	velador.libro_de_almas[condemned_id]["vivant"] = false
	var victim := _find_player(condemned_id)
	if victim:
		victim.set_ghost_state.rpc(true)

	_rpc_execution_resolved.rpc(condemned_id, reason_text)

	if condemned_role == VeladorDirector.Role.MARTIR and not condemned_altere:
		_trigger_victory("NAHUAL|Sacrilège sur La Ofrenda ! Le village a soufflé le cierge d'El Mártir (%s) : le Monstre triomphe !" % velador.get_villager_name(condemned_id))
		return true

	if condemned_role == VeladorDirector.Role.NAHUAL and living_before >= 5:
		for pid in velador.libro_de_almas:
			var p: Dictionary = velador.libro_de_almas[pid]
			if p["vivant"] and p["vrai_role"] == VeladorDirector.Role.VIUDA and not velador.is_player_altere(pid):
				p["vrai_role"] = VeladorDirector.Role.NAHUAL
				p["role_apparent"] = VeladorDirector.Role.NAHUAL
				if pid not in state_machine.nocturnal_peer_ids:
					state_machine.nocturnal_peer_ids.append(pid)
				if pid == 1 or not velador._is_bot_peer(pid):
					RoleActionsManager._rpc_notify_traspaso.rpc_id(pid, pid)
				return false

	var win_str := velador.check_victory_conditions(false, true)
	if not win_str.is_empty():
		_trigger_victory(win_str)
		return true
	if condemned_role == VeladorDirector.Role.NAHUAL and not velador.is_ofrenda_complete():
		_rpc_announce_nomination_outcome.rpc(
			"Attention : La Gran Ofrenda est encore inachevée (%d/%d offrandes) ! Déposez toutes les offrandes avant le Jour %d (Día de los Muertos) pour sceller le salut de San Luto !" % [
				velador.ofrenda_prep_delivered, velador.ofrenda_prep_required, velador.dia_de_muertos_day
			]
		)
	return false

func trigger_external_victory(camp: String, reason: String) -> void:
	_trigger_victory("%s|%s" % [camp, reason])

func _trigger_victory(encoded: String) -> void:
	var parts := encoded.split("|", true, 1)
	var camp := parts[0]
	var reason := parts[1] if parts.size() > 1 else ""
	if state_machine:
		state_machine.stop_match_loop()
	var grimoire := velador.build_grimoire_summary()
	_rpc_match_ended_full.rpc(camp, reason, grimoire)

func _find_player(peer_id: int) -> PlayerController:
	for node in get_tree().get_nodes_in_group("players"):
		if str(node.name).to_int() == peer_id:
			return node as PlayerController
	return null

@rpc("authority", "call_local", "reliable")
func _rpc_nomination_started(accuser_id: int, p_accused_id: int, p_required: int, p_nom_timer: float) -> void:
	accused_peer_id = p_accused_id
	votes_required = p_required
	nomination_timer = p_nom_timer
	nomination_started.emit(accuser_id, p_accused_id, p_required)

@rpc("authority", "call_local", "reliable")
func _rpc_vote_updated(p_accused_id: int, p_count: int, p_required: int, p_leader_id: int, p_leader_votes: int) -> void:
	accused_peer_id = p_accused_id
	vote_count = p_count
	votes_required = p_required
	leading_accused_id = p_leader_id
	leading_votes = p_leader_votes
	vote_updated.emit(p_accused_id, p_count, p_required, p_leader_id, p_leader_votes)

@rpc("authority", "call_local", "reliable")
func _rpc_sync_ofrenda_petals(p_accused_id: int, voter_ids: Array) -> void:
	client_voter_ids.clear()
	for v in voter_ids:
		client_voter_ids.append(int(v))
	var ofrenda := get_tree().get_first_node_in_group("gran_ofrenda") as GranOfrendaAltar
	if ofrenda:
		ofrenda.sync_petals_for_voters(p_accused_id, voter_ids)

@rpc("authority", "call_local", "reliable")
func _rpc_execution_resolved(executed_id: int, reason: String) -> void:
	execution_resolved.emit(executed_id, reason)

@rpc("authority", "call_local", "reliable")
func _rpc_match_ended_full(winner_camp: String, reason: String, grimoire: Array) -> void:
	GreyboxHUD.show_grimoire_end_screen(winner_camp, reason, grimoire)
	match_ended.emit(winner_camp, reason)

func start_trial() -> void:
	if not multiplayer.is_server():
		return
	var living_count := velador.get_living_count()
	votes_required = maxi(1, ceili(float(living_count) / 2.0))
	is_trial_active = true
	accused_peer_id = -1
	nomination_timer = 0.0
	accusers_today.clear()
	nominated_today.clear()
	leading_accused_id = -1
	leading_votes = 0
	is_tied_leader = false
	_has_saved_accused_transform = false
	voters.clear()
	vote_count = 0
	_rpc_sync_ofrenda_petals.rpc(-1, [])
	_rpc_vote_updated.rpc(-1, 0, votes_required, -1, 0)

func end_trial() -> void:
	is_trial_active = false
	accused_peer_id = -1
	nomination_timer = 0.0
	voters.clear()
	vote_count = 0
	_rpc_sync_ofrenda_petals.rpc(-1, [])
