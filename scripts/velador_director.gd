extends Node

# Casting des rôles de San Luto (Bible de conception Section 2.A & 2.B)
enum Role {
	# --- Noyau 7 Rôles ---
	NAHUAL,         # El Nahual (Démon / Fléau - Nuit)
	YERBERA,        # La Yerbera (Profano - Poison Nuit)
	EMBRUJADO,      # El Embrujado (Perdido - Croit être Padre ou Adivina)
	PADRE,          # El Padre (Vecino - Médaillon voisins Jour)
	CURANDERO,      # El Curandero (Vecino - Barrière de pétales Nuit)
	ADIVINA,        # La Adivina (Vecino - Astrolabe 2 cibles Nuit)
	CHARRO,         # El Charro (Vecino - Balle d'argent Jour/Procès)
	# --- Rôles Complémentaires de San Luto ---
	LAVANDERA,      # La Lavandera (Vecino - Aube 1 : 1 parmi 2 est un Vecino précis)
	ALGUACIL,       # El Alguacil (Vecino - Aube 1 : 1 parmi 2 est un Profano)
	PANADERO,       # El Panadero (Vecino - Aube 1 : paires adjacentes du camp Nahual)
	VETERANO,       # El Veterano (Vecino - Passif : immunisé à l'attaque nocturne du Nahual)
	ALCALDE,        # El Alcalde (Vecino - Passif : victoire à 3 vivants sans exécution)
	NOVICIA,        # La Novicia (Vecino - Procès : 1er accusateur Vecino exécuté)
	ERMITANO,       # El Ermitaño (Perdido - Peut apparaître comme membre du camp Nahual)
	MARTIR,         # El Mártir (Perdido - Si exécuté au procès, le camp Nahual gagne)
	VIUDA           # La Viuda (Profano - Si >=5 vivants quand Nahual exécuté, devient Nahual)
}

enum GameMode {
	CLASSIC_7,      # Les 7 rôles fondamentaux du prototype
	EXTENDED_BIBLE  # Tirage varié incluant les rôles complémentaires de la Bible
}

const CAMP_NAHUAL := [Role.NAHUAL, Role.YERBERA, Role.VIUDA]
const ROLES_PERDIDOS := [Role.EMBRUJADO, Role.ERMITANO, Role.MARTIR]
const ROLES_PROFANOS := [Role.YERBERA, Role.VIUDA]
const ROLES_NOCTURNES := [Role.NAHUAL, Role.YERBERA, Role.CURANDERO, Role.ADIVINA]
const ROLES_INFO := [Role.PADRE, Role.ADIVINA, Role.LAVANDERA, Role.ALGUACIL, Role.PANADERO]

# Pool de 10 rôles (2 Profanos : NAHUAL + YERBERA, et 8 Innocents / Perdidos)
const POOL_8_INNOCENTS_PERDIDOS: Array[Role] = [
	Role.PADRE,
	Role.CURANDERO,
	Role.ADIVINA,
	Role.CHARRO,
	Role.EMBRUJADO,
	Role.LAVANDERA,
	Role.ALGUACIL,
	Role.PANADERO
]

const HISTORY_FILE := "user://san_luto_role_history.cfg"

# El Libro de Almas : vérité serveur complète
var libro_de_almas: Dictionary = {}
var ordre_maisons: Array[int] = []
var faux_semblant_peer_id: int = -1
var game_mode: GameMode = GameMode.CLASSIC_7
var novicia_triggered: bool = false
var active_roles: Array[Role] = []
var reserve_roles: Array[Role] = [] # Les 3 rôles en réserve NON communiqués (accessoires physiques dans le village)
var nahual_bluff_roles: Array[Role] = [] # Alias rétrocompatible de reserve_roles côté serveur uniquement
var local_is_profano: bool = false

# Annuaire public des habitants (synchronisé à tous : nom, maison, couleur, modèle)
var public_directory: Dictionary = {} # { peer_id: { "name", "title", "house_num", "color", "model", "is_bot" } }

# Préparatifs de La Ofrenda avant le dernier jour (Día de los Muertos)
var fiesta_progress: float = 0.0
var ofrenda_prep_delivered: int = 0
var ofrenda_prep_required: int = 8
var dia_de_muertos_day: int = 5

@export var state_machine: GameStateMachine

signal roles_distributed(active_roles: Array, reserve_roles: Array)
signal ofrenda_prep_updated(delivered: int, required: int, progress: float)
signal role_assigned(peer_id: int, apparent_role: Role)
signal local_role_received(apparent_role: Role)
signal dawn_clue_received(clue_text: String)
signal directory_updated()
signal fiesta_progress_changed(progress: float)
signal padre_reading_result(peer_id: int, result: int)
signal adivina_result(peer_id: int, result: bool)
signal nightly_statuses_reset()
signal yerbera_poison_applied(yerbera_id: int, cible_id: int)
signal curandero_protection_applied(curandero_id: int, cible_id: int)
signal nahual_attack_resolved(cible_id: int, survit: bool)
signal charro_shot_resolved(charro_id: int, cible_id: int, touche: bool)
signal traspaso_triggered(new_nahual_id: int)

func register_public_directory(entries: Dictionary) -> void:
	public_directory = entries.duplicate(true)
	if multiplayer.has_multiplayer_peer() and multiplayer.is_server():
		_rpc_sync_directory.rpc(public_directory)
	else:
		directory_updated.emit()

@rpc("authority", "call_local", "reliable")
func _rpc_sync_directory(entries: Dictionary) -> void:
	public_directory = entries
	directory_updated.emit()

func get_villager_name(peer_id: int) -> String:
	if public_directory.has(peer_id):
		return str(public_directory[peer_id]["name"])
	return "Habitant #%d" % peer_id

func get_villager_house_num(peer_id: int) -> int:
	if public_directory.has(peer_id):
		return int(public_directory[peer_id]["house_num"])
	if libro_de_almas.has(peer_id):
		return int(libro_de_almas[peer_id]["maison_idx"]) + 1
	return 1

func get_villager_color(peer_id: int) -> Color:
	if public_directory.has(peer_id):
		return public_directory[peer_id]["color"] as Color
	return Color(0.9, 0.75, 0.45)

func is_profano(peer_id: int) -> bool:
	if libro_de_almas.has(peer_id):
		return libro_de_almas[peer_id]["vrai_role"] in CAMP_NAHUAL
	if peer_id == multiplayer.get_unique_id():
		return local_is_profano
	return false

func is_ofrenda_complete() -> bool:
	return ofrenda_prep_required > 0 and ofrenda_prep_delivered >= ofrenda_prep_required

func set_ofrenda_prep_state(delivered: int, required: int) -> void:
	if not multiplayer.is_server():
		return
	ofrenda_prep_required = maxi(1, required)
	ofrenda_prep_delivered = clampi(delivered, 0, ofrenda_prep_required)
	fiesta_progress = clampf(100.0 * float(ofrenda_prep_delivered) / float(ofrenda_prep_required), 0.0, 100.0)
	_rpc_sync_ofrenda_prep.rpc(ofrenda_prep_delivered, ofrenda_prep_required, fiesta_progress, dia_de_muertos_day)

	# Si El Nahual a déjà été éliminé et que les habitants viennent d'achever La Ofrenda avant le Día de los Muertos -> Victoire immédiate !
	if state_machine and state_machine.match_active and is_ofrenda_complete():
		var win_str := check_victory_conditions(false)
		if not win_str.is_empty():
			var trial_mgr := get_tree().get_first_node_in_group("trial_manager") as TrialManager
			if trial_mgr:
				trial_mgr._trigger_victory(win_str)

func add_fiesta_progress(amount: float) -> void:
	if not multiplayer.is_server():
		return
	fiesta_progress = clampf(fiesta_progress + amount, 0.0, 100.0)
	var equiv_delivered := int(round((fiesta_progress / 100.0) * float(maxi(1, ofrenda_prep_required))))
	ofrenda_prep_delivered = clampi(equiv_delivered, ofrenda_prep_delivered, ofrenda_prep_required)
	_rpc_sync_ofrenda_prep.rpc(ofrenda_prep_delivered, ofrenda_prep_required, fiesta_progress, dia_de_muertos_day)

@rpc("authority", "call_local", "reliable")
func _rpc_sync_ofrenda_prep(delivered: int, required: int, val: float, deadline_day: int) -> void:
	ofrenda_prep_delivered = delivered
	ofrenda_prep_required = required
	fiesta_progress = val
	dia_de_muertos_day = deadline_day
	ofrenda_prep_updated.emit(ofrenda_prep_delivered, ofrenda_prep_required, fiesta_progress)
	fiesta_progress_changed.emit(fiesta_progress)

func setup_match(peer_ids: Array[int], mode: GameMode = GameMode.CLASSIC_7) -> void:
	if not multiplayer.is_server():
		return
	# Brassage entropique fort à chaque nouvelle partie pour éviter toute répétition de graine
	seed(Time.get_ticks_usec() ^ int(Time.get_unix_time_from_system() * 1000.0) ^ randi())
	randomize()

	game_mode = mode
	novicia_triggered = false
	ordre_maisons = peer_ids.duplicate()
	var total_players := ordre_maisons.size()

	# Dernier jour = Día de los Muertos (ex: Jour 5 à 7 joueurs -> Jours 1..4 pour achever La Ofrenda !)
	dia_de_muertos_day = maxi(4, total_players - 2)
	ofrenda_prep_required = maxi(6, total_players + 1)
	ofrenda_prep_delivered = 0
	fiesta_progress = 0.0
	_rpc_sync_ofrenda_prep.rpc(ofrenda_prep_delivered, ofrenda_prep_required, fiesta_progress, dia_de_muertos_day)

	libro_de_almas.clear()
	active_roles.clear()
	reserve_roles.clear()
	nahual_bluff_roles.clear()

	var previous_human_role := _load_last_human_role()
	var roles_pool: Array[Role] = []
	var drawn_reserve: Array[Role] = []

	# Tirer les rôles actifs + les 3 rôles en réserve (en évitant de redonner au joueur #1 le même rôle 2 fois de suite)
	var human_idx := ordre_maisons.find(1)
	var role_factice: Role = Role.PADRE
	for _attempt in range(18):
		var built := _build_roles_and_bluffs(total_players, mode)
		roles_pool = built["in_play"] as Array[Role]
		drawn_reserve = (built["reserve"] as Array[Role]).duplicate()
		roles_pool.shuffle()

		# Si El Embrujado fait partie des rôles actifs, il croit être un rôle d'enquête (pioché en priorité dans la réserve)
		role_factice = Role.PADRE
		if Role.EMBRUJADO in roles_pool:
			var reserve_info: Array[Role] = []
			for uv in drawn_reserve:
				if uv in ROLES_INFO:
					reserve_info.append(uv)
			if human_idx != -1 and roles_pool[human_idx] == Role.EMBRUJADO and previous_human_role != -1 and reserve_info.size() > 1:
				reserve_info.erase(previous_human_role as Role)
			if not reserve_info.is_empty():
				role_factice = reserve_info.pick_random()
			else:
				var fallback_info: Array[Role] = [Role.PADRE, Role.ADIVINA, Role.LAVANDERA, Role.PANADERO, Role.ALGUACIL]
				for r_in in roles_pool:
					fallback_info.erase(r_in)
				role_factice = fallback_info.pick_random() if not fallback_info.is_empty() else Role.PADRE

		if human_idx == -1 or previous_human_role == -1:
			break
		var human_apparent: Role = role_factice if roles_pool[human_idx] == Role.EMBRUJADO else roles_pool[human_idx]
		if int(human_apparent) != previous_human_role:
			break

	active_roles = roles_pool.duplicate()
	drawn_reserve.shuffle()
	for i in range(mini(3, drawn_reserve.size())):
		reserve_roles.append(drawn_reserve[i])
		nahual_bluff_roles.append(drawn_reserve[i])

	var nocturnal_ids: Array[int] = []
	var candidats_vecinos: Array[int] = []

	for i in range(ordre_maisons.size()):
		var pid := ordre_maisons[i]
		var vrai_role: Role = roles_pool[i % roles_pool.size()]
		var role_apparent: Role = role_factice if vrai_role == Role.EMBRUJADO else vrai_role
		libro_de_almas[pid] = {
			"vrai_role": vrai_role,
			"role_apparent": role_apparent,
			"vivant": true,
			"empoisonne": false,
			"protege": false,
			"tir_utilise": false,
			"ultima_vela_used": false,
			"maison_idx": i,
			"dawn_clue": ""
		}
		if role_apparent in ROLES_NOCTURNES:
			nocturnal_ids.append(pid)
		if vrai_role not in CAMP_NAHUAL and vrai_role != Role.ADIVINA:
			candidats_vecinos.append(pid)
		role_assigned.emit(pid, role_apparent)

	if libro_de_almas.has(1):
		_save_last_human_role(int(libro_de_almas[1]["role_apparent"]))

	if not candidats_vecinos.is_empty():
		faux_semblant_peer_id = candidats_vecinos.pick_random()
	else:
		faux_semblant_peer_id = -1

	if state_machine:
		state_machine.nocturnal_peer_ids = nocturnal_ids

	# Générer les indices d'Aube 1 (SANS divulguer les 3 rôles en réserve : ils sont spawnaient physiquement dans le village !)
	_generate_dawn_clues()

	for pid in libro_de_almas:
		var apparent_int := int(libro_de_almas[pid]["role_apparent"])
		var clue_str := str(libro_de_almas[pid]["dawn_clue"])
		var profano_flag := is_profano(pid)
		if pid == 1 or not _is_bot_peer(pid):
			_rpc_receive_apparent_role.rpc_id(pid, apparent_int, clue_str, profano_flag)

	roles_distributed.emit(active_roles, reserve_roles)
	print_player_roles()

func _load_last_human_role() -> int:
	var cfg := ConfigFile.new()
	if cfg.load(HISTORY_FILE) == OK:
		return int(cfg.get_value("history", "last_role", -1))
	return -1

func _save_last_human_role(role_id: int) -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("history", "last_role", role_id)
	cfg.save(HISTORY_FILE)

func _is_bot_peer(peer_id: int) -> bool:
	if public_directory.has(peer_id):
		return bool(public_directory[peer_id].get("is_bot", false))
	return peer_id >= 101 and peer_id <= 199

func _build_roles_and_bluffs(count: int, mode: GameMode) -> Dictionary:
	# Cas standard (Pool de 10 rôles : 2 Profanos + 8 Innocents/Perdidos -> 7 actifs + 3 en réserve)
	if mode == GameMode.CLASSIC_7 and count <= 7:
		var pool_classic: Array[Role] = [Role.NAHUAL]
		if count >= 6:
			pool_classic.append(Role.YERBERA)
		var candidates_8: Array[Role] = POOL_8_INNOCENTS_PERDIDOS.duplicate()
		candidates_8.shuffle()
		var needed_innocents := maxi(0, count - pool_classic.size())
		var reserve_classic: Array[Role] = []
		for i in range(candidates_8.size()):
			if i < needed_innocents:
				pool_classic.append(candidates_8[i])
			else:
				reserve_classic.append(candidates_8[i])
		return {"in_play": pool_classic, "reserve": reserve_classic}

	# Mode étendu (8 à 12 joueurs) : conserve toujours au moins 3 rôles innocents/Perdidos en réserve !
	var pool: Array[Role] = [Role.NAHUAL]
	var profanos_candidates: Array[Role] = [Role.YERBERA, Role.VIUDA]
	profanos_candidates.shuffle()
	var nb_profanos := 0 if count <= 5 else (1 if count <= 9 else 2)
	for i in range(mini(nb_profanos, profanos_candidates.size())):
		pool.append(profanos_candidates[i])

	var extended_innocents: Array[Role] = [
		Role.PADRE, Role.CURANDERO, Role.ADIVINA, Role.CHARRO,
		Role.EMBRUJADO, Role.LAVANDERA, Role.ALGUACIL, Role.PANADERO,
		Role.VETERANO, Role.ALCALDE, Role.NOVICIA, Role.ERMITANO, Role.MARTIR
	]
	extended_innocents.shuffle()
	var needed := maxi(0, count - pool.size())
	var reserve_ext: Array[Role] = []
	for i in range(extended_innocents.size()):
		if i < needed:
			pool.append(extended_innocents[i])
		else:
			reserve_ext.append(extended_innocents[i])

	return {"in_play": pool, "reserve": reserve_ext}

func _generate_dawn_clues() -> void:
	# IMPORTANT (Spécification 2.A) : Les 3 rôles en réserve NE SONT PAS communiqués par texte !
	# Leurs 3 accessoires physiques sont placés dans le village par OfrendaPrepManager.
	var nahual_names: PackedStringArray = []
	var profano_names: PackedStringArray = []
	for pid in libro_de_almas:
		var vr: Role = libro_de_almas[pid]["vrai_role"]
		if vr == Role.NAHUAL:
			nahual_names.append("%s (M%d)" % [get_villager_name(pid), get_villager_house_num(pid)])
		elif vr in ROLES_PROFANOS:
			profano_names.append("%s (M%d)" % [get_villager_name(pid), get_villager_house_num(pid)])

	for pid in libro_de_almas:
		var p: Dictionary = libro_de_almas[pid]
		var role_app: Role = p["role_apparent"]
		var vrai_r: Role = p["vrai_role"]
		var altere := _is_altere(pid) and _get_vecinos_advantage_score() >= 0.0

		if vrai_r == Role.NAHUAL:
			var comp_txt := ", ".join(profano_names) if not profano_names.is_empty() else "Aucun complice (5 joueurs)"
			p["dawn_clue"] = "Pacte Nocturne — Votre complice Profano : %s.\nLes 3 rôles absents sont INCONNUS : fouillez les maisons ouvertes et recoins le Jour pour dérober [E] l'un des 3 accessoires en réserve et bluffer [Clic G] !" % comp_txt
			continue
		elif vrai_r in ROLES_PROFANOS:
			var nah_txt := ", ".join(nahual_names)
			p["dawn_clue"] = "Allégeance Secrète — El Nahual est %s (protégez-le !).\nFouillez le village le Jour pour dérober [E] l'un des 3 accessoires de rôles absents et forger votre alibi [Clic G] !" % nah_txt
			continue

		match role_app:
			Role.LAVANDERA:
				var targets := _pick_other_peers(pid, 2)
				if targets.size() == 2:
					var shown_role: Role = libro_de_almas[targets[0]]["role_apparent"]
					if altere or libro_de_almas[targets[0]]["vrai_role"] in CAMP_NAHUAL:
						shown_role = [Role.CURANDERO, Role.CHARRO, Role.PADRE, Role.VETERANO].pick_random()
					p["dawn_clue"] = "Indice de la Lavandière : entre %s (M%d) et %s (M%d), l'un est %s.\nAllez les interroger [C]/micro pour confirmer lequel dit vrai et innocenter un allié." % [
						get_villager_name(targets[0]), get_villager_house_num(targets[0]),
						get_villager_name(targets[1]), get_villager_house_num(targets[1]),
						role_to_string(shown_role)
					]
			Role.ALGUACIL:
				var profano_id := -1
				for other_id in libro_de_almas:
					if other_id != pid and (libro_de_almas[other_id]["vrai_role"] in ROLES_PROFANOS or libro_de_almas[other_id]["vrai_role"] == Role.ERMITANO):
						profano_id = other_id
						break
				var others := _pick_other_peers(pid, 2)
				if not altere and profano_id != -1 and others.size() >= 1:
					var decoy: int = others[0] if others[0] != profano_id else (others[1] if others.size() > 1 else pid)
					p["dawn_clue"] = "Indice de l'Alguacil : un complice Profano se cache entre %s (M%d) et %s (M%d).\nObservez leurs allées et venues et confrontez leurs alibis au Procès !" % [
						get_villager_name(profano_id), get_villager_house_num(profano_id),
						get_villager_name(decoy), get_villager_house_num(decoy)
					]
				elif others.size() == 2:
					p["dawn_clue"] = "Indice de l'Alguacil : un complice Profano se cache entre %s (M%d) et %s (M%d).\nObservez leurs allées et venues et confrontez leurs alibis au Procès !" % [
						get_villager_name(others[0]), get_villager_house_num(others[0]),
						get_villager_name(others[1]), get_villager_house_num(others[1])
					]
			Role.PANADERO:
				var pairs := _count_adjacent_evil_pairs()
				if altere:
					pairs = 1 if pairs == 0 else 0
				if pairs == 0:
					p["dawn_clue"] = "Indice du Boulanger : 0 paire de maisons consécutives maudites.\nAucun membre du camp d'El Nahual n'habite dans un numéro de maison qui touche celui d'un autre (ordre des maisons dans [Tab]) : si un coupable tombe, ses deux voisins de numéro sont donc probablement innocents !"
				elif pairs == 1:
					p["dawn_clue"] = "Indice du Boulanger : 1 paire de maisons consécutives maudites.\nDeux membres du camp d'El Nahual habitent deux maisons aux numéros qui se suivent (ex. M2 et M3, ou la dernière Maison et M1 — ordre visible dans [Tab]). Dès qu'un suspect est démasqué, surveillez ses voisins directs !"
				else:
					p["dawn_clue"] = "Indice du Boulanger : %d paires de maisons consécutives maudites.\nPlusieurs coupables du camp d'El Nahual vivent dans des numéros de maisons qui se suivent (voir l'ordre dans [Tab]). Recoupez cet indice avec El Padre et La Adivina !" % pairs

func _pick_other_peers(exclude_id: int, n: int) -> Array[int]:
	var arr: Array[int] = []
	for pid in ordre_maisons:
		if pid != exclude_id:
			arr.append(pid)
	arr.shuffle()
	return arr.slice(0, mini(n, arr.size()))

func _count_adjacent_evil_pairs() -> int:
	var total := ordre_maisons.size()
	if total < 2:
		return 0
	var pairs := 0
	for i in range(total):
		var a := ordre_maisons[i]
		var b := ordre_maisons[(i + 1) % total]
		var a_evil: bool = libro_de_almas[a]["vrai_role"] in CAMP_NAHUAL or libro_de_almas[a]["vrai_role"] == Role.ERMITANO
		var b_evil: bool = libro_de_almas[b]["vrai_role"] in CAMP_NAHUAL or libro_de_almas[b]["vrai_role"] == Role.ERMITANO
		if a_evil and b_evil:
			pairs += 1
	return pairs

@rpc("authority", "call_local", "reliable")
func _rpc_receive_apparent_role(role_apparent: int, clue_str: String, is_profano_flag: bool = false) -> void:
	local_is_profano = is_profano_flag
	var local_player := get_tree().get_first_node_in_group("local_player")
	if local_player and local_player.has_method("set_assigned_role"):
		local_player.set_assigned_role(role_apparent, is_profano_flag)
	local_role_received.emit(role_apparent as Role)
	if not clue_str.is_empty():
		dawn_clue_received.emit(clue_str)

func _get_vecinos_advantage_score() -> float:
	var vecinos_vivants := 0
	var nahual_vivants := 0
	var roles_info_actifs := 0
	for pid in libro_de_almas:
		var p: Dictionary = libro_de_almas[pid]
		if not p["vivant"]:
			continue
		if p["vrai_role"] in CAMP_NAHUAL:
			nahual_vivants += 1
		else:
			vecinos_vivants += 1
			if p["vrai_role"] in [Role.PADRE, Role.ADIVINA]:
				roles_info_actifs += 1
	return float(vecinos_vivants - (nahual_vivants * 2)) + (roles_info_actifs * 0.5)

func _is_altere(peer_id: int) -> bool:
	if not libro_de_almas.has(peer_id):
		return false
	var p: Dictionary = libro_de_almas[peer_id]
	return bool(p["empoisonne"]) or p["vrai_role"] == Role.EMBRUJADO

func _appears_evil_to_tools(peer_id: int) -> bool:
	if not libro_de_almas.has(peer_id):
		return false
	var r: Role = libro_de_almas[peer_id]["vrai_role"]
	return r in CAMP_NAHUAL or r == Role.ERMITANO

func resolve_padre_reading(peer_id: int) -> int:
	if not libro_de_almas.has(peer_id) or not libro_de_almas[peer_id]["vivant"]:
		return 0
	var vrai_compte := _count_nahual_living_neighbors(peer_id)
	var result: int = vrai_compte
	if _is_altere(peer_id) and _get_vecinos_advantage_score() >= 0.0:
		var fausses_options := [0, 1, 2].filter(func(v): return v != vrai_compte)
		result = fausses_options.pick_random()
	padre_reading_result.emit(peer_id, result)
	return result

func resolve_adivina_reading(peer_id: int, cible_a: int, cible_b: int) -> bool:
	if not libro_de_almas.has(peer_id) or not libro_de_almas[peer_id]["vivant"]:
		return false
	if not libro_de_almas.has(cible_a) or not libro_de_almas.has(cible_b):
		return false
	var vrai_resultat: bool = (
		libro_de_almas[cible_a]["vrai_role"] == Role.NAHUAL
		or libro_de_almas[cible_b]["vrai_role"] == Role.NAHUAL
		or libro_de_almas[cible_a]["vrai_role"] == Role.ERMITANO
		or libro_de_almas[cible_b]["vrai_role"] == Role.ERMITANO
		or cible_a == faux_semblant_peer_id
		or cible_b == faux_semblant_peer_id
	)
	var resultat: bool = vrai_resultat
	if _is_altere(peer_id) and _get_vecinos_advantage_score() >= 0.0:
		resultat = not vrai_resultat
	adivina_result.emit(peer_id, resultat)
	return resultat

func _count_nahual_living_neighbors(peer_id: int) -> int:
	var count := 0
	var idx: int = libro_de_almas[peer_id]["maison_idx"]
	var total := ordre_maisons.size()
	if total <= 1:
		return 0
	var checked: Array[int] = []
	for dir in [-1, 1]:
		for step in range(1, total):
			var check_idx := posmod(idx + (dir * step), total)
			var voisin_id := ordre_maisons[check_idx]
			if libro_de_almas[voisin_id]["vivant"]:
				if voisin_id not in checked:
					checked.append(voisin_id)
					if _appears_evil_to_tools(voisin_id):
						count += 1
				break
	return count

func get_living_ring_neighbors(peer_id: int) -> Array[int]:
	var result: Array[int] = []
	if not libro_de_almas.has(peer_id):
		return result
	var idx: int = libro_de_almas[peer_id]["maison_idx"]
	var total := ordre_maisons.size()
	if total <= 1:
		return result
	for dir in [-1, 1]:
		for step in range(1, total):
			var check_idx := posmod(idx + (dir * step), total)
			var voisin_id := ordre_maisons[check_idx]
			if libro_de_almas[voisin_id]["vivant"]:
				if voisin_id not in result:
					result.append(voisin_id)
				break
	return result

func reset_nightly_statuses() -> void:
	for pid in libro_de_almas:
		libro_de_almas[pid]["empoisonne"] = false
		libro_de_almas[pid]["protege"] = false
	nightly_statuses_reset.emit()

func apply_yerbera_poison(yerbera_id: int, cible_id: int) -> void:
	if not libro_de_almas.has(yerbera_id) or not libro_de_almas.has(cible_id):
		return
	if libro_de_almas[yerbera_id]["vrai_role"] == Role.YERBERA and libro_de_almas[yerbera_id]["vivant"]:
		libro_de_almas[cible_id]["empoisonne"] = true
		yerbera_poison_applied.emit(yerbera_id, cible_id)

func apply_curandero_protection(curandero_id: int, cible_id: int) -> void:
	if not libro_de_almas.has(curandero_id) or not libro_de_almas.has(cible_id):
		return
	# Bible 6.B : Si le Curandero est empoisonné, la barrière visuelle apparaît mais ne protège pas
	if libro_de_almas[curandero_id]["vrai_role"] == Role.CURANDERO and not _is_altere(curandero_id):
		if cible_id != curandero_id:
			libro_de_almas[cible_id]["protege"] = true
			curandero_protection_applied.emit(curandero_id, cible_id)

func resolve_nahual_attack(cible_id: int) -> int:
	# Retourne l'ID de la victime effectivement tuée, ou -1 si repoussé / immunisé
	if not libro_de_almas.has(cible_id) or not libro_de_almas[cible_id]["vivant"]:
		return -1
	if libro_de_almas[cible_id]["protege"]:
		nahual_attack_resolved.emit(cible_id, true)
		return -1
	# El Veterano (non altéré) est immunisé contre l'attaque nocturne
	if libro_de_almas[cible_id]["vrai_role"] == Role.VETERANO and not _is_altere(cible_id):
		nahual_attack_resolved.emit(cible_id, true)
		return -1
	# El Alcalde (non altéré) : El Velador peut dévier la mort sur un autre habitant si avantage Nahual
	var actual_victim := cible_id
	if libro_de_almas[cible_id]["vrai_role"] == Role.ALCALDE and not _is_altere(cible_id):
		for other_id in ordre_maisons:
			if other_id != cible_id and libro_de_almas[other_id]["vivant"] and libro_de_almas[other_id]["vrai_role"] not in CAMP_NAHUAL:
				actual_victim = other_id
				break
	libro_de_almas[actual_victim]["vivant"] = false
	nahual_attack_resolved.emit(actual_victim, false)
	return actual_victim

func resolve_charro_shot(charro_id: int, cible_id: int) -> bool:
	if not libro_de_almas.has(charro_id) or not libro_de_almas.has(cible_id):
		return false
	var charro: Dictionary = libro_de_almas[charro_id]
	if charro["tir_utilise"] or not charro["vivant"]:
		return false
	charro["tir_utilise"] = true
	if charro["vrai_role"] == Role.CHARRO and not _is_altere(charro_id):
		if libro_de_almas[cible_id]["vrai_role"] == Role.NAHUAL:
			libro_de_almas[cible_id]["vivant"] = false
			charro_shot_resolved.emit(charro_id, cible_id, true)
			return true
	charro_shot_resolved.emit(charro_id, cible_id, false)
	return false

func check_victory_conditions(no_execution_at_trial: bool = false, end_of_trial_check: bool = false) -> String:
	# Retourne "" si la partie continue, sinon "VECINOS|raison" ou "NAHUAL|raison"
	var living_total := 0
	var nahual_alive := false
	var alcalde_unpoisoned_alive := false

	for pid in libro_de_almas:
		var p: Dictionary = libro_de_almas[pid]
		if p["vivant"]:
			living_total += 1
			if p["vrai_role"] == Role.NAHUAL:
				nahual_alive = true
			if p["vrai_role"] == Role.ALCALDE and not _is_altere(pid):
				alcalde_unpoisoned_alive = true

	var cur_day := state_machine.day_number if state_machine else 1
	var prep_done := is_ofrenda_complete()

	# 1. Échéance du Día de los Muertos (dernier jour atteint sans avoir terminé les préparatifs de La Ofrenda !)
	if cur_day >= dia_de_muertos_day and not prep_done:
		return "NAHUAL|Le Día de los Muertos (Jour %d) s'est levé sur une Ofrenda inachevée (%d/%d offrandes) : les âmes s'égarent et El Nahual triomphe !" % [
			dia_de_muertos_day, ofrenda_prep_delivered, ofrenda_prep_required
		]

	# 2. Double condition cumulative de victoire pour Los Vecinos :
	#    El Nahual neutralisé (ou paix d'El Alcalde) ET préparatifs de La Ofrenda terminés (100%) avant le dernier jour !
	if not nahual_alive:
		if prep_done:
			return "VECINOS|El Nahual a été banni ET La Gran Ofrenda est achevée (%d/%d offrandes) avant le Día de los Muertos : San Luto resplendit !" % [
				ofrenda_prep_delivered, ofrenda_prep_required
			]
		if living_total <= 0:
			return "NAHUAL|Plus aucun habitant vivant ne subsiste pour achever La Gran Ofrenda avant le Día de los Muertos..."
		if end_of_trial_check and (cur_day + 1) >= dia_de_muertos_day:
			return "NAHUAL|La veille du Día de los Muertos s'achève avec une Ofrenda incomplète (%d/%d offrandes) : le rituel échoue !" % [
				ofrenda_prep_delivered, ofrenda_prep_required
			]
		# Sinon la partie se poursuit pour permettre aux survivants de déposer les dernières offrandes sur La Ofrenda !
		return ""

	if no_execution_at_trial and living_total == 3 and alcalde_unpoisoned_alive and prep_done:
		return "VECINOS|Sous l'autorité d'El Alcalde et devant une Ofrenda achevée, les 3 survivants dissipent la malédiction !"

	if living_total <= 2 and nahual_alive:
		return "NAHUAL|Il ne reste plus assez d'âmes à San Luto pour s'opposer à El Nahual..."

	if end_of_trial_check and cur_day >= dia_de_muertos_day and nahual_alive:
		return "NAHUAL|Le dernier soir du Día de los Muertos tombe et El Nahual rôde toujours parmi les vivants..."

	return ""

func get_living_count() -> int:
	var c := 0
	for pid in libro_de_almas:
		if libro_de_almas[pid]["vivant"]:
			c += 1
	return c

func get_player_role(peer_id: int) -> Role:
	if libro_de_almas.has(peer_id):
		return libro_de_almas[peer_id]["vrai_role"]
	return Role.NAHUAL

func get_player_apparent_role(peer_id: int) -> Role:
	if libro_de_almas.has(peer_id):
		return libro_de_almas[peer_id]["role_apparent"]
	return Role.NAHUAL

func is_player_alive(peer_id: int) -> bool:
	if libro_de_almas.has(peer_id):
		return bool(libro_de_almas[peer_id]["vivant"])
	return false

func is_player_altere(peer_id: int) -> bool:
	return _is_altere(peer_id)

func has_used_ultima_vela(peer_id: int) -> bool:
	if libro_de_almas.has(peer_id):
		return bool(libro_de_almas[peer_id]["ultima_vela_used"])
	return true

func consume_ultima_vela(peer_id: int) -> void:
	if libro_de_almas.has(peer_id):
		libro_de_almas[peer_id]["ultima_vela_used"] = true

func get_nahual_count() -> int:
	var count := 0
	for pid in libro_de_almas:
		if libro_de_almas[pid]["vivant"] and libro_de_almas[pid]["vrai_role"] in CAMP_NAHUAL:
			count += 1
	return count

func get_vecinos_count() -> int:
	var count := 0
	for pid in libro_de_almas:
		if libro_de_almas[pid]["vivant"] and libro_de_almas[pid]["vrai_role"] not in CAMP_NAHUAL:
			count += 1
	return count

func build_grimoire_summary() -> Array[Dictionary]:
	# Utilisé uniquement à la FIN de la partie pour révéler El Libro de Almas (style Grimoire BotC)
	var rows: Array[Dictionary] = []
	for pid in ordre_maisons:
		if not libro_de_almas.has(pid):
			continue
		var p: Dictionary = libro_de_almas[pid]
		rows.append({
			"peer_id": pid,
			"name": get_villager_name(pid),
			"house_num": get_villager_house_num(pid),
			"true_role": role_to_string(p["vrai_role"]),
			"apparent_role": role_to_string(p["role_apparent"]),
			"camp": role_camp_string(p["vrai_role"]),
			"alive": bool(p["vivant"]),
			"is_faux_semblant": (pid == faux_semblant_peer_id)
		})
	return rows

func print_player_roles() -> void:
	print("[VeladorDirector] === El Libro de Almas (San Luto) ===")
	for pid in ordre_maisons:
		var p: Dictionary = libro_de_almas[pid]
		var tags := ""
		if p["empoisonne"]:
			tags += " [empoisonné]"
		if p["vrai_role"] == Role.EMBRUJADO:
			tags += " [embrujado]"
		if pid == faux_semblant_peer_id:
			tags += " [faux-semblant]"
		print("  Maison %d - %s (#%d): %s (apparent: %s)%s" % [
			get_villager_house_num(pid), get_villager_name(pid), pid,
			role_to_string(p["vrai_role"]), role_to_string(p["role_apparent"]), tags
		])

func role_camp_string(role: Role) -> String:
	if role == Role.NAHUAL:
		return "El Nahual"
	if role in ROLES_PROFANOS:
		return "Los Profanos"
	if role in ROLES_PERDIDOS:
		return "Los Perdidos"
	return "Los Vecinos"

func role_description(role: Role) -> String:
	match role:
		Role.NAHUAL:
			return "Tueur nocturne (pouvoir actif la Nuit) : éliminez un habitant isolé la Nuit [Clic G], sabotez l'avancée de La Ofrenda [F] et volez un outil d'alibi le Jour [E] pour vous forger une couverture."
		Role.YERBERA:
			return "Complice empoisonneuse (pouvoir actif la Nuit) : approchez d'un habitant ou de sa porte la Nuit [Clic G] pour l'empoisonner et fausser tous ses indices (Médaillon, Astrolabe, etc.), afin de protéger El Nahual."
		Role.EMBRUJADO:
			return "Rôle trompeur : vous pensez posséder un don d'enquête, mais vos lectures peuvent être faussées par la malédiction. Confrontez toujours vos résultats avec ceux du reste du village avant de voter !"
		Role.PADRE:
			return "Enquêteur actif de Jour : appuyez sur [Clic G] une fois par jour pour consulter votre Médaillon ; il indique combien de vos deux voisins de maison vivants (Maison précédente et Maison suivante dans [Tab]) appartiennent au camp d'El Nahual."
		Role.CURANDERO:
			return "Protecteur actif de Nuit : sortez dans la rue la Nuit [E] et bénissez la porte d'un habitant [Clic G] pour le sauver si El Nahual tente de le tuer cette nuit-là."
		Role.ADIVINA:
			return "Voyante active de Nuit : appuyez sur [Clic G] la Nuit pour ouvrir votre Astrolabe et tester deux habitants : il révèle si El Nahual (ou un suspect assimilé) se trouve parmi ce duo."
		Role.CHARRO:
			return "Tireur justicier (1 seule balle d'argent) : visez un habitant en plein Jour ou au Procès et tirez [Clic G] pour l'abattre immédiatement. Gardez votre tir pour la cible la plus sûre !"
		Role.LAVANDERA:
			return "Rôle d'enquête passif (indice de début de partie) : aucun pouvoir à cliquer. Dès le Jour 1, votre Carnet [Tab] désigne deux habitants dont l'un porte avec certitude le rôle innocent indiqué : interrogez-les pour innocenter cet allié."
		Role.ALGUACIL:
			return "Rôle d'enquête passif (indice de début de partie) : aucun pouvoir à cliquer. Dès le Jour 1, votre Carnet [Tab] cite deux habitants parmi lesquels se cache un complice d'El Nahual : observez-les et exposez le coupable au Procès."
		Role.PANADERO:
			return "Rôle d'enquête passif (indice de début de partie) : aucun pouvoir à cliquer. Dès le Jour 1, vous connaissez le nombre de paires de maisons aux numéros qui se suivent (M1-M2, ..., dernière-M1 dans [Tab]) habitées par deux membres du camp d'El Nahual. Croisez ce chiffre avec les suspects découverts !"
		Role.VETERANO:
			return "Protecteur passif : vous ne craignez pas l'attaque nocturne d'El Nahual (vous y survivez automatiquement). N'hésitez pas à attirer les soupçons du monstre sur vous pendant les débats pour lui faire perdre une nuit."
		Role.ALCALDE:
			return "Pacificateur passif : si exactement 3 habitants restent en vie après un Procès sans exécution et que La Gran Ofrenda est achevée, le village remporte aussitôt la partie. Poussez à l'égalité des votes si 3 survivants sont innocents !"
		Role.NOVICIA:
			return "Pouvoir passif d'immunité : la toute première fois qu'un Vecino innocent désigne votre cierge au Procès pour vous accuser, il meurt foudroyé à votre place, prouvant aussitôt votre innocence au village."
		Role.ERMITANO:
			return "Innocent maudit (passif) : votre aura solitaire peut tromper les outils d'enquête (Astrolabe, Alguacil, Boulanger) et vous faire passer pour un membre du camp d'El Nahual. Préparez vos alibis !"
		Role.MARTIR:
			return "Rôle piège : si le village se laisse berner et exécute votre cierge au Procès, le camp d'El Nahual gagne instantanément ! Défendez votre vie à tout prix et collectez les offrandes [E]."
		Role.VIUDA:
			return "Héritière profane (camp du Nahual) : aidez El Nahual sans vous exposer ; s'il est exécuté au Procès alors qu'au moins 5 habitants vivent encore, vous devenez secrètement le nouvel El Nahual la nuit suivante."
	return ""

func build_role_reveal_briefing(role: Role, dawn_clue: String, _day_sec: float, _trial_sec: float, _night_sec: float, _total_players: int) -> Dictionary:
	var is_evil := role in CAMP_NAHUAL
	var is_nocturnal := role in ROLES_NOCTURNES
	var camp_label := "Camp d'El Nahual" if is_evil else (
		"Los Perdidos · Camp de San Luto" if role in ROLES_PERDIDOS else "Los Vecinos · Camp de San Luto"
	)

	var day_detail := ""
	var night_detail := ""
	match role:
		Role.NAHUAL:
			day_detail = "Fouillez les demeures ouvertes pour dérober un outil d'alibi [E] et bluffer [Clic G] ; simulez ou freinez La Ofrenda [F]."
			night_detail = "Votre porte s'ouvre la Nuit [E] : traquez et frappez un habitant isolé [Clic G], ou cédez la malédiction [Maj + Clic G]."
		Role.YERBERA:
			day_detail = "Dérobez un outil en réserve [E] pour feindre l'innocence [Clic G] et détournez les soupçons loin d'El Nahual."
			night_detail = "Votre porte s'ouvre la Nuit [E] : approchez d'un habitant ou de son seuil pour l'empoisonner [Clic G]."
		Role.VIUDA:
			day_detail = "Aidez discrètement El Nahual sans attirer l'attention, montrez votre voile [Clic G] ou volez un outil d'alibi [E]."
			night_detail = "Porte close tant qu'El Nahual vit ; guettez au Judas [E]. S'il tombe à 5+ vivants, vous reprenez la chasse !"
		Role.PADRE:
			day_detail = "Appuyez sur [Clic G] 1 fois/jour pour lire votre Médaillon (voisins de numéro), puis portez des offrandes au Kiosque [E]."
			night_detail = "Porte close : observez la rue par le Judas [E] ou collez l'oreille contre la porte [Clic D]."
		Role.CURANDERO:
			day_detail = "Portez des offrandes vers La Ofrenda [E], interrogez le village [C] et repérez qui protéger à la nuit tombée."
			night_detail = "Votre porte s'ouvre [E] : bénissez la porte d'une maison voisine [Clic G] pour bloquer l'attaque d'El Nahual."
		Role.ADIVINA:
			day_detail = "Recoupez vos visions nocturnes (dans [Tab]) avec les outils trouvés au sol et garnissez La Ofrenda [E]."
			night_detail = "Porte libre : ouvrez votre Astrolabe [Clic G] pour sonder deux âmes et vérifier si El Nahual s'y cache."
		Role.CHARRO:
			day_detail = "Gardez votre unique balle d'argent [Clic G] pour un coupable certain, et aidez à garnir La Ofrenda [E]."
			night_detail = "Porte close : guettez par le Judas [E] qui rôde dehors pendant la brume nocturne."
		Role.LAVANDERA, Role.ALGUACIL, Role.PANADERO:
			day_detail = "Pas de clic spécial : votre indice est déjà noté dans votre Carnet [Tab] ! Interrogez le village [C]/micro, brandissez votre objet [Clic G] pour prouver votre rôle et portez les offrandes [E]."
			night_detail = "Porte close : guettez la rue par le Judas [E] et écoutez les bruits dehors contre la porte [Clic D]."
		Role.VETERANO, Role.ALCALDE, Role.NOVICIA:
			day_detail = "Pouvoir passif automatique : récoltez des offrandes [E], débattez [C] et utilisez votre immunité ou votre rôle d'arbitre pour déstabiliser El Nahual."
			night_detail = "Porte close : surveillez les silhouettes par le Judas [E] ou écoutez derrière votre porte [Clic D]."
		Role.ERMITANO:
			day_detail = "Votre aura trompeuse peut inquiéter les enquêteurs : participez activement à La Ofrenda [E] et expliquez votre innocence."
			night_detail = "Porte close : guettez par le Judas [E] et repérez les véritables rôdeurs nocturnes."
		Role.MARTIR:
			day_detail = "Ne vous laissez JAMAIS accuser au Procès : montrez votre innocence en garnissant La Ofrenda [E] et en aidant les Vecinos !"
			night_detail = "Porte close : restez discret, observez par le Judas [E] et préparez votre défense."
		Role.EMBRUJADO:
			day_detail = "Agissez comme un enquêteur en portant les offrandes [E], tout en vérifiant vos pistes dans [Tab] avec les autres."
			night_detail = "Porte close : guettez par le Judas [E] et tendez l'oreille contre votre porte [Clic D]."

	var trial_detail := "Désignez un cierge suspect [E] ou [R], puis déposez votre Cempasúchil (Pétale de vote) [G] si vous voulez l'exécuter."

	var win_text := ""
	if is_evil:
		win_text = "Condition de victoire : éliminer les habitants jusqu'à la fin du village OU empêcher l'achèvement de La Ofrenda avant le Jour %d." % dia_de_muertos_day
	else:
		win_text = "Condition de victoire : démasquer El Nahual ET achever La Gran Ofrenda (%d offrandes) avant le Jour %d (Día de los Muertos)." % [ofrenda_prep_required, dia_de_muertos_day]

	return {
		"role_name": role_to_string(role),
		"camp_name": camp_label,
		"is_evil": is_evil,
		"is_nocturnal": is_nocturnal,
		"objective": role_description(role),
		"dawn_clue": dawn_clue,
		"phase_day": day_detail,
		"phase_trial": trial_detail,
		"phase_night": night_detail,
		"win_conditions": win_text,
		"lose_conditions": ""
	}

func get_live_action_guide(role: Role, phase: int, is_alive: bool) -> String:
	var local_uid := multiplayer.get_unique_id() if multiplayer.has_multiplayer_peer() else 1
	if not is_alive:
		var vela_left := not has_used_ultima_vela(local_uid)
		if phase == GameStateMachine.Phase.TRIAL:
			return "Il vous reste La Última Vela pour un ultime vote [G]." if vela_left else "Votre souffle spectral veille en silence sur le procès."
		return "Vous traversez les murs en esprit jusqu'à l'aube prochaine."

	match phase:
		GameStateMachine.Phase.DAY:
			match role:
				Role.PADRE:
					if not RoleActionsManager.local_day_padre_used:
						return "Consultez votre Médaillon [Clic G] (voisins dans [Tab]), puis portez les offrandes au Kiosque [E]."
					return "Fouillez les demeures ouvertes et garnissez La Ofrenda (Autel du Kiosque) [E]."
				Role.CHARRO:
					return "Garnissez La Ofrenda [E] ; gardez votre balle d'argent [Clic G] pour le vrai coupable."
				Role.NAHUAL:
					return "Dérobez un outil d'alibi [E] pour bluffer [Clic G] et sabotez La Ofrenda [F]."
				Role.YERBERA:
					return "Dérobez un outil d'alibi [E] pour feindre l'innocence [Clic G] et protégez El Nahual."
				Role.PANADERO, Role.LAVANDERA, Role.ALGUACIL:
					return "Relisez votre indice [Tab], comparez avec les voisins [C]/micro et portez des offrandes au Kiosque [E]."
				Role.MARTIR:
					return "Évitez tout soupçon au Procès ! Récoltez et déposez les offrandes sur La Ofrenda [E]."
				_:
					return "Fouillez les demeures ouvertes [E], conversez [C] et garnissez La Ofrenda au Kiosque [E]."

		GameStateMachine.Phase.TRIAL:
			var tm := get_tree().get_first_node_in_group("trial_manager") as TrialManager
			if tm and tm.accused_peer_id != -1:
				return "Votez sur La Ofrenda (Autel du Kiosque) [G] contre %s." % get_villager_name(tm.accused_peer_id)
			return "Rejoignez le Kiosque central et désignez un cierge suspect [E] ou [R]."

		GameStateMachine.Phase.NIGHT:
			var my_noct := (local_uid in GameStateMachine.nocturnal_peer_ids) or (role in ROLES_NOCTURNES)
			if not my_noct:
				return "Guettez la rue par le Judas [E] ou écoutez contre votre porte [Clic D]."
			if RoleActionsManager.local_night_action_used:
				return "Votre geste nocturne est accompli ; regagnez votre demeure avant l'aube."
			match role:
				Role.NAHUAL:
					return "Sortez dans la brume [E] et frappez une âme isolée [Clic G]."
				Role.YERBERA:
					return "Sortez dans la brume [E] et empoisonnez une demeure voisine [Clic G]."
				Role.CURANDERO:
					return "Sortez [E] et protégez la porte d'un voisin [Clic G]."
				Role.ADIVINA:
					return "Sondez deux âmes sous les étoiles avec votre astrolabe [Clic G]."
				_:
					return "Regagnez votre demeure avant les premières lueurs de l'aube."

	return "La cloche rassemble le village..."

func role_to_string(role: Role) -> String:
	match role:
		Role.NAHUAL: return "El Nahual (Monstre nocturne)"
		Role.YERBERA: return "La Yerbera (Complice empoisonneuse)"
		Role.EMBRUJADO: return "El Embrujado (Innocent envoûté)"
		Role.PADRE: return "El Padre (Prêtre enquêteur)"
		Role.CURANDERO: return "El Curandero (Guérisseur protecteur)"
		Role.ADIVINA: return "La Adivina (Voyante stellaire)"
		Role.CHARRO: return "El Charro (Tireur justicier)"
		Role.LAVANDERA: return "La Lavandera (Lavandière témoin)"
		Role.ALGUACIL: return "El Alguacil (Shérif enquêteur)"
		Role.PANADERO: return "El Panadero (Boulanger veilleur)"
		Role.VETERANO: return "El Veterano (Ancien invulnérable)"
		Role.ALCALDE: return "El Alcalde (Maire pacificateur)"
		Role.NOVICIA: return "La Novicia (Novice intouchable)"
		Role.ERMITANO: return "El Ermitaño (Ermite suspect)"
		Role.MARTIR: return "El Mártir (Martyr piège)"
		Role.VIUDA: return "La Viuda (Veuve héritière)"
	return "Inconnu"

func role_prop_title(role: Role) -> String:
	match role:
		Role.PADRE: return "Médaillon d'El Padre"
		Role.CURANDERO: return "Encensoir d'El Curandero"
		Role.ADIVINA: return "Astrolabe de La Adivina"
		Role.CHARRO: return "Revolver d'El Charro"
		Role.EMBRUJADO: return "Figurine maudite d'El Embrujado"
		Role.LAVANDERA: return "Battoir brodé de La Lavandera"
		Role.ALGUACIL: return "Étoile de cuivre d'El Alguacil"
		Role.PANADERO: return "Pelle à four d'El Panadero"
		Role.VETERANO: return "Scapulaire de fer d'El Veterano"
		Role.ALCALDE: return "Canne à pommeau d'El Alcalde"
		Role.NOVICIA: return "Rosaire blanc de La Novicia"
		Role.ERMITANO: return "Lanterne soufrée d'El Ermitaño"
		Role.MARTIR: return "Couronne d'épines d'El Mártir"
		Role.YERBERA: return "Fiole d'herbes de La Yerbera"
		Role.VIUDA: return "Voile noir de La Viuda"
		Role.NAHUAL: return "Griffe d'obsidienne d'El Nahual"
	return "Accessoire mystérieux"
