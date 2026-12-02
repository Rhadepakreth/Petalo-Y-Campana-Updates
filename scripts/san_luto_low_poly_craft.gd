class_name SanLutoLowPolyCraft
extends RefCounted

# Bibliothèque d'artisanat low-poly fidèle à la DA de kit-dia-de-muertos (facettes franches 6/8 pans,
# fer forgé mat #2a2a30, laiton patiné #b58938, cèdre ciré #6b462b, verre fumé #18223d — zéro cylindre/sphère grossiers).

static var _iron_mat: StandardMaterial3D
static var _brass_mat: StandardMaterial3D
static var _lens_mat: StandardMaterial3D
static var _linen_mat: StandardMaterial3D
static var _clay_mat: StandardMaterial3D
static var _ash_dust_mat: StandardMaterial3D
static var _cleaned_house_meshes: Dictionary = {} # { MeshRID_int: ArrayMesh }

static func get_wrought_iron_mat() -> StandardMaterial3D:
	if not _iron_mat:
		_iron_mat = StandardMaterial3D.new()
		_iron_mat.albedo_color = Color(0.14, 0.14, 0.16)
		_iron_mat.metallic = 0.25
		_iron_mat.roughness = 0.78
	return _iron_mat

static func get_antique_brass_mat() -> StandardMaterial3D:
	if not _brass_mat:
		_brass_mat = StandardMaterial3D.new()
		_brass_mat.albedo_color = Color(0.66, 0.49, 0.21)
		_brass_mat.metallic = 0.68
		_brass_mat.roughness = 0.42
	return _brass_mat

static func get_smoked_lens_mat() -> StandardMaterial3D:
	if not _lens_mat:
		_lens_mat = StandardMaterial3D.new()
		_lens_mat.albedo_color = Color(0.08, 0.12, 0.22)
		_lens_mat.metallic = 0.35
		_lens_mat.roughness = 0.16
	return _lens_mat

static func get_terracotta_clay_mat() -> StandardMaterial3D:
	if not _clay_mat:
		_clay_mat = StandardMaterial3D.new()
		_clay_mat.albedo_color = Color(0.62, 0.31, 0.19)
		_clay_mat.roughness = 0.86
	return _clay_mat

static func get_linen_mat() -> StandardMaterial3D:
	if not _linen_mat:
		_linen_mat = StandardMaterial3D.new()
		_linen_mat.albedo_color = Color(0.86, 0.80, 0.69)
		_linen_mat.roughness = 0.92
	return _linen_mat

static func get_ash_dust_mat() -> StandardMaterial3D:
	if not _ash_dust_mat:
		_ash_dust_mat = StandardMaterial3D.new()
		_ash_dust_mat.albedo_color = Color(0.68, 0.63, 0.55)
		_ash_dust_mat.roughness = 0.96
	return _ash_dust_mat

# Retire la cloison de pierre factice cuite dans colonial-house.glb (z ~ 3.24, x in 0.45..1.95, y in 0.30..2.40)
# afin que l'ouverture des doubles portes offre une vraie vue traversante sur l'intérieur éclairé aux bougies !
static func carve_open_doorway_in_house_mesh(house_mesh_inst: MeshInstance3D) -> void:
	if not house_mesh_inst or not house_mesh_inst.mesh:
		return
	var src_mesh := house_mesh_inst.mesh
	var key := src_mesh.get_rid().get_id()
	if _cleaned_house_meshes.has(key):
		house_mesh_inst.mesh = _cleaned_house_meshes[key] as ArrayMesh
		return

	var new_mesh := ArrayMesh.new()
	for s_idx in range(src_mesh.get_surface_count()):
		var arrays := src_mesh.surface_get_arrays(s_idx)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var norms: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var cols: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]

		var out_v := PackedVector3Array()
		var out_n := PackedVector3Array()
		var out_c := PackedColorArray()
		var has_norms := norms.size() == verts.size()
		var has_cols := cols.size() == verts.size()

		var tri_count := (indices.size() / 3) if not indices.is_empty() else (verts.size() / 3)
		for t in range(tri_count):
			var i0 := indices[t * 3] if not indices.is_empty() else (t * 3)
			var i1 := indices[t * 3 + 1] if not indices.is_empty() else (t * 3 + 1)
			var i2 := indices[t * 3 + 2] if not indices.is_empty() else (t * 3 + 2)
			var v0 := verts[i0]
			var v1 := verts[i1]
			var v2 := verts[i2]
			var cx := (v0.x + v1.x + v2.x) / 3.0
			var cy := (v0.y + v1.y + v2.y) / 3.0
			var cz := (v0.z + v1.z + v2.z) / 3.0
			# Supprime intégralement le sas factice (DOOR_DEEP=0.95 -> z=2.44..3.39) cuit dans colonial-house.glb
			# (fond plein à z=2.44 + parois/plafond/sol internes du sas entre z=2.40 et z=3.38) !
			var in_door_opening_xy := (cx > 0.43 and cx < 1.97 and cy > 0.28 and cy < 2.43)
			if in_door_opening_xy and cz > 2.38 and cz < 3.385:
				# On conserve uniquement la fine bande de seuil de pierre sous les battants (y ~ 0.30, z >= 3.32)
				var is_outer_threshold := (cy < 0.315 and cz >= 3.32)
				if not is_outer_threshold:
					continue
			out_v.append(v0)
			out_v.append(v1)
			out_v.append(v2)
			if has_norms:
				out_n.append(norms[i0])
				out_n.append(norms[i1])
				out_n.append(norms[i2])
			if has_cols:
				out_c.append(cols[i0])
				out_c.append(cols[i1])
				out_c.append(cols[i2])

		var new_arr := []
		new_arr.resize(Mesh.ARRAY_MAX)
		new_arr[Mesh.ARRAY_VERTEX] = out_v
		if has_norms:
			new_arr[Mesh.ARRAY_NORMAL] = out_n
		if has_cols:
			new_arr[Mesh.ARRAY_COLOR] = out_c
		if not out_v.is_empty():
			new_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, new_arr)
			var orig_mat := src_mesh.surface_get_material(s_idx)
			if orig_mat:
				new_mesh.surface_set_material(new_mesh.get_surface_count() - 1, orig_mat)

	_cleaned_house_meshes[key] = new_mesh
	house_mesh_inst.mesh = new_mesh

# Construit un Judas colonial mexicain minimaliste & low-poly (Mirilla de hierro forjado y latón) :
# double-face (visible dedans ET dehors), platine octogonale rivetée, lunette biseautée en laiton vieilli,
# lentille sombre fumée, croisillon extérieur en fer forgé et petit cache-œilleton pivotant côté intérieur.
static func build_colonial_judas_visual() -> Node3D:
	var root := Node3D.new()
	root.name = "JudasCraftVisual"
	var iron := get_wrought_iron_mat()
	var brass := get_antique_brass_mat().duplicate() as StandardMaterial3D
	var lens := get_smoked_lens_mat()
	root.set_meta("highlight_brass_mat", brass)

	# 1. Platines octogonales chanfreinées affleurantes (côté intérieur z=+0.033 et côté rue z=-0.033, centrées sur le battant de 5 cm)
	for z_plate in [0.033, -0.033]:
		var plate := MeshInstance3D.new()
		var oct := CylinderMesh.new()
		oct.radial_segments = 8
		oct.rings = 1
		oct.top_radius = 0.058
		oct.bottom_radius = 0.068
		oct.height = 0.012
		plate.mesh = oct
		plate.rotation_degrees.x = 90.0 if z_plate > 0.0 else -90.0
		plate.position = Vector3(0.0, 0.0, z_plate)
		plate.material_override = iron
		root.add_child(plate)

		# 4 rivets forgés à 6 pans sur le pourtour de chaque platine
		for i in range(4):
			var ang := PI * 0.25 + float(i) * PI * 0.5
			var rivet := MeshInstance3D.new()
			var r_cyl := CylinderMesh.new()
			r_cyl.radial_segments = 6
			r_cyl.rings = 1
			r_cyl.top_radius = 0.0055
			r_cyl.bottom_radius = 0.0070
			r_cyl.height = 0.008
			rivet.mesh = r_cyl
			rivet.rotation_degrees.x = 90.0 if z_plate > 0.0 else -90.0
			rivet.position = Vector3(cos(ang) * 0.048, sin(ang) * 0.048, z_plate + (0.006 if z_plate > 0.0 else -0.006))
			rivet.material_override = iron
			root.add_child(rivet)

	# 2. Manchon optique octogonal traversant le battant + collerette biseautée en laiton patiné
	var sleeve := MeshInstance3D.new()
	var sl_cyl := CylinderMesh.new()
	sl_cyl.radial_segments = 8
	sl_cyl.rings = 1
	sl_cyl.top_radius = 0.038
	sl_cyl.bottom_radius = 0.038
	sl_cyl.height = 0.072
	sleeve.mesh = sl_cyl
	sleeve.rotation_degrees.x = 90.0
	sleeve.position = Vector3(0.0, 0.0, 0.0)
	sleeve.material_override = brass
	root.add_child(sleeve)

	for z_rim in [0.039, -0.039]:
		var bezel := MeshInstance3D.new()
		var bz_torus := CylinderMesh.new()
		bz_torus.radial_segments = 8
		bz_torus.rings = 1
		bz_torus.top_radius = 0.034
		bz_torus.bottom_radius = 0.044
		bz_torus.height = 0.010
		bezel.mesh = bz_torus
		bezel.rotation_degrees.x = 90.0 if z_rim > 0.0 else -90.0
		bezel.position = Vector3(0.0, 0.0, z_rim)
		bezel.material_override = brass
		root.add_child(bezel)

	# 3. Verre optique sombre encastré (2 faces pour refléter les bougies dedans et dehors)
	for z_lens in [0.037, -0.037]:
		var glass := MeshInstance3D.new()
		var g_cyl := CylinderMesh.new()
		g_cyl.radial_segments = 8
		g_cyl.rings = 1
		g_cyl.top_radius = 0.030
		g_cyl.bottom_radius = 0.030
		g_cyl.height = 0.004
		glass.mesh = g_cyl
		glass.rotation_degrees.x = 90.0
		glass.position = Vector3(0.0, 0.0, z_lens)
		glass.material_override = lens
		root.add_child(glass)

	# 4. Croisillon miniature de protection (reja) côté rue (-Z local Peephole = extérieur porte)
	for rot_z in [0.0, 90.0]:
		var bar := MeshInstance3D.new()
		var bb := BoxMesh.new()
		bb.size = Vector3(0.068, 0.006, 0.006)
		bar.mesh = bb
		bar.rotation_degrees.z = rot_z
		bar.position = Vector3(0.0, 0.0, -0.043)
		bar.material_override = iron
		root.add_child(bar)

	# 5. Cache-œilleton articulé (tapa de mirilla) entrouvert sur pivot supérieur côté intérieur (+Z local)
	var flap_pivot := Node3D.new()
	flap_pivot.position = Vector3(0.0, 0.044, 0.044)
	flap_pivot.rotation_degrees.z = 34.0
	root.add_child(flap_pivot)
	root.set_meta("flap_pivot", flap_pivot)

	var hinge_pin := MeshInstance3D.new()
	var hp_cyl := CylinderMesh.new()
	hp_cyl.radial_segments = 6
	hp_cyl.top_radius = 0.006
	hp_cyl.bottom_radius = 0.006
	hp_cyl.height = 0.009
	hinge_pin.mesh = hp_cyl
	hinge_pin.rotation_degrees.x = 90.0
	hinge_pin.material_override = brass
	flap_pivot.add_child(hinge_pin)

	var flap_body := MeshInstance3D.new()
	var fb_cyl := CylinderMesh.new()
	fb_cyl.radial_segments = 6
	fb_cyl.top_radius = 0.026
	fb_cyl.bottom_radius = 0.022
	fb_cyl.height = 0.006
	flap_body.mesh = fb_cyl
	flap_body.rotation_degrees.x = 90.0
	flap_body.position = Vector3(0.0, -0.036, 0.003)
	flap_body.material_override = iron
	flap_pivot.add_child(flap_body)

	var flap_tab := MeshInstance3D.new()
	var ft_box := BoxMesh.new()
	ft_box.size = Vector3(0.010, 0.016, 0.008)
	flap_tab.mesh = ft_box
	flap_tab.position = Vector3(0.0, -0.062, 0.005)
	flap_tab.material_override = brass
	flap_pivot.add_child(flap_tab)

	return root

static func set_judas_visual_highlight(judas_root: Node3D, active: bool) -> void:
	if not judas_root or not is_instance_valid(judas_root):
		return
	var bmat := judas_root.get_meta("highlight_brass_mat", null) as StandardMaterial3D
	if bmat:
		bmat.emission_enabled = active
		if active:
			bmat.emission = Color(1.0, 0.76, 0.28)
			bmat.emission_energy_multiplier = 0.85
			bmat.albedo_color = Color(0.92, 0.72, 0.34)
		else:
			bmat.emission_energy_multiplier = 0.0
			bmat.albedo_color = Color(0.66, 0.49, 0.21)
	var flap := judas_root.get_meta("flap_pivot", null) as Node3D
	if flap and is_instance_valid(flap):
		flap.rotation_degrees.z = 58.0 if active else 34.0

# Croix coloniale murale en bois de cèdre & laiton plaquée au mur au-dessus de l'autel domestique
static func build_wall_wooden_cross(wood_mat: Material) -> Node3D:
	var root := Node3D.new()
	root.name = "WallAltarCross"
	var brass := get_antique_brass_mat()

	var v_beam := MeshInstance3D.new()
	var vb := BoxMesh.new()
	vb.size = Vector3(0.068, 0.56, 0.028)
	v_beam.mesh = vb
	v_beam.position = Vector3(0.0, 0.0, 0.014)
	v_beam.material_override = wood_mat
	root.add_child(v_beam)

	var h_beam := MeshInstance3D.new()
	var hb := BoxMesh.new()
	hb.size = Vector3(0.38, 0.068, 0.028)
	h_beam.mesh = hb
	h_beam.position = Vector3(0.0, 0.11, 0.014)
	h_beam.material_override = wood_mat
	root.add_child(h_beam)

	var inlay_v := MeshInstance3D.new()
	var iv := BoxMesh.new()
	iv.size = Vector3(0.018, 0.48, 0.008)
	inlay_v.mesh = iv
	inlay_v.position = Vector3(0.0, 0.0, 0.030)
	inlay_v.material_override = brass
	root.add_child(inlay_v)

	var inlay_h := MeshInstance3D.new()
	var ih := BoxMesh.new()
	ih.size = Vector3(0.30, 0.018, 0.008)
	inlay_h.mesh = ih
	inlay_h.position = Vector3(0.0, 0.11, 0.030)
	inlay_h.material_override = brass
	root.add_child(inlay_h)

	var center_med := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.radial_segments = 8
	cm.rings = 1
	cm.top_radius = 0.036
	cm.bottom_radius = 0.042
	cm.height = 0.014
	center_med.mesh = cm
	center_med.rotation_degrees.x = 90.0
	center_med.position = Vector3(0.0, 0.11, 0.032)
	center_med.material_override = brass
	root.add_child(center_med)

	return root

# Menuiserie intérieure low-poly d'un battant de porte coloniale (montants, traverses, 2 panneaux moulurés, pentures & anneau)
static func build_inner_door_joinery(leaf_width: float, sign_dir: float, wood_mat: Material, with_bolt: bool) -> Node3D:
	var root := Node3D.new()
	root.name = "SolidInnerLeafR" if sign_dir < 0.0 else "SolidInnerLeafL"
	var iron := get_wrought_iron_mat()
	var brass := get_antique_brass_mat()
	var cx := sign_dir * (leaf_width * 0.5)

	# Âme pleine en cèdre massif calée au millimètre sur DOOR_T = 0.050m et leaf_width = 0.738m (zéro jour sur la tranche ni au seuil !)
	var core := MeshInstance3D.new()
	var cbox := BoxMesh.new()
	cbox.size = Vector3(leaf_width, 2.092, 0.050)
	core.mesh = cbox
	core.position = Vector3(cx, 1.046, 0.025)
	core.material_override = wood_mat
	root.add_child(core)

	# 2 panneaux à plate-bande en relief côté intérieur (fidèles aux cotes 0.16..0.94 et 1.10..1.92 de colonial-house.mjs)
	for panel_cfg in [[0.55, 0.72], [1.51, 0.78]]:
		var py: float = panel_cfg[0]
		var ph: float = panel_cfg[1]
		var panel := MeshInstance3D.new()
		var pbox := BoxMesh.new()
		pbox.size = Vector3(leaf_width - 0.22, ph, 0.014)
		panel.mesh = pbox
		panel.position = Vector3(cx, py, -0.005)
		panel.material_override = wood_mat
		root.add_child(panel)

	# Pentures en fer forgé à pointe de lance en haut et en bas (face intérieure z=0.0)
	for strap_y in [0.36, 1.76]:
		var strap := MeshInstance3D.new()
		var sbox := BoxMesh.new()
		sbox.size = Vector3(leaf_width - 0.09, 0.046, 0.010)
		strap.mesh = sbox
		strap.position = Vector3(cx - sign_dir * 0.02, strap_y, -0.007)
		strap.material_override = iron
		root.add_child(strap)

		var spear := MeshInstance3D.new()
		var pm := PrismMesh.new()
		pm.size = Vector3(0.056, 0.056, 0.010)
		spear.mesh = pm
		spear.rotation_degrees.z = -90.0 if sign_dir > 0.0 else 90.0
		spear.position = Vector3(cx + sign_dir * (leaf_width * 0.5 - 0.07), strap_y, -0.007)
		spear.material_override = iron
		root.add_child(spear)

	# Couvre-joint central monobloc traversant (fusionne de z=-0.014 à z=+0.080 avec le battement extérieur de colonial-house.mjs !)
	if with_bolt:
		var astragal := MeshInstance3D.new()
		var abox := BoxMesh.new()
		abox.size = Vector3(0.060, 2.092, 0.094)
		astragal.mesh = abox
		astragal.position = Vector3(sign_dir * 0.742, 1.046, 0.033)
		astragal.material_override = wood_mat
		root.add_child(astragal)

		# Loquet / verrou coulissant horizontal à hauteur de main (y = 1.02)
		var bolt_plate := MeshInstance3D.new()
		var bp_box := BoxMesh.new()
		bp_box.size = Vector3(0.22, 0.055, 0.012)
		bolt_plate.mesh = bp_box
		bolt_plate.position = Vector3(sign_dir * (leaf_width - 0.12), 1.02, -0.018)
		bolt_plate.material_override = iron
		root.add_child(bolt_plate)

		var bolt_bar := MeshInstance3D.new()
		var bb_cyl := CylinderMesh.new()
		bb_cyl.radial_segments = 6
		bb_cyl.top_radius = 0.010
		bb_cyl.bottom_radius = 0.010
		bb_cyl.height = 0.28
		bolt_bar.mesh = bb_cyl
		bb_cyl.rings = 1
		bolt_bar.rotation_degrees.z = 90.0
		bolt_bar.position = Vector3(sign_dir * (leaf_width - 0.06), 1.02, -0.028)
		bolt_bar.material_override = iron
		root.add_child(bolt_bar)

		var ring_pull := MeshInstance3D.new()
		var rt := TorusMesh.new()
		rt.rings = 8
		rt.ring_segments = 6
		rt.inner_radius = 0.032
		rt.outer_radius = 0.046
		ring_pull.mesh = rt
		ring_pull.rotation_degrees.x = 82.0
		ring_pull.position = Vector3(sign_dir * (leaf_width - 0.20), 0.95, -0.026)
		ring_pull.material_override = brass
		root.add_child(ring_pull)

	return root

# Plaque nominative coloniale en bois de cèdre gravé + lanterne murale en fer forgé & verre translucide (éteinte le jour, allumée le soir/nuit)
static func build_engraved_wood_plaque_and_lantern(cedar_mat: Material, flame_mat: Material) -> Dictionary:
	var root := Node3D.new()
	root.name = "PlayerNamePlaque"
	var iron := get_wrought_iron_mat()
	var brass := get_antique_brass_mat()

	var carved_wood := StandardMaterial3D.new()
	carved_wood.albedo_color = Color(0.13, 0.07, 0.04)
	carved_wood.roughness = 0.88

	var wax_mat := StandardMaterial3D.new()
	wax_mat.albedo_color = Color(0.95, 0.89, 0.74)
	wax_mat.roughness = 0.58

	var glass_mat := StandardMaterial3D.new()
	glass_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	glass_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	glass_mat.albedo_color = Color(0.86, 0.90, 0.94, 0.24)
	glass_mat.roughness = 0.15
	glass_mat.metallic_specular = 0.85

	# 1. Pattes de scellement mural + grande planche cèdre (0.76m x 0.34m) + fond creusé + cadre mouluré
	for sx in [-0.28, 0.28]:
		var bracket := MeshInstance3D.new()
		var bbx := BoxMesh.new()
		bbx.size = Vector3(0.040, 0.24, 0.030)
		bracket.mesh = bbx
		bracket.position = Vector3(sx, 0.0, -0.015)
		bracket.material_override = iron
		root.add_child(bracket)

	var board := MeshInstance3D.new()
	var board_box := BoxMesh.new()
	board_box.size = Vector3(0.76, 0.34, 0.030)
	board.mesh = board_box
	board.position = Vector3(0.0, 0.0, 0.0)
	board.material_override = cedar_mat
	root.add_child(board)

	var recess := MeshInstance3D.new()
	var rec_box := BoxMesh.new()
	rec_box.size = Vector3(0.696, 0.276, 0.012)
	recess.mesh = rec_box
	recess.position = Vector3(0.0, 0.0, 0.014)
	recess.material_override = carved_wood
	root.add_child(recess)

	# Cadre mouluré biseauté (4 baguettes) + 4 clous d'angle en fer forgé
	for trim_cfg in [
		[Vector3(0.76, 0.032, 0.014), Vector3(0.0, 0.154, 0.018)],
		[Vector3(0.76, 0.032, 0.014), Vector3(0.0, -0.154, 0.018)],
		[Vector3(0.032, 0.276, 0.014), Vector3(-0.364, 0.0, 0.018)],
		[Vector3(0.032, 0.276, 0.014), Vector3(0.364, 0.0, 0.018)]
	]:
		var strip := MeshInstance3D.new()
		var sb := BoxMesh.new()
		sb.size = trim_cfg[0]
		strip.mesh = sb
		strip.position = trim_cfg[1]
		strip.material_override = cedar_mat
		root.add_child(strip)

	for sx in [-0.356, 0.356]:
		for sy in [-0.146, 0.146]:
			var stud := MeshInstance3D.new()
			var scyl := CylinderMesh.new()
			scyl.radial_segments = 6
			scyl.rings = 1
			scyl.top_radius = 0.008
			scyl.bottom_radius = 0.011
			scyl.height = 0.012
			stud.mesh = scyl
			stud.rotation_degrees.x = 90.0
			stud.position = Vector3(sx, sy, 0.026)
			stud.material_override = iron
			root.add_child(stud)

	# 2. Nom du propriétaire pyrogravé dans le cèdre sur 1 ou 2 lignes (devant le biseau à z=0.029, jamais rogné !)
	var lbl := Label3D.new()
	lbl.name = "PlaqueOwnerName"
	lbl.billboard = BaseMaterial3D.BILLBOARD_DISABLED
	lbl.shaded = true
	lbl.position = Vector3(0.0, 0.0, 0.029)
	lbl.pixel_size = 0.0019
	lbl.font = SanLutoUITheme.font_medium()
	lbl.font_size = 42
	lbl.outline_size = 3
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl.width = 338.0
	lbl.line_spacing = -6.0
	lbl.modulate = Color(0.96, 0.85, 0.58)
	lbl.outline_modulate = Color(0.10, 0.05, 0.02)
	lbl.text = "San Luto"
	root.add_child(lbl)

	# 3. Lanterne coloniale en fer forgé & verre translucide (Farolillo) dégagée au-dessus de la grande plaque
	var lantern := Node3D.new()
	lantern.name = "PlaqueLantern"
	lantern.position = Vector3(0.0, 0.44, 0.0)
	root.add_child(lantern)

	var wall_plate := MeshInstance3D.new()
	var wpc := CylinderMesh.new()
	wpc.radial_segments = 8
	wpc.rings = 1
	wpc.top_radius = 0.045
	wpc.bottom_radius = 0.052
	wpc.height = 0.016
	wall_plate.mesh = wpc
	wall_plate.rotation_degrees.x = 90.0
	wall_plate.position = Vector3(0.0, -0.02, 0.004)
	wall_plate.material_override = iron
	lantern.add_child(wall_plate)

	var arm := MeshInstance3D.new()
	var arm_box := BoxMesh.new()
	arm_box.size = Vector3(0.024, 0.026, 0.17)
	arm.mesh = arm_box
	arm.position = Vector3(0.0, -0.02, 0.085)
	arm.material_override = iron
	lantern.add_child(arm)

	var lantern_base := MeshInstance3D.new()
	var lb_cyl := CylinderMesh.new()
	lb_cyl.radial_segments = 6
	lb_cyl.rings = 1
	lb_cyl.top_radius = 0.072
	lb_cyl.bottom_radius = 0.044
	lb_cyl.height = 0.036
	lantern_base.mesh = lb_cyl
	lantern_base.position = Vector3(0.0, -0.10, 0.16)
	lantern_base.material_override = iron
	lantern.add_child(lantern_base)

	# Montants verticaux de la cage (4 barres inclinées aux coins)
	for c_idx in range(4):
		var a := PI * 0.25 + float(c_idx) * PI * 0.5
		var post := MeshInstance3D.new()
		var pb := BoxMesh.new()
		pb.size = Vector3(0.012, 0.17, 0.012)
		post.mesh = pb
		post.position = Vector3(cos(a) * 0.068, -0.005, 0.16 + sin(a) * 0.068)
		post.material_override = iron
		lantern.add_child(post)

	# Chapiteau pyramidal hexagonal + couronne laiton
	var cap := MeshInstance3D.new()
	var cap_cyl := CylinderMesh.new()
	cap_cyl.radial_segments = 6
	cap_cyl.rings = 1
	cap_cyl.top_radius = 0.016
	cap_cyl.bottom_radius = 0.095
	cap_cyl.height = 0.072
	cap.mesh = cap_cyl
	cap.position = Vector3(0.0, 0.105, 0.16)
	cap.material_override = iron
	lantern.add_child(cap)

	var finial := MeshInstance3D.new()
	var fn_cyl := CylinderMesh.new()
	fn_cyl.radial_segments = 6
	fn_cyl.rings = 1
	fn_cyl.top_radius = 0.005
	fn_cyl.bottom_radius = 0.018
	fn_cyl.height = 0.032
	finial.mesh = fn_cyl
	finial.position = Vector3(0.0, 0.155, 0.16)
	finial.material_override = brass
	lantern.add_child(finial)

	# Verre translucide à 6 pans
	var panes := MeshInstance3D.new()
	panes.name = "PlaqueLanternPanes"
	var p_cyl := CylinderMesh.new()
	p_cyl.radial_segments = 6
	p_cyl.rings = 1
	p_cyl.top_radius = 0.064
	p_cyl.bottom_radius = 0.056
	p_cyl.height = 0.15
	panes.mesh = p_cyl
	panes.position = Vector3(0.0, -0.005, 0.16)
	panes.material_override = glass_mat
	panes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	lantern.add_child(panes)

	# Bougie en cire d'abeille visible à l'intérieur + mèche + flamme jour/nuit
	var saucer := MeshInstance3D.new()
	var s_cyl := CylinderMesh.new()
	s_cyl.radial_segments = 6
	s_cyl.rings = 1
	s_cyl.top_radius = 0.026
	s_cyl.bottom_radius = 0.020
	s_cyl.height = 0.010
	saucer.mesh = s_cyl
	saucer.position = Vector3(0.0, -0.078, 0.16)
	saucer.material_override = brass
	lantern.add_child(saucer)

	var candle := MeshInstance3D.new()
	var c_cyl := CylinderMesh.new()
	c_cyl.radial_segments = 6
	c_cyl.rings = 1
	c_cyl.top_radius = 0.017
	c_cyl.bottom_radius = 0.019
	c_cyl.height = 0.072
	candle.mesh = c_cyl
	candle.position = Vector3(0.0, -0.038, 0.16)
	candle.material_override = wax_mat
	lantern.add_child(candle)

	var wick := MeshInstance3D.new()
	var w_cyl := CylinderMesh.new()
	w_cyl.radial_segments = 5
	w_cyl.rings = 1
	w_cyl.top_radius = 0.0025
	w_cyl.bottom_radius = 0.003
	w_cyl.height = 0.016
	wick.mesh = w_cyl
	wick.position = Vector3(0.0, 0.004, 0.16)
	wick.material_override = iron
	lantern.add_child(wick)

	var flame := MeshInstance3D.new()
	flame.name = "PlaqueLanternFlame"
	var f_cyl := CylinderMesh.new()
	f_cyl.radial_segments = 5
	f_cyl.rings = 1
	f_cyl.top_radius = 0.002
	f_cyl.bottom_radius = 0.015
	f_cyl.height = 0.044
	flame.mesh = f_cyl
	flame.position = Vector3(0.0, 0.028, 0.16)
	flame.material_override = flame_mat
	flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	lantern.add_child(flame)

	var sconce_light := CandleLightFlicker.new()
	sconce_light.name = "PlaqueLanternLight"
	sconce_light.position = Vector3(0.0, 0.03, 0.22)
	sconce_light.light_color = Color(1.0, 0.70, 0.28)
	sconce_light.base_energy = 0.0
	sconce_light.flicker_amplitude = 0.10
	sconce_light.omni_range = 3.2
	sconce_light.omni_attenuation = 1.55
	sconce_light.visible = false
	lantern.add_child(sconce_light)

	return {
		"root": root,
		"label": lbl,
		"flame_mesh": flame,
		"glass_mat": glass_mat,
		"light": sconce_light
	}

# Mât colonial low-poly (socle cantera, fût cèdre, anneau forgé) servant d'ancrage physique aux guirlandes de rue
static func build_fiesta_garland_mast(anchor_y: float = 4.20) -> Node3D:
	var root := Node3D.new()
	root.name = "FiestaGarlandMast"
	var iron := get_wrought_iron_mat()
	var brass := get_antique_brass_mat()
	var cedar := SanLutoMaterialLibrary.get_colonial_door_timber_material()
	var stone := SanLutoMaterialLibrary.make_architectural_material(
		3, Color(0.46, 0.40, 0.35), Color(0.32, 0.28, 0.24), Vector2(2.0, 1.0), 0.22
	)

	var plinth := MeshInstance3D.new()
	var p_cyl := CylinderMesh.new()
	p_cyl.radial_segments = 8
	p_cyl.rings = 1
	p_cyl.top_radius = 0.13
	p_cyl.bottom_radius = 0.17
	p_cyl.height = 0.42
	plinth.mesh = p_cyl
	plinth.position = Vector3(0.0, 0.21, 0.0)
	plinth.material_override = stone
	root.add_child(plinth)

	var pole_h := maxf(2.8, anchor_y + 0.14 - 0.42)
	var pole := MeshInstance3D.new()
	var pc := CylinderMesh.new()
	pc.radial_segments = 8
	pc.rings = 1
	pc.top_radius = 0.056
	pc.bottom_radius = 0.082
	pc.height = pole_h
	pole.mesh = pc
	pole.position = Vector3(0.0, 0.42 + pole_h * 0.5, 0.0)
	pole.material_override = cedar
	root.add_child(pole)

	var ring_col := MeshInstance3D.new()
	var rc := CylinderMesh.new()
	rc.radial_segments = 8
	rc.rings = 1
	rc.top_radius = 0.072
	rc.bottom_radius = 0.072
	rc.height = 0.07
	ring_col.mesh = rc
	ring_col.position = Vector3(0.0, anchor_y, 0.0)
	ring_col.material_override = iron
	root.add_child(ring_col)

	var finial := MeshInstance3D.new()
	var fc := CylinderMesh.new()
	fc.radial_segments = 8
	fc.rings = 1
	fc.top_radius = 0.012
	fc.bottom_radius = 0.070
	fc.height = 0.16
	finial.mesh = fc
	finial.position = Vector3(0.0, 0.42 + pole_h + 0.08, 0.0)
	finial.material_override = brass
	root.add_child(finial)

	var sb := StaticBody3D.new()
	sb.collision_layer = 1
	sb.collision_mask = 0
	var cs := CollisionShape3D.new()
	var col_cyl := CylinderShape3D.new()
	col_cyl.radius = 0.15
	col_cyl.height = anchor_y
	cs.shape = col_cyl
	cs.position = Vector3(0.0, anchor_y * 0.5, 0.0)
	sb.add_child(cs)
	root.add_child(sb)

	return root

# Lot de pétales facettés de Cempasúchil (losanges galbés low-poly — remplace tout carré grossier au sol !)
static func build_scattered_marigold_petals(seed_val: int, count: int = 6, spread_radius: float = 0.18) -> Node3D:
	var root := Node3D.new()
	root.name = "CempasuchilPetalCluster"
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val

	var palette := [
		Color(0.96, 0.54, 0.05),
		Color(1.0, 0.72, 0.14),
		Color(0.84, 0.36, 0.04)
	]

	for i in range(count):
		var col: Color = palette[i % palette.size()]
		var mat := StandardMaterial3D.new()
		mat.albedo_color = col
		mat.roughness = 0.74
		mat.emission_enabled = true
		mat.emission = col
		mat.emission_energy_multiplier = 0.32
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED

		var mi := MeshInstance3D.new()
		var arr_m := ArrayMesh.new()
		var v := PackedVector3Array([
			Vector3(0.0, 0.002, 0.024),
			Vector3(0.012, 0.007, 0.0),
			Vector3(0.0, 0.001, -0.020),
			Vector3(-0.012, 0.006, 0.0)
		])
		var n := PackedVector3Array([
			Vector3.UP, Vector3.UP, Vector3.UP, Vector3.UP
		])
		var idx := PackedInt32Array([0, 1, 2, 0, 2, 3])
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = v
		arrays[Mesh.ARRAY_NORMAL] = n
		arrays[Mesh.ARRAY_INDEX] = idx
		arr_m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mi.mesh = arr_m
		mi.material_override = mat
		var ang := rng.randf_range(0.0, TAU)
		var r := rng.randf_range(0.04, spread_radius)
		mi.position = Vector3(cos(ang) * r, rng.randf_range(0.002, 0.009), sin(ang) * r)
		mi.rotation_degrees = Vector3(rng.randf_range(-8.0, 8.0), rng.randf_range(0.0, 360.0), rng.randf_range(-8.0, 8.0))
		mi.scale = Vector3.ONE * rng.randf_range(0.85, 1.25)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mi)

	return root
