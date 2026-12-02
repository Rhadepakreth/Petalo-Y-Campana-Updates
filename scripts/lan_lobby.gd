extends Node

const DEFAULT_PORT := 7777
const MAX_CLIENTS := 11
const PORT_SEARCH_SPAN := 12
const AUTH_TIMEOUT_MS := 5000

@export var player_scene: PackedScene
@export var players_container: Node3D
@export var state_machine: GameStateMachine
@export var velador: VeladorDirector

var bootstrap: SanLutoBootstrap
var church_lobby: SanLutoChurchLobby

@export var all_house_doors: Array[DoorNode] = []
@export var all_house_spawns: Array[Marker3D] = []
var all_house_labels: Array[Label3D] = []

# Paramètres du salon choisis par l'hôte & pseudonymes des joueurs
var configured_player_count: int = 7
var configured_mode: VeladorDirector.GameMode = VeladorDirector.GameMode.CLASSIC_7
var is_in_church_lobby: bool = false
var is_public_salon: bool = true
var local_custom_player_name: String = ""
var custom_names_by_peer: Dictionary = {} # { peer_id: String }

# Réseau & Codes d'accès (Local 5 car. + Internet)
var bound_port: int = DEFAULT_PORT
var salon_local_code: String = ""
var salon_internet_code: String = ""
var host_lan_ip: String = "127.0.0.1"
var host_external_ip: String = ""
var upnp_status_text: String = ""
var discovery: SanLutoLanDiscovery

var peer: ENetMultiplayerPeer
var _active_bot_brains: Array[SanLutoBotBrain] = []
var _pending_auth_peers: Dictionary = {}   # { peer_id: connect_ticks_ms }
var _authenticated_peers: Dictionary = {}  # { peer_id: true }

var _pending_join_secret: String = ""
var _pending_join_is_public: bool = false
var _pending_join_active: bool = false

var _upnp_thread: Thread = null
var _upnp_cancel_flag: bool = false

signal player_list_changed(peer_ids: Array[int])
signal lobby_entered(is_host: bool, target_players: int)
signal lobby_settings_synced(target_players: int, day_s: float, trial_s: float, night_s: float)
signal salon_codes_updated(local_code: String, internet_code: String, is_public: bool, status_note: String)
signal join_rejected(reason: String)
signal join_status_changed(status_text: String)
signal connection_failed()
signal match_started()

func _ready() -> void:
	if not state_machine:
		state_machine = GameStateMachine
	if not velador:
		velador = VeladorDirector

	discovery = SanLutoLanDiscovery.new()
	discovery.name = "SanLutoLanDiscovery"
	add_child(discovery)

	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)

func _exit_tree() -> void:
	_join_upnp_thread()
	if discovery:
		discovery.stop_advertising()
		discovery.cancel_code_lookup()
	_close_active_peer()

func _process(_delta: float) -> void:
	if not multiplayer.has_multiplayer_peer() or not multiplayer.is_server():
		return
	if _pending_auth_peers.is_empty():
		return
	var now_ms := Time.get_ticks_msec()
	var timed_out: Array[int] = []
	for pid in _pending_auth_peers.keys():
		if now_ms - int(_pending_auth_peers[pid]) > AUTH_TIMEOUT_MS:
			timed_out.append(int(pid))
	for pid in timed_out:
		_pending_auth_peers.erase(pid)
		if peer and multiplayer.multiplayer_peer == peer:
			peer.disconnect_peer(pid, true)

func is_peer_authenticated(peer_id: int) -> bool:
	if peer_id == 1:
		return true
	return _authenticated_peers.has(peer_id)

func _close_active_peer() -> void:
	if discovery:
		discovery.stop_advertising()
		discovery.cancel_code_lookup()
	_pending_auth_peers.clear()
	_authenticated_peers.clear()
	if peer:
		peer.close()
		peer = null
	if multiplayer.has_multiplayer_peer():
		multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()

func _join_upnp_thread() -> void:
	_upnp_cancel_flag = true
	if _upnp_thread and _upnp_thread.is_started():
		_upnp_thread.wait_to_finish()
	_upnp_thread = null
	_upnp_cancel_flag = false

# --- CRÉATION DU SALON & ENTRÉE DANS L'ÉGLISE PAROISSIALE ---

func create_salon(
	target_players: int = 7,
	day_sec: float = 120.0,
	trial_sec: float = 75.0,
	night_sec: float = 50.0,
	mode: VeladorDirector.GameMode = VeladorDirector.GameMode.CLASSIC_7,
	open_lan_port: bool = true,
	port: int = DEFAULT_PORT,
	p_is_public: bool = true
) -> Error:
	if SanLutoBuildInfo.is_beta_edition():
		push_warning("[LanLobby] Création de salon refusée en Édition Bêta.")
		join_rejected.emit("Création de salon désactivée dans l'Édition Bêta.")
		return ERR_UNAUTHORIZED

	_join_upnp_thread()
	_close_active_peer()
	clear_actors()

	configured_player_count = clampi(target_players, 5, 12)
	configured_mode = mode
	is_public_salon = p_is_public
	bound_port = port
	salon_local_code = ""
	salon_internet_code = ""
	host_external_ip = ""
	upnp_status_text = ""
	state_machine.configure_durations(day_sec, trial_sec, night_sec)

	var network_ok := false
	if open_lan_port:
		for offset in range(PORT_SEARCH_SPAN + 1):
			var candidate := port + offset
			var try_peer := ENetMultiplayerPeer.new()
			var err := try_peer.create_server(candidate, MAX_CLIENTS)
			if err == OK:
				peer = try_peer
				peer.refuse_new_connections = false
				bound_port = candidate
				multiplayer.multiplayer_peer = peer
				network_ok = true
				break
			try_peer.close()
		if not network_ok:
			push_error("[LanLobby] Aucun port UDP libre entre %d et %d." % [port, port + PORT_SEARCH_SPAN])
			join_rejected.emit("Impossible d'ouvrir le serveur réseau (ports %d-%d occupés)." % [port, port + PORT_SEARCH_SPAN])
			return ERR_CANT_CREATE
	else:
		multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()

	is_in_church_lobby = true
	_pending_auth_peers.clear()
	_authenticated_peers = {1: true}
	custom_names_by_peer.clear()
	if not local_custom_player_name.strip_edges().is_empty():
		custom_names_by_peer[1] = local_custom_player_name.strip_edges()

	_spawn_human_in_church(1, 0)
	_refresh_lobby_directory()

	if network_ok:
		host_lan_ip = SanLutoLobbyCodes.detect_best_lan_ipv4()
		salon_local_code = SanLutoLobbyCodes.generate_local_code()
		salon_internet_code = SanLutoLobbyCodes.encode_internet_code(host_lan_ip, bound_port, salon_local_code)
		upnp_status_text = "Ouverture automatique du port Internet..."
		_update_discovery_beacon()
		salon_codes_updated.emit(salon_local_code, salon_internet_code, is_public_salon, upnp_status_text)

		var skip_upnp := ("--no-upnp" in OS.get_cmdline_args()) or ("--no-upnp" in OS.get_cmdline_user_args())
		if not skip_upnp:
			_upnp_thread = Thread.new()
			_upnp_thread.start(_thread_try_upnp_mapping.bind(bound_port, salon_local_code))
		else:
			upnp_status_text = "Code prêt (port %d)" % bound_port
			salon_codes_updated.emit(salon_local_code, salon_internet_code, is_public_salon, upnp_status_text)

	var ids := _get_human_peer_ids()
	player_list_changed.emit(ids)
	lobby_entered.emit(true, configured_player_count)
	return OK

func _thread_try_upnp_mapping(p_port: int, p_local_code: String) -> void:
	var ext_ip := ""
	var mapped_ok := false
	var status := "Code réseau prêt (UPnP indisponible — redirection manuelle UDP %d si derrière NAT strict)" % p_port

	if not _upnp_cancel_flag:
		var upnp := UPNP.new()
		var discover_res := upnp.discover(1400, 2, "InternetGatewayDevice")
		if discover_res == UPNP.UPNP_RESULT_SUCCESS and upnp.get_device_count() > 0 and not _upnp_cancel_flag:
			var map_res := upnp.add_port_mapping(p_port, p_port, "Petalo y Campana", "UDP")
			if map_res == UPNP.UPNP_RESULT_SUCCESS or map_res == UPNP.UPNP_RESULT_CONFLICT_WITH_OTHER_MAPPING:
				mapped_ok = true
			var queried := upnp.query_external_address()
			if not queried.is_empty() and SanLutoLobbyCodes._parse_ipv4(queried).size() == 4:
				ext_ip = queried
				if mapped_ok:
					status = "Port UDP %d ouvert automatiquement (UPnP actif · IP %s)" % [p_port, ext_ip]
				else:
					status = "IP Internet détectée (%s · port UDP %d)" % [ext_ip, p_port]

	if not _upnp_cancel_flag:
		call_deferred("_on_upnp_completed", ext_ip, mapped_ok, status, p_port, p_local_code)

func _on_upnp_completed(ext_ip: String, _mapped_ok: bool, status_msg: String, p_port: int, p_local_code: String) -> void:
	if not is_in_church_lobby or not multiplayer.is_server():
		return
	if p_local_code != salon_local_code or p_port != bound_port:
		return
	host_external_ip = ext_ip
	upnp_status_text = status_msg
	if not ext_ip.is_empty():
		salon_internet_code = SanLutoLobbyCodes.encode_internet_code(ext_ip, bound_port, salon_local_code)
	salon_codes_updated.emit(salon_local_code, salon_internet_code, is_public_salon, upnp_status_text)

func _update_discovery_beacon() -> void:
	if not discovery or not multiplayer.has_multiplayer_peer() or not multiplayer.is_server():
		return
	if not is_in_church_lobby or (state_machine and state_machine.match_active):
		discovery.stop_advertising()
		return
	var humans := _get_human_peer_ids().size()
	var can_join := (humans < configured_player_count)
	var closed_reason := "" if can_join else ("Ce salon est complet (%d/%d habitants)." % [configured_player_count, configured_player_count])
	var host_name := _resolve_display_name(1, str(SanLutoData.get_villager_profile(0)["name"]))
	var beacon := {
		"host": host_name,
		"players": humans,
		"max": configured_player_count,
		"mode": int(configured_mode),
		"ip": host_lan_ip,
		"port": bound_port,
		"is_public": is_public_salon,
		"joinable": can_join,
		"reason": closed_reason
	}
	if not discovery._advertising:
		discovery.start_advertising(beacon, salon_local_code)
	else:
		discovery.update_advertising(beacon)

func set_local_player_name(new_name: String) -> void:
	local_custom_player_name = new_name.strip_edges().left(24)

@rpc("any_peer", "call_local", "reliable")
func _rpc_register_client_name(desired_name: String) -> void:
	if multiplayer.has_multiplayer_peer() and not multiplayer.is_server():
		return
	var sender := multiplayer.get_remote_sender_id()
	if sender == 0:
		sender = 1
	if not is_peer_authenticated(sender):
		return
	var clean := desired_name.strip_edges().left(24)
	if not clean.is_empty():
		custom_names_by_peer[sender] = clean
		if is_in_church_lobby:
			_refresh_lobby_directory()
			_update_discovery_beacon()

# --- CONNEXIONS CLIENT (PUBLIQUE & PAR DOUBLE CODE) ---

func join_public_salon(ip: String, port: int = DEFAULT_PORT) -> Error:
	_pending_join_secret = ""
	_pending_join_is_public = true
	join_status_changed.emit("Connexion au salon public (%s:%d)..." % [ip, port])
	return join_game(ip, port)

func join_by_code(raw_code: String) -> void:
	var cleaned := SanLutoLobbyCodes.clean_code(raw_code)
	if cleaned.is_empty():
		join_rejected.emit("Saisissez un Code Local (5 caractères) ou un Code Internet.")
		return

	# 1. Code Local court à 5 caractères
	if SanLutoLobbyCodes.is_valid_local_code(cleaned):
		join_status_changed.emit("Recherche du salon local %s..." % cleaned)
		discovery.resolve_local_code(cleaned, func(res: Dictionary) -> void:
			if not bool(res.get("ok", false)):
				join_rejected.emit(str(res.get("error", "Salon local introuvable.")))
				return
			_pending_join_secret = str(res.get("secret", cleaned))
			_pending_join_is_public = false
			join_status_changed.emit("Connexion au salon local %s..." % cleaned)
			var err := join_game(str(res.get("ip", "127.0.0.1")), int(res.get("port", DEFAULT_PORT)))
			if err != OK:
				join_rejected.emit("Impossible de joindre l'hôte sur le réseau local.")
		)
		return

	# 2. Code Internet (ou ip:port#CODE)
	var decoded := SanLutoLobbyCodes.decode_internet_code(raw_code)
	if not bool(decoded.get("ok", false)):
		join_rejected.emit(str(decoded.get("error", "Code de salon invalide.")))
		return

	_pending_join_secret = str(decoded.get("secret", ""))
	_pending_join_is_public = false
	var target_ip := str(decoded.get("ip", "127.0.0.1"))
	var target_port := int(decoded.get("port", DEFAULT_PORT))
	join_status_changed.emit("Connexion via Internet (%s:%d)..." % [target_ip, target_port])
	var err := join_game(target_ip, target_port)
	if err != OK:
		join_rejected.emit("Impossible d'établir la connexion vers l'hôte.")

func join_game(ip: String = "127.0.0.1", port: int = DEFAULT_PORT) -> Error:
	_join_upnp_thread()
	_close_active_peer()
	clear_actors()
	_pending_join_active = true
	peer = ENetMultiplayerPeer.new()
	var err := peer.create_client(ip, port)
	if err != OK:
		_pending_join_active = false
		push_error("[LanLobby] Impossible de se connecter à %s:%d (err=%d)" % [ip, port, err])
		return err
	multiplayer.multiplayer_peer = peer
	return OK

func _on_connected_to_server() -> void:
	_rpc_authenticate_join.rpc_id(1, _pending_join_secret, local_custom_player_name, _pending_join_is_public)

@rpc("any_peer", "call_remote", "reliable")
func _rpc_authenticate_join(secret: String, desired_name: String, is_public_browser: bool) -> void:
	if not multiplayer.is_server():
		return
	var sender := multiplayer.get_remote_sender_id()
	if sender <= 1:
		return

	_pending_auth_peers.erase(sender)

	if not is_in_church_lobby or (state_machine and state_machine.match_active):
		_reject_peer_with_reason(sender, "La partie a déjà débuté.")
		return

	var current_humans := _get_human_peer_ids()
	if current_humans.size() >= configured_player_count:
		_reject_peer_with_reason(sender, "Ce salon est complet (%d/%d habitants)." % [configured_player_count, configured_player_count])
		return

	var clean_secret := SanLutoLobbyCodes.clean_code(secret)
	if not is_public_salon:
		if clean_secret != salon_local_code:
			_reject_peer_with_reason(sender, "Code de salon privé invalide.")
			return
	else:
		if not is_public_browser and not clean_secret.is_empty() and clean_secret != salon_local_code:
			_reject_peer_with_reason(sender, "Code de salon invalide.")
			return

	_authenticated_peers[sender] = true
	var clean_name := desired_name.strip_edges().left(24)
	if not clean_name.is_empty():
		custom_names_by_peer[sender] = clean_name

	var ids := _get_human_peer_ids()
	var seat_idx := maxi(0, ids.find(sender))
	_spawn_human_in_church(sender, seat_idx)
	_refresh_lobby_directory()
	_update_discovery_beacon()

	player_list_changed.emit(ids)
	_rpc_join_accepted.rpc_id(sender, configured_player_count, is_public_salon, salon_local_code, salon_internet_code)
	_rpc_sync_lobby_state.rpc(
		ids,
		configured_player_count,
		state_machine.duration_day,
		state_machine.duration_trial,
		state_machine.duration_night,
		is_public_salon
	)
	if church_lobby:
		state_machine._rpc_teleport_player.rpc_id(sender, church_lobby.get_spawn_transform(seat_idx))

func _reject_peer_with_reason(peer_id: int, reason: String) -> void:
	_authenticated_peers.erase(peer_id)
	_pending_auth_peers.erase(peer_id)
	_rpc_join_rejected.rpc_id(peer_id, reason)
	var p_ref := peer
	get_tree().create_timer(0.35).timeout.connect(func() -> void:
		if p_ref and multiplayer.multiplayer_peer == p_ref and peer_id in multiplayer.get_peers():
			p_ref.disconnect_peer(peer_id, false)
	)

@rpc("authority", "call_remote", "reliable")
func _rpc_join_accepted(target_players: int, p_is_public: bool, p_local_code: String, p_internet_code: String) -> void:
	_pending_join_active = false
	configured_player_count = target_players
	is_public_salon = p_is_public
	salon_local_code = p_local_code
	salon_internet_code = p_internet_code
	is_in_church_lobby = true
	salon_codes_updated.emit(salon_local_code, salon_internet_code, is_public_salon, "")
	lobby_entered.emit(false, configured_player_count)

@rpc("authority", "call_remote", "reliable")
func _rpc_join_rejected(reason: String) -> void:
	_pending_join_active = false
	is_in_church_lobby = false
	_close_active_peer()
	join_rejected.emit(reason)

func clear_actors() -> void:
	is_in_church_lobby = false
	if state_machine:
		state_machine.stop_match_loop()
	_active_bot_brains.clear()
	if players_container:
		for child in players_container.get_children():
			players_container.remove_child(child)
			child.free()
	var nb_container := get_tree().get_first_node_in_group("dropped_notebooks")
	if nb_container:
		for c in nb_container.get_children():
			c.queue_free()

func _on_peer_connected(peer_id: int) -> void:
	if multiplayer.is_server():
		# En attente d'authentification (_rpc_authenticate_join) avant tout spawn dans l'église
		_pending_auth_peers[peer_id] = Time.get_ticks_msec()

func _on_peer_disconnected(peer_id: int) -> void:
	if multiplayer.is_server():
		_pending_auth_peers.erase(peer_id)
		var was_auth := _authenticated_peers.has(peer_id)
		_authenticated_peers.erase(peer_id)
		custom_names_by_peer.erase(peer_id)
		if players_container:
			var player := players_container.get_node_or_null(str(peer_id))
			if player:
				player.queue_free()
		if was_auth:
			if is_in_church_lobby:
				_refresh_lobby_directory()
				_update_discovery_beacon()
			var ids := _get_human_peer_ids()
			player_list_changed.emit(ids)
			_rpc_sync_lobby_state.rpc(
				ids,
				configured_player_count,
				state_machine.duration_day,
				state_machine.duration_trial,
				state_machine.duration_night,
				is_public_salon
			)

func _on_connection_failed() -> void:
	_pending_join_active = false
	is_in_church_lobby = false
	_close_active_peer()
	connection_failed.emit()
	join_rejected.emit("Connexion impossible à l'hôte (délai dépassé ou port inaccessible).")

func _on_server_disconnected() -> void:
	var was_pending := _pending_join_active
	_pending_join_active = false
	var was_active := is_in_church_lobby or (state_machine and state_machine.match_active)
	is_in_church_lobby = false
	_close_active_peer()
	clear_actors()
	if was_pending:
		connection_failed.emit()
		join_rejected.emit("Connexion refusée ou interrompue par l'hôte.")
	elif was_active:
		connection_failed.emit()
		join_rejected.emit("L'hôte a fermé le salon.")

func _spawn_human_in_church(peer_id: int, seat_idx: int) -> PlayerController:
	if not player_scene or not players_container:
		push_error("[LanLobby] player_scene ou players_container manquant !")
		return null
	var existing := players_container.get_node_or_null(str(peer_id)) as PlayerController
	if existing:
		return existing
	var player := player_scene.instantiate() as PlayerController
	player.name = str(peer_id)
	player.is_bot = false
	player.add_to_group("players")
	players_container.add_child(player, true)
	if church_lobby:
		var xf := church_lobby.get_spawn_transform(seat_idx)
		player.global_transform = xf
		player.sync_net_pos = xf.origin
		player.sync_net_yaw = xf.basis.get_euler().y
	else:
		player.global_position = Vector3(0, 0.3, -90.0)
		player.sync_net_pos = player.global_position
	return player

func _resolve_display_name(peer_id: int, default_villager_name: String) -> String:
	var cname := str(custom_names_by_peer.get(peer_id, "")).strip_edges()
	if not cname.is_empty():
		return cname
	return default_villager_name

func _refresh_lobby_directory() -> void:
	# Donne dès le salon d'église leurs noms et avatars Día de Muertos aux joueurs présents !
	var ids := _get_human_peer_ids()
	var dir: Dictionary = {}
	for i in range(ids.size()):
		var pid := ids[i]
		var prof := SanLutoData.get_villager_profile(i)
		dir[pid] = {
			"name": _resolve_display_name(pid, str(prof["name"])),
			"title": prof["title"],
			"house_num": i + 1,
			"color": prof["color"],
			"model": prof["model"],
			"is_bot": false
		}
	velador.register_public_directory(dir)

func trigger_church_voice_test(origin_pos: Vector3) -> void:
	# Émet deux messages de test depuis l'alcôve de la nef pour calibrer les volumes Voix & Murmure !
	var local_p := get_tree().get_first_node_in_group("local_player") as Node3D
	if not local_p:
		return
	var dist := local_p.global_position.distance_to(origin_pos)
	VoiceChatSystem._rpc_deliver_speech(
		999,
		"Chantre de la Parroquia",
		Color(0.58, 0.88, 1.0),
		origin_pos + Vector3(0, 0.55, 0),
		"Réglage voix normale (12 m) : Que les cloches et les chants guident vos pas dans San Luto !",
		false,
		false
	)
	var timer := get_tree().create_timer(1.4)
	timer.timeout.connect(func() -> void:
		VoiceChatSystem._rpc_deliver_speech(
			999,
			"Chantre de la Parroquia",
			Color(0.82, 0.62, 1.0),
			origin_pos + Vector3(0, 0.55, 0),
			"Test de murmure secret (2.5 m) — approchez-vous à moins de 3 m ou écoutez à travers la cloison [Clic Droit] (distance actuelle : %.1f m)." % dist,
			true,
			false
		)
	)

# --- LANCEMENT DE LA PARTIE DEPUIS LE SALON D'ÉGLISE ---

func launch_from_lobby() -> void:
	if not multiplayer.is_server():
		return
	start_match(true, configured_player_count, configured_mode)

func start_solo_game(total_villagers: int = 7, mode: VeladorDirector.GameMode = VeladorDirector.GameMode.CLASSIC_7) -> void:
	if SanLutoBuildInfo.is_beta_edition():
		push_warning("[LanLobby] Partie solo hôte refusée en Édition Bêta.")
		return
	_join_upnp_thread()
	_close_active_peer()
	clear_actors()
	configured_player_count = clampi(total_villagers, 5, 12)
	configured_mode = mode
	is_public_salon = false
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	_authenticated_peers = {1: true}
	_spawn_human_in_church(1, 0)
	start_match(true, configured_player_count, configured_mode)

func _spawn_bot_player(bot_id: int, personality: String) -> PlayerController:
	if not player_scene or not players_container:
		return null
	var bot_node := player_scene.instantiate() as PlayerController
	bot_node.name = str(bot_id)
	bot_node.is_bot = true
	bot_node.add_to_group("players")
	players_container.add_child(bot_node, true)

	var brain := SanLutoBotBrain.new()
	brain.name = "BotBrain"
	brain.setup_bot(bot_id, bot_node, personality)
	bot_node.add_child(brain)
	_active_bot_brains.append(brain)
	return bot_node

func start_match(
	fill_with_bots: bool = true,
	target_count: int = 7,
	mode: VeladorDirector.GameMode = VeladorDirector.GameMode.CLASSIC_7
) -> void:
	if not multiplayer.is_server():
		return

	is_in_church_lobby = false
	if discovery:
		discovery.stop_advertising()

	var desired := clampi(target_count, 5, 12)
	configured_player_count = desired
	configured_mode = mode

	var layout_data := {"chosen_lots": [], "color_indices": []}
	if bootstrap:
		if not local_custom_player_name.strip_edges().is_empty():
			custom_names_by_peer[1] = local_custom_player_name.strip_edges()
		layout_data = bootstrap.rebuild_village_houses(desired)

	for b in _active_bot_brains:
		if is_instance_valid(b) and b.get_parent():
			players_container.remove_child(b.get_parent())
			b.get_parent().free()
	_active_bot_brains.clear()

	if not players_container.get_node_or_null("1"):
		_spawn_human_in_church(1, 0)

	var all_ids: Array[int] = _get_human_peer_ids()
	if fill_with_bots:
		var next_bot_id := 101
		while all_ids.size() < desired:
			var prof := SanLutoData.get_villager_profile(all_ids.size())
			_spawn_bot_player(next_bot_id, str(prof["personality"]))
			all_ids.append(next_bot_id)
			next_bot_id += 1

	var directory: Dictionary = {}
	state_machine.house_doors.clear()
	state_machine.house_spawns.clear()

	for i in range(all_ids.size()):
		var pid := all_ids[i]
		var prof := SanLutoData.get_villager_profile(i)
		var display_name := _resolve_display_name(pid, str(prof["name"]))
		directory[pid] = {
			"name": display_name,
			"title": prof["title"],
			"house_num": i + 1,
			"color": prof["color"],
			"model": prof["model"],
			"is_bot": (pid >= 101 and pid <= 199)
		}
		if i < all_house_doors.size():
			var door: DoorNode = all_house_doors[i]
			door.owner_peer_id = pid
			door.house_index = i + 1
			door.server_set_open(false)
			door.set_locked_server(false)
			state_machine.house_doors[pid] = door
		if i < all_house_spawns.size():
			state_machine.house_spawns[pid] = all_house_spawns[i]

	velador.register_public_directory(directory)
	_rpc_sync_village_and_plaques.rpc(
		layout_data["chosen_lots"],
		layout_data["color_indices"],
		directory,
		all_ids
	)
	velador.setup_match(all_ids, mode)

	for brain in _active_bot_brains:
		if is_instance_valid(brain):
			brain.initialize_for_match()

	state_machine._teleport_all_actors_home()
	state_machine.start_match_loop()
	_rpc_on_match_started.rpc(desired)

@rpc("authority", "call_local", "reliable")
func _rpc_sync_lobby_state(
	peer_ids: Array[int],
	target_players: int,
	day_s: float,
	trial_s: float,
	night_s: float,
	p_is_public: bool = true
) -> void:
	configured_player_count = target_players
	is_public_salon = p_is_public
	state_machine.duration_day = day_s
	state_machine.duration_trial = trial_s
	state_machine.duration_night = night_s
	player_list_changed.emit(peer_ids)
	lobby_settings_synced.emit(target_players, day_s, trial_s, night_s)

@rpc("authority", "call_local", "reliable")
func _rpc_sync_village_and_plaques(chosen_lots: Array, color_indices: Array, directory: Dictionary, ordered_ids: Array) -> void:
	if not bootstrap:
		return
	var typed_lots: Array[int] = []
	for v in chosen_lots:
		typed_lots.append(int(v))
	var typed_cols: Array[int] = []
	for c in color_indices:
		typed_cols.append(int(c))
	var typed_ids: Array[int] = []
	for pid in ordered_ids:
		typed_ids.append(int(pid))

	if not multiplayer.is_server():
		bootstrap.apply_village_layout(typed_lots, typed_cols)
		for i in range(mini(typed_ids.size(), all_house_doors.size())):
			all_house_doors[i].owner_peer_id = typed_ids[i]
			all_house_doors[i].house_index = i + 1

	bootstrap.update_all_player_plaques(directory, typed_ids)

@rpc("authority", "call_local", "reliable")
func _rpc_on_match_started(total_villagers: int) -> void:
	is_in_church_lobby = false
	configured_player_count = total_villagers
	match_started.emit()

func _get_human_peer_ids() -> Array[int]:
	var ids: Array[int] = [1]
	if multiplayer.has_multiplayer_peer():
		var active_peers := multiplayer.get_peers()
		for raw_id in active_peers:
			var id := int(raw_id)
			if _authenticated_peers.has(id) and id not in ids:
				ids.append(id)
	ids.sort()
	return ids
