class_name OfrendaPrepManager
extends Node3D

# Gestionnaire serveur-autoritaire (synchronisé LAN) :
# - Spawne physiquement les 3 accessoires des rôles en réserve (ItemType.ALIBI_PROP)
# - Spawne les fournitures du Día de los Muertos (ItemType.OFRENDA_PREP) sur "prep_spawn_points"
# - Gère le ramassage universel [E] des préparatifs, le vol restreint aux Profanos [E] des alibis,
#   et le dépôt sur La Gran Ofrenda centrale.

enum ItemType {
	OFRENDA_PREP = 0,
	ALIBI_PROP = 1
}

enum PrepKind {
	VELADORAS = 0,
	CEMPASUCHIL = 1,
	PAN_DE_MUERTO = 2,
	PAPEL_PICADO = 3,
	COPAL = 4
}

const PREP_ITEMS_DATA := {
	PrepKind.VELADORAS: {
		"name": "Veladoras (Cierges d'offrande)",
		"glb": "res://assets/kit-dia-de-muertos/veladora-votives.glb",
		"ground_scale": 1.15,
		"hand_scale": 0.74,
		"color": Color(1.0, 0.82, 0.34)
	},
	PrepKind.CEMPASUCHIL: {
		"name": "Cempasúchil (Soucis d'offrande)",
		"glb": "res://assets/kit-dia-de-muertos/cempasuchil-pot.glb",
		"ground_scale": 0.92,
		"hand_scale": 0.38,
		"color": Color(1.0, 0.56, 0.08)
	},
	PrepKind.PAN_DE_MUERTO: {
		"name": "Pan de Muerto (Pain d'offrande)",
		"glb": "res://assets/kit-dia-de-muertos/pan-de-muerto-plate.glb",
		"ground_scale": 1.15,
		"hand_scale": 1.05,
		"color": Color(0.94, 0.72, 0.38)
	},
	PrepKind.PAPEL_PICADO: {
		"name": "Papel Picado (Guirlandes sacrées)",
		"glb": "res://assets/kit-dia-de-muertos/offerings-tray.glb",
		"ground_scale": 1.05,
		"hand_scale": 0.50,
		"color": Color(0.92, 0.38, 0.78)
	},
	PrepKind.COPAL: {
		"name": "Copal (Encens sacré)",
		"glb": "res://assets/kit-dia-de-muertos/copal-burner.glb",
		"ground_scale": 1.08,
		"hand_scale": 0.45,
		"color": Color(0.76, 0.84, 0.96)
	}
}

signal alibi_prop_discovered_by_vecino(role_id: int)
signal alibi_prop_stolen_by_profano(role_id: int)

var _spawned_nodes: Dictionary = {} # { spawn_id: Area3D }
var _server_spawn_records: Dictionary = {} # { spawn_id: Dictionary }
var _altar_decor_nodes: Array[Node3D] = []
var _next_spawn_id: int = 1

# État serveur autoritaire des joueurs
var carried_prep_by_peer: Dictionary = {}  # { peer_id: int (PrepKind ou -1) }
var stolen_alibis_by_peer: Dictionary = {} # { peer_id: Array[int] }
var active_alibi_by_peer: Dictionary = {}  # { peer_id: int (Role ou -1) }
var _vecino_noted_props: Dictionary = {}   # { "peer_role": true }

func _ready() -> void:
	add_to_group("ofrenda_prep_manager")
	VeladorDirector.roles_distributed.connect(_on_roles_distributed)
	RoleActionsManager.player_killed_at_night.connect(_on_player_died_drop_prep)
	call_deferred("_connect_trial_and_peers")

func _connect_trial_and_peers() -> void:
	var tm := get_tree().get_first_node_in_group("trial_manager") as TrialManager
	if tm and not tm.execution_resolved.is_connected(_on_trial_execution_drop_prep):
		tm.execution_resolved.connect(_on_trial_execution_drop_prep)
	if not multiplayer.peer_connected.is_connected(_on_peer_connected):
		multiplayer.peer_connected.connect(_on_peer_connected)

func _on_peer_connected(peer_id: int) -> void:
	if not multiplayer.is_server():
		return
	if not _server_spawn_records.is_empty():
		_rpc_sync_all_spawns.rpc_id(peer_id, _server_spawn_records.values())

func _on_roles_distributed(_active_roles: Array, p_reserve_roles: Array) -> void:
	if not multiplayer.is_server():
		return
	# Différé d'une frame pour s'assurer que toutes les maisons reconstruites ont enregistré leurs Marker3D
	call_deferred("server_spawn_match_items", p_reserve_roles)

func clear_all_items() -> void:
	for sid in _spawned_nodes:
		var node: Node = _spawned_nodes[sid]
		if is_instance_valid(node):
			node.queue_free()
	_spawned_nodes.clear()
	_server_spawn_records.clear()

	for d in _altar_decor_nodes:
		if is_instance_valid(d):
			d.queue_free()
	_altar_decor_nodes.clear()

	carried_prep_by_peer.clear()
	stolen_alibis_by_peer.clear()
	active_alibi_by_peer.clear()
	_vecino_noted_props.clear()

	for p in get_tree().get_nodes_in_group("players"):
		if p is PlayerController:
			(p as PlayerController).reset_held_items_state()

func server_spawn_match_items(p_reserve_roles: Array) -> void:
	if not multiplayer.is_server():
		return
	clear_all_items()
	_next_spawn_id = 1

	var raw_markers := get_tree().get_nodes_in_group("prep_spawn_points")
	var open_markers: Array[Marker3D] = []
	var house_markers: Array[Marker3D] = []

	for m in raw_markers:
		if m is Marker3D and is_instance_valid(m):
			var mk := m as Marker3D
			if _is_inside_habited_house(mk):
				house_markers.append(mk)
			else:
				open_markers.append(mk)

	open_markers.shuffle()
	house_markers.shuffle()

	# Mélanger tous les points disponibles tout en garantissant que les 3 accessoires en réserve
	# soient répartis entre maisons ouvertes / recoins accessibles dès le Jour 1 !
	var all_markers: Array[Marker3D] = []
	all_markers.append_array(open_markers)
	all_markers.append_array(house_markers)
	all_markers.shuffle()

	var used_positions: Array[Vector3] = []
	var chosen_markers: Array[Marker3D] = []
	for mk in all_markers:
		var pos := mk.global_position
		var duplicate_spot := false
		for up in used_positions:
			if up.distance_to(pos) < 1.0:
				duplicate_spot = true
				break
		if not duplicate_spot:
			used_positions.append(pos)
			chosen_markers.append(mk)

	var marker_cursor := 0

	# 1. Spawner les 3 accessoires des rôles en réserve (ItemType.ALIBI_PROP)
	for r_var in p_reserve_roles:
		if marker_cursor >= chosen_markers.size():
			break
		var mk := chosen_markers[marker_cursor]
		marker_cursor += 1
		var sid := _next_spawn_id
		_next_spawn_id += 1
		_server_spawn_records[sid] = {
			"spawn_id": sid,
			"item_type": int(ItemType.ALIBI_PROP),
			"sub_id": int(r_var),
			"pos": mk.global_position,
			"yaw": mk.global_rotation_degrees.y
		}

	# 2. Spawner les objets de préparatifs de La Ofrenda (ItemType.OFRENDA_PREP)
	#    On spawne un surplus (+5 au-delà du quota requis) pour récompenser la fouille sans blocage.
	var prep_quota_on_map := mini(chosen_markers.size() - marker_cursor, VeladorDirector.ofrenda_prep_required + 5)
	for i in range(maxi(0, prep_quota_on_map)):
		var mk2 := chosen_markers[marker_cursor]
		marker_cursor += 1
		var sid2 := _next_spawn_id
		_next_spawn_id += 1
		var kind := i % PREP_ITEMS_DATA.size()
		_server_spawn_records[sid2] = {
			"spawn_id": sid2,
			"item_type": int(ItemType.OFRENDA_PREP),
			"sub_id": kind,
			"pos": mk2.global_position,
			"yaw": randf_range(0.0, 360.0)
		}

	_rpc_sync_all_spawns.rpc(_server_spawn_records.values())

func _is_inside_habited_house(n: Node) -> bool:
	var cur := n.get_parent()
	while cur:
		if cur is SanLutoHouse:
			return true
		cur = cur.get_parent()
	return false

@rpc("authority", "call_local", "reliable")
func _rpc_sync_all_spawns(records: Array) -> void:
	for sid in _spawned_nodes:
		var old_n: Node = _spawned_nodes[sid]
		if is_instance_valid(old_n):
			old_n.queue_free()
	_spawned_nodes.clear()

	for rec_var in records:
		if rec_var is Dictionary:
			_instantiate_world_item(rec_var as Dictionary)

@rpc("authority", "call_local", "reliable")
func _rpc_add_single_spawn(rec: Dictionary) -> void:
	_instantiate_world_item(rec)

func _instantiate_world_item(rec: Dictionary) -> void:
	var sid := int(rec["spawn_id"])
	var itype := int(rec["item_type"])
	var sub_id := int(rec["sub_id"])
	var pos: Vector3 = rec["pos"]
	var yaw := float(rec.get("yaw", 0.0))

	var area := Area3D.new()
	area.name = "WorldItem_%d" % sid
	area.add_to_group("ofrenda_world_item")
	area.collision_layer = 4
	area.collision_mask = 0
	area.set_meta("spawn_id", sid)
	area.set_meta("item_type", itype)
	area.set_meta("sub_id", sub_id)
	add_child(area)
	area.global_position = pos
	area.rotation_degrees.y = yaw

	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.95, 0.95, 0.95)
	cs.shape = box
	cs.position = Vector3(0, 0.35, 0)
	area.add_child(cs)

	if itype == ItemType.OFRENDA_PREP:
		var vis := build_prep_visual(sub_id, false)
		area.add_child(vis)
		var min_y := compute_node_min_y(vis)
		vis.position = Vector3(0.0, -min_y, 0.0)
		var glow := OmniLight3D.new()
		glow.position = Vector3(0, 0.45, 0)
		var pinfo: Dictionary = PREP_ITEMS_DATA.get(sub_id, PREP_ITEMS_DATA[PrepKind.VELADORAS])
		glow.light_color = pinfo["color"] as Color
		glow.light_energy = 0.85
		glow.omni_range = 2.8
		area.add_child(glow)
	else:
		# Accessoire de rôle en réserve posé sur un petit coussin rituel sombre (haut à y=0.050)
		var cushion := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.22
		cyl.bottom_radius = 0.25
		cyl.height = 0.05
		cushion.mesh = cyl
		cushion.position = Vector3(0, 0.025, 0)
		var cmat := StandardMaterial3D.new()
		cmat.albedo_color = Color(0.24, 0.12, 0.28)
		cmat.roughness = 0.85
		cushion.material_override = cmat
		area.add_child(cushion)

		var prop_vis := build_role_prop_visual(sub_id, false)
		area.add_child(prop_vis)
		var prop_min_y := compute_node_min_y(prop_vis)
		prop_vis.position = Vector3(0.0, 0.050 - prop_min_y, 0.0)

		var p_glow := OmniLight3D.new()
		p_glow.position = Vector3(0, 0.42, 0)
		p_glow.light_color = Color(0.95, 0.78, 0.42)
		p_glow.light_energy = 0.95
		p_glow.omni_range = 2.6
		area.add_child(p_glow)

	_spawned_nodes[sid] = area

# === INTERACTIONS JOUEURS & BOTS (SERVEUR AUTORITAIRE) ===

@rpc("any_peer", "call_local", "reliable")
func request_interact_world_item(spawn_id: int) -> void:
	if multiplayer.has_multiplayer_peer() and not multiplayer.is_server():
		return
	var sender := multiplayer.get_remote_sender_id()
	if sender == 0:
		sender = 1
	server_interact_world_item(sender, spawn_id)

func server_interact_world_item(peer_id: int, spawn_id: int) -> bool:
	if not multiplayer.is_server():
		return false
	if not VeladorDirector.is_player_alive(peer_id):
		return false
	if not _server_spawn_records.has(spawn_id):
		return false

	var pnode := _find_player(peer_id)
	var rec: Dictionary = _server_spawn_records[spawn_id]
	var item_pos: Vector3 = rec["pos"]
	if pnode and pnode.global_position.distance_to(item_pos) > 6.0:
		return false

	var itype := int(rec["item_type"])
	var sub_id := int(rec["sub_id"])

	if itype == ItemType.OFRENDA_PREP:
		if int(carried_prep_by_peer.get(peer_id, -1)) != -1:
			if peer_id == 1 or not VeladorDirector._is_bot_peer(peer_id):
				_rpc_toast_to_peer.rpc_id(peer_id, "Vous portez déjà une offrande ! Allez la déposer sur La Gran Ofrenda [E] au centre de la place.")
			return false

		_server_spawn_records.erase(spawn_id)
		_rpc_remove_world_item.rpc(spawn_id)
		carried_prep_by_peer[peer_id] = sub_id
		if pnode:
			pnode.sync_carried_prep.rpc(sub_id)
		if peer_id == 1 or not VeladorDirector._is_bot_peer(peer_id):
			_rpc_play_world_foley.rpc_id(peer_id, "pickup", item_pos)
			_rpc_toast_to_peer.rpc_id(peer_id, "Offrande ramassée : %s — Rapportez-la sur La Gran Ofrenda [E] !" % get_prep_item_name(sub_id))
		return true

	# Cas ItemType.ALIBI_PROP (Accessoire d'un des 3 rôles en réserve)
	if VeladorDirector.is_profano(peer_id):
		_server_spawn_records.erase(spawn_id)
		_rpc_remove_world_item.rpc(spawn_id)

		if not stolen_alibis_by_peer.has(peer_id):
			stolen_alibis_by_peer[peer_id] = []
		var arr: Array = stolen_alibis_by_peer[peer_id]
		if sub_id not in arr:
			arr.append(sub_id)
		active_alibi_by_peer[peer_id] = sub_id

		if pnode:
			pnode.server_grant_stolen_alibi(sub_id)
		if peer_id == 1 or not VeladorDirector._is_bot_peer(peer_id):
			_rpc_notify_profano_alibi_stolen.rpc_id(peer_id, sub_id)
		return true
	else:
		# Vecino / Innocent : NE PEUT PAS ramasser l'accessoire, mais obtient un indice d'enquête crucial !
		if peer_id == 1 or not VeladorDirector._is_bot_peer(peer_id):
			_rpc_notify_vecino_inspected_alibi.rpc_id(peer_id, sub_id)
		return false

@rpc("any_peer", "call_local", "reliable")
func request_deposit_on_ofrenda() -> void:
	if multiplayer.has_multiplayer_peer() and not multiplayer.is_server():
		return
	var sender := multiplayer.get_remote_sender_id()
	if sender == 0:
		sender = 1
	server_deposit_on_ofrenda(sender)

func server_deposit_on_ofrenda(peer_id: int) -> bool:
	if not multiplayer.is_server():
		return false
	if not VeladorDirector.is_player_alive(peer_id):
		return false
	var carried := int(carried_prep_by_peer.get(peer_id, -1))
	if carried == -1:
		return false

	var pnode := _find_player(peer_id)
	var ofrenda := get_tree().get_first_node_in_group("gran_ofrenda") as Node3D
	var altar_pos := ofrenda.global_position if ofrenda else Vector3.ZERO
	if pnode and pnode.global_position.distance_to(altar_pos) > 6.2:
		return false

	carried_prep_by_peer[peer_id] = -1
	if pnode:
		pnode.sync_carried_prep.rpc(-1)

	var new_delivered := mini(VeladorDirector.ofrenda_prep_required, VeladorDirector.ofrenda_prep_delivered + 1)
	_rpc_place_offering_on_altar.rpc(carried, new_delivered)
	_rpc_play_world_foley.rpc("deposit", altar_pos)
	VeladorDirector.set_ofrenda_prep_state(new_delivered, VeladorDirector.ofrenda_prep_required)

	var item_label := get_prep_item_name(carried)
	VoiceChatSystem.emit_speech(
		peer_id,
		"Je dépose %s sur La Gran Ofrenda (%d/%d) !" % [item_label, new_delivered, VeladorDirector.ofrenda_prep_required],
		false,
		{"tag": "fiesta_prep"}
	)
	if peer_id == 1 or not VeladorDirector._is_bot_peer(peer_id):
		_rpc_toast_to_peer.rpc_id(
			peer_id,
			"%s déposé sur La Ofrenda ! Progression : %d / %d offrandes." % [
				item_label, new_delivered, VeladorDirector.ofrenda_prep_required
			]
		)
	return true

func get_peer_carried_prep(peer_id: int) -> int:
	return int(carried_prep_by_peer.get(peer_id, -1))

func get_nearest_spawn_record(from_pos: Vector3, desired_type: int) -> Dictionary:
	var best: Dictionary = {}
	var best_d := 999999.0
	for sid in _server_spawn_records:
		var rec: Dictionary = _server_spawn_records[sid]
		if int(rec["item_type"]) != desired_type:
			continue
		var d := from_pos.distance_to(rec["pos"] as Vector3)
		if d < best_d:
			best_d = d
			best = rec
	return best

func _on_player_died_drop_prep(victim_id: int, _pos: Vector3) -> void:
	if multiplayer.is_server():
		_drop_carried_prep_on_death(victim_id)

func _on_trial_execution_drop_prep(executed_id: int, _reason: String) -> void:
	if multiplayer.is_server() and executed_id != -1:
		_drop_carried_prep_on_death(executed_id)

func _drop_carried_prep_on_death(victim_id: int) -> void:
	var carried := int(carried_prep_by_peer.get(victim_id, -1))
	if carried == -1:
		return
	carried_prep_by_peer[victim_id] = -1
	var pnode := _find_player(victim_id)
	if pnode:
		pnode.sync_carried_prep.rpc(-1)

	# Respawner l'offrande sur un point libre pour éviter tout blocage de victoire
	var markers := get_tree().get_nodes_in_group("prep_spawn_points")
	markers.shuffle()
	for m in markers:
		if m is Marker3D:
			var pos := (m as Marker3D).global_position
			var free_spot := true
			for sid in _server_spawn_records:
				if ((_server_spawn_records[sid]["pos"]) as Vector3).distance_to(pos) < 1.0:
					free_spot = false
					break
			if free_spot:
				var new_sid := _next_spawn_id
				_next_spawn_id += 1
				var rec := {
					"spawn_id": new_sid,
					"item_type": int(ItemType.OFRENDA_PREP),
					"sub_id": carried,
					"pos": pos,
					"yaw": randf_range(0.0, 360.0)
				}
				_server_spawn_records[new_sid] = rec
				_rpc_add_single_spawn.rpc(rec)
				return

# === RPC CLIENTS (SYNCHRO MONDE, OFRENDA & INDICES) ===

@rpc("authority", "call_local", "reliable")
func _rpc_remove_world_item(spawn_id: int) -> void:
	if _spawned_nodes.has(spawn_id):
		var n: Node = _spawned_nodes[spawn_id]
		if is_instance_valid(n):
			n.queue_free()
		_spawned_nodes.erase(spawn_id)

@rpc("authority", "call_local", "reliable")
func _rpc_place_offering_on_altar(prep_kind: int, slot_index: int) -> void:
	var ofrenda := get_tree().get_first_node_in_group("gran_ofrenda") as Node3D
	if not ofrenda:
		return
	var vis := build_prep_visual(prep_kind, true)
	var ang := float(slot_index) * 0.85
	var radius := 0.52 + float(slot_index % 3) * 0.14
	vis.position = Vector3(cos(ang) * radius, 0.98, sin(ang) * radius)
	vis.rotation_degrees.y = rad_to_deg(-ang)
	ofrenda.add_child(vis)
	_altar_decor_nodes.append(vis)

@rpc("authority", "call_local", "reliable")
func _rpc_toast_to_peer(msg: String) -> void:
	GreyboxHUD.push_system_toast(msg)

@rpc("authority", "call_local", "reliable")
func _rpc_play_world_foley(kind: String, pos: Vector3) -> void:
	if kind == "pickup":
		SanLutoAudio.play_item_pickup_3d(pos)
	elif kind == "deposit":
		SanLutoAudio.play_ofrenda_deposit_3d(pos)

@rpc("authority", "call_local", "reliable")
func _rpc_notify_profano_alibi_stolen(role_id: int) -> void:
	var role_enum := role_id as VeladorDirector.Role
	var prop_name := VeladorDirector.role_prop_title(role_enum)
	var role_name := VeladorDirector.role_to_string(role_enum)
	SanLutoAudio.play_alibi_clue_2d(true)
	GreyboxHUD.push_system_toast("Alibi dérobé : %s ! Le rôle %s est ABSENT de la partie. Appuyez/maintenez [Clic Gauche] le Jour pour le dégainer en bluff !" % [prop_name, role_name])
	var lp := get_tree().get_first_node_in_group("local_player") as PlayerController
	if lp and lp.notebook:
		lp.notebook._append_auto_clue("[color=#e89c38][b]Alibi volé :[/b][/color] [color=#f4eee3]%s → [b]%s[/b] est absent de la partie (bluff sûr avec [Clic G] !).[/color]" % [prop_name, role_name])
	alibi_prop_stolen_by_profano.emit(role_id)

@rpc("authority", "call_local", "reliable")
func _rpc_notify_vecino_inspected_alibi(role_id: int) -> void:
	var role_enum := role_id as VeladorDirector.Role
	var prop_name := VeladorDirector.role_prop_title(role_enum)
	var role_name := VeladorDirector.role_to_string(role_enum)
	SanLutoAudio.play_alibi_clue_2d(false)
	GreyboxHUD.push_system_toast("Indice physique : %s est posé ici — le rôle %s n'a été attribué à personne ! (Impossible à ramasser pour un innocent)." % [prop_name, role_name])
	var key := "local_%d" % role_id
	if not _vecino_noted_props.has(key):
		_vecino_noted_props[key] = true
		var lp := get_tree().get_first_node_in_group("local_player") as PlayerController
		if lp and lp.notebook:
			lp.notebook._append_auto_clue("[color=#e89c38][b]Indice matériel :[/b][/color] [color=#f4eee3]%s vu dans le village → aucun vrai [b]%s[/b] en jeu ![/color]" % [prop_name, role_name])
	alibi_prop_discovered_by_vecino.emit(role_id)

func _find_player(peer_id: int) -> PlayerController:
	for node in get_tree().get_nodes_in_group("players"):
		if str(node.name).to_int() == peer_id:
			return node as PlayerController
	return null

# === FABRIQUES VISUELLES PARTAGÉES (SOL & HELDITEMSOCKET FPS/3D) ===

static func compute_node_min_y(node: Node3D) -> float:
	var root_xf := Transform3D(node.transform.basis, Vector3.ZERO)
	var min_y: float = _collect_min_y(node, root_xf, INF)
	return -0.02 if min_y == INF else min_y

static func _collect_min_y(n: Node, local_xf: Transform3D, cur_min: float) -> float:
	var best: float = cur_min
	if n is MeshInstance3D:
		var mi := n as MeshInstance3D
		if mi.mesh:
			var aabb := mi.mesh.get_aabb()
			for sx in [0.0, 1.0]:
				for sy in [0.0, 1.0]:
					for sz in [0.0, 1.0]:
						var corner := aabb.position + Vector3(aabb.size.x * sx, aabb.size.y * sy, aabb.size.z * sz)
						var p := local_xf * corner
						best = minf(best, p.y)
	for c in n.get_children():
		var c_xf := local_xf * (c as Node3D).transform if c is Node3D else local_xf
		best = _collect_min_y(c, c_xf, best)
	return best

static func get_prep_item_name(prep_kind: int) -> String:
	var info: Dictionary = PREP_ITEMS_DATA.get(prep_kind, PREP_ITEMS_DATA[PrepKind.VELADORAS])
	return str(info["name"])

static func build_prep_visual(prep_kind: int, in_hand: bool) -> Node3D:
	var root := Node3D.new()
	var info: Dictionary = PREP_ITEMS_DATA.get(prep_kind, PREP_ITEMS_DATA[PrepKind.VELADORAS])
	var glb_path := str(info["glb"])
	var sc := float(info["hand_scale"] if in_hand else info["ground_scale"])
	var packed := load(glb_path) as PackedScene
	if packed:
		var inst := packed.instantiate() as Node3D
		inst.scale = Vector3.ONE * sc
		if in_hand:
			inst.position = Vector3(0.0, -0.05, 0.0)
		SanLutoMaterialLibrary.apply_kit_materials(inst, true)
		root.add_child(inst)
	else:
		var fallback := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.24, 0.18, 0.24)
		fallback.mesh = bm
		var mat := StandardMaterial3D.new()
		mat.albedo_color = info["color"] as Color
		fallback.material_override = mat
		root.add_child(fallback)
	return root

static func build_role_prop_visual(role_id: int, in_hand: bool) -> MeshInstance3D:
	# Accessoires de rôles low-poly ciselés à facettes franches (6/8 pans), fidèles à la DA de kit-dia-de-muertos
	var root_mesh := MeshInstance3D.new()
	var mat := StandardMaterial3D.new()
	mat.metallic = 0.35
	mat.roughness = 0.48
	var iron := SanLutoLowPolyCraft.get_wrought_iron_mat()
	var brass := SanLutoLowPolyCraft.get_antique_brass_mat()
	var scale_mult := 0.90 if in_hand else 1.15

	match role_id as VeladorDirector.Role:
		VeladorDirector.Role.PADRE:
			# Médaillon octogonal biseauté en laiton vieilli avec croix latine et bélière
			var cyl := CylinderMesh.new()
			cyl.radial_segments = 8
			cyl.top_radius = 0.088 * scale_mult
			cyl.bottom_radius = 0.098 * scale_mult
			cyl.height = 0.022 * scale_mult
			root_mesh.mesh = cyl
			root_mesh.rotation_degrees.x = 90.0 if in_hand else 0.0
			mat.albedo_color = Color(0.76, 0.58, 0.22)
			for bar_sz in [Vector3(0.022, 0.032, 0.115), Vector3(0.075, 0.032, 0.022)]:
				var cross_p := MeshInstance3D.new()
				var bx := BoxMesh.new()
				bx.size = bar_sz * scale_mult
				cross_p.mesh = bx
				cross_p.material_override = iron
				root_mesh.add_child(cross_p)
			var bail := MeshInstance3D.new()
			var bt := TorusMesh.new()
			bt.rings = 6
			bt.ring_segments = 5
			bt.inner_radius = 0.016 * scale_mult
			bt.outer_radius = 0.025 * scale_mult
			bail.mesh = bt
			bail.position = Vector3(0, 0, -0.105 * scale_mult)
			bail.material_override = brass
			root_mesh.add_child(bail)

		VeladorDirector.Role.CURANDERO:
			# Encensoir hexagonal (Sahumerio) à couvercle pyramidal et braise de copal
			var censer := CylinderMesh.new()
			censer.radial_segments = 6
			censer.top_radius = 0.082 * scale_mult
			censer.bottom_radius = 0.050 * scale_mult
			censer.height = 0.11 * scale_mult
			root_mesh.mesh = censer
			mat.albedo_color = Color(0.58, 0.34, 0.18)
			mat.roughness = 0.72
			var lid := MeshInstance3D.new()
			var lc := CylinderMesh.new()
			lc.radial_segments = 6
			lc.top_radius = 0.018 * scale_mult
			lc.bottom_radius = 0.084 * scale_mult
			lc.height = 0.075 * scale_mult
			lid.mesh = lc
			lid.position = Vector3(0, 0.105 * scale_mult, 0)
			lid.material_override = brass
			root_mesh.add_child(lid)

		VeladorDirector.Role.ADIVINA:
			# Astrolabe octogonal à double anneau céleste & alidade de visée
			var ring := TorusMesh.new()
			ring.rings = 8
			ring.ring_segments = 6
			ring.inner_radius = 0.072 * scale_mult
			ring.outer_radius = 0.102 * scale_mult
			root_mesh.mesh = ring
			mat.albedo_color = Color(0.66, 0.50, 0.24)
			var inner_ring := MeshInstance3D.new()
			var r2 := TorusMesh.new()
			r2.rings = 8
			r2.ring_segments = 6
			r2.inner_radius = 0.038 * scale_mult
			r2.outer_radius = 0.056 * scale_mult
			inner_ring.mesh = r2
			inner_ring.rotation_degrees.x = 62.0
			inner_ring.material_override = mat
			root_mesh.add_child(inner_ring)
			var vane := MeshInstance3D.new()
			var vb := BoxMesh.new()
			vb.size = Vector3(0.19, 0.012, 0.014) * scale_mult
			vane.mesh = vb
			vane.rotation_degrees.z = 32.0
			vane.material_override = iron
			root_mesh.add_child(vane)

		VeladorDirector.Role.CHARRO:
			# Revolver colonial à canon octogonal, barillet 6 coups et crosse en noyer
			var barrel := CylinderMesh.new()
			barrel.radial_segments = 8
			barrel.top_radius = 0.018 * scale_mult
			barrel.bottom_radius = 0.020 * scale_mult
			barrel.height = 0.24 * scale_mult
			root_mesh.mesh = barrel
			if in_hand:
				root_mesh.rotation_degrees = Vector3(90.0, 0.0, 0.0)
			else:
				root_mesh.rotation_degrees = Vector3(90.0, 0.0, 90.0)
			mat.albedo_color = Color(0.68, 0.71, 0.75)
			mat.metallic = 0.68
			mat.roughness = 0.32
			var cyl_drum := MeshInstance3D.new()
			var dm := CylinderMesh.new()
			dm.radial_segments = 6
			dm.top_radius = 0.036 * scale_mult
			dm.bottom_radius = 0.036 * scale_mult
			dm.height = 0.075 * scale_mult
			cyl_drum.mesh = dm
			cyl_drum.position = Vector3(0, 0.055 * scale_mult, 0.012 * scale_mult)
			cyl_drum.material_override = iron
			root_mesh.add_child(cyl_drum)
			var grip := MeshInstance3D.new()
			var gm := BoxMesh.new()
			gm.size = Vector3(0.038, 0.065, 0.12) * scale_mult
			grip.mesh = gm
			grip.position = Vector3(0, 0.105 * scale_mult, 0.065 * scale_mult)
			grip.rotation_degrees.x = 24.0
			var gmat := StandardMaterial3D.new()
			gmat.albedo_color = Color(0.32, 0.18, 0.10)
			gmat.roughness = 0.78
			grip.material_override = gmat
			root_mesh.add_child(grip)

		VeladorDirector.Role.YERBERA:
			# Fiole d'apothicaire à 6 pans, col étroit et bouchon de liège
			var vial := CylinderMesh.new()
			vial.radial_segments = 6
			vial.top_radius = 0.042 * scale_mult
			vial.bottom_radius = 0.056 * scale_mult
			vial.height = 0.115 * scale_mult
			root_mesh.mesh = vial
			mat.albedo_color = Color(0.16, 0.56, 0.32)
			mat.roughness = 0.28
			var neck := MeshInstance3D.new()
			var nc := CylinderMesh.new()
			nc.radial_segments = 6
			nc.top_radius = 0.020 * scale_mult
			nc.bottom_radius = 0.022 * scale_mult
			nc.height = 0.042 * scale_mult
			neck.mesh = nc
			neck.position = Vector3(0, 0.072 * scale_mult, 0)
			neck.material_override = mat
			root_mesh.add_child(neck)
			var cork := MeshInstance3D.new()
			var ck := CylinderMesh.new()
			ck.radial_segments = 6
			ck.top_radius = 0.019 * scale_mult
			ck.bottom_radius = 0.016 * scale_mult
			ck.height = 0.028 * scale_mult
			cork.mesh = ck
			cork.position = Vector3(0, 0.102 * scale_mult, 0)
			cork.material_override = SanLutoLowPolyCraft.get_terracotta_clay_mat()
			root_mesh.add_child(cork)

		VeladorDirector.Role.NAHUAL:
			# Totem à trois griffes d'obsidienne taillées sur ligature de cuir
			var base_grip := CylinderMesh.new()
			base_grip.radial_segments = 6
			base_grip.top_radius = 0.045 * scale_mult
			base_grip.bottom_radius = 0.038 * scale_mult
			base_grip.height = 0.055 * scale_mult
			root_mesh.mesh = base_grip
			mat.albedo_color = Color(0.26, 0.15, 0.10)
			mat.roughness = 0.85
			var obs_mat := StandardMaterial3D.new()
			obs_mat.albedo_color = Color(0.10, 0.08, 0.12)
			obs_mat.metallic = 0.45
			obs_mat.roughness = 0.22
			for k in [-1, 0, 1]:
				var talon := MeshInstance3D.new()
				var pm := PrismMesh.new()
				pm.size = Vector3(0.028, 0.16, 0.042) * scale_mult
				talon.mesh = pm
				talon.position = Vector3(float(k) * 0.032 * scale_mult, 0.095 * scale_mult, 0)
				talon.rotation_degrees.z = float(-k) * 11.0
				talon.material_override = obs_mat
				root_mesh.add_child(talon)

		VeladorDirector.Role.LAVANDERA:
			# Battoir de lavandière en bois rainuré, manche tourné & linge indigo plié
			var paddle := BoxMesh.new()
			paddle.size = Vector3(0.13, 0.026, 0.18) * scale_mult
			root_mesh.mesh = paddle
			mat.albedo_color = Color(0.44, 0.27, 0.15)
			mat.roughness = 0.82
			var handle := MeshInstance3D.new()
			var hb := CylinderMesh.new()
			hb.radial_segments = 6
			hb.top_radius = 0.015 * scale_mult
			hb.bottom_radius = 0.017 * scale_mult
			hb.height = 0.10 * scale_mult
			handle.mesh = hb
			handle.rotation_degrees.x = 90.0
			handle.position = Vector3(0, 0, 0.13 * scale_mult)
			handle.material_override = mat
			root_mesh.add_child(handle)
			var cloth := MeshInstance3D.new()
			var cb := BoxMesh.new()
			cb.size = Vector3(0.11, 0.022, 0.11) * scale_mult
			cloth.mesh = cb
			cloth.position = Vector3(0, 0.022 * scale_mult, -0.02 * scale_mult)
			var cmat := StandardMaterial3D.new()
			cmat.albedo_color = Color(0.20, 0.34, 0.64)
			cmat.roughness = 0.88
			cloth.material_override = cmat
			root_mesh.add_child(cloth)

		VeladorDirector.Role.ALGUACIL:
			# Insigne étoilé à 6 branches en cuivre patiné & cabochon central
			var badge := CylinderMesh.new()
			badge.radial_segments = 6
			badge.top_radius = 0.088 * scale_mult
			badge.bottom_radius = 0.096 * scale_mult
			badge.height = 0.020 * scale_mult
			root_mesh.mesh = badge
			root_mesh.rotation_degrees.x = 90.0 if in_hand else 0.0
			mat.albedo_color = Color(0.72, 0.45, 0.22)
			mat.metallic = 0.65
			var boss := MeshInstance3D.new()
			var bc := CylinderMesh.new()
			bc.radial_segments = 6
			bc.top_radius = 0.032 * scale_mult
			bc.bottom_radius = 0.038 * scale_mult
			bc.height = 0.028 * scale_mult
			boss.mesh = bc
			boss.material_override = iron
			root_mesh.add_child(boss)

		VeladorDirector.Role.PANADERO:
			# Pelle de four biseautée à manche long garnie d'une miche dorée
			var peel := BoxMesh.new()
			peel.size = Vector3(0.15, 0.018, 0.18) * scale_mult
			root_mesh.mesh = peel
			mat.albedo_color = Color(0.58, 0.38, 0.20)
			mat.roughness = 0.80
			var shaft := MeshInstance3D.new()
			var sc_m := CylinderMesh.new()
			sc_m.radial_segments = 6
			sc_m.top_radius = 0.013 * scale_mult
			sc_m.bottom_radius = 0.015 * scale_mult
			sc_m.height = 0.14 * scale_mult
			shaft.mesh = sc_m
			shaft.rotation_degrees.x = 90.0
			shaft.position = Vector3(0, 0, 0.15 * scale_mult)
			shaft.material_override = mat
			root_mesh.add_child(shaft)
			var loaf := MeshInstance3D.new()
			var lc2 := CylinderMesh.new()
			lc2.radial_segments = 7
			lc2.top_radius = 0.042 * scale_mult
			lc2.bottom_radius = 0.056 * scale_mult
			lc2.height = 0.042 * scale_mult
			loaf.mesh = lc2
			loaf.position = Vector3(0, 0.028 * scale_mult, -0.01 * scale_mult)
			var lmat := StandardMaterial3D.new()
			lmat.albedo_color = Color(0.78, 0.52, 0.22)
			lmat.roughness = 0.76
			loaf.material_override = lmat
			root_mesh.add_child(loaf)

		VeladorDirector.Role.EMBRUJADO:
			# Poupée d'envoûtement cousue en toile brute & épingle rituelle
			var torso := CylinderMesh.new()
			torso.radial_segments = 6
			torso.top_radius = 0.038 * scale_mult
			torso.bottom_radius = 0.048 * scale_mult
			torso.height = 0.115 * scale_mult
			root_mesh.mesh = torso
			mat.albedo_color = Color(0.58, 0.50, 0.40)
			mat.roughness = 0.92
			var head_d := MeshInstance3D.new()
			var hc := CylinderMesh.new()
			hc.radial_segments = 6
			hc.top_radius = 0.032 * scale_mult
			hc.bottom_radius = 0.034 * scale_mult
			hc.height = 0.052 * scale_mult
			head_d.mesh = hc
			head_d.position = Vector3(0, 0.088 * scale_mult, 0)
			head_d.material_override = mat
			root_mesh.add_child(head_d)
			var pin := MeshInstance3D.new()
			var pc := CylinderMesh.new()
			pc.radial_segments = 5
			pc.top_radius = 0.004 * scale_mult
			pc.bottom_radius = 0.004 * scale_mult
			pc.height = 0.12 * scale_mult
			pin.mesh = pc
			pin.rotation_degrees.z = 52.0
			pin.position = Vector3(0.01 * scale_mult, 0.02 * scale_mult, 0)
			pin.material_override = iron
			root_mesh.add_child(pin)

		_:
			var relic := CylinderMesh.new()
			relic.radial_segments = 6
			relic.top_radius = 0.055 * scale_mult
			relic.bottom_radius = 0.068 * scale_mult
			relic.height = 0.13 * scale_mult
			root_mesh.mesh = relic
			mat.albedo_color = Color(0.74, 0.58, 0.32)

	root_mesh.material_override = mat
	return root_mesh
