class_name SanLutoBootstrap
extends Node3D

# 14 parcelles urbaines de San Luto réparties le long des rues et quartiers (grille 2m fidèle à scene-dia-de-muertos.glb)
# À chaque partie, le serveur tire aléatoirement N parcelles pour les maisons des joueurs (avec plaques nominatives)
# et transforme les (14 - N) parcelles restantes en maisons ouvertes visitables ("Casa Abierta") pour la fouille !
const VILLAGE_LOTS := [
	{"pos": Vector3(-12.0, 0.0, -20.0), "yaw": 0.0,   "district": "Plaza Nord-Ouest"},
	{"pos": Vector3(-11.0, 0.0, -32.0), "yaw": 90.0,  "district": "Calle de la Parroquia"},
	{"pos": Vector3(11.0, 0.0, -32.0),  "yaw": -90.0, "district": "Calle de la Parroquia"},
	{"pos": Vector3(12.0, 0.0, -20.0),  "yaw": 0.0,   "district": "Plaza Nord-Est"},
	{"pos": Vector3(22.0, 0.0, -11.0),  "yaw": 0.0,   "district": "Calle del Panteón"},
	{"pos": Vector3(31.0, 0.0, -11.0),  "yaw": 0.0,   "district": "Barrio del Panteón"},
	{"pos": Vector3(31.0, 0.0, 11.0),   "yaw": 180.0, "district": "Barrio del Panteón"},
	{"pos": Vector3(22.0, 0.0, 11.0),   "yaw": 180.0, "district": "Calle del Panteón"},
	{"pos": Vector3(12.0, 0.0, 21.0),   "yaw": 180.0, "district": "Plaza Sud-Est"},
	{"pos": Vector3(11.0, 0.0, 33.0),   "yaw": -90.0, "district": "Calle de las Ánimas"},
	{"pos": Vector3(-11.0, 0.0, 33.0),  "yaw": 90.0,  "district": "Calle de las Ánimas"},
	{"pos": Vector3(-12.0, 0.0, 21.0),  "yaw": 180.0, "district": "Plaza Sud-Ouest"},
	{"pos": Vector3(-25.0, 0.0, 11.0),  "yaw": 180.0, "district": "Barrio del Mercado"},
	{"pos": Vector3(-25.0, 0.0, -11.0), "yaw": 0.0,   "district": "Los Portales"}
]

# Palette coloniale mexicaine (convertie pour le stuc à la chaux)
const COLONIAL_FACADE_COLORS := [
	Color(0.85, 0.56, 0.20), # Ocre doré
	Color(0.20, 0.38, 0.72), # Bleu cobalt
	Color(0.84, 0.32, 0.54), # Rosa mexicano
	Color(0.95, 0.92, 0.85), # Blanco cal (chaux blanche)
	Color(0.22, 0.54, 0.36), # Verde jade
	Color(0.62, 0.20, 0.22), # Rouge tezontle
	Color(0.46, 0.30, 0.66), # Violet añil
	Color(0.90, 0.44, 0.12)  # Cempasúchil brûlé
]

@export var players_container: Node3D
@export var player_scene: PackedScene
@export var sun_light: DirectionalLight3D
@export var world_env: WorldEnvironment
@export var gallows_marker: Marker3D
@export var houses_container: Node3D
@export var trial_spawns_container: Node3D

var church_lobby: SanLutoChurchLobby
var fog_boundary: VillageFogBoundary
var sky_dome: DynamicSkyDome
var _house_packed_scene: PackedScene
var active_player_houses: Array[SanLutoHouse] = []
var active_chosen_lot_indices: Array[int] = []
var _lobby_cam_angle: float = 0.27
var _lobby_cam: Camera3D = null

func _ready() -> void:
	_house_packed_scene = load("res://scenes/house_colonial_san_luto.tscn") as PackedScene
	_lobby_cam = get_node_or_null("LobbyCamera") as Camera3D
	_apply_ground_terrain_shader()
	_ensure_rim_light()
	_ensure_fog_boundary_and_sky_dome()
	_ensure_church_lobby()
	# Construire un premier agencement villageois dès l'écran d'accueil (plus aucun cercle !)
	var default_lots: Array[int] = [0, 2, 4, 6, 8, 10, 13]
	var default_cols: Array[int] = [0, 1, 2, 3, 4, 5, 6, 7, 0, 1, 2, 3, 4, 5]
	apply_village_layout(default_lots, default_cols)
	_bind_autoloads()
	_print_bindings()

func _process(delta: float) -> void:
	if _lobby_cam and _lobby_cam.current:
		_lobby_cam_angle += delta * 0.045
		var rx := sin(_lobby_cam_angle) * 28.5
		var rz := cos(_lobby_cam_angle) * 28.5
		var ry := 11.4 + sin(_lobby_cam_angle * 2.0) * 0.65
		_lobby_cam.global_position = Vector3(rx, ry, rz)
		_lobby_cam.look_at(Vector3(0.0, 2.6, -1.5), Vector3.UP)

func _apply_ground_terrain_shader() -> void:
	var ground_body := get_node_or_null("Ground") as StaticBody3D
	var g_mesh := get_node_or_null("Ground/MeshInstance3D") as MeshInstance3D
	var g_col := get_node_or_null("Ground/CollisionShape3D") as CollisionShape3D
	if ground_body and g_mesh:
		ground_body.position = Vector3.ZERO
		var terrain_mesh := SanLutoTerrainRelief.build_terrain_mesh(96.0, 1.5)
		g_mesh.mesh = terrain_mesh
		if g_col:
			g_col.shape = terrain_mesh.create_trimesh_shape()
	var t_shader := load("res://shaders/terrain_san_luto.gdshader") as Shader
	if g_mesh and t_shader:
		var smat := ShaderMaterial.new()
		smat.shader = t_shader
		g_mesh.material_override = smat

func _ensure_rim_light() -> void:
	if get_node_or_null("RimFillLight"):
		return
	# Contre-jour céleste très discret pour effleurer les toits sans jamais supprimer la pénombre intérieure
	var rim := DirectionalLight3D.new()
	rim.name = "RimFillLight"
	rim.add_to_group("rim_fill_light")
	rim.rotation_degrees = Vector3(-38.0, -145.0, 0.0)
	rim.light_color = Color(0.78, 0.86, 1.0)
	rim.light_energy = 0.12
	rim.shadow_enabled = false
	add_child(rim)

func _ensure_fog_boundary_and_sky_dome() -> void:
	fog_boundary = get_node_or_null("VillageFogBoundary") as VillageFogBoundary
	if not fog_boundary:
		fog_boundary = VillageFogBoundary.new()
		add_child(fog_boundary)

	sky_dome = get_node_or_null("DynamicSkyDome") as DynamicSkyDome
	if not sky_dome:
		sky_dome = DynamicSkyDome.new()
		var rim := get_node_or_null("RimFillLight") as DirectionalLight3D
		sky_dome.setup(sun_light, rim, world_env, fog_boundary)
		add_child(sky_dome)

func _ensure_church_lobby() -> void:
	church_lobby = get_node_or_null("ChurchLobby") as SanLutoChurchLobby
	if not church_lobby:
		church_lobby = SanLutoChurchLobby.new()
		church_lobby.name = "ChurchLobby"
		church_lobby.position = Vector3(0, 0, -95.0)
		add_child(church_lobby)

# Appelé côté serveur au lancement de chaque partie : tire aléatoirement les parcelles habitées parmi les 14 du village !
func rebuild_village_houses(house_count: int) -> Dictionary:
	var n := clampi(house_count, 5, 12)
	var all_indices: Array[int] = []
	for i in range(VILLAGE_LOTS.size()):
		all_indices.append(i)
	all_indices.shuffle()

	var chosen: Array[int] = all_indices.slice(0, n)
	# Trier selon l'ordre géographique des quartiers pour que "voisins" (Padre / Panadero) suive les rues du village
	chosen.sort()

	var color_indices: Array[int] = []
	for i in range(VILLAGE_LOTS.size()):
		color_indices.append((i + randi() % COLONIAL_FACADE_COLORS.size()) % COLONIAL_FACADE_COLORS.size())
	color_indices.shuffle()

	apply_village_layout(chosen, color_indices)
	return {"chosen_lots": chosen, "color_indices": color_indices}

func apply_village_layout(chosen_lot_indices: Array[int], color_indices: Array[int]) -> void:
	if not houses_container or not _house_packed_scene:
		return

	for child in houses_container.get_children():
		houses_container.remove_child(child)
		child.free()

	active_player_houses.clear()
	active_chosen_lot_indices = chosen_lot_indices.duplicate()

	# 1. Instancier d'abord dans l'ordre exact 1..N les maisons des joueurs sur les parcelles tirées au sort
	for rank in range(chosen_lot_indices.size()):
		var lot_idx := chosen_lot_indices[rank]
		var lot: Dictionary = VILLAGE_LOTS[lot_idx]
		var h := _house_packed_scene.instantiate() as SanLutoHouse
		h.name = "House_%02d" % (rank + 1)
		h.auto_face_origin = false
		h.position = lot["pos"] as Vector3
		h.rotation_degrees.y = float(lot["yaw"])
		houses_container.add_child(h)
		var col_idx := color_indices[lot_idx % color_indices.size()] if not color_indices.is_empty() else (rank % COLONIAL_FACADE_COLORS.size())
		var p_col: Color = COLONIAL_FACADE_COLORS[col_idx % COLONIAL_FACADE_COLORS.size()]
		h.set_meta("district_name", str(lot["district"]))
		h.set_meta("facade_color", p_col)
		var def_prof := SanLutoData.get_villager_profile(rank)
		h.configure_player_plaque(rank + 1, str(def_prof["name"]), str(lot["district"]), def_prof["color"] as Color, p_col)
		active_player_houses.append(h)

	# 2. Remplir toutes les autres parcelles du village avec des maisons ouvertes inoccupées ("Casa Abierta") pour la fouille !
	var open_num := 1
	for lot_idx in range(VILLAGE_LOTS.size()):
		if lot_idx in chosen_lot_indices:
			continue
		var lot2: Dictionary = VILLAGE_LOTS[lot_idx]
		var oh := _house_packed_scene.instantiate() as SanLutoHouse
		oh.name = "OpenVillageHouse_%02d" % open_num
		open_num += 1
		oh.auto_face_origin = false
		oh.position = lot2["pos"] as Vector3
		oh.rotation_degrees.y = float(lot2["yaw"])
		houses_container.add_child(oh)
		var col_idx2 := color_indices[lot_idx % color_indices.size()] if not color_indices.is_empty() else (lot_idx % COLONIAL_FACADE_COLORS.size())
		var p_col2: Color = COLONIAL_FACADE_COLORS[col_idx2 % COLONIAL_FACADE_COLORS.size()]
		oh.configure_open_uninhabited_house(str(lot2["district"]), p_col2)

	_collect_house_bindings()

func update_all_player_plaques(directory: Dictionary, ordered_ids: Array[int]) -> void:
	for i in range(mini(ordered_ids.size(), active_player_houses.size())):
		var pid := ordered_ids[i]
		var h := active_player_houses[i]
		if not is_instance_valid(h) or not directory.has(pid):
			continue
		var info: Dictionary = directory[pid]
		var pname := str(info.get("name", "Habitant"))
		var hnum := int(info.get("house_num", i + 1))
		var bcol: Color = info.get("color", Color(1.0, 0.78, 0.32))
		var dist_name := str(h.get_meta("district_name", "San Luto"))
		var fcol: Color = h.get_meta("facade_color", COLONIAL_FACADE_COLORS[i % COLONIAL_FACADE_COLORS.size()])
		h.configure_player_plaque(hnum, pname, dist_name, bcol, fcol)

func _collect_house_bindings() -> void:
	var doors: Array[DoorNode] = []
	var spawns: Array[Marker3D] = []
	for house in active_player_houses:
		if not is_instance_valid(house):
			continue
		var door := house.get_node_or_null("Door") as DoorNode
		var spawn := house.get_node_or_null("InteriorSpawn") as Marker3D
		if door:
			doors.append(door)
		if spawn:
			spawns.append(spawn)
	LanLobby.all_house_doors = doors
	LanLobby.all_house_spawns = spawns

func _bind_autoloads() -> void:
	LanLobby.bootstrap = self
	LanLobby.church_lobby = church_lobby
	LanLobby.players_container = players_container
	LanLobby.player_scene = player_scene
	LanLobby.state_machine = GameStateMachine
	LanLobby.velador = VeladorDirector
	_collect_house_bindings()

	GameStateMachine.sun_light = sun_light
	if world_env:
		GameStateMachine.world_env = world_env
	if trial_spawns_container:
		var t_spawns: Array[Marker3D] = []
		for child in trial_spawns_container.get_children():
			if child is Marker3D:
				var m := child as Marker3D
				var center := Vector3(0.0, m.global_position.y, 0.0)
				if m.global_position.distance_to(center) > 0.5:
					m.look_at(center, Vector3.UP)
				t_spawns.append(m)
		GameStateMachine.trial_spawn_points = t_spawns

	var trial_mgr := get_tree().get_first_node_in_group("trial_manager") as TrialManager
	if trial_mgr:
		trial_mgr.state_machine = GameStateMachine
		trial_mgr.velador = VeladorDirector
		trial_mgr.gallows_marker = gallows_marker
		GreyboxHUD.bind_trial_manager(trial_mgr)

	VeladorDirector.state_machine = GameStateMachine
	RoleActionsManager.state_machine = GameStateMachine
	RoleActionsManager.velador = VeladorDirector

func _print_bindings() -> void:
	print("[SanLutoBootstrap] === Village de San Luto Initialisé ===")
	print("[SanLutoBootstrap]  - Parcelles village: %d lots (%d habitées, %d maisons ouvertes) | ChurchLobby: %d bancs" % [
		VILLAGE_LOTS.size(),
		LanLobby.all_house_doors.size(),
		VILLAGE_LOTS.size() - LanLobby.all_house_doors.size(),
		church_lobby.spawn_markers.size() if church_lobby else 0
	])
	print("[SanLutoBootstrap]  - TrialSpawns: %d | TrialManager: %s" % [
		GameStateMachine.trial_spawn_points.size(),
		"OK" if get_tree().get_first_node_in_group("trial_manager") else "manquant"
	])
