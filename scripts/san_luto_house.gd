class_name SanLutoHouse
extends Node3D

@export var auto_face_origin: bool = false
@export var is_uninhabited_open: bool = false

const KIT_DIR := "res://assets/kit-dia-de-muertos/"

var _stucco_shader: Shader
var _tile_shader: Shader
var _plaque_root: Node3D
var _plaque_label: Label3D
var _plaque_flame_mesh: MeshInstance3D
var _plaque_glass_mat: StandardMaterial3D
var _plaque_light: CandleLightFlicker
var _doorstep_flame_meshes: Array[MeshInstance3D] = []
var _peephole_node: Area3D
var _peephole_lens_marker: Marker3D

func _ready() -> void:
	if auto_face_origin:
		var flat := Vector3(global_position.x, 0.0, global_position.z)
		if flat.length_squared() > 1.0:
			look_at(global_position + flat, Vector3.UP)

	_stucco_shader = load("res://shaders/colonial_stucco.gdshader") as Shader
	_tile_shader = load("res://shaders/colonial_wood_tile.gdshader") as Shader

	_peephole_node = get_node_or_null("Peephole") as Area3D
	_peephole_lens_marker = get_node_or_null("PeepholeLensView") as Marker3D

	_build_colonial_name_plaque()
	_apply_interior_shaders()
	_populate_authentic_interior()

	var model_inst := get_node_or_null("ColonialModel")
	if model_inst:
		var h_mesh := model_inst.find_child("house-mesh", true, false) as MeshInstance3D
		if h_mesh:
			SanLutoLowPolyCraft.carve_open_doorway_in_house_mesh(h_mesh)
	var door_node := get_node_or_null("Door") as DoorNode
	if model_inst and door_node:
		var dl := model_inst.find_child("door-left", true, false) as Node3D
		var dr := model_inst.find_child("door-right", true, false) as Node3D
		door_node.door_left_pivot = dl
		door_node.door_right_pivot = dr
		_setup_solid_doors_and_judas(dl, dr, door_node)
		door_node.attach_leaf_interact_areas()
		if not door_node.state_changed.is_connected(_on_door_state_changed):
			door_node.state_changed.connect(_on_door_state_changed)
		door_node._apply_visual_state(false)
		_sync_peephole_availability(door_node.is_open)
	if model_inst:
		var ap := model_inst.find_child("AnimationPlayer", true, false) as AnimationPlayer
		if ap and ap.has_animation("tick"):
			var anim := ap.get_animation("tick")
			if anim:
				anim.loop_mode = Animation.LOOP_LINEAR
			ap.play("tick")

	if GameStateMachine and not GameStateMachine.phase_changed.is_connected(_on_phase_changed_update_lantern):
		GameStateMachine.phase_changed.connect(_on_phase_changed_update_lantern)

	# Appliquer un stuc par défaut patiné si pas encore configuré par le serveur
	apply_facade_colorway(Color(0.79, 0.55, 0.23))
	_refresh_lantern_and_votives_lighting()

func get_peephole_lens_transform() -> Transform3D:
	if _peephole_lens_marker and is_instance_valid(_peephole_lens_marker):
		return _peephole_lens_marker.global_transform
	if _peephole_node and is_instance_valid(_peephole_node):
		return _peephole_node.global_transform
	return global_transform

func apply_facade_colorway(paint_srgb: Color) -> void:
	var model_inst := get_node_or_null("ColonialModel")
	if not model_inst or not _stucco_shader:
		return
	var stucco_mat := ShaderMaterial.new()
	stucco_mat.shader = _stucco_shader
	stucco_mat.set_shader_parameter("use_vertex_color", true)
	stucco_mat.set_shader_parameter("paint_color", paint_srgb)
	stucco_mat.set_shader_parameter("plaster_grain_strength", 0.042)
	stucco_mat.set_shader_parameter("base_dirt_strength", 0.25)
	stucco_mat.set_shader_parameter("base_dirt_height", 0.56)
	stucco_mat.set_shader_parameter("floor_y_offset", 0.0)

	# 1. Murs extérieurs uniquement sur house-mesh
	var house_mesh := model_inst.find_child("house-mesh", true, false) as MeshInstance3D
	if house_mesh:
		house_mesh.material_override = stucco_mat

	# 2. Portes coloniales en VRAI BOIS MASSIF DE CÈDRE (extérieur ET intérieur — jamais le matériau des murs !)
	var door_timber_mat := SanLutoMaterialLibrary.get_colonial_door_timber_material()
	for d_mesh_name in ["door-left-mesh", "door-right-mesh"]:
		var dm := model_inst.find_child(d_mesh_name, true, false) as MeshInstance3D
		if dm:
			dm.material_override = door_timber_mat

	# 3. Guirlandes papel-picado, veladoras de seuil & flammes (sans jamais écraser JudasCraftVisual ni les ferrures !)
	var kit_clean := SanLutoMaterialLibrary.get_kit_character_material()
	var flame_mat := SanLutoMaterialLibrary.get_candle_flame_material()
	_doorstep_flame_meshes.clear()
	for sub_name in ["papel-picado", "veladoras"]:
		var sub_node := model_inst.find_child(sub_name, true, false)
		if sub_node:
			for mi in _collect_meshes(sub_node):
				if "flame" in mi.name.to_lower():
					mi.material_override = flame_mat
					mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
					_doorstep_flame_meshes.append(mi)
				else:
					mi.material_override = kit_clean

func _setup_solid_doors_and_judas(dl: Node3D, dr: Node3D, _door_node: DoorNode) -> void:
	# 1. Menuiserie coloniale low-poly double-face en cèdre massif + ferrures forgées (zéro matériau de mur !)
	var aged_door_wood := SanLutoMaterialLibrary.get_colonial_door_timber_material()

	if dl and not dl.get_node_or_null("SolidInnerLeafL"):
		dl.add_child(SanLutoLowPolyCraft.build_inner_door_joinery(0.738, 1.0, aged_door_wood, false))

	if dr and not dr.get_node_or_null("SolidInnerLeafR"):
		dr.add_child(SanLutoLowPolyCraft.build_inner_door_joinery(0.738, -1.0, aged_door_wood, true))

		# 2. Judas colonial low-poly (mirilla) à hauteur d'yeux (y=1.82m) et EXACTEMENT au milieu de la largeur de la porte (x=1.20m) !
		if _peephole_node and _peephole_node.get_parent() != dr:
			_peephole_node.get_parent().remove_child(_peephole_node)
			dr.add_child(_peephole_node)
			_peephole_node.position = Vector3(1.20 - 1.942, 1.52, 0.025)
			_peephole_node.rotation_degrees = Vector3(0.0, 180.0, 0.0)
			# Avance la zone d'interaction du Judas côté intérieur (z = 3.135..3.355) devant le battant Door (3.24) et LeafInteractR (3.28)
			var p_cs := _peephole_node.get_node_or_null("CollisionShape3D") as CollisionShape3D
			if p_cs:
				var p_box := BoxShape3D.new()
				p_box.size = Vector3(0.32, 0.32, 0.22)
				p_cs.shape = p_box
				p_cs.position = Vector3(0.0, 0.0, 0.12)
			if not _peephole_node.get_node_or_null("JudasCraftVisual"):
				_peephole_node.add_child(SanLutoLowPolyCraft.build_colonial_judas_visual())

func _on_door_state_changed(open_state: bool, _locked_state: bool) -> void:
	_sync_peephole_availability(open_state)

func _sync_peephole_availability(door_is_open: bool) -> void:
	if not _peephole_node:
		return
	var active := (not door_is_open) and (not is_uninhabited_open)
	_peephole_node.monitoring = active
	_peephole_node.monitorable = active
	var p_cs := _peephole_node.get_node_or_null("CollisionShape3D") as CollisionShape3D
	if p_cs:
		p_cs.disabled = not active
	if not active:
		set_judas_highlighted(false)

func set_judas_highlighted(highlighted: bool) -> void:
	if not _peephole_node:
		return
	var vis := _peephole_node.get_node_or_null("JudasCraftVisual") as Node3D
	if vis:
		SanLutoLowPolyCraft.set_judas_visual_highlight(vis, highlighted)

func _apply_interior_shaders() -> void:
	var shell := get_node_or_null("ShellCollisions")
	if not shell:
		return

	var barro_mat := SanLutoMaterialLibrary.make_architectural_material(
		0,
		Color(0.58, 0.29, 0.18),
		Color(0.45, 0.33, 0.25),
		Vector2(2.0, 2.0),
		0.25
	)
	var wood_ceil_mat := SanLutoMaterialLibrary.make_architectural_material(
		1,
		Color(0.32, 0.19, 0.10),
		Color(0.18, 0.10, 0.05),
		Vector2(2.0, 2.0),
		0.25
	)

	var fl := shell.get_node_or_null("InteriorFloor") as CSGBox3D
	if fl:
		fl.material = barro_mat
	var ceil_b := shell.get_node_or_null("Ceiling") as CSGBox3D
	if ceil_b:
		ceil_b.material = wood_ceil_mat

	if _stucco_shader:
		var inner_wall_mat := ShaderMaterial.new()
		inner_wall_mat.shader = _stucco_shader
		inner_wall_mat.set_shader_parameter("use_vertex_color", false)
		inner_wall_mat.set_shader_parameter("fallback_stucco", Color(0.92, 0.87, 0.78))
		inner_wall_mat.set_shader_parameter("plaster_grain_strength", 0.036)
		inner_wall_mat.set_shader_parameter("base_dirt_strength", 0.18)
		inner_wall_mat.set_shader_parameter("base_dirt_height", 0.48)
		inner_wall_mat.set_shader_parameter("floor_y_offset", 0.30)

		for wall_name in ["BackWall", "LeftWall", "RightWall", "FrontLeftWall", "FrontRightWall", "FrontLintel"]:
			var w := shell.get_node_or_null(wall_name) as CSGBox3D
			if w:
				w.material = inner_wall_mat

func _populate_authentic_interior() -> void:
	var props_root := get_node_or_null("InteriorProps") as Node3D
	if not props_root or props_root.get_node_or_null("InteriorCraftBuilt"):
		return
	var marker_built := Node3D.new()
	marker_built.name = "InteriorCraftBuilt"
	props_root.add_child(marker_built)

	# 1. Appliquer le shader propre aux offrandes/objets intérieurs
	SanLutoMaterialLibrary.apply_kit_materials(props_root, true)

	var beam_wood_mat := SanLutoMaterialLibrary.get_colonial_door_timber_material()
	var stone_plinth_mat := SanLutoMaterialLibrary.make_architectural_material(
		3,
		Color(0.46, 0.39, 0.34),
		Color(0.32, 0.26, 0.22),
		Vector2(4.0, 1.0),
		0.25
	)
	var sarape_cloth_mat := SanLutoMaterialLibrary.make_architectural_material(
		2,
		Color(0.68, 0.19, 0.16),
		Color(0.16, 0.34, 0.48),
		Vector2(5.0, 3.0),
		0.25
	)

	# 2. Poutres de charpente en cèdre (Vigas) au plafond + fin chambranle d'huisserie (affleurant z=3.34 sans aucun effet sas !)
	for beam_z in [-2.65, -1.05, 0.55, 2.15]:
		var viga := MeshInstance3D.new()
		var vbox := BoxMesh.new()
		vbox.size = Vector3(5.48, 0.16, 0.20)
		viga.mesh = vbox
		viga.position = Vector3(0.0, 3.28, beam_z)
		viga.material_override = beam_wood_mat
		marker_built.add_child(viga)

	for jamb_x in [0.41, 1.99]:
		var jamb := MeshInstance3D.new()
		var jbox := BoxMesh.new()
		jbox.size = Vector3(0.11, 2.16, 0.13)
		jamb.mesh = jbox
		jamb.position = Vector3(jamb_x, 1.38, 3.31)
		jamb.material_override = beam_wood_mat
		marker_built.add_child(jamb)
	var head_trim := MeshInstance3D.new()
	var ht_box := BoxMesh.new()
	ht_box.size = Vector3(1.69, 0.10, 0.13)
	head_trim.mesh = ht_box
	head_trim.position = Vector3(1.20, 2.44, 3.31)
	head_trim.material_override = beam_wood_mat
	marker_built.add_child(head_trim)

	# 3. Soubassement continu en pierre Cantera au bas des 4 murs intérieurs (y compris à droite de la porte !)
	var baseboards := [
		{"pos": Vector3(0.0, 0.43, -3.38), "size": Vector3(5.44, 0.26, 0.04)},
		{"pos": Vector3(-2.70, 0.43, -0.06), "size": Vector3(0.04, 0.26, 6.68)},
		{"pos": Vector3(2.70, 0.43, -0.06), "size": Vector3(0.04, 0.26, 6.68)},
		{"pos": Vector3(-1.16, 0.43, 3.26), "size": Vector3(3.06, 0.26, 0.04)},
		{"pos": Vector3(2.38, 0.43, 3.26), "size": Vector3(0.68, 0.26, 0.04)}
	]
	for bb in baseboards:
		var zoclo := MeshInstance3D.new()
		var zbox := BoxMesh.new()
		zbox.size = bb["size"] as Vector3
		zoclo.mesh = zbox
		zoclo.position = bb["pos"] as Vector3
		zoclo.material_override = stone_plinth_mat
		marker_built.add_child(zoclo)

	# 4. Volets intérieurs en bois clouté sur les parois latérales (brisant l'effet cube aveugle)
	for side_s in [-1.0, 1.0]:
		var shutter := MeshInstance3D.new()
		var sbox := BoxMesh.new()
		sbox.size = Vector3(0.08, 1.25, 0.96)
		shutter.mesh = sbox
		shutter.position = Vector3(side_s * 2.52, 1.72, -0.65 if side_s < 0.0 else 0.85)
		shutter.material_override = beam_wood_mat
		marker_built.add_child(shutter)

	# 5. Tapis tissé mexicain au centre de la pièce (sans collision pour ne jamais gêner la marche)
	_spawn_kit_prop("sawdust-carpet-tile", Vector3(0.10, 0.295, -0.35), 90.0, Vector3(1.18, 0.35, 1.45), Vector3.ZERO, marker_built)

	# 6. Lit-banquette mexicain low-poly (Camastro) à 4 montants tournés, tête à barreaux & sarape
	var bed_body := StaticBody3D.new()
	bed_body.collision_layer = 1
	bed_body.collision_mask = 0
	bed_body.position = Vector3(1.78, 0.29, -2.15)
	marker_built.add_child(bed_body)

	var bed_cs := CollisionShape3D.new()
	var bed_shape := BoxShape3D.new()
	bed_shape.size = Vector3(1.18, 0.56, 1.98)
	bed_cs.shape = bed_shape
	bed_cs.position = Vector3(0.0, 0.28, 0.0)
	bed_body.add_child(bed_cs)

	var bed_rails := MeshInstance3D.new()
	var br_box := BoxMesh.new()
	br_box.size = Vector3(1.14, 0.16, 1.92)
	bed_rails.mesh = br_box
	bed_rails.position = Vector3(0.0, 0.28, 0.0)
	bed_rails.material_override = beam_wood_mat
	bed_body.add_child(bed_rails)

	for px in [-0.54, 0.54]:
		for pz in [-0.93, 0.93]:
			var post := MeshInstance3D.new()
			var p_cyl := CylinderMesh.new()
			p_cyl.radial_segments = 6
			p_cyl.top_radius = 0.042
			p_cyl.bottom_radius = 0.034
			var post_h := 0.92 if pz < 0.0 else 0.54
			p_cyl.height = post_h
			post.mesh = p_cyl
			post.position = Vector3(px, post_h * 0.5, pz)
			post.material_override = beam_wood_mat
			bed_body.add_child(post)

	var head_rail := MeshInstance3D.new()
	var hr_box := BoxMesh.new()
	hr_box.size = Vector3(1.16, 0.12, 0.06)
	head_rail.mesh = hr_box
	head_rail.position = Vector3(0.0, 0.82, -0.93)
	head_rail.material_override = beam_wood_mat
	bed_body.add_child(head_rail)

	for slat_x in [-0.36, -0.18, 0.0, 0.18, 0.36]:
		var slat := MeshInstance3D.new()
		var sl_box := BoxMesh.new()
		sl_box.size = Vector3(0.045, 0.42, 0.03)
		slat.mesh = sl_box
		slat.position = Vector3(slat_x, 0.58, -0.93)
		slat.material_override = beam_wood_mat
		bed_body.add_child(slat)

	var mattress := MeshInstance3D.new()
	var mat_box := BoxMesh.new()
	mat_box.size = Vector3(1.08, 0.15, 1.82)
	mattress.mesh = mat_box
	mattress.position = Vector3(0.0, 0.42, 0.02)
	mattress.material_override = sarape_cloth_mat
	bed_body.add_child(mattress)

	var pillow := MeshInstance3D.new()
	var pil_cyl := CylinderMesh.new()
	pil_cyl.radial_segments = 6
	pil_cyl.top_radius = 0.11
	pil_cyl.bottom_radius = 0.11
	pil_cyl.height = 0.78
	pillow.mesh = pil_cyl
	pillow.rotation_degrees.z = 90.0
	pillow.scale = Vector3(0.65, 1.0, 1.25)
	pillow.position = Vector3(0.0, 0.53, -0.68)
	pillow.material_override = SanLutoLowPolyCraft.get_linen_mat()
	bed_body.add_child(pillow)

	# 7. Crédence mexicaine à pieds et étagère basse (Trastero, support physique du point HousePrepSpawn à y=1.06 !)
	var credence := StaticBody3D.new()
	credence.collision_layer = 1
	credence.collision_mask = 0
	credence.position = Vector3(-1.95, 0.29, -0.55)
	marker_built.add_child(credence)

	var cred_cs := CollisionShape3D.new()
	var cred_shape := BoxShape3D.new()
	cred_shape.size = Vector3(0.78, 0.76, 1.32)
	cred_cs.shape = cred_shape
	cred_cs.position = Vector3(0.0, 0.38, 0.0)
	credence.add_child(cred_cs)

	var cred_top := MeshInstance3D.new()
	var ct_box := BoxMesh.new()
	ct_box.size = Vector3(0.82, 0.07, 1.36)
	cred_top.mesh = ct_box
	cred_top.position = Vector3(0.0, 0.725, 0.0)
	cred_top.material_override = beam_wood_mat
	credence.add_child(cred_top)

	var cred_shelf := MeshInstance3D.new()
	var csh_box := BoxMesh.new()
	csh_box.size = Vector3(0.70, 0.05, 1.22)
	cred_shelf.mesh = csh_box
	cred_shelf.position = Vector3(0.0, 0.22, 0.0)
	cred_shelf.material_override = beam_wood_mat
	credence.add_child(cred_shelf)

	for lx in [-0.33, 0.33]:
		for lz in [-0.58, 0.58]:
			var c_leg := MeshInstance3D.new()
			var cl_box := BoxMesh.new()
			cl_box.size = Vector3(0.07, 0.70, 0.07)
			c_leg.mesh = cl_box
			c_leg.position = Vector3(lx, 0.35, lz)
			c_leg.material_override = beam_wood_mat
			credence.add_child(c_leg)

	# Jarre en terre cuite low-poly (Olla de barro) posée sur l'étagère basse de la crédence
	var olla := MeshInstance3D.new()
	var ol_cyl := CylinderMesh.new()
	ol_cyl.radial_segments = 7
	ol_cyl.top_radius = 0.09
	ol_cyl.bottom_radius = 0.14
	ol_cyl.height = 0.28
	olla.mesh = ol_cyl
	olla.position = Vector3(0.05, 0.38, 0.32)
	olla.material_override = SanLutoLowPolyCraft.get_terracotta_clay_mat()
	credence.add_child(olla)

	# 8. Table & chaises de cantina garnies de Pan de Muerto, plateau d'offrandes, cadre d'ancêtre & guirlande
	_spawn_kit_prop("cantina-table-set", Vector3(-1.58, 0.29, 1.55), 18.0, Vector3.ONE, Vector3(1.05, 0.85, 1.05), marker_built)
	_spawn_kit_prop("pan-de-muerto-plate", Vector3(-1.58, 1.05, 1.55), 35.0, Vector3.ONE * 0.95, Vector3.ZERO, marker_built)
	_spawn_kit_prop("offerings-tray", Vector3(-1.95, 1.05, -1.02), 12.0, Vector3.ONE * 0.85, Vector3.ZERO, marker_built)
	# Cadre à chevalet posé proprement sur la crédence en bois (et non encastré en lévitation dans le mur !)
	_spawn_kit_prop("ofrenda-portrait-frame", Vector3(-1.95, 1.052, -0.04), 78.0, Vector3.ONE * 0.90, Vector3.ZERO, marker_built)
	# Croix coloniale en cèdre & laiton plaquée au mur du fond juste au-dessus de l'autel domestique
	var wall_cross := SanLutoLowPolyCraft.build_wall_wooden_cross(beam_wood_mat)
	wall_cross.position = Vector3(-1.25, 2.24, -3.395)
	marker_built.add_child(wall_cross)
	_spawn_kit_prop("brass-candelabra", Vector3(2.12, 0.29, -0.65), -90.0, Vector3.ONE * 0.92, Vector3(0.45, 1.25, 0.45), marker_built)
	# Guirlande intérieure tendue exactement entre les deux murs sous la poutre beam_z=-1.05 (+2 pitons forgés aux extrémités !)
	var inner_swag := _spawn_kit_prop("papel-picado-string", Vector3(0.0, 0.57, -1.05), 0.0, Vector3(1.37, 0.85, 0.85), Vector3.ZERO, marker_built)
	if inner_swag:
		for sx in [-2.71, 2.71]:
			var hook := MeshInstance3D.new()
			var h_cyl := CylinderMesh.new()
			h_cyl.radial_segments = 6
			h_cyl.top_radius = 0.022
			h_cyl.bottom_radius = 0.022
			h_cyl.height = 0.08
			hook.mesh = h_cyl
			hook.rotation_degrees.z = 90.0
			hook.position = Vector3(sx, 3.12, -1.05)
			hook.material_override = SanLutoLowPolyCraft.get_wrought_iron_mat()
			marker_built.add_child(hook)

	# 9. Éclairage localisé vacillant à ombres portées (Chiaroscuro mexicain chaleureux, zéro lumière plate !)
	var main_candle := CandleLightFlicker.new()
	main_candle.name = "AltarShadowCandle"
	main_candle.position = Vector3(-1.05, 1.58, -2.15)
	main_candle.light_color = Color(1.0, 0.66, 0.25)
	main_candle.base_energy = 1.45
	main_candle.flicker_amplitude = 0.22
	main_candle.omni_range = 6.4
	main_candle.omni_attenuation = 1.65
	main_candle.light_size = 0.34
	main_candle.shadow_enabled = true
	main_candle.shadow_blur = 2.40
	main_candle.shadow_opacity = 0.72
	marker_built.add_child(main_candle)

	var door_candle := CandleLightFlicker.new()
	door_candle.name = "ThresholdRimCandle"
	door_candle.position = Vector3(1.82, 0.82, 2.48)
	door_candle.light_color = Color(1.0, 0.70, 0.30)
	door_candle.base_energy = 0.58
	door_candle.flicker_amplitude = 0.12
	door_candle.omni_range = 3.6
	door_candle.omni_attenuation = 1.75
	door_candle.shadow_enabled = false
	marker_built.add_child(door_candle)

func _spawn_kit_prop(
	part_name: String,
	pos: Vector3,
	yaw_deg: float,
	scale_vec: Vector3,
	collider_size: Vector3,
	parent_node: Node3D
) -> Node3D:
	var ps := load(KIT_DIR + part_name + ".glb") as PackedScene
	if not ps:
		return null
	var inst := ps.instantiate() as Node3D
	parent_node.add_child(inst)
	inst.position = pos
	inst.rotation_degrees.y = yaw_deg
	inst.scale = scale_vec
	SanLutoMaterialLibrary.apply_kit_materials(inst)
	if collider_size != Vector3.ZERO:
		var sb := StaticBody3D.new()
		sb.collision_layer = 1
		sb.collision_mask = 0
		var cs := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = collider_size
		cs.shape = box
		cs.position = Vector3(0.0, collider_size.y * 0.5, 0.0)
		sb.add_child(cs)
		inst.add_child(sb)
	return inst

func _build_colonial_name_plaque() -> void:
	if get_node_or_null("PlayerNamePlaque"):
		return
	# Plaque nominative en bois de cèdre pyrogravé & lanterne murale posées DEVANT la façade FZ=+3.55 (z=+3.57) !
	var cedar_mat := SanLutoMaterialLibrary.get_colonial_door_timber_material()
	var flame_mat := SanLutoMaterialLibrary.get_candle_flame_material()
	var pack := SanLutoLowPolyCraft.build_engraved_wood_plaque_and_lantern(cedar_mat, flame_mat)
	_plaque_root = pack["root"] as Node3D
	_plaque_label = pack["label"] as Label3D
	_plaque_flame_mesh = pack["flame_mesh"] as MeshInstance3D
	_plaque_glass_mat = pack["glass_mat"] as StandardMaterial3D
	_plaque_light = pack["light"] as CandleLightFlicker
	_plaque_root.position = Vector3(2.555, 1.54, 3.57)
	add_child(_plaque_root)

func _on_phase_changed_update_lantern(_new_phase: GameStateMachine.Phase) -> void:
	_refresh_lantern_and_votives_lighting()

func _refresh_lantern_and_votives_lighting() -> void:
	var is_evening_or_night := false
	var energy := 0.0
	if GameStateMachine and GameStateMachine.match_active:
		match GameStateMachine.current_phase:
			GameStateMachine.Phase.TRIAL, GameStateMachine.Phase.TRANSITION_TRIAL:
				is_evening_or_night = true
				energy = 0.95
			GameStateMachine.Phase.NIGHT, GameStateMachine.Phase.TRANSITION_NIGHT:
				is_evening_or_night = true
				energy = 1.45

	var plaque_lit := is_evening_or_night and not is_uninhabited_open
	if _plaque_flame_mesh:
		_plaque_flame_mesh.visible = plaque_lit
	if _plaque_light:
		_plaque_light.visible = plaque_lit
		_plaque_light.base_energy = energy if plaque_lit else 0.0
		_plaque_light.light_energy = _plaque_light.base_energy
	if _plaque_glass_mat:
		if plaque_lit:
			_plaque_glass_mat.albedo_color = Color(1.0, 0.80, 0.44, 0.36)
			_plaque_glass_mat.emission_enabled = true
			_plaque_glass_mat.emission = Color(1.0, 0.62, 0.18)
			_plaque_glass_mat.emission_energy_multiplier = 0.65 if energy < 1.2 else 0.90
		else:
			_plaque_glass_mat.albedo_color = Color(0.86, 0.90, 0.94, 0.24)
			_plaque_glass_mat.emission_enabled = false
			_plaque_glass_mat.emission_energy_multiplier = 0.0

	for fm in _doorstep_flame_meshes:
		if is_instance_valid(fm):
			fm.visible = is_evening_or_night

func configure_player_plaque(_house_num: int, player_name: String, _district_name: String, _badge_color: Color, paint_color: Color) -> void:
	is_uninhabited_open = false
	apply_facade_colorway(paint_color)
	if _plaque_root:
		_plaque_root.visible = true
	if _plaque_label:
		var clean_name := player_name.strip_edges()
		if " " in clean_name:
			var parts := clean_name.split(" ", false, 1)
			_plaque_label.text = "%s\n%s" % [parts[0], parts[1]]
			var longest := maxi(parts[0].length(), parts[1].length())
			_plaque_label.font_size = 36 if longest >= 10 else 42
		else:
			_plaque_label.text = clean_name
			_plaque_label.font_size = 38 if clean_name.length() >= 10 else 46
	if _peephole_node:
		_peephole_node.visible = true
	var door_node := get_node_or_null("Door") as DoorNode
	_sync_peephole_availability(door_node.is_open if door_node else false)
	_refresh_lantern_and_votives_lighting()

func configure_open_uninhabited_house(_district_name: String, paint_color: Color) -> void:
	is_uninhabited_open = true
	apply_facade_colorway(paint_color)
	# Maison inhabitée : AUCUNE plaque nominative ni texte "Casa Abierta" (règle stricte du zéro texte non justifié !)
	if _plaque_root:
		_plaque_root.visible = false
	var door_node := get_node_or_null("Door") as DoorNode
	if door_node:
		door_node.owner_peer_id = -1
		door_node.is_locked = false
		door_node.is_open = true
		door_node._apply_visual_state(false)
	if _peephole_node:
		_peephole_node.visible = false
	_sync_peephole_availability(true)
	_refresh_lantern_and_votives_lighting()

func _collect_meshes(n: Node) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	if n is MeshInstance3D:
		out.append(n as MeshInstance3D)
	for c in n.get_children():
		out.append_array(_collect_meshes(c))
	return out
