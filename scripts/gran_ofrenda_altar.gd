class_name GranOfrendaAltar
extends Node3D

# Autel central de San Luto : un cierge vivant par habitant (Marker3D),
# couronne de pétales de cempasúchil lors des votes, et extinction dans la fumée de copal.

const CANDLE_RING_RADIUS := 0.88
const ALTAR_DECK_Y := 0.84

var candle_slots: Dictionary = {} # { peer_id: Dictionary }
var _petal_nodes_by_voter: Dictionary = {} # { voter_id: Node3D }
var _highlighted_accused_id: int = -1
var _time_acc: float = 0.0

var _altar_model_scene: PackedScene
var _copal_model_scene: PackedScene

func _ready() -> void:
	add_to_group("gran_ofrenda")
	_altar_model_scene = load("res://assets/kit-dia-de-muertos/tiered-ofrenda-altar.glb") as PackedScene
	_copal_model_scene = load("res://assets/kit-dia-de-muertos/copal-burner.glb") as PackedScene
	_build_altar_base()

	VeladorDirector.directory_updated.connect(_rebuild_villager_candles)
	RoleActionsManager.player_killed_at_night.connect(_on_night_victim_killed)
	call_deferred("_connect_trial_signals")

func _connect_trial_signals() -> void:
	var tm := get_tree().get_first_node_in_group("trial_manager") as TrialManager
	if not tm:
		return
	if not tm.nomination_started.is_connected(_on_nomination_started):
		tm.nomination_started.connect(_on_nomination_started)
	if not tm.execution_resolved.is_connected(_on_sentence_resolved):
		tm.execution_resolved.connect(_on_sentence_resolved)

func _build_altar_base() -> void:
	# Socle de pierre volcanique cantera burinée supportant la Grande Ofrenda au centre du Kiosque
	var plinth := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 1.18
	cyl.bottom_radius = 1.30
	cyl.height = ALTAR_DECK_Y
	plinth.mesh = cyl
	plinth.position = Vector3(0, ALTAR_DECK_Y * 0.5, 0)
	plinth.material_override = SanLutoMaterialLibrary.make_architectural_material(
		3,
		Color(0.38, 0.30, 0.26),
		Color(0.20, 0.15, 0.13),
		Vector2(3.5, 1.5),
		0.86
	)
	add_child(plinth)

	# Nappe brodée violet/or Día de Muertos patinée à la cire sur le plateau où reposent les cierges
	var cloth := MeshInstance3D.new()
	var cloth_cyl := CylinderMesh.new()
	cloth_cyl.top_radius = 1.21
	cloth_cyl.bottom_radius = 1.25
	cloth_cyl.height = 0.06
	cloth.mesh = cloth_cyl
	cloth.position = Vector3(0, ALTAR_DECK_Y + 0.02, 0)
	cloth.material_override = SanLutoMaterialLibrary.make_architectural_material(
		1,
		Color(0.36, 0.13, 0.44),
		Color(0.58, 0.34, 0.14),
		Vector2(4.0, 4.0),
		0.78
	)
	add_child(cloth)

	# Autel central et brûleurs de copal du kit Día de Muertos (avec couleurs vertex et patine !)
	if _altar_model_scene:
		var altar_center := _altar_model_scene.instantiate() as Node3D
		altar_center.scale = Vector3.ONE * 0.54
		altar_center.position = Vector3(0, ALTAR_DECK_Y + 0.04, 0)
		add_child(altar_center)
		SanLutoMaterialLibrary.apply_kit_materials(altar_center)

	if _copal_model_scene:
		for side in [-1.0, 1.0]:
			var copal := _copal_model_scene.instantiate() as Node3D
			copal.position = Vector3(side * 1.06, ALTAR_DECK_Y + 0.04, 0.0)
			add_child(copal)
			SanLutoMaterialLibrary.apply_kit_materials(copal)

	# Petit collider central uniquement sur la table d'autel (rayon 1.08m) : large coursive libre tout autour sur le Kiosque !
	var table_body := StaticBody3D.new()
	table_body.collision_layer = 1
	table_body.collision_mask = 0
	var table_cs := CollisionShape3D.new()
	var table_cyl := CylinderShape3D.new()
	table_cyl.radius = 1.08
	table_cyl.height = ALTAR_DECK_Y + 0.28
	table_cs.shape = table_cyl
	table_cs.position = Vector3(0, (ALTAR_DECK_Y + 0.28) * 0.5, 0)
	table_body.add_child(table_cs)
	add_child(table_body)

	# Zone d'interaction large et accessible à 360° autour de La Ofrenda sur le plateau du Kiosque
	var interact_area := Area3D.new()
	interact_area.name = "OfrendaVoteArea"
	interact_area.add_to_group("ofrenda_altar")
	interact_area.collision_layer = 4
	interact_area.collision_mask = 0
	interact_area.position = Vector3(0, ALTAR_DECK_Y + 0.35, 0)
	var cs := CollisionShape3D.new()
	var bs := CylinderShape3D.new()
	bs.radius = 2.65
	bs.height = 2.10
	cs.shape = bs
	interact_area.add_child(cs)
	add_child(interact_area)

func _rebuild_villager_candles() -> void:
	clear_all_petals()
	for pid in candle_slots:
		var slot_data: Dictionary = candle_slots[pid]
		var marker: Node3D = slot_data.get("marker", null)
		if is_instance_valid(marker):
			marker.queue_free()
	candle_slots.clear()

	var pids := VeladorDirector.public_directory.keys()
	pids.sort_custom(func(a, b):
		return int(VeladorDirector.public_directory[a]["house_num"]) < int(VeladorDirector.public_directory[b]["house_num"])
	)

	var total := maxi(1, pids.size())
	for i in range(pids.size()):
		var pid := int(pids[i])
		var info: Dictionary = VeladorDirector.public_directory[pid]
		var angle := (TAU * float(i) / float(total)) + PI * 0.5 # Maison 1 devant côté sud
		var slot_pos := Vector3(cos(angle) * CANDLE_RING_RADIUS, ALTAR_DECK_Y + 0.05, sin(angle) * CANDLE_RING_RADIUS)

		var marker := Marker3D.new()
		marker.name = "CandleMarker_%d" % pid
		marker.position = slot_pos
		add_child(marker)

		# Coupelle en laiton à 6 pans (platillo) & corps en cire d'abeille facetté low-poly (CSIDES=6)
		var saucer := MeshInstance3D.new()
		var s_cyl := CylinderMesh.new()
		s_cyl.radial_segments = 6
		s_cyl.top_radius = 0.092
		s_cyl.bottom_radius = 0.072
		s_cyl.height = 0.022
		saucer.mesh = s_cyl
		saucer.position = Vector3(0, 0.011, 0)
		saucer.material_override = SanLutoLowPolyCraft.get_antique_brass_mat()
		marker.add_child(saucer)

		var wax_mesh := MeshInstance3D.new()
		var wax_cyl := CylinderMesh.new()
		wax_cyl.radial_segments = 6
		wax_cyl.rings = 1
		wax_cyl.top_radius = 0.050
		wax_cyl.bottom_radius = 0.062
		wax_cyl.height = 0.33
		wax_mesh.mesh = wax_cyl
		wax_mesh.position = Vector3(0, 0.175, 0)
		var wax_mat := StandardMaterial3D.new()
		wax_mat.albedo_color = Color(0.95, 0.88, 0.72)
		wax_mat.roughness = 0.62
		wax_mesh.material_override = wax_mat
		marker.add_child(wax_mesh)

		# Anneau coloré à 6 pans à la base du cierge (couleur de l'habitant)
		var ribbon := MeshInstance3D.new()
		var rib_torus := CylinderMesh.new()
		rib_torus.radial_segments = 6
		rib_torus.rings = 1
		rib_torus.top_radius = 0.068
		rib_torus.bottom_radius = 0.068
		rib_torus.height = 0.042
		ribbon.mesh = rib_torus
		ribbon.position = Vector3(0, 0.065, 0)
		var rib_mat := StandardMaterial3D.new()
		var vcol: Color = info.get("color", Color(1.0, 0.72, 0.22))
		rib_mat.albedo_color = vcol
		rib_mat.roughness = 0.78
		ribbon.material_override = rib_mat
		marker.add_child(ribbon)

		# Mèche noire facettée
		var wick := MeshInstance3D.new()
		var wick_cyl := CylinderMesh.new()
		wick_cyl.radial_segments = 5
		wick_cyl.top_radius = 0.006
		wick_cyl.bottom_radius = 0.008
		wick_cyl.height = 0.036
		wick.mesh = wick_cyl
		wick.position = Vector3(0, 0.355, 0)
		wick.material_override = SanLutoLowPolyCraft.get_wrought_iron_mat()
		marker.add_child(wick)

		# Flamme vivante facettée low-poly (5 pans, fidèle à buildFlame de colonial-house.mjs)
		var flame_pivot := Node3D.new()
		flame_pivot.position = Vector3(0, 0.37, 0)
		marker.add_child(flame_pivot)

		var flame_mesh := MeshInstance3D.new()
		var prism := CylinderMesh.new()
		prism.radial_segments = 5
		prism.rings = 1
		prism.top_radius = 0.004
		prism.bottom_radius = 0.032
		prism.height = 0.115
		flame_mesh.mesh = prism
		flame_mesh.position = Vector3(0, 0.052, 0)
		var flame_mat := SanLutoMaterialLibrary.get_candle_flame_material()
		flame_mesh.material_override = flame_mat
		flame_pivot.add_child(flame_mesh)

		var candle_light := OmniLight3D.new()
		candle_light.position = Vector3(0, 0.08, 0)
		candle_light.light_color = Color(1.0, 0.72, 0.26)
		candle_light.light_energy = 0.75
		candle_light.omni_range = 2.4
		candle_light.omni_attenuation = 1.65
		flame_pivot.add_child(candle_light)

		# Halo d'accusation au sol sous le cierge (visible uniquement quand cet habitant est accusé)
		var halo := MeshInstance3D.new()
		var halo_mesh := TorusMesh.new()
		halo_mesh.inner_radius = 0.11
		halo_mesh.outer_radius = 0.16
		halo.mesh = halo_mesh
		halo.position = Vector3(0, 0.01, 0)
		halo.visible = false
		var halo_mat := StandardMaterial3D.new()
		halo_mat.albedo_color = Color(1.0, 0.55, 0.08)
		halo_mat.emission_enabled = true
		halo_mat.emission = Color(1.0, 0.45, 0.05)
		halo_mat.emission_energy_multiplier = 2.4
		halo.material_override = halo_mat
		marker.add_child(halo)

		# Plaque nominative physique inclinée en laiton patiné & faïence Talavera au pied du cierge (Zéro texte flottant !)
		var outward_yaw := atan2(cos(angle), sin(angle))
		var plaque_root := Node3D.new()
		plaque_root.name = "CandlePlaque"
		plaque_root.position = Vector3(cos(angle) * 0.165, 0.046, sin(angle) * 0.165)
		plaque_root.rotation.y = outward_yaw
		marker.add_child(plaque_root)

		var easel_foot := MeshInstance3D.new()
		var foot_box := BoxMesh.new()
		foot_box.size = Vector3(0.06, 0.046, 0.06)
		easel_foot.mesh = foot_box
		easel_foot.position = Vector3(0.0, -0.020, -0.020)
		var brass_mat := StandardMaterial3D.new()
		brass_mat.albedo_color = Color(0.56, 0.41, 0.17)
		brass_mat.metallic = 0.74
		brass_mat.roughness = 0.42
		easel_foot.material_override = brass_mat
		plaque_root.add_child(easel_foot)

		var tablet_pivot := Node3D.new()
		tablet_pivot.name = "TabletFace"
		tablet_pivot.rotation_degrees.x = -38.0
		plaque_root.add_child(tablet_pivot)

		var brass_plate := MeshInstance3D.new()
		var b_box := BoxMesh.new()
		b_box.size = Vector3(0.24, 0.086, 0.014)
		brass_plate.mesh = b_box
		brass_plate.material_override = brass_mat
		tablet_pivot.add_child(brass_plate)

		var ceramic_tile := MeshInstance3D.new()
		var c_tile_box := BoxMesh.new()
		c_tile_box.size = Vector3(0.216, 0.066, 0.010)
		ceramic_tile.mesh = c_tile_box
		ceramic_tile.position = Vector3(0.0, 0.0, 0.005)
		ceramic_tile.material_override = SanLutoMaterialLibrary.make_architectural_material(
			2,
			Color(0.94, 0.89, 0.78),
			vcol.darkened(0.35),
			Vector2(2.0, 1.0),
			0.38
		)
		tablet_pivot.add_child(ceramic_tile)

		var lbl := Label3D.new()
		lbl.name = "CandleOwnerName"
		lbl.position = Vector3(0.0, 0.0, 0.012)
		lbl.billboard = BaseMaterial3D.BILLBOARD_DISABLED
		lbl.shaded = true
		lbl.text = str(info.get("name", "Habitant"))
		lbl.font_size = 28
		lbl.outline_size = 3
		lbl.outline_modulate = Color(0.92, 0.87, 0.76)
		lbl.pixel_size = 0.0011
		lbl.modulate = Color(0.14, 0.10, 0.08)
		tablet_pivot.add_child(lbl)

		# Zone individuelle du cierge (permet aussi de viser un cierge précis !)
		var c_area := Area3D.new()
		c_area.name = "CandleTarget_%d" % pid
		c_area.add_to_group("ofrenda_candle")
		c_area.set_meta("candle_owner_id", pid)
		c_area.collision_layer = 4
		c_area.collision_mask = 0
		c_area.position = Vector3(0, 0.22, 0)
		var c_shape := CollisionShape3D.new()
		var c_box := BoxShape3D.new()
		c_box.size = Vector3(0.36, 0.72, 0.36)
		c_shape.shape = c_box
		c_area.add_child(c_shape)
		marker.add_child(c_area)

		candle_slots[pid] = {
			"marker": marker,
			"flame_pivot": flame_pivot,
			"flame_mat": flame_mat,
			"light": candle_light,
			"halo": halo,
			"label": lbl,
			"lit": true,
			"phase_offset": float(i) * 1.37
		}

func _process(delta: float) -> void:
	_time_acc += delta
	# Vacillement naturel et vivant de chaque flamme allumée
	for pid in candle_slots:
		var slot: Dictionary = candle_slots[pid]
		if not bool(slot["lit"]):
			continue
		var fp := slot["flame_pivot"] as Node3D
		var lt := slot["light"] as OmniLight3D
		if not is_instance_valid(fp) or not is_instance_valid(lt):
			continue
		var off := float(slot["phase_offset"])
		var flick := sin(_time_acc * 9.5 + off) * 0.08 + cos(_time_acc * 16.3 + off * 1.7) * 0.05
		var is_accused := (int(pid) == _highlighted_accused_id)
		var base_scale := 1.35 if is_accused else 1.0
		fp.scale = Vector3(base_scale + flick * 0.4, base_scale + flick, base_scale + flick * 0.4)
		fp.rotation.z = sin(_time_acc * 6.2 + off) * 0.09
		lt.light_energy = (1.55 if is_accused else 0.85) + flick * 1.4

# === GESTION DES PÉTALES DE CEMPASÚCHIL (VOTES) ===

func _on_nomination_started(_accuser_id: int, accused_id: int, _required: int) -> void:
	set_accused_highlight(accused_id)

func set_accused_highlight(accused_id: int) -> void:
	_highlighted_accused_id = accused_id
	clear_all_petals()
	for pid in candle_slots:
		var halo := candle_slots[pid]["halo"] as Node3D
		if is_instance_valid(halo):
			halo.visible = (int(pid) == accused_id)

func sync_petals_for_voters(accused_id: int, voter_ids: Array) -> void:
	if accused_id == -1 or not candle_slots.has(accused_id):
		clear_all_petals()
		return

	_highlighted_accused_id = accused_id
	for pid in candle_slots:
		var halo := candle_slots[pid]["halo"] as Node3D
		if is_instance_valid(halo):
			halo.visible = (int(pid) == accused_id)

	# Retirer les pétales des joueurs ayant repris leur vote
	for existing_vid in _petal_nodes_by_voter.keys():
		if existing_vid not in voter_ids:
			var old_petal: Node3D = _petal_nodes_by_voter[existing_vid]
			_petal_nodes_by_voter.erase(existing_vid)
			if is_instance_valid(old_petal):
				var tw_out := create_tween()
				tw_out.tween_property(old_petal, "scale", Vector3.ZERO, 0.22)
				tw_out.tween_callback(old_petal.queue_free)

	# Ajouter avec une animation fluide les nouveaux pétales déposés devant le cierge
	var marker := candle_slots[accused_id]["marker"] as Marker3D
	if not is_instance_valid(marker):
		return

	var outward_dir := Vector2(marker.position.x, marker.position.z).normalized()
	var base_yaw := atan2(outward_dir.x, outward_dir.y)

	for idx in range(voter_ids.size()):
		var vid := int(voter_ids[idx])
		if _petal_nodes_by_voter.has(vid) and is_instance_valid(_petal_nodes_by_voter[vid]):
			continue
		var spread := (float(idx) - 2.5) * 0.26
		var radius := 0.21 + float(idx % 2) * 0.05
		var local_pos := Vector3(
			sin(base_yaw + spread) * radius,
			0.018,
			cos(base_yaw + spread) * radius
		)
		var petal := _create_marigold_petal_node(local_pos, base_yaw + spread)
		marker.add_child(petal)
		_petal_nodes_by_voter[vid] = petal

func _create_marigold_petal_node(target_local_pos: Vector3, yaw: float) -> Node3D:
	var root_p := Node3D.new()
	root_p.position = target_local_pos + Vector3(0, 0.22, 0)
	root_p.rotation.y = yaw
	root_p.scale = Vector3.ONE * 0.05

	var mi := MeshInstance3D.new()
	var pm := SphereMesh.new()
	pm.radius = 0.042
	pm.height = 0.016
	mi.mesh = pm
	mi.scale = Vector3(0.85, 1.0, 1.45)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.54, 0.04)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.44, 0.02)
	mat.emission_energy_multiplier = 1.65
	mi.material_override = mat
	root_p.add_child(mi)

	if is_inside_tree():
		var tw := create_tween().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
		tw.tween_property(root_p, "position", target_local_pos, 0.34)
		tw.parallel().tween_property(root_p, "scale", Vector3.ONE, 0.34)
	else:
		root_p.position = target_local_pos
		root_p.scale = Vector3.ONE
	return root_p

func clear_all_petals() -> void:
	for vid in _petal_nodes_by_voter:
		var n: Node3D = _petal_nodes_by_voter[vid]
		if is_instance_valid(n):
			n.queue_free()
	_petal_nodes_by_voter.clear()

# === EXTINCTION DU CIERGE & PANACHE DE FUMÉE DE COPAL ===

func _on_sentence_resolved(condemned_id: int, _reason: String) -> void:
	set_accused_highlight(-1)
	if condemned_id != -1:
		extinguish_candle(condemned_id, true)

func _on_night_victim_killed(victim_id: int, _pos: Vector3) -> void:
	# La bougie de la victime nocturne s'éteint aussi sur La Ofrenda !
	extinguish_candle(victim_id, false)

func extinguish_candle(peer_id: int, dramatic_bell_ritual: bool = true) -> void:
	if not candle_slots.has(peer_id):
		return
	var slot: Dictionary = candle_slots[peer_id]
	if not bool(slot["lit"]):
		return
	slot["lit"] = false

	var marker := slot["marker"] as Marker3D
	var fp := slot["flame_pivot"] as Node3D
	var lt := slot["light"] as OmniLight3D
	var lbl := slot["label"] as Label3D

	if is_instance_valid(lbl):
		lbl.modulate = Color(0.32, 0.36, 0.42, 0.85)

	if not is_inside_tree() or not is_instance_valid(marker):
		if is_instance_valid(fp):
			fp.visible = false
		return

	if dramatic_bell_ritual and is_instance_valid(fp) and is_instance_valid(lt):
		# Sursaut d'or et de violet au son de la Campana, puis souffle d'extinction
		var tw := create_tween()
		tw.tween_property(fp, "scale", Vector3(1.9, 2.6, 1.9), 0.22)
		tw.parallel().tween_property(lt, "light_energy", 3.8, 0.22)
		tw.tween_property(fp, "scale", Vector3(0.05, 0.05, 0.05), 0.30)
		tw.parallel().tween_property(lt, "light_energy", 0.0, 0.30)
		tw.tween_callback(func() -> void:
			if is_instance_valid(fp):
				fp.visible = false
			_spawn_copal_smoke_plume(marker.global_position + Vector3(0, 0.36, 0), true)
		)
	else:
		if is_instance_valid(fp):
			fp.visible = false
		if is_instance_valid(lt):
			lt.light_energy = 0.0
		_spawn_copal_smoke_plume(marker.global_position + Vector3(0, 0.36, 0), false)

func _spawn_copal_smoke_plume(world_origin: Vector3, intense: bool) -> void:
	# 1. GPUParticles3D de fumée d'encens de copal et flammèches d'âme vers le Mictlán
	var particles := GPUParticles3D.new()
	particles.emitting = false
	particles.one_shot = true
	particles.amount = 36 if intense else 16
	particles.lifetime = 2.6
	particles.explosiveness = 0.78

	var pmat := ParticleProcessMaterial.new()
	pmat.direction = Vector3(0, 1, 0)
	pmat.spread = 22.0
	pmat.initial_velocity_min = 0.45
	pmat.initial_velocity_max = 1.35 if intense else 0.85
	pmat.gravity = Vector3(0, 0.35, 0)
	pmat.damping_min = 0.3
	pmat.damping_max = 0.7
	pmat.scale_min = 0.6
	pmat.scale_max = 1.7
	particles.process_material = pmat

	var puff_mesh := SphereMesh.new()
	puff_mesh.radius = 0.075
	puff_mesh.height = 0.14
	var smoke_mat := StandardMaterial3D.new()
	smoke_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	smoke_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	smoke_mat.albedo_color = Color(0.82, 0.88, 0.96, 0.52)
	puff_mesh.material = smoke_mat
	particles.draw_pass_1 = puff_mesh

	get_tree().current_scene.add_child(particles)
	particles.global_position = world_origin
	particles.emitting = true

	# 2. Volutes sculpturales douces (garantit un rendu splendide même sur pilotes sans compute shaders)
	var puff_count := 9 if intense else 4
	for i in range(puff_count):
		var wisp := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.06 + float(i) * 0.015
		sm.height = sm.radius * 1.6
		wisp.mesh = sm
		var wmat := StandardMaterial3D.new()
		wmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		wmat.albedo_color = Color(0.84, 0.90, 0.98, 0.62) if i % 2 == 0 else Color(0.48, 0.86, 1.0, 0.55)
		wmat.emission_enabled = true
		wmat.emission = Color(0.42, 0.78, 0.98)
		wmat.emission_energy_multiplier = 0.65
		wisp.material_override = wmat
		get_tree().current_scene.add_child(wisp)
		wisp.global_position = world_origin + Vector3(randf_range(-0.04, 0.04), 0.0, randf_range(-0.04, 0.04))

		var drift := Vector3(
			randf_range(-0.32, 0.32),
			1.35 + float(i) * 0.18,
			randf_range(-0.32, 0.32)
		)
		var dur := 1.6 + float(i) * 0.14
		var tw := create_tween().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_SINE)
		if i > 0:
			tw.tween_interval(float(i) * 0.07)
		tw.tween_property(wisp, "global_position", world_origin + drift, dur)
		tw.parallel().tween_property(wisp, "scale", Vector3.ONE * 2.6, dur)
		tw.parallel().tween_property(wmat, "albedo_color:a", 0.0, dur)
		tw.tween_callback(wisp.queue_free)

	var cleanup_timer := get_tree().create_timer(3.2)
	cleanup_timer.timeout.connect(func() -> void:
		if is_instance_valid(particles):
			particles.queue_free()
	)
