class_name SanLutoWorldBuilder
extends Node3D

# Construction du village authentique de San Luto fidèle à scene-dia-de-muertos.glb (LAYOUT.json) :
# - Zócalo rectangulaire en dalles cantera & tapis de sciure colorée (sawdust-carpet-tile)
# - 4 vraies rues pavées (cobbled-street-tile) & ruelles de gravier (gravel-path-tile) sur grille 2m
# - Galerie à arcades (portal-arcade-run), marché couvert, champs de cempasúchil au Sud,
#   Parroquia & chapelles au Nord, Panteón muré (cemetery-wall-run, nicho-wall-run, grilles) à l'Est !

const KIT_DIR := "res://assets/kit-dia-de-muertos/"

var _cache: Dictionary = {}
var _fiesta_tier_nodes: Array[Node3D] = []
var _street_lantern_entries: Array[Dictionary] = []

func _ready() -> void:
	_build_zocalo_and_cobblestone_streets()
	_build_portales_and_plaza_life()
	_build_parroquia_and_campos_south()
	_build_walled_panteon_east()
	_build_village_nooks_and_prep_spawns()
	_build_progressive_fiesta_decor()
	_build_flora_and_bougainvillea()
	_build_sierra_horizon_mesas()
	_build_village_rocks_and_pebbles()
	_build_barrio_density_props()

	VeladorDirector.fiesta_progress_changed.connect(_on_fiesta_progress_changed)
	GameStateMachine.phase_changed.connect(_on_phase_changed)
	_on_fiesta_progress_changed(VeladorDirector.fiesta_progress)
	_on_phase_changed(GameStateMachine.current_phase)

func _load_kit(part_name: String) -> PackedScene:
	if not _cache.has(part_name):
		_cache[part_name] = load(KIT_DIR + part_name + ".glb")
	return _cache[part_name] as PackedScene

func _place(
	part_name: String,
	pos: Vector3,
	yaw_deg: float = 0.0,
	scale_val: float = 1.0,
	add_box_collider: Vector3 = Vector3.ZERO,
	parent_node: Node3D = self
) -> Node3D:
	var ps := _load_kit(part_name)
	if not ps:
		return null
	var inst := ps.instantiate() as Node3D
	parent_node.add_child(inst)
	inst.position = pos
	inst.rotation_degrees.y = yaw_deg
	if scale_val != 1.0:
		inst.scale = Vector3.ONE * scale_val
	SanLutoMaterialLibrary.apply_kit_materials(inst)

	var ap := inst.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if ap:
		if ap.has_animation("tick"):
			var a := ap.get_animation("tick")
			if a:
				a.loop_mode = Animation.LOOP_LINEAR
			ap.play("tick")
		elif ap.has_animation("Idle"):
			var a2 := ap.get_animation("Idle")
			if a2:
				a2.loop_mode = Animation.LOOP_LINEAR
			ap.play("Idle")

	if add_box_collider != Vector3.ZERO:
		var sb := StaticBody3D.new()
		sb.collision_layer = 1
		sb.collision_mask = 0
		var cs := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = add_box_collider
		cs.shape = box
		cs.position = Vector3(0, add_box_collider.y * 0.5, 0)
		sb.add_child(cs)
		inst.add_child(sb)
	return inst

func _build_zocalo_and_cobblestone_streets() -> void:
	var tiles_root := Node3D.new()
	tiles_root.name = "VillageStreetsAndZocalo"
	add_child(tiles_root)

	# 1. Zócalo rectangulaire central (-10..+10 en X, -10..+10 en Z) sur module strict 2m (y = 0.006 anti z-fighting)
	for gx in range(-5, 6):
		for gz in range(-5, 6):
			var wx := float(gx * 2)
			var wz := float(gz * 2)
			var is_carpet := (gx == 0 and absi(gz) >= 3 and absi(gz) <= 4) or (gz == 0 and absi(gx) >= 3 and absi(gx) <= 4)
			var part := "sawdust-carpet-tile" if is_carpet else "plaza-flagstone-tile"
			_place(part, Vector3(wx, 0.006, wz), float(((gx + gz) & 3) * 90), 1.0, Vector3.ZERO, tiles_root)

	# 2. Calle de la Parroquia (Nord : z = -12 .. -40, largeur 6m)
	for gz_n in range(-20, -5):
		for gx_n in [-2, 0, 2]:
			_place("cobbled-street-tile", Vector3(float(gx_n), 0.006, float(gz_n * 2)), 0.0, 1.0, Vector3.ZERO, tiles_root)

	# 3. Calle de las Ánimas (Sud : z = 12 .. 42, largeur 6m) + Champs de Cempasúchil de chaque côté !
	for gz_s in range(6, 22):
		for gx_s in [-2, 0, 2]:
			_place("cobbled-street-tile", Vector3(float(gx_s), 0.006, float(gz_s * 2)), 0.0, 1.0, Vector3.ZERO, tiles_root)
	for fz in range(19, 24):
		for fx in [-10, -8, -6, 6, 8, 10]:
			_place("cempasuchil-field-tile", Vector3(float(fx), 0.006, float(fz * 2)), float((fx + fz) % 2 * 90), 1.0, Vector3.ZERO, tiles_root)

	# 4. Calle del Panteón (Est : x = 12 .. 38, largeur 6m) + Chemin de gravier dans le cimetière
	for gx_e in range(6, 20):
		for gz_e in [-2, 0, 2]:
			_place("cobbled-street-tile", Vector3(float(gx_e * 2), 0.006, float(gz_e)), 90.0, 1.0, Vector3.ZERO, tiles_root)
	for gx_p in range(20, 25):
		for gz_p in [-2, 0, 2]:
			_place("gravel-path-tile", Vector3(float(gx_p * 2), 0.006, float(gz_p)), 0.0, 1.0, Vector3.ZERO, tiles_root)

	# 5. Callejón del Mercado & Los Portales (Ouest : x = -12 .. -32, largeur 6m)
	for gx_w in range(-16, -5):
		for gz_w in [-2, 0, 2]:
			_place("cobbled-street-tile", Vector3(float(gx_w * 2), 0.006, float(gz_w)), 90.0, 1.0, Vector3.ZERO, tiles_root)

	# 6. Ruelles transversales de gravier reliant les îlots d'habitations
	for gz_side in [-15, -14, 14, 15]:
		for gx_side in [-9, -7, -5, 5, 7, 9]:
			_place("gravel-path-tile", Vector3(float(gx_side * 2), 0.006, float(gz_side)), 0.0, 1.0, Vector3.ZERO, tiles_root)

func _build_portales_and_plaza_life() -> void:
	# Galerie coloniale Los Portales (6 travées de 2m bordant l'Ouest du Zócalo, comme dans scene-dia-de-muertos.glb !)
	for i in range(-3, 3):
		_place("portal-arcade-run", Vector3(-13.5, 0.05, float(i * 2 + 1)), 90.0, 1.0)

	# Kiosque octogonal central praticable au cœur du Zócalo (abritant La Gran Ofrenda) & Fontaine en pierre cantera
	_build_central_walkable_kiosco()
	_place("plaza-fountain", Vector3(8.5, 0.05, -8.0), 22.0, 1.0, Vector3(2.3, 1.4, 2.3))

	# Bancs publics du Zócalo
	_place("plaza-bench", Vector3(-6.2, 0.05, 8.2), 0.0, 1.0, Vector3(1.8, 0.9, 0.7))
	_place("plaza-bench", Vector3(6.2, 0.05, 8.2), 0.0, 1.0, Vector3(1.8, 0.9, 0.7))
	_place("plaza-bench", Vector3(8.6, 0.05, 5.2), -90.0, 1.0, Vector3(1.8, 0.9, 0.7))
	_place("plaza-bench", Vector3(-8.6, 0.05, 5.2), 90.0, 1.0, Vector3(1.8, 0.9, 0.7))

	# Rangée d'étals du Mercado de las Flores à l'Ouest
	_place("market-stall", Vector3(-18.5, 0.05, -5.5), 90.0, 1.0, Vector3(2.1, 2.1, 1.2))
	_place("market-stall", Vector3(-18.5, 0.05, 5.5), 90.0, 1.0, Vector3(2.1, 2.1, 1.2))
	_place("market-stall", Vector3(-31.5, 0.05, 0.0), 90.0, 1.0, Vector3(2.1, 2.1, 1.2))
	_place("shopfront-house", Vector3(-35.5, 0.0, 0.0), 90.0, 1.0, Vector3(5.6, 3.6, 5.6))
	_place("cantina-table-set", Vector3(-31.8, 0.05, -3.5), 25.0, 1.0, Vector3(1.1, 0.9, 1.1))
	_place("cantina-table-set", Vector3(-31.8, 0.05, 3.5), -20.0, 1.0, Vector3(1.1, 0.9, 1.1))

	# Lampadaires coloniaux vitrés le long des 4 rues et du Zócalo (0 guirlande volante, verre translucide, bougie jour/nuit !)
	var lamp_positions := [
		Vector3(-9.5, 0.05, -3.5), Vector3(9.5, 0.05, -3.5),
		Vector3(-9.5, 0.05, 3.5),  Vector3(9.5, 0.05, 3.5),
		Vector3(-3.6, 0.05, -18.0), Vector3(3.6, 0.05, -28.0),
		Vector3(17.5, 0.05, -3.6), Vector3(27.5, 0.05, 3.6),
		Vector3(-3.6, 0.05, 18.0), Vector3(3.6, 0.05, 28.0),
		Vector3(-17.5, 0.05, -3.6), Vector3(-27.5, 0.05, 3.6)
	]
	for idx_l in range(lamp_positions.size()):
		var lpos: Vector3 = lamp_positions[idx_l]
		var lamp := _place("colonial-lamp-post", lpos, 0.0, 1.0, Vector3(0.45, 3.2, 0.45))
		if lamp:
			_upgrade_colonial_lamp_post(lamp, idx_l < 4)

	# Guirlandes de papel picado tendues sur des mâts coloniaux (0 lévitation !) & arches de cempasúchil aux entrées du Zócalo
	_place("cempasuchil-arch", Vector3(0, 0.05, -11.4), 0.0, 1.15)
	_place("cempasuchil-arch", Vector3(0, 0.05, 11.4), 180.0, 1.15)
	_place("cempasuchil-arch", Vector3(11.6, 0.05, 0), 90.0, 1.15)
	_place("cempasuchil-arch", Vector3(-11.6, 0.05, 0), -90.0, 1.15)

	for s_z in [-16.0, -26.0, 16.0, 26.0]:
		_place_anchored_street_garland(Vector3(0.0, 0.0, s_z), 0.0)
	for s_x in [-16.5, 16.5]:
		_place_anchored_street_garland(Vector3(s_x, 0.0, 0.0), 90.0)

	# Chien Xoloitzcuintli vivant et autonome patrouillant sur le Zócalo et les ruelles !
	var xolo_dog := XoloVillageDog.new()
	xolo_dog.position = Vector3(-6.4, 0.056, -6.2)
	xolo_dog.rotation_degrees.y = 42.0
	add_child(xolo_dog)
	_place("burro-with-panniers", Vector3(-16.2, 0.05, -7.8), 65.0, 1.0, Vector3(1.0, 1.3, 1.6))
	_place("elote-cart", Vector3(-16.5, 0.05, 7.8), 110.0, 1.0, Vector3(1.4, 1.5, 1.8))
	_place("flower-hand-cart", Vector3(14.5, 0.05, 5.2), -55.0, 1.0, Vector3(1.3, 1.3, 1.8))
	_place("flower-bicycle", Vector3(6.8, 0.05, -9.2), -20.0, 1.0)
	_place("procession-float", Vector3(5.8, 0.05, 12.8), 165.0, 1.0, Vector3(2.1, 2.0, 4.5))

func _build_central_walkable_kiosco() -> void:
	# Cotes exactes issues de plaza-kiosco.mjs à l'échelle 1.30 :
	# - Apothème soubassement pierre : DECK_R * 1.30 = 4.875m, marche basse STEP_R * 1.30 = 5.20m, hauteur plateau DECK_H * 1.30 = 1.17m.
	# - Escaliers encastrés Est (+X) et Ouest (-X) : largeur libre |z| <= 0.97m, du pied |x|=5.25m (y=0) au sommet |x|=3.90m (y=1.17m) !
	var kiosco_scale := 1.30
	var deck_y := 1.17
	var kiosco_vis := _place("plaza-kiosco", Vector3.ZERO, 0.0, kiosco_scale, Vector3.ZERO)
	if not kiosco_vis:
		return
	kiosco_vis.name = "CentralWalkableKiosco"

	var col_body := StaticBody3D.new()
	col_body.name = "KioscoWalkableBody"
	col_body.collision_layer = 1
	col_body.collision_mask = 0
	add_child(col_body)

	# 1. Cœur central du plateau (jusqu'à la crête intérieure des escaliers |x| = 3.90m, sommet exact à y = 1.17m)
	var deck_cs := CollisionShape3D.new()
	deck_cs.name = "KioscoDeckShape"
	var deck_cyl := CylinderShape3D.new()
	deck_cyl.radius = 3.90
	deck_cyl.height = deck_y
	deck_cs.shape = deck_cyl
	deck_cs.position = Vector3(0.0, deck_y * 0.5, 0.0)
	col_body.add_child(deck_cs)

	# 2. Soubassement octogonal plein (Nord, Sud, pans coupés 45° et piédestaux d'escaliers) couvrant 100 % de la maçonnerie jusqu'à 5.20m !
	#    Empêche absolument tout personnage ou bot de traverser le soubassement en pierre du Kiosque !
	for z_sign in [1.0, -1.0]:
		var wing_cs := CollisionShape3D.new()
		var wing_box := BoxShape3D.new()
		wing_box.size = Vector3(4.30, deck_y, 4.22)
		wing_cs.shape = wing_box
		wing_cs.position = Vector3(0.0, deck_y * 0.5, z_sign * 3.09) # couvre |z| = 0.98 .. 5.20m
		col_body.add_child(wing_cs)

	for diag_deg in [45.0, 135.0, -45.0, -135.0]:
		var drad := deg_to_rad(diag_deg)
		var corner_cs := CollisionShape3D.new()
		var corner_box := BoxShape3D.new()
		corner_box.size = Vector3(2.55, deck_y, 4.10)
		corner_cs.shape = corner_box
		corner_cs.position = Vector3(cos(drad) * 3.92, deck_y * 0.5, sin(drad) * 3.92) # face externe à apothème 5.20m !
		corner_cs.rotation.y = -drad
		col_body.add_child(corner_cs)

	# Les 4 piédestaux de pierre bordant les escaliers Est et Ouest (|x| = 3.85..5.22m, |z| = 0.98..1.88m, hauteur 1.33m)
	for sx in [1.0, -1.0]:
		for sz in [1.0, -1.0]:
			var ped_cs := CollisionShape3D.new()
			var ped_box := BoxShape3D.new()
			ped_box.size = Vector3(1.38, 1.33, 0.90)
			ped_cs.shape = ped_box
			ped_cs.position = Vector3(sx * 4.54, 0.665, sz * 1.43)
			col_body.add_child(ped_cs)

	# 3. Deux rampes d'escalier encastrées (Est +X et Ouest -X, largeur 1.90m) affleurant |x|=3.88m (y=1.175m) -> |x|=5.52m (y=-0.035m)
	var run_x := 1.64
	var rise_y := 1.21
	var ramp_len := sqrt(run_x * run_x + rise_y * rise_y)
	var ramp_thick := 0.24
	var theta := atan2(rise_y, run_x) # ~36.4° (franchi sans effort avec floor_max_angle = 48°)
	for side_sign in [1.0, -1.0]:
		var ramp_cs := CollisionShape3D.new()
		ramp_cs.name = "KioscoStairRamp_East" if side_sign > 0.0 else "KioscoStairRamp_West"
		var rbox := BoxShape3D.new()
		rbox.size = Vector3(ramp_len, ramp_thick, 1.90)
		ramp_cs.shape = rbox
		var mid_top := Vector3(side_sign * (3.88 + run_x * 0.5), (1.175 - 0.035) * 0.5, 0.0)
		var up_normal := Vector3(side_sign * sin(theta), cos(theta), 0.0)
		ramp_cs.position = mid_top - up_normal * (ramp_thick * 0.5)
		ramp_cs.rotation = Vector3(0.0, 0.0, -side_sign * theta)
		col_body.add_child(ramp_cs)

	# 4. Garde-corps physiques sur les 6 pans à balustrades (laissant +X Est et -X Ouest 100 % ouverts !)
	for deg in [45.0, 90.0, 135.0, -45.0, -90.0, -135.0]:
		var rad := deg_to_rad(deg)
		var rail_cs := CollisionShape3D.new()
		var rail_box := BoxShape3D.new()
		rail_box.size = Vector3(0.20, 1.08, 2.75)
		rail_cs.shape = rail_box
		rail_cs.position = Vector3(cos(rad) * 4.78, deck_y + 0.54, sin(rad) * 4.78)
		rail_cs.rotation.y = -rad
		col_body.add_child(rail_cs)

	# 5. Lustre chaud vacillant sous la coupole du Kiosque projetant de vraies ombres sur La Gran Ofrenda
	var dome_light := CandleLightFlicker.new()
	dome_light.name = "KioscoDomeLantern"
	dome_light.position = Vector3(0.0, 3.70, 0.0)
	dome_light.light_color = Color(1.0, 0.72, 0.30)
	dome_light.base_energy = 1.65
	dome_light.flicker_amplitude = 0.20
	dome_light.omni_range = 13.5
	dome_light.omni_attenuation = 1.45
	dome_light.light_size = 0.44
	dome_light.shadow_enabled = true
	dome_light.shadow_blur = 2.60
	dome_light.shadow_opacity = 0.68
	add_child(dome_light)

func _build_parroquia_and_campos_south() -> void:
	# Nord : Parroquia de San Luto, parvis aux cierges et chapelle latérale
	_place("parish-church", Vector3(0.0, 0.0, -46.0), 0.0, 1.0, Vector3(10.0, 10.0, 16.0))
	_place("cirio-stand", Vector3(-2.6, 0.05, -36.5), 0.0, 1.0)
	_place("cirio-stand", Vector3(2.6, 0.05, -36.5), 0.0, 1.0)
	_place("capilla-shrine", Vector3(-6.8, 0.0, -39.0), 25.0, 1.05, Vector3(2.0, 2.2, 2.0))

	# Sud : Arche de bienvenue de San Luto, camionnette chargée de soucis & autel champêtre
	_place("town-welcome-arch", Vector3(0.0, 0.0, 43.0), 180.0, 1.15)
	_place("marigold-pickup", Vector3(-5.8, 0.0, 41.0), 150.0, 1.0, Vector3(2.2, 1.8, 4.4))
	_place("capilla-shrine", Vector3(6.8, 0.0, 40.0), -155.0, 1.05, Vector3(2.0, 2.2, 2.0))

func _build_walled_panteon_east() -> void:
	# Est : Enceinte continue du Panteón (zéro trou autour du portail & grilles alignées dans leurs poteaux)
	_place("cemetery-gate", Vector3(39.0, 0.0, 0.0), -90.0, 1.0)
	for wz in [-11, -9, -7, -5, -3, 3, 5, 7, 9, 11]:
		var part_w := "iron-cemetery-fence-run" if absi(wz) <= 7 else "cemetery-wall-run"
		var w_inst := _place(part_w, Vector3(39.0, 0.0, float(wz)), 90.0, 1.0, Vector3(2.0, 2.2, 0.4))
		if w_inst and part_w == "iron-cemetery-fence-run":
			_straighten_iron_fence_gate_leaf(w_inst)
	for nx in [40, 42, 44, 46, 48, 50, 52, 54]:
		_place("nicho-wall-run", Vector3(float(nx), 0.0, -12.0), 0.0, 1.0, Vector3(2.0, 2.4, 0.6))
		_place("cemetery-wall-run", Vector3(float(nx), 0.0, 12.0), 180.0, 1.0, Vector3(2.0, 2.2, 0.5))
	for wz_back in [-11, -9, -7, -5, 5, 7, 9, 11]:
		_place("cemetery-wall-run", Vector3(55.0, 0.0, float(wz_back)), -90.0, 1.0, Vector3(2.0, 2.2, 0.4))

	_place("panteon-chapel", Vector3(51.0, 0.0, 0.0), -90.0, 1.0, Vector3(6.0, 6.0, 8.0))
	_place("family-mausoleum", Vector3(44.5, 0.0, -8.2), 0.0, 1.0, Vector3(3.2, 3.6, 3.2))
	_place("family-mausoleum", Vector3(44.5, 0.0, 8.2), 180.0, 1.0, Vector3(3.2, 3.6, 3.2))
	_place("grave-plot", Vector3(43.0, 0.0, -4.2), -90.0, 1.0, Vector3(1.8, 0.9, 2.2))
	_place("grave-plot", Vector3(46.5, 0.0, -4.2), -90.0, 1.0, Vector3(1.8, 0.9, 2.2))
	_place("childs-grave", Vector3(43.0, 0.0, 4.2), -90.0, 1.0, Vector3(1.4, 0.9, 1.8))
	_place("stone-grave-angel", Vector3(46.8, 0.0, 4.5), -110.0, 1.0, Vector3(1.4, 2.2, 1.4))
	_place("grave-cross", Vector3(41.5, 0.0, 6.8), -90.0, 1.0)
	_place("panteon-cypress", Vector3(40.5, 0.0, -9.5), 0.0, 1.2)
	_place("panteon-cypress", Vector3(40.5, 0.0, 9.5), 40.0, 1.2)
	_place("panteon-cypress", Vector3(50.0, 0.0, -8.5), 15.0, 1.15)
	_place("panteon-cypress", Vector3(50.0, 0.0, 8.5), -25.0, 1.15)

func _straighten_iron_fence_gate_leaf(fence_inst: Node3D) -> void:
	# Dans iron-cemetery-fence-run.glb, 'gate-leaf' est pivoté de 27° d'origine : on le remet strictement droit entre ses poteaux !
	var leaf := fence_inst.find_child("gate-leaf", true, false) as Node3D
	if leaf:
		leaf.rotation_degrees = Vector3.ZERO
	var ap := fence_inst.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if ap and ap.has_animation("tick"):
		var anim := ap.get_animation("tick").duplicate() as Animation
		for ti in range(anim.get_track_count() - 1, -1, -1):
			if "gate-leaf" in str(anim.track_get_path(ti)):
				anim.remove_track(ti)
		var lib := ap.get_animation_library("")
		if lib:
			lib.add_animation("tick_straight", anim)
			ap.play("tick_straight")

func _build_village_nooks_and_prep_spawns() -> void:
	# Recoins extérieurs + échoppes qui complètent les 14 maisons (habitées et ouvertes) pour la fouille !
	var spawn_root := Node3D.new()
	spawn_root.name = "VillagePrepSpawns"
	add_child(spawn_root)

	var spawn_coords := [
		Vector3(-14.2, 0.12, -2.0),  # Sous la galerie Los Portales Nord
		Vector3(-14.2, 0.12, 3.0),   # Sous la galerie Los Portales Sud
		Vector3(-17.4, 0.12, -5.2),  # Étal du Mercado Nord
		Vector3(-17.4, 0.12, 5.2),   # Étal du Mercado Sud
		Vector3(-31.2, 0.12, -2.4),  # Terrasse de la Cantina Ouest
		Vector3(-5.8, 0.12, -37.2),  # Chapelle du Parvis Nord
		Vector3(3.2, 0.12, -36.2),   # Cierges de la Parroquia
		Vector3(5.8, 0.12, 38.6),    # Sanctuaire des Champs Sud
		Vector3(-4.2, 0.12, 39.2),   # Près de la camionnette de Cempasúchil
		Vector3(41.2, 0.12, -2.2),   # Allée d'entrée du Panteón
		Vector3(47.2, 0.12, 0.0),    # Parvis de la chapelle du Panteón
		Vector3(44.2, 0.12, -6.2),   # Devant le mausolée Nord du Panteón
		Vector3(7.2, 0.12, -6.8),    # Rebord de la fontaine du Zócalo
		Vector3(-7.2, 0.12, 7.2),    # Banc Sud-Ouest du Zócalo
		Vector3(16.5, 0.12, -16.5),  # Ruelle Nord-Est derrière les maisons
		Vector3(-18.5, 0.12, 16.5)   # Ruelle Sud-Ouest derrière le marché
	]
	for idx in range(spawn_coords.size()):
		var mk := Marker3D.new()
		mk.name = "PrepSpawn_%02d" % (idx + 1)
		var sc: Vector3 = spawn_coords[idx]
		mk.position = Vector3(sc.x, SanLutoTerrainRelief.sample_height(sc.x, sc.z) + 0.006, sc.z)
		mk.add_to_group("prep_spawn_points")
		spawn_root.add_child(mk)

func _build_progressive_fiesta_decor() -> void:
	# Paliers visuels qui illuminent le Zócalo à mesure que La Gran Ofrenda se garnit (25% / 50% / 75% / 100%) !
	var t1 := Node3D.new()
	add_child(t1)
	_place("alebrije", Vector3(-3.6, 0.05, -7.2), 25.0, 1.15, Vector3.ZERO, t1)
	_place("alebrije", Vector3(3.6, 0.05, -7.2), -25.0, 1.15, Vector3.ZERO, t1)
	_fiesta_tier_nodes.append(t1)

	var t2 := Node3D.new()
	add_child(t2)
	_place("mojiganga", Vector3(-4.2, 0.05, 8.8), 165.0, 1.0, Vector3.ZERO, t2)
	_place("mojiganga", Vector3(4.2, 0.05, 8.8), -165.0, 1.0, Vector3.ZERO, t2)
	_fiesta_tier_nodes.append(t2)

	var t3 := Node3D.new()
	add_child(t3)
	for i in range(8):
		if i == 0 or i == 4:
			continue # Laisse les escaliers Est (+X) et Ouest (-X) du Kiosque 100 % dégagés !
		var a := TAU * float(i) / 8.0
		_place("veladora-votives", Vector3(cos(a) * 5.6, 0.06, sin(a) * 5.6), 0.0, 1.3, Vector3.ZERO, t3)
	var grand_glow := CandleLightFlicker.new()
	grand_glow.position = Vector3(0, 3.8, 0)
	grand_glow.light_color = Color(1.0, 0.68, 0.22)
	grand_glow.base_energy = 1.65
	grand_glow.flicker_amplitude = 0.20
	grand_glow.omni_range = 16.0
	t3.add_child(grand_glow)
	_fiesta_tier_nodes.append(t3)

func _build_flora_and_bougainvillea() -> void:
	# Murs fleuris de bougainvilliers délimitant les jardins et ruelles + végétation mexicaine
	var walls_and_flora := [
		["bougainvillea-wall", Vector3(-18.0, 0, -20.0), 90.0],
		["bougainvillea-wall", Vector3(18.0, 0, -20.0), -90.0],
		["bougainvillea-wall", Vector3(-18.0, 0, 21.0), 90.0],
		["bougainvillea-wall", Vector3(18.0, 0, 21.0), -90.0],
		["bougainvillea-wall", Vector3(-7.0, 0, -27.5), 0.0],
		["bougainvillea-wall", Vector3(7.0, 0, -27.5), 0.0],
		["mesquite-tree", Vector3(-34, 0, -18), 15.0],
		["mesquite-tree", Vector3(-34, 0, 18), 80.0],
		["mesquite-tree", Vector3(26, 0, 24), -45.0],
		["mesquite-tree", Vector3(24, 0, -25), 120.0],
		["mesquite-tree", Vector3(-22, 0, -35), -70.0],
		["mesquite-tree", Vector3(22, 0, -35), 40.0],
		["agave", Vector3(-24, 0, 28), 0.0],
		["agave", Vector3(22, 0, 30), 50.0],
		["agave", Vector3(36, 0, -16), 25.0],
		["nopal-cactus", Vector3(-36, 0, 9), 30.0],
		["nopal-cactus", Vector3(18, 0, 36), -20.0],
		["nopal-cactus", Vector3(36, 0, 16), 65.0]
	]
	for item in walls_and_flora:
		var p: Vector3 = item[1] as Vector3
		var pname := str(item[0])
		var ground_y := SanLutoTerrainRelief.sample_height(p.x, p.z)
		var sink := 0.16 if pname == "bougainvillea-wall" else 0.06
		var snapped := Vector3(p.x, ground_y - sink, p.z)
		_place(pname, snapped, float(item[2]), 1.0)

func _on_fiesta_progress_changed(progress: float) -> void:
	if _fiesta_tier_nodes.size() >= 3:
		_fiesta_tier_nodes[0].visible = progress >= 25.0
		_fiesta_tier_nodes[1].visible = progress >= 50.0
		_fiesta_tier_nodes[2].visible = progress >= 75.0

func _on_phase_changed(new_phase: GameStateMachine.Phase) -> void:
	var is_lit := false
	var energy := 0.0
	if GameStateMachine and GameStateMachine.match_active:
		match new_phase:
			GameStateMachine.Phase.TRIAL, GameStateMachine.Phase.TRANSITION_TRIAL:
				is_lit = true
				energy = 1.45
			GameStateMachine.Phase.NIGHT, GameStateMachine.Phase.TRANSITION_NIGHT:
				is_lit = true
				energy = 2.15
	_apply_street_lanterns_phase(is_lit, energy)

func _upgrade_colonial_lamp_post(lamp: Node3D, cast_shadows: bool) -> void:
	# 1. Masquer intégralement le bout de guirlande en lévitation ('papel') tout en préservant l'AnimationPlayer (zéro warning !)
	var floating_papel := lamp.find_child("papel", true, false) as Node3D
	if floating_papel:
		floating_papel.visible = false
		floating_papel.scale = Vector3.ZERO

	# 2. Transformer 'panes' en vrai verre translucide (zéro surface grise opaque !)
	var glass_mat := StandardMaterial3D.new()
	glass_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	glass_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	glass_mat.albedo_color = Color(0.84, 0.90, 0.94, 0.22)
	glass_mat.roughness = 0.14
	glass_mat.metallic_specular = 0.86

	var panes_mesh := lamp.find_child("panes", true, false) as MeshInstance3D
	if panes_mesh:
		panes_mesh.material_override = glass_mat
		panes_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	# 3. Installer une vraie bougie en cire d'abeille visible à l'intérieur de la cage vitrée (y = 2.34 .. 2.94)
	var interior_candle := Node3D.new()
	interior_candle.name = "InteriorWaxCandle"
	lamp.add_child(interior_candle)

	var saucer := MeshInstance3D.new()
	var sc := CylinderMesh.new()
	sc.radial_segments = 6
	sc.rings = 1
	sc.top_radius = 0.056
	sc.bottom_radius = 0.042
	sc.height = 0.018
	saucer.mesh = sc
	saucer.position = Vector3(0.0, 2.37, 0.0)
	saucer.material_override = SanLutoLowPolyCraft.get_antique_brass_mat()
	interior_candle.add_child(saucer)

	var wax_mat := StandardMaterial3D.new()
	wax_mat.albedo_color = Color(0.95, 0.89, 0.74)
	wax_mat.roughness = 0.58
	var wax := MeshInstance3D.new()
	var wc := CylinderMesh.new()
	wc.radial_segments = 6
	wc.rings = 1
	wc.top_radius = 0.036
	wc.bottom_radius = 0.042
	wc.height = 0.22
	wax.mesh = wc
	wax.position = Vector3(0.0, 2.49, 0.0)
	wax.material_override = wax_mat
	interior_candle.add_child(wax)

	var wick := MeshInstance3D.new()
	var wk := CylinderMesh.new()
	wk.radial_segments = 5
	wk.rings = 1
	wk.top_radius = 0.004
	wk.bottom_radius = 0.005
	wk.height = 0.028
	wick.mesh = wk
	wick.position = Vector3(0.0, 2.61, 0.0)
	wick.material_override = SanLutoLowPolyCraft.get_wrought_iron_mat()
	interior_candle.add_child(wick)

	# 4. Flamme pilotée Jour/Nuit (masquer l'ancienne flamme décentrée sans casser la piste d'animation)
	var old_flame := lamp.find_child("flame", true, false) as Node3D
	if old_flame:
		old_flame.visible = false
		old_flame.scale = Vector3.ZERO

	var flame_mesh := MeshInstance3D.new()
	flame_mesh.name = "InteriorCandleFlame"
	var fc := CylinderMesh.new()
	fc.radial_segments = 5
	fc.rings = 1
	fc.top_radius = 0.003
	fc.bottom_radius = 0.028
	fc.height = 0.095
	flame_mesh.mesh = fc
	flame_mesh.position = Vector3(0.0, 2.67, 0.0)
	flame_mesh.material_override = SanLutoMaterialLibrary.get_candle_flame_material()
	flame_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	flame_mesh.visible = false
	interior_candle.add_child(flame_mesh)

	var omni := CandleLightFlicker.new()
	omni.name = "StreetLanternLight"
	omni.position = Vector3(0, 2.72, 0)
	omni.light_color = Color(1.0, 0.68, 0.28)
	omni.base_energy = 0.0
	omni.flicker_amplitude = 0.09
	omni.omni_range = 12.5
	omni.omni_attenuation = 1.55
	omni.light_size = 0.48
	omni.shadow_enabled = cast_shadows
	omni.shadow_blur = 2.85
	omni.shadow_opacity = 0.65
	omni.shadow_normal_bias = 1.6
	omni.visible = false
	lamp.add_child(omni)

	_street_lantern_entries.append({
		"light": omni,
		"flame": flame_mesh,
		"glass_mat": glass_mat
	})

func _apply_street_lanterns_phase(is_lit: bool, energy: float) -> void:
	for entry in _street_lantern_entries:
		var omni := entry.get("light", null) as CandleLightFlicker
		var flame := entry.get("flame", null) as Node3D
		var gmat := entry.get("glass_mat", null) as StandardMaterial3D
		if is_instance_valid(flame):
			flame.visible = is_lit
		if is_instance_valid(omni):
			omni.visible = is_lit
			omni.base_energy = energy if is_lit else 0.0
			omni.light_energy = omni.base_energy
		if gmat:
			if is_lit:
				gmat.albedo_color = Color(1.0, 0.78, 0.42, 0.34)
				gmat.emission_enabled = true
				gmat.emission = Color(1.0, 0.62, 0.18)
				gmat.emission_energy_multiplier = 0.65 if energy < 1.8 else 0.95
			else:
				gmat.albedo_color = Color(0.84, 0.90, 0.94, 0.22)
				gmat.emission_enabled = false
				gmat.emission_energy_multiplier = 0.0

func _place_anchored_street_garland(center_pos: Vector3, yaw_deg: float) -> void:
	# Portée totale = 6.20m (demi-portée 3.10m) : ancre les deux bouts de corde dans l'anneau à y=4.20m de deux vrais mâts sur les trottoirs !
	const HALF_SPAN := 3.10
	const ANCHOR_Y := 4.20
	const SCALE_YZ := 1.05
	var garland := _place(
		"papel-picado-string",
		Vector3(center_pos.x, ANCHOR_Y - 3.0 * SCALE_YZ, center_pos.z),
		yaw_deg,
		1.0
	)
	if garland:
		garland.scale = Vector3(HALF_SPAN / 2.0, SCALE_YZ, SCALE_YZ)

	var rad := deg_to_rad(yaw_deg)
	var span_dir := Vector3(cos(rad), 0.0, -sin(rad))
	for end_sign in [-1.0, 1.0]:
		var mast := SanLutoLowPolyCraft.build_fiesta_garland_mast(ANCHOR_Y)
		mast.add_to_group("fiesta_garland_mast")
		mast.position = center_pos + span_dir * (end_sign * HALF_SPAN)
		add_child(mast)

# === RELIEF MEXICAIN : MESAS DE LA SIERRA, ROCHERS, CAILLOUX & DENSITÉ DE QUARTIERS ===

var _sierra_rock_mat: ShaderMaterial
var _boulder_rock_mat: ShaderMaterial
var _env_props_mat: StandardMaterial3D

func _get_sierra_rock_mat() -> ShaderMaterial:
	if not _sierra_rock_mat:
		var sh := load("res://shaders/mexican_rock.gdshader") as Shader
		_sierra_rock_mat = ShaderMaterial.new()
		_sierra_rock_mat.shader = sh
		_sierra_rock_mat.set_shader_parameter("rock_base_color", Color(0.66, 0.42, 0.27))
		_sierra_rock_mat.set_shader_parameter("rock_strata_color", Color(0.49, 0.30, 0.20))
		_sierra_rock_mat.set_shader_parameter("dust_top_color", Color(0.76, 0.57, 0.40))
		_sierra_rock_mat.set_shader_parameter("strata_scale", 0.72)
		_sierra_rock_mat.set_shader_parameter("dust_amount", 0.58)
	return _sierra_rock_mat

func _get_boulder_rock_mat() -> ShaderMaterial:
	if not _boulder_rock_mat:
		var sh := load("res://shaders/mexican_rock.gdshader") as Shader
		_boulder_rock_mat = ShaderMaterial.new()
		_boulder_rock_mat.shader = sh
		_boulder_rock_mat.set_shader_parameter("rock_base_color", Color(0.58, 0.45, 0.35))
		_boulder_rock_mat.set_shader_parameter("rock_strata_color", Color(0.42, 0.32, 0.24))
		_boulder_rock_mat.set_shader_parameter("dust_top_color", Color(0.69, 0.54, 0.40))
		_boulder_rock_mat.set_shader_parameter("strata_scale", 2.45)
		_boulder_rock_mat.set_shader_parameter("dust_amount", 0.48)
	return _boulder_rock_mat

func _get_env_props_mat() -> StandardMaterial3D:
	if not _env_props_mat:
		_env_props_mat = StandardMaterial3D.new()
		_env_props_mat.albedo_texture = load("res://assets/free-environment-props-3d-low-poly-models/Texture/Texture.png") as Texture2D
		_env_props_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		_env_props_mat.roughness = 0.88
		_env_props_mat.specular_mode = BaseMaterial3D.SPECULAR_SCHLICK_GGX
	return _env_props_mat

func _apply_material_override_recursive(node: Node, mat: Material) -> void:
	if node is MeshInstance3D:
		(node as MeshInstance3D).material_override = mat
	for child in node.get_children():
		_apply_material_override_recursive(child, mat)

func _place_external_scene(
	res_path: String,
	pos: Vector3,
	yaw_deg: float,
	scale_vec: Vector3,
	mat_override: Material,
	parent_node: Node3D,
	collider_radius: float = 0.0
) -> Node3D:
	var ps := load(res_path) as PackedScene
	if not ps:
		return null
	var inst := ps.instantiate() as Node3D
	if not inst:
		return null
	parent_node.add_child(inst)
	inst.position = pos
	inst.rotation_degrees.y = yaw_deg
	inst.scale = scale_vec
	if mat_override:
		_apply_material_override_recursive(inst, mat_override)
	if collider_radius > 0.05:
		var sb := StaticBody3D.new()
		sb.collision_layer = 1
		sb.collision_mask = 0
		var cs := CollisionShape3D.new()
		var sph := SphereShape3D.new()
		sph.radius = collider_radius
		cs.shape = sph
		cs.position = Vector3(0.0, collider_radius * 0.45, 0.0)
		sb.add_child(cs)
		parent_node.add_child(sb)
		sb.global_position = pos
	return inst

func _build_sierra_horizon_mesas() -> void:
	var root := Node3D.new()
	root.name = "SierraMadreHorizon"
	add_child(root)

	var mountain_dir := "res://assets/free-desert-mountain-3d-low-poly-models/Fbx/"
	var mesas := [
		"Plateau_desert_001.fbx", "Plateau_desert_002.fbx", "Plateau_desert_003.fbx",
		"Plateau_desert_004.fbx", "Plateau_desert_005.fbx"
	]
	var peaks := [
		"Mountain_desert_001.fbx", "Mountain_desert_002.fbx", "Mountain_desert_003.fbx",
		"Mountain_desert_005.fbx", "Mountain_desert_006.fbx", "Mountain_desert_008.fbx",
		"Mountain_desert_009.fbx"
	]
	var hills := [
		"Hill_desert_001.fbx", "Hill_desert_002.fbx", "Hill_desert_003.fbx",
		"Hill_desert_004.fbx", "Hill_desert_005.fbx"
	]

	var mat := _get_sierra_rock_mat()
	var rng := RandomNumberGenerator.new()
	rng.seed = 18840107

	# Couronne principale de collines et plateaux autour de San Luto (recentrée pour laisser > 12 m derrière la chapelle du Panteón !)
	var ring_center := Vector2(8.0, -2.0)
	var ring_count := 26
	for i in range(ring_count):
		var angle := (TAU * float(i) / float(ring_count)) + rng.randf_range(-0.05, 0.05)
		var dist := rng.randf_range(86.0, 108.0)
		var wx := ring_center.x + sin(angle) * dist
		var wz := ring_center.y + cos(angle) * dist
		# Préserver la poche isolée du sanctuaire ChurchLobby (z = -95) et toute l'emprise du Panteón (x <= 72, |z| <= 24)
		if wz < -68.0 and absf(wx) < 30.0:
			continue
		if wx > 32.0 and wx < 78.0 and absf(wz) < 28.0:
			continue
		var fname := str(mesas[i % mesas.size()]) if (i % 3 == 0) else str(hills[i % hills.size()])
		var gy := SanLutoTerrainRelief.sample_height(clampf(wx, -92.0, 92.0), clampf(wz, -92.0, 92.0))
		var sc := rng.randf_range(1.05, 1.45)
		_place_external_scene(
			mountain_dir + fname,
			Vector3(wx, gy - 4.4, wz),
			rng.randf_range(0.0, 360.0),
			Vector3(sc, sc * rng.randf_range(0.90, 1.25), sc),
			mat,
			root
		)

	# Second anneau lointain de grands pitons et mesas de la Sierra Madre (r = 114m..138m)
	var outer_count := 22
	for j in range(outer_count):
		var ang2 := (TAU * float(j) / float(outer_count)) + 0.14
		var dist2 := rng.randf_range(114.0, 138.0)
		var wx2 := ring_center.x + sin(ang2) * dist2
		var wz2 := ring_center.y + cos(ang2) * dist2
		if wz2 < -68.0 and absf(wx2) < 34.0:
			continue
		var fname2 := str(peaks[j % peaks.size()]) if (j % 2 == 0) else str(mesas[j % mesas.size()])
		var gy2 := clampf(SanLutoTerrainRelief.sample_height(clampf(wx2, -92.0, 92.0), clampf(wz2, -92.0, 92.0)), 4.0, 16.0)
		var sc2 := rng.randf_range(1.30, 1.85)
		_place_external_scene(
			mountain_dir + fname2,
			Vector3(wx2, gy2 - 5.8, wz2),
			rng.randf_range(0.0, 360.0),
			Vector3(sc2, sc2 * rng.randf_range(1.0, 1.38), sc2),
			mat,
			root
		)

func _build_village_rocks_and_pebbles() -> void:
	var root := Node3D.new()
	root.name = "VillageRocksAndPebbles"
	add_child(root)

	var obj_dir := "res://assets/Update 1.1/OBJ/"
	var lp_dir := "res://assets/LowPoly Environment Pack/"
	var boulder_mat := _get_boulder_rock_mat()
	var rng := RandomNumberGenerator.new()
	rng.seed = 18840219

	# 1. Affleurements rocheux & blocs naturels sur les tertres, lisières de quartiers et pourtour du Panteón
	var rock_anchors: Array[Vector2] = [
		Vector2(-19.5, -24.0), Vector2(-28.0, -21.5), Vector2(-33.5, -29.0),
		Vector2(-17.5, -36.0), Vector2(-29.0, -35.0), Vector2(-14.5, -42.5),
		Vector2(17.5, -24.5), Vector2(27.0, -22.5), Vector2(34.5, -28.0),
		Vector2(18.5, -36.5), Vector2(29.5, -36.0), Vector2(14.5, -43.0),
		Vector2(25.5, -18.0), Vector2(35.0, -17.5), Vector2(40.5, -14.5),
		Vector2(40.5, 14.5), Vector2(34.5, 18.0), Vector2(24.5, 18.5),
		Vector2(18.5, 25.5), Vector2(28.5, 27.5), Vector2(34.0, 33.5),
		Vector2(17.5, 36.5), Vector2(12.5, 42.0), Vector2(-12.5, 42.0),
		Vector2(-18.5, 36.5), Vector2(-28.0, 33.5), Vector2(-34.0, 26.5),
		Vector2(-19.5, 24.5), Vector2(-26.5, 18.5), Vector2(-36.5, 14.5),
		Vector2(-38.0, -14.0), Vector2(-36.0, 7.5), Vector2(-36.5, -7.5),
		Vector2(59.0, -13.5), Vector2(59.0, 13.5), Vector2(48.0, -16.5), Vector2(48.0, 16.5)
	]

	var obj_rocks := ["rock01.obj", "rock02.obj", "rock03.obj", "rock04.obj", "rock05.obj", "rock06.obj", "rock07.obj", "rock08.obj"]
	var slab_rocks := ["Rock_1.fbx", "Rock_2.fbx", "Rock_3.fbx", "Rock_4.fbx", "Rock_5.fbx", "Rock_6.fbx"]

	for idx in range(rock_anchors.size()):
		var pt: Vector2 = rock_anchors[idx]
		var gy := SanLutoTerrainRelief.sample_height(pt.x, pt.y)
		var r_mesh := load(obj_dir + str(obj_rocks[idx % obj_rocks.size()])) as Mesh
		if r_mesh:
			var mi := MeshInstance3D.new()
			mi.mesh = r_mesh
			var sc := rng.randf_range(0.32, 0.72)
			mi.position = Vector3(pt.x, gy - sc * 0.45, pt.y)
			mi.rotation_degrees = Vector3(rng.randf_range(-7.0, 7.0), rng.randf_range(0.0, 360.0), rng.randf_range(-7.0, 7.0))
			mi.scale = Vector3(sc * rng.randf_range(0.9, 1.25), sc * rng.randf_range(0.75, 1.05), sc * rng.randf_range(0.9, 1.25))
			mi.material_override = boulder_mat
			root.add_child(mi)

			var sb := StaticBody3D.new()
			sb.collision_layer = 1
			sb.collision_mask = 0
			var cs := CollisionShape3D.new()
			var sph := SphereShape3D.new()
			sph.radius = sc * 1.45
			cs.shape = sph
			sb.add_child(cs)
			sb.position = Vector3(pt.x, gy + sc * 0.45, pt.y)
			root.add_child(sb)

		# Dalle rocheuse plate LowPoly Environment Pack enchâssée au pied de l'affleurement (à bonne distance du centre)
		var slab_name := str(slab_rocks[idx % slab_rocks.size()])
		var slab_ang := rng.randf_range(0.0, TAU)
		var slab_rad := rng.randf_range(1.75, 2.85)
		var slab_pos := pt + Vector2(cos(slab_ang) * slab_rad, sin(slab_ang) * slab_rad)
		if SanLutoTerrainRelief.flat_mask(slab_pos.x, slab_pos.y) > 0.10:
			var sy := SanLutoTerrainRelief.sample_height(slab_pos.x, slab_pos.y)
			var ssc := rng.randf_range(0.55, 1.05)
			_place_external_scene(
				lp_dir + slab_name,
				Vector3(slab_pos.x, sy - 0.14, slab_pos.y),
				rng.randf_range(0.0, 360.0),
				Vector3(ssc, ssc * 0.9, ssc),
				boulder_mat,
				root
			)

		# Touffes d'aloès, cactus ou buissons arides nichés à côté du rocher (jamais posés dessus !)
		var plant_ang := slab_ang + rng.randf_range(1.6, 2.8)
		var plant_rad := rng.randf_range(1.85, 2.85)
		var flora_pt := pt + Vector2(cos(plant_ang) * plant_rad, sin(plant_ang) * plant_rad)
		if idx % 2 == 0:
			if SanLutoTerrainRelief.flat_mask(flora_pt.x, flora_pt.y) > 0.12 and _is_clear_for_pebble(flora_pt.x, flora_pt.y):
				var fy := SanLutoTerrainRelief.sample_height(flora_pt.x, flora_pt.y)
				var fmesh_name := "aloe.obj" if (idx % 4 == 0) else ("cactus01.obj" if (idx % 6 == 0) else "cactus02.obj")
				var fmesh := load(obj_dir + fmesh_name) as Mesh
				if fmesh:
					var fmi := MeshInstance3D.new()
					fmi.mesh = fmesh
					var fsc := rng.randf_range(0.68, 1.05) if fmesh_name == "aloe.obj" else rng.randf_range(1.35, 2.15)
					fmi.position = Vector3(flora_pt.x, fy - 0.08, flora_pt.y)
					fmi.rotation_degrees.y = rng.randf_range(0.0, 360.0)
					fmi.scale = Vector3.ONE * fsc
					root.add_child(fmi)
		else:
			if SanLutoTerrainRelief.flat_mask(flora_pt.x, flora_pt.y) > 0.20 and _is_clear_for_pebble(flora_pt.x, flora_pt.y):
				var by := SanLutoTerrainRelief.sample_height(flora_pt.x, flora_pt.y)
				var bname := "Bush_%d.fbx" % ((idx % 3) + 1)
				var bsc := rng.randf_range(0.55, 0.90)
				var bmat := StandardMaterial3D.new()
				bmat.albedo_color = Color(0.36, 0.42, 0.23)
				bmat.roughness = 0.90
				_place_external_scene(
					lp_dir + bname,
					Vector3(flora_pt.x, by - 0.12, flora_pt.y),
					rng.randf_range(0.0, 360.0),
					Vector3.ONE * bsc,
					bmat,
					root
				)

	# 2. Semis dense de ~950 cailloux et pierres naturelles (MultiMeshInstance3D)
	var pebble_mesh := load(obj_dir + "rock02.obj") as Mesh
	if pebble_mesh:
		var pebble_positions: Array[Vector3] = []
		var pebble_scales: Array[Vector3] = []
		var pebble_yaws: Array[float] = []

		# a) Cailloux et éboulis moyens autour des 37 affleurements rocheux
		for pt2 in rock_anchors:
			for _k in range(13):
				var ang := rng.randf_range(0.0, TAU)
				var rad := rng.randf_range(1.2, 4.8)
				var px := pt2.x + cos(ang) * rad
				var pz := pt2.y + sin(ang) * rad
				if _is_clear_for_pebble(px, pz):
					var py := SanLutoTerrainRelief.sample_height(px, pz)
					var s := rng.randf_range(0.055, 0.165)
					pebble_positions.append(Vector3(px, py - s * 0.32, pz))
					pebble_scales.append(Vector3(s * rng.randf_range(0.85, 1.38), s * rng.randf_range(0.50, 0.88), s * rng.randf_range(0.85, 1.38)))
					pebble_yaws.append(rng.randf_range(0.0, TAU))

		# b) Bordures des rues pavées & terrains terreux de tout le village
		for _m in range(520):
			var px2 := rng.randf_range(-42.0, 46.0)
			var pz2 := rng.randf_range(-46.0, 44.0)
			if _is_clear_for_pebble(px2, pz2):
				var py2 := SanLutoTerrainRelief.sample_height(px2, pz2)
				var s2 := rng.randf_range(0.042, 0.125)
				pebble_positions.append(Vector3(px2, py2 - s2 * 0.30, pz2))
				pebble_scales.append(Vector3(s2 * rng.randf_range(0.82, 1.40), s2 * rng.randf_range(0.48, 0.85), s2 * rng.randf_range(0.82, 1.40)))
				pebble_yaws.append(rng.randf_range(0.0, TAU))

		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = pebble_mesh
		mm.instance_count = pebble_positions.size()
		for i in range(pebble_positions.size()):
			var ppos: Vector3 = pebble_positions[i]
			var nrm := SanLutoTerrainRelief.sample_normal(ppos.x, ppos.z)
			var b := Basis(Vector3.UP, pebble_yaws[i])
			var q_align := Quaternion(Vector3.UP, nrm)
			b = Basis(q_align) * b
			b = b.scaled(pebble_scales[i])
			mm.set_instance_transform(i, Transform3D(b, ppos))

		var mmi := MultiMeshInstance3D.new()
		mmi.name = "ScatteredVillagePebbles"
		mmi.multimesh = mm
		mmi.material_override = boulder_mat
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mmi)

func _is_clear_for_pebble(x: float, z: float) -> bool:
	# Ne jamais poser de caillou sur les dalles du Zócalo, les rues pavées, les intérieurs de maisons ni la Parroquia
	if absf(x) <= 11.4 and absf(z) <= 11.4:
		return false
	if absf(x) <= 3.35 and z >= -46.0 and z <= 44.0:
		return false
	if absf(z) <= 3.35 and x >= -36.0 and x <= 52.0:
		return false
	for lc in SanLutoTerrainRelief.VILLAGE_LOT_CENTERS:
		if absf(x - lc.x) <= 3.6 and absf(z - lc.y) <= 3.6:
			return false
	if absf(x) <= 7.0 and z >= -54.0 and z <= -36.0:
		return false
	return true

func _build_barrio_density_props() -> void:
	var root := Node3D.new()
	root.name = "BarrioDensityProps"
	add_child(root)

	var env_dir := "res://assets/free-environment-props-3d-low-poly-models/FBX/"
	var lp_dir := "res://assets/LowPoly Environment Pack/"
	var env_mat := _get_env_props_mat()
	var rock_mat := _get_boulder_rock_mat()

	# 1. Clôtures rustiques mexicaines UNIQUEMENT sur les terrains plats/stables (zéro rail flottant en pente !)
	var fences := [
		["Fense_1.fbx", Vector3(-13.8, 0.0, 36.2), 0.0],
		["Fense_2.fbx", Vector3(-13.8, 0.0, 40.0), 0.0],
		["Fense_3.fbx", Vector3(13.8, 0.0, 36.2), 180.0],
		["Fense_4.fbx", Vector3(13.8, 0.0, 40.0), 180.0],
		["Fense_1.fbx", Vector3(-19.5, 0.0, -28.0), 90.0],
		["Fense_2.fbx", Vector3(19.5, 0.0, -28.0), 90.0]
	]
	for f_item in fences:
		var fp: Vector3 = f_item[1] as Vector3
		var fy := SanLutoTerrainRelief.sample_height(fp.x, fp.z)
		_place_external_scene(env_dir + str(f_item[0]), Vector3(fp.x, fy - 0.14, fp.z), float(f_item[2]), Vector3.ONE * 0.92, env_mat, root, 0.55)

	# 2. Sacs de maïs / cacao & caisses autour du Mercado, de la Cantina et des étals
	var sack_spots := [
		["Bag_1.fbx", Vector3(-19.8, 0.0, -4.6), 25.0, 0.88],
		["bag_2.fbx", Vector3(-19.4, 0.0, -6.4), -35.0, 0.85],
		["Bag_1.fbx", Vector3(-19.8, 0.0, 4.7), 115.0, 0.88],
		["bag_2.fbx", Vector3(-32.8, 0.0, 2.2), -20.0, 0.86],
		["Bag_1.fbx", Vector3(-33.4, 0.0, -2.5), 60.0, 0.84],
		["Log_1.fbx", Vector3(-27.0, 0.0, -22.5), 32.0, 0.50],
		["Log_2.fbx", Vector3(27.5, 0.0, 21.5), -48.0, 0.48]
	]
	for s_item in sack_spots:
		var sp: Vector3 = s_item[1] as Vector3
		var sy := SanLutoTerrainRelief.sample_height(sp.x, sp.z)
		var is_lp := str(s_item[0]).begins_with("Log_")
		var full_p := (lp_dir if is_lp else env_dir) + str(s_item[0])
		var mat_use: Material = null if is_lp else env_mat
		_place_external_scene(full_p, Vector3(sp.x, sy - 0.10, sp.z), float(s_item[2]), Vector3.ONE * float(s_item[3]), mat_use, root, 0.48)

	# 3. Dalles rocheuses gréseuses naturelles (LowPoly Environment Pack Rock_1..4) encastrées dans les sentiers & herbages arides
	var flat_slabs := [
		Vector3(-16.5, 0.0, -18.5), Vector3(16.5, 0.0, -18.5),
		Vector3(-16.5, 0.0, 19.5), Vector3(16.5, 0.0, 19.5),
		Vector3(-25.0, 0.0, -6.2), Vector3(-25.0, 0.0, 6.2),
		Vector3(26.5, 0.0, -6.2), Vector3(26.5, 0.0, 6.2),
		Vector3(-21.0, 0.0, -18.0), Vector3(-22.5, 0.0, -24.5)
	]
	for st_i in range(flat_slabs.size()):
		var stp: Vector3 = flat_slabs[st_i]
		var sty := SanLutoTerrainRelief.sample_height(stp.x, stp.z)
		_place_external_scene(
			lp_dir + "Rock_%d.fbx" % ((st_i % 4) + 1),
			Vector3(stp.x, sty - 0.09, stp.z),
			float(st_i * 47),
			Vector3(0.45, 0.42, 0.45),
			rock_mat,
			root
		)

	# Herbes sèches et plantes basses arides dans les creux terreux
	var grass_mat := StandardMaterial3D.new()
	grass_mat.albedo_color = Color(0.44, 0.46, 0.24)
	grass_mat.roughness = 0.90
	var grass_spots := [
		Vector2(-18.5, -19.5), Vector2(-21.5, -22.5), Vector2(-24.0, -21.0),
		Vector2(18.5, -19.5), Vector2(22.0, -23.0), Vector2(18.5, 20.0),
		Vector2(-18.5, 20.0), Vector2(-24.0, 22.0), Vector2(24.0, 22.0)
	]
	for gi in range(grass_spots.size()):
		var gp: Vector2 = grass_spots[gi]
		var gy := SanLutoTerrainRelief.sample_height(gp.x, gp.y)
		_place_external_scene(
			lp_dir + ("Grass_1.fbx" if gi % 2 == 0 else "Plant_1.fbx"),
			Vector3(gp.x, gy - 0.04, gp.y),
			float(gi * 53),
			Vector3.ONE * (0.95 if gi % 2 == 0 else 0.72),
			grass_mat,
			root
		)

	# 4. Touches de vie mexicaine aux carrefours et devant les murets (jarres, pots de soucis, paniers, bancs)
	var village_vignettes := [
		["cempasuchil-pot", Vector3(-11.4, 0.0, -11.4), 15.0, 1.05],
		["cempasuchil-pot", Vector3(11.4, 0.0, -11.4), -25.0, 1.05],
		["cempasuchil-pot", Vector3(-11.4, 0.0, 11.4), 45.0, 1.05],
		["cempasuchil-pot", Vector3(11.4, 0.0, 11.4), -40.0, 1.05],
		["veladora-votives", Vector3(-14.2, 0.0, -4.8), 20.0, 1.1],
		["veladora-votives", Vector3(-14.2, 0.0, 4.8), -30.0, 1.1],
		["copal-burner", Vector3(4.6, 0.0, -35.8), 10.0, 1.05],
		["cempasuchil-pot", Vector3(-17.8, 0.0, -7.8), 15.0, 1.15],
		["cempasuchil-pot", Vector3(-17.8, 0.0, 7.8), -20.0, 1.15],
		["plaza-bench", Vector3(18.0, 0.0, -4.6), 0.0, 1.0],
		["plaza-bench", Vector3(28.0, 0.0, 4.6), 180.0, 1.0],
		["plaza-bench", Vector3(-4.6, 0.0, -24.0), 90.0, 1.0],
		["plaza-bench", Vector3(4.6, 0.0, 24.0), -90.0, 1.0]
	]
	for v_item in village_vignettes:
		var vp: Vector3 = v_item[1] as Vector3
		var vy := SanLutoTerrainRelief.sample_height(vp.x, vp.z)
		var vname := str(v_item[0])
		var col_sz := Vector3(1.6, 0.85, 0.65) if vname == "plaza-bench" else Vector3.ZERO
		_place(vname, Vector3(vp.x, vy + 0.02, vp.z), float(v_item[2]), float(v_item[3]), col_sz, root)

