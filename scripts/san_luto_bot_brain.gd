class_name SanLutoBotBrain
extends Node

var bot_id: int = -1
var body: PlayerController
var personality: String = "methodique"

# Connaissances internes du bot (strictement locales à son esprit, sans triche)
var true_role: VeladorDirector.Role = VeladorDirector.Role.PADRE
var apparent_role: VeladorDirector.Role = VeladorDirector.Role.PADRE
var bluff_role: VeladorDirector.Role = VeladorDirector.Role.PADRE
var is_evil: bool = false
var evil_partner_id: int = -1

var suspicion: Dictionary = {}          # { peer_id: float (0.0 .. 1.0) }
var heard_role_claims: Dictionary = {}  # { peer_id: VeladorDirector.Role }
var discovered_absent_roles: Dictionary = {} # { role_id: true } appris physiquement en fouillant le village !
var has_stolen_alibi_prop: bool = false
var journal_entries: Array[String] = []
var latest_clue_summary: String = ""

# Machine de comportement physique
var _nav_target: Vector3 = Vector3.ZERO
var _has_nav_target: bool = false
var _look_focus: Variant = null
var _want_sprint: bool = false

var _think_timer: float = 1.0
var _speech_cooldown: float = 4.0
var _trial_action_timer: float = 4.0
var _has_voted_current_nominee: int = -999
var _defended_this_trial: bool = false
var _night_stage: int = 0 # 0=attente, 1=sortie vers cible, 2=retour maison, 3=rentré
var _night_target_id: int = -1
var _night_target_b_id: int = -1
var _day_inspected_scene: bool = false
var _peeking_at_night: bool = false
var _spotted_night_prowler_house: int = -1

func setup_bot(p_bot_id: int, p_body: PlayerController, p_personality: String) -> void:
	bot_id = p_bot_id
	body = p_body
	personality = p_personality

func _ready() -> void:
	VoiceChatSystem.utterance_broadcast.connect(_on_utterance_heard)
	GameStateMachine.phase_changed.connect(_on_phase_changed)
	var trial_mgr := get_tree().get_first_node_in_group("trial_manager") as TrialManager
	if trial_mgr:
		trial_mgr.nomination_started.connect(_on_nomination_started)

func initialize_for_match() -> void:
	if not VeladorDirector.libro_de_almas.has(bot_id):
		return
	var entry: Dictionary = VeladorDirector.libro_de_almas[bot_id]
	true_role = entry["vrai_role"]
	apparent_role = entry["role_apparent"]
	is_evil = (true_role in VeladorDirector.CAMP_NAHUAL)
	evil_partner_id = -1

	suspicion.clear()
	heard_role_claims.clear()
	discovered_absent_roles.clear()
	has_stolen_alibi_prop = false
	journal_entries.clear()
	latest_clue_summary = ""
	_spotted_night_prowler_house = -1

	for pid in VeladorDirector.ordre_maisons:
		if pid == bot_id:
			continue
		suspicion[pid] = randf_range(0.20, 0.34)
		if is_evil and VeladorDirector.libro_de_almas[pid]["vrai_role"] in VeladorDirector.CAMP_NAHUAL:
			evil_partner_id = pid
			suspicion[pid] = 0.0

	if is_evil:
		_choose_evil_bluff()
	else:
		bluff_role = apparent_role

	if body:
		# Mains nues au repos (Spécification 2.B : aucun outil visible par défaut !)
		body.set_assigned_role(int(apparent_role), is_evil)

	# Consigner l'indice d'Aube 1 éventuel (uniquement pour les rôles innocents d'enquête Aube 1)
	var dawn_clue := str(entry.get("dawn_clue", ""))
	if not dawn_clue.is_empty() and not is_evil:
		latest_clue_summary = dawn_clue
		_add_journal_line("Aube 1 — " + dawn_clue)
		_digest_dawn_clue(dawn_clue)
	else:
		_add_journal_line("Jour 1 — Rôle déclaré : %s." % VeladorDirector.role_to_string(bluff_role if is_evil else apparent_role))

	_speech_cooldown = randf_range(3.0, 9.5)
	_think_timer = randf_range(1.2, 3.2)

func _choose_evil_bluff() -> void:
	# ZÉRO TRICHE SERVEUR : tant que le bot Profano n'a pas physiquement trouvé et volé un accessoire en réserve,
	# il adopte un bluff prudent générique ; dès qu'il dérobe un ALIBI_PROP, il adopte ce rôle garanti absent !
	var safe_bluffs: Array[VeladorDirector.Role] = [
		VeladorDirector.Role.PADRE,
		VeladorDirector.Role.CURANDERO,
		VeladorDirector.Role.ADIVINA,
		VeladorDirector.Role.LAVANDERA,
		VeladorDirector.Role.PANADERO
	]
	bluff_role = safe_bluffs.pick_random()
	_update_evil_alibi_summary()

func _update_evil_alibi_summary() -> void:
	match bluff_role:
		VeladorDirector.Role.PADRE:
			latest_clue_summary = "Mon médaillon est resté d'un bleu apaisant : mes voisins directs semblent innocents."
		VeladorDirector.Role.CURANDERO:
			latest_clue_summary = "Je veille discrètement sur nos portes avec mon encensoir."
		VeladorDirector.Role.ADIVINA:
			latest_clue_summary = "Mon astrolabe n'a encore révélé qu'un calme vert, je poursuis mes lectures."
		VeladorDirector.Role.LAVANDERA:
			latest_clue_summary = "J'ai trouvé un linge brodé rassurant sur un habitant du village."
		_:
			latest_clue_summary = "Je fouille les maisons pour rapporter des offrandes sur La Gran Ofrenda."

func _digest_dawn_clue(clue: String) -> void:
	if "complice Profano" in clue:
		for pid in suspicion.keys():
			if VeladorDirector.get_villager_name(pid) in clue:
				_adjust_suspicion(pid, 0.24)

func _add_journal_line(line: String) -> void:
	journal_entries.append(line)
	if journal_entries.size() > 10:
		journal_entries.pop_front()
	if body and body.notebook:
		var header := "Rôle déclaré : %s\n" % VeladorDirector.role_to_string(bluff_role if is_evil else apparent_role)
		var top_sus := _get_most_suspicious_living()
		var sus_line := ""
		if top_sus != -1 and float(suspicion.get(top_sus, 0.0)) >= 0.45:
			sus_line = "\nPrincipal suspect : %s (%d%%)" % [
				VeladorDirector.get_villager_name(top_sus),
				int(float(suspicion[top_sus]) * 100.0)
			]
		body.notebook.current_notes = header + "\n".join(journal_entries) + sus_line

func _adjust_suspicion(target_id: int, delta_val: float) -> void:
	if target_id == bot_id or not suspicion.has(target_id):
		return
	if is_evil and target_id == evil_partner_id:
		return
	suspicion[target_id] = clampf(float(suspicion[target_id]) + delta_val, 0.02, 0.98)

func _on_phase_changed(new_phase: GameStateMachine.Phase) -> void:
	if not multiplayer.is_server() or not GameStateMachine.match_active or not body:
		return
	# Ré-actualiser le vrai rôle au cas où El Traspaso ou La Viuda a promu ce bot en Nahual !
	if VeladorDirector.libro_de_almas.has(bot_id):
		true_role = VeladorDirector.libro_de_almas[bot_id]["vrai_role"]
		apparent_role = VeladorDirector.libro_de_almas[bot_id]["role_apparent"]
		is_evil = (true_role in VeladorDirector.CAMP_NAHUAL)

	_has_nav_target = false
	_look_focus = null
	_want_sprint = false
	body.set_bot_movement(Vector3.ZERO, null)

	match new_phase:
		GameStateMachine.Phase.DAY:
			_peeking_at_night = false
			_day_inspected_scene = false
			_think_timer = randf_range(1.2, 3.5)
			_speech_cooldown = randf_range(3.5, 9.0)
			if _spotted_night_prowler_house != -1 and body.is_alive:
				latest_clue_summary = "Depuis mon œilleton cette nuit, j'ai aperçu une silhouette rôder près de la Maison %d !" % _spotted_night_prowler_house
				_add_journal_line("Jour %d — %s" % [GameStateMachine.day_number, latest_clue_summary])
			if is_evil:
				_refresh_evil_day_bluff()
		GameStateMachine.Phase.TRIAL:
			_defended_this_trial = false
			_has_voted_current_nominee = -999
			_trial_action_timer = randf_range(4.0, 10.5)
			_look_focus = Vector3(0, 1.4, 0)
		GameStateMachine.Phase.NIGHT:
			_night_stage = 0
			_spotted_night_prowler_house = -1
			_think_timer = randf_range(2.2, 5.8)

func _refresh_evil_day_bluff() -> void:
	var victim := RoleActionsManager.last_night_victim_id
	var scapegoat := _pick_random_innocent_living()
	if scapegoat == -1:
		return
	var sname := VeladorDirector.get_villager_name(scapegoat)
	match bluff_role:
		VeladorDirector.Role.PADRE:
			latest_clue_summary = "Mon médaillon a lui d'une lueur ambre ce matin : l'un de mes voisins vivants cache quelque chose."
		VeladorDirector.Role.ADIVINA:
			latest_clue_summary = "Mon astrolabe a tourné au violet cette nuit en sondant les environs de %s !" % sname
		VeladorDirector.Role.CURANDERO:
			if victim != -1:
				latest_clue_summary = "J'avais protégé la porte de %s cette nuit, hélas le Nahual a frappé ailleurs..." % sname
		_:
			latest_clue_summary = "Je me méfie du comportement de %s près des maisons hier." % sname

func _physics_process(delta: float) -> void:
	if not multiplayer.is_server() or not GameStateMachine.match_active or not body:
		return
	if body.is_ragdolled():
		body.set_bot_movement(Vector3.ZERO, null)
		return

	if body.has_meta("last_slapped_by"):
		var attacker_id := int(body.get_meta("last_slapped_by", -1))
		body.remove_meta("last_slapped_by")
		if attacker_id != -1 and attacker_id != bot_id:
			_adjust_suspicion(attacker_id, 0.06)
			if body.is_alive and _speech_cooldown <= 0.0:
				_speech_cooldown = 7.5
				VoiceChatSystem.emit_speech(
					bot_id,
					"¡Ay! Gardez vos mains pour vous, %s !" % VeladorDirector.get_villager_name(attacker_id),
					false,
					{"tag": "slap_react"}
				)

	_speech_cooldown = maxf(0.0, _speech_cooldown - delta)
	_think_timer -= delta

	match GameStateMachine.current_phase:
		GameStateMachine.Phase.DAY:
			_process_day(delta)
		GameStateMachine.Phase.TRIAL:
			_process_trial(delta)
		GameStateMachine.Phase.NIGHT:
			_process_night(delta)
		_:
			body.set_bot_movement(Vector3.ZERO, null)
			return

	_execute_navigation(delta)

# === COMPORTEMENT DE JOUR ===

func _process_day(_delta: float) -> void:
	if _think_timer > 0.0:
		return
	_think_timer = randf_range(2.8, 5.4)

	# 1. Si El Padre vivant non-maléfique, dégainer brièvement et consulter le médaillon tôt dans la journée
	if body.is_alive and not is_evil and apparent_role == VeladorDirector.Role.PADRE:
		if not RoleActionsManager.used_day_padre_check.get(bot_id, false) and GameStateMachine.phase_timer < GameStateMachine.duration_day - 4.0:
			body.server_trigger_role_prop_draw(VeladorDirector.Role.PADRE, 2.6)
			var count := RoleActionsManager.server_padre_check(bot_id)
			if count != -1:
				_on_own_padre_result(count)
				return

	# 2. Si le bot est encore à l'intérieur de sa maison, ouvrir sa porte et sortir sur la place
	if _is_inside_own_house():
		_open_own_door()
		_set_destination(_get_plaza_stroll_point(), false)
		return

	# Observer au passage les accessoires de rôles en réserve visibles dans le décor (pour les Vecinos !)
	if body.is_alive and not is_evil:
		_scan_nearby_reserve_props()

	# 3. Si le bot porte déjà un objet de préparatif, gravir l'escalier Est (+X) ou Ouest (-X) du Kiosque pour le déposer sur La Gran Ofrenda !
	var prep_mgr := get_tree().get_first_node_in_group("ofrenda_prep_manager") as OfrendaPrepManager
	if body.is_alive and prep_mgr and prep_mgr.get_peer_carried_prep(bot_id) != -1:
		var ofrenda := get_tree().get_first_node_in_group("gran_ofrenda") as Node3D
		var altar_pos := ofrenda.global_position if ofrenda else Vector3(0.0, 1.16, 0.0)
		if body.global_position.distance_to(altar_pos) <= 3.8:
			prep_mgr.server_deposit_on_ofrenda(bot_id)
		elif body.global_position.y < 0.75 and (absf(body.global_position.z) > 1.35 or absf(body.global_position.x) > 6.2):
			var stair_side := 1.0 if body.global_position.x >= 0.0 else -1.0
			_set_destination(Vector3(stair_side * 5.75, 0.1, 0.0), false)
		else:
			var side_approach := 1.0 if body.global_position.x >= 0.0 else -1.0
			_set_destination(Vector3(side_approach * 2.1, altar_pos.y, randf_range(-0.4, 0.4)), false)
		return

	# 4. Enquête sur la scène de crime / carnets au sol / traces de boue
	if not _day_inspected_scene and GameStateMachine.day_number > 1:
		_day_inspected_scene = true
		if _try_handle_dropped_notebooks():
			return
		var victim_id := RoleActionsManager.last_night_victim_id
		if victim_id != -1 and GameStateMachine.house_doors.has(victim_id):
			var vdoor: DoorNode = GameStateMachine.house_doors[victim_id]
			if is_instance_valid(vdoor):
				_set_destination(_get_door_street_front(vdoor, 2.4), false)
				_inspect_footprints_clues()
				return

	# 5. Si El Charro authentique avec quasi-certitude (suspicion >= 0.87 au Jour 2+), dégainer le revolver et tirer !
	if body.is_alive and not is_evil and apparent_role == VeladorDirector.Role.CHARRO:
		if GameStateMachine.day_number >= 2 and not bool(VeladorDirector.libro_de_almas[bot_id]["tir_utilise"]):
			var prime := _get_most_suspicious_living()
			if prime != -1 and float(suspicion.get(prime, 0.0)) >= 0.87:
				var pnode := _find_actor(prime)
				if pnode and body.global_position.distance_to(pnode.global_position) <= 10.0:
					body.server_trigger_role_prop_draw(VeladorDirector.Role.CHARRO, 2.6)
					RoleActionsManager.server_charro_shot(bot_id, prime)
					return

	# 6. Opportunisme des Profanos : fouiller pour dérober l'un des 3 accessoires de rôles en réserve s'il n'y a pas de témoin !
	if body.is_alive and is_evil:
		if _try_evil_opportunism(prep_mgr):
			return

	# 7. Collecte physique d'offrandes (OFRENDA_PREP) pour achever La Ofrenda avant le Día de los Muertos
	var roll := randf()
	var prep_chance := 0.44 if (not is_evil and not VeladorDirector.is_ofrenda_complete()) else (0.14 if not VeladorDirector.is_ofrenda_complete() else 0.0)
	if roll < prep_chance and body.is_alive and prep_mgr:
		var nearest_prep := prep_mgr.get_nearest_spawn_record(body.global_position, OfrendaPrepManager.ItemType.OFRENDA_PREP)
		if not nearest_prep.is_empty():
			var ppos: Vector3 = nearest_prep["pos"]
			var sid := int(nearest_prep["spawn_id"])
			if body.global_position.distance_to(ppos) <= 2.8:
				prep_mgr.server_interact_world_item(bot_id, sid)
			else:
				_set_destination(ppos, false)
			return

	if roll < 0.78:
		var partner := _pick_conversation_partner()
		if partner:
			var dist := body.global_position.distance_to(partner.global_position)
			if dist > 2.6:
				var offset := (body.global_position - partner.global_position).normalized() * 1.9
				if offset.length_squared() < 0.1:
					offset = Vector3(1.8, 0, 0)
				_set_destination(partner.global_position + offset, false)
				_look_focus = partner.global_position
			else:
				_has_nav_target = false
				_look_focus = partner.global_position
				if _speech_cooldown <= 0.0:
					_initiate_social_exchange(str(partner.name).to_int(), partner.global_position)
			return

	# Sinon flâner naturellement sur la Plaza Mayor
	_set_destination(_get_plaza_stroll_point(), false)

func _on_own_padre_result(count: int) -> void:
	var neighbors := VeladorDirector.get_living_ring_neighbors(bot_id)
	var n_names: PackedStringArray = []
	for nid in neighbors:
		n_names.append(VeladorDirector.get_villager_name(nid))
		if count == 0:
			_adjust_suspicion(nid, -0.26)
		elif count == 1:
			_adjust_suspicion(nid, 0.25)
		else:
			_adjust_suspicion(nid, 0.48)
	var color_word := "bleu pur (0 menace)" if count == 0 else ("ambre (1 suspect)" if count == 1 else "rouge brûlant (2 suspects)")
	latest_clue_summary = "Mon médaillon d'El Padre a brillé %s concernant mes voisins (%s)." % [color_word, ", ".join(n_names)]
	_add_journal_line("Jour %d — %s" % [GameStateMachine.day_number, latest_clue_summary])

func _inspect_footprints_clues() -> void:
	for pid in GameStateMachine.house_doors:
		if pid == bot_id or not VeladorDirector.is_player_alive(pid):
			continue
		var door: DoorNode = GameStateMachine.house_doors[pid]
		if not is_instance_valid(door):
			continue
		var total_traces := FootprintManager.count_traces_near(door.global_position, 4.5, false)
		var petal_traces := FootprintManager.count_traces_near(door.global_position, 4.5, true)
		var mud_traces := total_traces - petal_traces
		if mud_traces >= 2:
			_adjust_suspicion(pid, 0.14)
			latest_clue_summary = "J'ai relevé des traces de boue fraîche près de la maison de %s !" % VeladorDirector.get_villager_name(pid)
			_add_journal_line("Jour %d — Traces de boue devant chez %s." % [GameStateMachine.day_number, VeladorDirector.get_villager_name(pid)])
			break

func _try_handle_dropped_notebooks() -> bool:
	var container := get_tree().get_first_node_in_group("dropped_notebooks")
	if not container or container.get_child_count() == 0:
		return false
	var nb := container.get_child(0) as DroppedNotebook
	if not nb:
		return false
	var dist := body.global_position.distance_to(nb.global_position)
	if dist > 2.4:
		_set_destination(nb.global_position, false)
		return true
	# Arrivé devant le carnet au sol
	if is_evil and not _any_witness_within(7.5):
		nb.request_destroy()
		return true
	# Lire les soupçons notés par le défunt
	var txt := nb.note_content
	for pid in suspicion.keys():
		var vname := VeladorDirector.get_villager_name(pid)
		if ("Principal suspect : " + vname) in txt:
			_adjust_suspicion(pid, 0.22)
			latest_clue_summary = "Le carnet retrouvé au sol désignait %s comme suspect !" % vname
			_add_journal_line("Carnet de %s lu : soupçonnait %s." % [nb.owner_name, vname])
	return false

func _scan_nearby_reserve_props() -> void:
	for item in get_tree().get_nodes_in_group("ofrenda_world_item"):
		if not (item is Node3D):
			continue
		var n3 := item as Node3D
		if int(n3.get_meta("item_type", 0)) != OfrendaPrepManager.ItemType.ALIBI_PROP:
			continue
		if body.global_position.distance_to(n3.global_position) <= 4.5:
			var r_id := int(n3.get_meta("sub_id", -1))
			if r_id != -1 and not discovered_absent_roles.has(r_id):
				discovered_absent_roles[r_id] = true
				var r_enum := r_id as VeladorDirector.Role
				var r_name := VeladorDirector.role_to_string(r_enum)
				var p_title := VeladorDirector.role_prop_title(r_enum)
				latest_clue_summary = "J'ai vu %s posé dans le village : le rôle %s n'a été attribué à personne !" % [p_title, r_name]
				_add_journal_line("Indice matériel : %s vu au sol (%s absent)." % [p_title, r_name])
				# Recouper avec les déclarations déjà entendues !
				for sp_id in heard_role_claims:
					if int(heard_role_claims[sp_id]) == r_id:
						_adjust_suspicion(sp_id, 0.48)

func _try_evil_opportunism(prep_mgr: OfrendaPrepManager) -> bool:
	if not prep_mgr or has_stolen_alibi_prop:
		return false
	if randf() < 0.35 and not _any_witness_within(7.5):
		var rec := prep_mgr.get_nearest_spawn_record(body.global_position, OfrendaPrepManager.ItemType.ALIBI_PROP)
		if not rec.is_empty():
			var ppos: Vector3 = rec["pos"]
			var sid := int(rec["spawn_id"])
			var role_id := int(rec["sub_id"])
			if body.global_position.distance_to(ppos) <= 2.8:
				if prep_mgr.server_interact_world_item(bot_id, sid):
					has_stolen_alibi_prop = true
					bluff_role = role_id as VeladorDirector.Role
					_update_evil_alibi_summary()
					_add_journal_line("Rôle déclaré : %s." % VeladorDirector.role_to_string(bluff_role))
			else:
				_set_destination(ppos, false)
			return true
	return false

func _initiate_social_exchange(partner_id: int, partner_pos: Vector3) -> void:
	var pname := VeladorDirector.get_villager_name(partner_id)
	var dist := body.global_position.distance_to(partner_pos)
	var can_whisper := dist <= 2.7

	# Complices maléfiques seuls ensemble : complotent en murmure !
	if is_evil and partner_id == evil_partner_id and can_whisper and not _any_other_witness_within(6.5, partner_id):
		var target := _pick_high_value_vecino_target()
		if target != -1:
			_speak(
				"Ne nous trahissons pas... Ce soir, occupons-nous de %s et faisons souffler le cierge d'un innocent sur La Ofrenda." % VeladorDirector.get_villager_name(target),
				true,
				{"tag": "evil_plot", "target_id": target}
			)
			return

	var top_sus := _get_most_suspicious_living()
	var top_score := float(suspicion.get(top_sus, 0.0)) if top_sus != -1 else 0.0

	# Si le bot a un indice précis, il le partage (et un Profano ayant dérobé un alibi peut le dégainer brièvement en bluff !)
	if not latest_clue_summary.is_empty() and randf() < 0.52:
		var use_whisper := can_whisper and (personality in ["prudente", "intuitive", "observatrice"] or randf() < 0.45)
		var role_shown := bluff_role if is_evil else apparent_role
		if is_evil and has_stolen_alibi_prop and body and randf() < 0.45:
			body.server_trigger_role_prop_draw(int(bluff_role), 2.6)
		var prefix := "Écoute bien %s, entre nous : " % pname if use_whisper else "%s, écoute ce que j'ai appris : " % pname
		_speak(
			prefix + latest_clue_summary,
			use_whisper,
			{"tag": "share_clue", "claimed_role": int(role_shown)}
		)
		return

	# Sinon exprimer un soupçon ou poser une question à l'interlocuteur
	if top_sus != -1 and top_sus != partner_id and top_score >= 0.50 and randf() < 0.55:
		var use_w := can_whisper and randf() < 0.40
		_speak(
			"%s, as-tu remarqué l'attitude étrange de %s ? Je ne lui fais pas confiance." % [pname, VeladorDirector.get_villager_name(top_sus)],
			use_w,
			{"tag": "accuse_hint", "accuse_id": top_sus}
		)
	else:
		_speak(
			"Dis-moi %s, quel est ton rôle au village ou qu'as-tu observé pour nous aider avant la veillée ?" % pname,
			false,
			{"tag": "ask_role", "addressed_id": partner_id}
		)

# === RÉACTION AUX PAROLES ENTENDUES (JOUEUR HUMAIN & AUTRES BOTS) ===

func _on_utterance_heard(payload: Dictionary) -> void:
	if not multiplayer.is_server() or not GameStateMachine.match_active or not body:
		return
	var speaker_id: int = payload["speaker_id"]
	if speaker_id == bot_id:
		return

	var my_ears := body.global_position + Vector3(0, 1.55, 0)
	if not VoiceChatSystem.can_bot_hear(my_ears, body.get_world_3d(), payload):
		return

	var meta: Dictionary = payload.get("meta", {})
	var tag := str(meta.get("tag", ""))

	# 1. Enregistrer les déclarations de rôles & détecter les doublons ou rôles vus en réserve !
	if meta.has("claimed_role"):
		var claimed := int(meta["claimed_role"]) as VeladorDirector.Role
		heard_role_claims[speaker_id] = claimed
		var my_known_role := apparent_role
		if not is_evil and discovered_absent_roles.has(int(claimed)):
			_adjust_suspicion(speaker_id, 0.52)
			_add_journal_line("%s prétend être %s alors que j'ai vu son accessoire en réserve !" % [
				VeladorDirector.get_villager_name(speaker_id), VeladorDirector.role_to_string(claimed)
			])
		elif not is_evil and claimed == my_known_role:
			# Quelqu'un usurpe MON rôle ! (ou l'un de nous est El Embrujado)
			_adjust_suspicion(speaker_id, 0.45)
			_add_journal_line("%s prétend être %s comme moi ! Mensonge probable !" % [
				VeladorDirector.get_villager_name(speaker_id), VeladorDirector.role_to_string(claimed)
			])
		else:
			for other_id in heard_role_claims:
				if other_id != speaker_id and heard_role_claims[other_id] == claimed:
					_adjust_suspicion(speaker_id, 0.22)
					_adjust_suspicion(other_id, 0.22)

	# 2. Prendre en compte un soupçon exprimé
	if meta.has("accuse_id"):
		var acc_id := int(meta["accuse_id"])
		var speaker_sus := float(suspicion.get(speaker_id, 0.3))
		if speaker_sus < 0.48:
			_adjust_suspicion(acc_id, 0.10)

	# 3. Si l'interlocuteur s'adresse directement à ce bot (ou pose une question à proximité immédiate)
	var addressed := int(meta.get("addressed_id", -1))
	var dist := my_ears.distance_to(payload["speaker_pos"])
	if (addressed == bot_id or (addressed == -1 and tag in ["ask_role", "ask_clue"] and dist <= 4.2)) and body.is_alive:
		_look_focus = payload["speaker_pos"]
		_schedule_reply(speaker_id, tag, bool(payload["is_whisper"]))

func _schedule_reply(asker_id: int, tag: String, whisper_mode: bool) -> void:
	var delay := randf_range(1.1, 2.3)
	var timer := get_tree().create_timer(delay)
	timer.timeout.connect(func() -> void:
		if not is_instance_valid(body) or not GameStateMachine.match_active:
			return
		var asker_name := VeladorDirector.get_villager_name(asker_id)
		var role_to_claim := bluff_role if is_evil else apparent_role
		# Les rôles précieux (Curandero, Adivina, Charro) préfèrent répondre en murmure si on est proche
		var asker_node := _find_actor(asker_id)
		var close_enough := asker_node != null and body.global_position.distance_to(asker_node.global_position) <= 2.9
		var reply_whisper := whisper_mode or (close_enough and role_to_claim in [VeladorDirector.Role.CURANDERO, VeladorDirector.Role.ADIVINA, VeladorDirector.Role.CHARRO])

		if tag == "ask_role":
			var txt := "%s, je suis %s. %s" % [
				asker_name,
				VeladorDirector.role_to_string(role_to_claim),
				latest_clue_summary if not latest_clue_summary.is_empty() else "Je garde l'œil ouvert."
			]
			VoiceChatSystem.emit_speech(bot_id, txt, reply_whisper, {"tag": "reply_role", "claimed_role": int(role_to_claim)})
		else:
			var top_s := _get_most_suspicious_living()
			var txt2 := latest_clue_summary if not latest_clue_summary.is_empty() else (
				"Pour l'instant, c'est %s qui m'inquiète le plus." % VeladorDirector.get_villager_name(top_s) if top_s != -1 else "Rien de certain encore, %s." % asker_name
			)
			VoiceChatSystem.emit_speech(bot_id, txt2, reply_whisper, {"tag": "reply_clue", "accuse_id": top_s})
	)

# === COMPORTEMENT AU PROCÈS ===

func _on_nomination_started(_accuser_id: int, p_accused_id: int, _req: int) -> void:
	_has_voted_current_nominee = -999
	if p_accused_id == bot_id and body and body.is_alive and not _defended_this_trial:
		_defended_this_trial = true
		var timer := get_tree().create_timer(randf_range(1.6, 3.0))
		timer.timeout.connect(func() -> void:
			if not is_instance_valid(body) or GameStateMachine.current_phase != GameStateMachine.Phase.TRIAL:
				return
			var claimed := bluff_role if is_evil else apparent_role
			var defense := "Écoutez-moi tous ! Ne soufflez pas mon cierge : je suis %s ! %s" % [
				VeladorDirector.role_to_string(claimed),
				latest_clue_summary if not latest_clue_summary.is_empty() else "Retirez vos pétales, ma flamme protège San Luto !"
			]
			VoiceChatSystem.emit_speech(bot_id, defense, false, {"tag": "defense", "claimed_role": int(claimed)})
		)

func _process_trial(delta: float) -> void:
	body.set_bot_movement(Vector3.ZERO, Vector3(0, 1.4, 0))
	_trial_action_timer -= delta
	if _trial_action_timer > 0.0:
		return
	_trial_action_timer = randf_range(3.2, 6.2)

	var trial_mgr := get_tree().get_first_node_in_group("trial_manager") as TrialManager
	if not trial_mgr or not trial_mgr.is_trial_active:
		return

	# 1. Si un accusé est actuellement sur l'estrade, décider de voter ou non
	if trial_mgr.accused_peer_id != -1 and _has_voted_current_nominee != trial_mgr.accused_peer_id:
		_has_voted_current_nominee = trial_mgr.accused_peer_id
		var acc_id := trial_mgr.accused_peer_id
		if acc_id == bot_id:
			trial_mgr.set_bot_vote(bot_id, false)
			return

		var should_vote := false
		var is_day_one := (GameStateMachine.day_number == 1)
		if not body.is_alive:
			if not VeladorDirector.has_used_ultima_vela(bot_id):
				should_vote = (float(suspicion.get(acc_id, 0.0)) >= 0.76) or (VeladorDirector.get_living_count() <= 4 and float(suspicion.get(acc_id, 0.0)) >= 0.58)
		elif is_evil:
			if acc_id == evil_partner_id:
				should_vote = false
			elif is_day_one:
				# Au Jour 1, les complices maléfiques ne votent pas aveuglément seuls pour ne pas se trahir !
				should_vote = (trial_mgr.vote_count >= 2 and randf() < 0.65)
			else:
				should_vote = randf() < 0.72
		else:
			# Au Jour 1, un villageois sensé exige une preuve solide (>= 0.68) avant d'éliminer quelqu'un !
			var threshold := 0.68 if is_day_one else 0.52
			should_vote = float(suspicion.get(acc_id, 0.0)) >= threshold

		trial_mgr.set_bot_vote(bot_id, should_vote)
		if should_vote and _speech_cooldown <= 0.0 and randf() < 0.55:
			_speak("Je dépose un pétale devant le cierge de %s : mes soupçons sont sérieux." % VeladorDirector.get_villager_name(acc_id), false, {"tag": "vote_yes"})
		elif not should_vote and is_day_one and _speech_cooldown <= 0.0 and randf() < 0.28:
			_speak("Pas assez de preuves contre %s dès le premier jour, je m'abstiens." % VeladorDirector.get_villager_name(acc_id), false, {"tag": "vote_no"})
		return

	# 2. Proposer une accusation uniquement si personne n'est déjà en cours de vote et si l'indice est sérieux !
	if body.is_alive and trial_mgr.accused_peer_id == -1 and not trial_mgr.accusers_today.has(bot_id):
		var is_day_one_nom := (GameStateMachine.day_number == 1)
		var candidate := _get_most_suspicious_living()
		if is_evil:
			# Au Jour 1, le Monstre évite de lancer la toute première accusation à l'aveugle !
			if is_day_one_nom:
				return
			candidate = _pick_random_innocent_living()
		if candidate != -1 and not trial_mgr.nominated_today.has(candidate):
			var score := 0.68 if is_evil else float(suspicion.get(candidate, 0.0))
			var min_nom := 0.68 if is_day_one_nom else 0.50
			if score >= min_nom:
				if trial_mgr.server_nominate(bot_id, candidate):
					var reason_txt := latest_clue_summary if not latest_clue_summary.is_empty() else "Plusieurs témoignages contredisent sa version !"
					VoiceChatSystem.emit_speech(
						bot_id,
						"Je désigne le cierge de %s sur La Ofrenda ! %s" % [VeladorDirector.get_villager_name(candidate), reason_txt],
						false,
						{"tag": "nominate", "accuse_id": candidate}
					)

# === COMPORTEMENT DE NUIT ===

func _process_night(_delta: float) -> void:
	if not body.is_alive:
		return

	var is_nocturnal := bot_id in GameStateMachine.nocturnal_peer_ids
	if not is_nocturnal:
		_process_night_indoors()
		return

	if _think_timer > 0.0 and _night_stage == 0:
		return

	match _night_stage:
		0:
			_select_night_targets()
			if _night_target_id == -1:
				_night_stage = 3
				return
			_open_own_door()
			if apparent_role == VeladorDirector.Role.ADIVINA and _night_target_b_id != -1:
				# L'Adivina sort sur le seuil de sa maison pour consulter les étoiles
				var door: DoorNode = GameStateMachine.house_doors.get(bot_id, null)
				if is_instance_valid(door):
					_set_destination(_get_door_street_front(door, 2.6), false)
				_night_stage = 1
			else:
				var t_door: DoorNode = GameStateMachine.house_doors.get(_night_target_id, null)
				if is_instance_valid(t_door):
					_set_destination(_get_door_street_front(t_door, 2.2), true)
					_night_stage = 1
				else:
					_night_stage = 3

		1:
			if not _has_nav_target or body.global_position.distance_to(_nav_target) <= 2.4:
				_perform_night_power()
				# Rentrer rapidement chez soi avant l'Aube !
				var home_spawn: Marker3D = GameStateMachine.house_spawns.get(bot_id, null)
				if is_instance_valid(home_spawn):
					_set_destination(home_spawn.global_position, true)
				_night_stage = 2

		2:
			if not _has_nav_target or body.global_position.distance_to(_nav_target) <= 1.6:
				_close_own_door()
				_night_stage = 3

		3:
			body.set_bot_movement(Vector3.ZERO, null)

func _process_night_indoors() -> void:
	# Les habitants enfermés chez eux s'approchent parfois de leur œilleton et peuvent apercevoir un rôdeur !
	if _spotted_night_prowler_house != -1:
		return
	var my_door: DoorNode = GameStateMachine.house_doors.get(bot_id, null)
	if not is_instance_valid(my_door):
		return
	for node in get_tree().get_nodes_in_group("players"):
		var other := node as PlayerController
		if not other or other == body or not other.is_alive:
			continue
		if other.global_position.distance_to(my_door.global_position) <= 8.5 and other.global_position.length() < 21.0:
			var oid := str(other.name).to_int()
			_spotted_night_prowler_house = VeladorDirector.get_villager_house_num(oid)
			_adjust_suspicion(oid, 0.22)
			break

func _select_night_targets() -> void:
	_night_target_id = -1
	_night_target_b_id = -1
	match apparent_role:
		VeladorDirector.Role.NAHUAL:
			_night_target_id = _pick_high_value_vecino_target()
		VeladorDirector.Role.YERBERA:
			_night_target_id = _pick_high_value_vecino_target()
		VeladorDirector.Role.CURANDERO:
			_night_target_id = _pick_least_suspicious_other()
		VeladorDirector.Role.ADIVINA:
			var cands := _get_living_others_sorted_by_suspicion()
			if cands.size() >= 2:
				_night_target_id = cands[0]
				_night_target_b_id = cands[1]

func _perform_night_power() -> void:
	if body:
		body.server_trigger_role_prop_draw(int(apparent_role), 2.6)
	match apparent_role:
		VeladorDirector.Role.NAHUAL:
			var t_door: DoorNode = GameStateMachine.house_doors.get(_night_target_id, null)
			var pos := t_door.global_position if is_instance_valid(t_door) else body.global_position
			RoleActionsManager.server_nahual_attack(bot_id, _night_target_id, pos)

		VeladorDirector.Role.YERBERA:
			RoleActionsManager.server_yerbera_poison(bot_id, _night_target_id)

		VeladorDirector.Role.CURANDERO:
			var t_door2: DoorNode = GameStateMachine.house_doors.get(_night_target_id, null)
			if is_instance_valid(t_door2):
				RoleActionsManager.server_curandero_protect(bot_id, _night_target_id, t_door2.global_position)
				latest_clue_summary = "J'ai tracé un cercle de pétales devant la porte de %s cette nuit." % VeladorDirector.get_villager_name(_night_target_id)
				_add_journal_line("Nuit %d — Pétales posés chez %s." % [GameStateMachine.day_number, VeladorDirector.get_villager_name(_night_target_id)])

		VeladorDirector.Role.ADIVINA:
			if _night_target_id != -1 and _night_target_b_id != -1:
				var positive := RoleActionsManager.server_adivina_check(bot_id, _night_target_id, _night_target_b_id)
				var na := VeladorDirector.get_villager_name(_night_target_id)
				var nb := VeladorDirector.get_villager_name(_night_target_b_id)
				if positive:
					_adjust_suspicion(_night_target_id, 0.30)
					_adjust_suspicion(_night_target_b_id, 0.30)
					latest_clue_summary = "Mon astrolabe a viré au violet entre %s et %s : l'un d'eux dégage une aura sombre !" % [na, nb]
				else:
					_adjust_suspicion(_night_target_id, -0.24)
					_adjust_suspicion(_night_target_b_id, -0.24)
					latest_clue_summary = "Mon astrolabe est resté vert pour %s et %s : aucun des deux n'est El Nahual." % [na, nb]
				_add_journal_line("Nuit %d — %s" % [GameStateMachine.day_number, latest_clue_summary])

# === NAVIGATION & MOUVEMENT FLUIDE AVEC ÉVITEMENT ===

func _set_destination(dest: Vector3, sprint: bool) -> void:
	_nav_target = dest
	_has_nav_target = true
	_want_sprint = sprint
	_look_focus = null

func _find_enclosing_house(world_pt: Vector3) -> SanLutoHouse:
	var village := get_tree().current_scene
	if not village:
		return null
	var hc := village.get_node_or_null("Houses")
	if not hc:
		return null
	for child in hc.get_children():
		if child is SanLutoHouse:
			var h := child as SanLutoHouse
			var lp := h.to_local(world_pt)
			if absf(lp.x) < 2.98 and lp.z > -3.68 and lp.z < 3.48:
				return h
	return null

func _execute_navigation(_delta: float) -> void:
	if not _has_nav_target:
		body.set_bot_movement(Vector3.ZERO, _look_focus)
		return

	var pos := body.global_position
	var flat_pos := Vector2(pos.x, pos.z)
	var flat_goal := Vector2(_nav_target.x, _nav_target.z)

	if flat_pos.distance_to(flat_goal) <= 0.85 and absf(pos.y - _nav_target.y) <= 0.95:
		_has_nav_target = false
		body.set_bot_movement(Vector3.ZERO, _look_focus)
		return

	var steer_goal := _nav_target
	var crossing_doorway := false

	# 1. Routage intelligent d'entrée/sortie pour TOUTES les maisons (habitées et maisons ouvertes !)
	var cur_house := _find_enclosing_house(pos)
	var dst_house := _find_enclosing_house(_nav_target)

	if cur_house != null and cur_house != dst_house:
		var d_out := cur_house.get_node_or_null("Door") as DoorNode
		if d_out and not d_out.is_locked:
			d_out.server_set_open(true)
		crossing_doorway = true
		var lp_in := cur_house.to_local(pos)
		if absf(lp_in.x - 1.20) > 0.45 and lp_in.z < 2.4:
			steer_goal = cur_house.to_global(Vector3(1.20, 0.30, 1.90))
		else:
			steer_goal = cur_house.to_global(Vector3(1.20, 0.05, 5.20))
	elif dst_house != null and cur_house != dst_house:
		var d_in := dst_house.get_node_or_null("Door") as DoorNode
		if d_in and not d_in.is_locked:
			d_in.server_set_open(true)
		var lp_out := dst_house.to_local(pos)
		if lp_out.z < 3.40:
			# Le bot est sur le côté ou derrière la maison : contourner largement jusqu'au perron avant !
			var side_s := 1.0 if lp_out.x >= 0.0 else -1.0
			steer_goal = dst_house.to_global(Vector3(side_s * 4.15, 0.05, 5.20))
		elif absf(lp_out.x - 1.20) > 0.55:
			steer_goal = dst_house.to_global(Vector3(1.20, 0.05, 5.10))
		else:
			crossing_doorway = true
			steer_goal = dst_house.to_global(Vector3(1.20, 0.30, 1.85))

	# 2. Accès propre aux escaliers Est/Ouest du Kiosque si la destination est sur le plateau central (r < 3.9m)
	var goal_on_kiosco := flat_goal.length() < 3.95 and _nav_target.y > 0.75
	if goal_on_kiosco and pos.y < 0.90:
		crossing_doorway = true
		var stair_s := 1.0 if pos.x >= 0.0 else -1.0
		if absf(pos.z) > 0.72 or absf(pos.x) > 6.4:
			steer_goal = Vector3(stair_s * 6.0, 0.05, 0.0)
		else:
			steer_goal = Vector3(stair_s * 2.4, 1.18, 0.0)

	var dir3 := (steer_goal - pos)
	dir3.y = 0.0
	if dir3.length_squared() < 0.001:
		body.set_bot_movement(Vector3.ZERO, _look_focus)
		return
	dir3 = dir3.normalized()

	# 3. Contournement large du soubassement octogonal en pierre du Kiosque (rayon 5.20m + marge = 5.95m) !
	if not goal_on_kiosco and pos.y < 0.75 and flat_pos.length() < 6.15:
		var radial_out := Vector3(pos.x, 0.0, pos.z).normalized()
		if radial_out.length_squared() > 0.01 and dir3.dot(radial_out) < 0.25:
			var tang := Vector3(-radial_out.z, 0.0, radial_out.x)
			if tang.dot(dir3) < 0.0:
				tang = -tang
			dir3 = (tang * 0.85 + radial_out * 0.35).normalized()

	# 4. Moustaches de détection d'obstacles à double hauteur (soubassement 0.55m + buste 1.15m)
	var space := body.get_world_3d().direct_space_state
	if space and body.is_alive and not crossing_doorway:
		var shin := pos + Vector3(0, 0.52, 0)
		var chest := pos + Vector3(0, 1.15, 0)
		var q_shin := PhysicsRayQueryParameters3D.create(shin, shin + dir3 * 1.65, 1, [body.get_rid()])
		var q_chest := PhysicsRayQueryParameters3D.create(chest, chest + dir3 * 1.65, 1, [body.get_rid()])
		if not space.intersect_ray(q_shin).is_empty() or not space.intersect_ray(q_chest).is_empty():
			var left_dir := dir3.rotated(Vector3.UP, 0.78)
			var right_dir := dir3.rotated(Vector3.UP, -0.78)
			var q_left := PhysicsRayQueryParameters3D.create(shin, shin + left_dir * 1.9, 1, [body.get_rid()])
			if space.intersect_ray(q_left).is_empty():
				dir3 = left_dir
			else:
				dir3 = right_dir

	var spd := PlayerController.SPEED_GHOST if not body.is_alive else (PlayerController.SPEED_SPRINT if _want_sprint else PlayerController.SPEED_WALK)
	body.set_bot_movement(dir3 * spd, _look_focus)

# === UTILITAIRES DE CIBLAGE ===

func _speak(text: String, whisper: bool, meta: Dictionary = {}) -> void:
	_speech_cooldown = randf_range(7.5, 14.0)
	VoiceChatSystem.emit_speech(bot_id, text, whisper, meta)

func _get_door_street_front(door: DoorNode, dist_out: float = 2.4) -> Vector3:
	if not is_instance_valid(door):
		return Vector3.ZERO
	var h := door.get_parent() as Node3D
	if h:
		return door.global_position + h.global_transform.basis.z.normalized() * dist_out
	return door.global_position

func _is_inside_own_house() -> bool:
	var door: DoorNode = GameStateMachine.house_doors.get(bot_id, null)
	if is_instance_valid(door) and door.get_parent() is Node3D:
		var h := door.get_parent() as Node3D
		var lp := h.to_local(body.global_position)
		return absf(lp.x) < 2.95 and lp.z > -3.9 and lp.z < 3.45
	var spawn: Marker3D = GameStateMachine.house_spawns.get(bot_id, null)
	if not is_instance_valid(spawn):
		return false
	return Vector2(body.global_position.x, body.global_position.z).distance_to(Vector2(spawn.global_position.x, spawn.global_position.z)) < 3.4

func _open_own_door() -> void:
	var door: DoorNode = GameStateMachine.house_doors.get(bot_id, null)
	if is_instance_valid(door) and not door.is_locked:
		door.server_set_open(true)

func _close_own_door() -> void:
	var door: DoorNode = GameStateMachine.house_doors.get(bot_id, null)
	if is_instance_valid(door):
		door.server_set_open(false)

func _get_plaza_stroll_point() -> Vector3:
	var angle := randf() * TAU
	var radius := randf_range(7.2, 15.5)
	return Vector3(cos(angle) * radius, 0.1, sin(angle) * radius)

func _pick_fiesta_station() -> FiestaTaskStation:
	var nodes := get_tree().get_nodes_in_group("fiesta_station")
	if nodes.is_empty():
		return null
	return nodes.pick_random() as FiestaTaskStation

func _pick_conversation_partner() -> PlayerController:
	var candidates: Array[PlayerController] = []
	for n in get_tree().get_nodes_in_group("players"):
		var pc := n as PlayerController
		if pc and pc != body and pc.is_alive and pc.global_position.length() < 26.5:
			candidates.append(pc)
	if candidates.is_empty():
		return null
	# Favoriser occasionnellement le joueur humain pour rendre le village très vivant autour de lui !
	for c in candidates:
		if str(c.name).to_int() == 1 and randf() < 0.42:
			return c
	return candidates.pick_random()

func _any_witness_within(radius: float) -> bool:
	for n in get_tree().get_nodes_in_group("players"):
		var pc := n as PlayerController
		if pc and pc != body and pc.is_alive:
			if pc.global_position.distance_to(body.global_position) <= radius:
				return true
	return false

func _any_other_witness_within(radius: float, allowed_id: int) -> bool:
	for n in get_tree().get_nodes_in_group("players"):
		var pc := n as PlayerController
		var pid := str(n.name).to_int()
		if pc and pc != body and pid != allowed_id and pc.is_alive:
			if pc.global_position.distance_to(body.global_position) <= radius:
				return true
	return false

func _get_most_suspicious_living() -> int:
	var best_id := -1
	var best_val := -1.0
	for pid in suspicion:
		if not VeladorDirector.is_player_alive(pid):
			continue
		if is_evil and pid == evil_partner_id:
			continue
		var v := float(suspicion[pid])
		if v > best_val:
			best_val = v
			best_id = pid
	return best_id

func _get_living_others_sorted_by_suspicion() -> Array[int]:
	var arr: Array[int] = []
	for pid in suspicion:
		if VeladorDirector.is_player_alive(pid):
			arr.append(pid)
	arr.sort_custom(func(a: int, b: int) -> bool: return float(suspicion[a]) > float(suspicion[b]))
	return arr

func _pick_least_suspicious_other() -> int:
	var best_id := -1
	var lowest := 999.0
	for pid in suspicion:
		if not VeladorDirector.is_player_alive(pid):
			continue
		var v := float(suspicion[pid])
		# Privilégier quelqu'un ayant déclaré un rôle d'info important
		if heard_role_claims.get(pid, -1) in [VeladorDirector.Role.PADRE, VeladorDirector.Role.ADIVINA]:
			v -= 0.25
		if v < lowest:
			lowest = v
			best_id = pid
	return best_id

func _pick_high_value_vecino_target() -> int:
	var priority: Array[int] = []
	var fallback: Array[int] = []
	for pid in VeladorDirector.ordre_maisons:
		if pid == bot_id or pid == evil_partner_id or not VeladorDirector.is_player_alive(pid):
			continue
		if VeladorDirector.libro_de_almas[pid]["vrai_role"] in VeladorDirector.CAMP_NAHUAL:
			continue
		if heard_role_claims.get(pid, -1) in [VeladorDirector.Role.PADRE, VeladorDirector.Role.ADIVINA, VeladorDirector.Role.CURANDERO, VeladorDirector.Role.CHARRO]:
			priority.append(pid)
		else:
			fallback.append(pid)
	if not priority.is_empty():
		return priority.pick_random()
	if not fallback.is_empty():
		return fallback.pick_random()
	return -1

func _pick_random_innocent_living() -> int:
	var cands: Array[int] = []
	for pid in VeladorDirector.ordre_maisons:
		if pid != bot_id and pid != evil_partner_id and VeladorDirector.is_player_alive(pid):
			if VeladorDirector.libro_de_almas[pid]["vrai_role"] not in VeladorDirector.CAMP_NAHUAL:
				cands.append(pid)
	return cands.pick_random() if not cands.is_empty() else -1

func _find_actor(peer_id: int) -> PlayerController:
	for n in get_tree().get_nodes_in_group("players"):
		if str(n.name).to_int() == peer_id:
			return n as PlayerController
	return null
