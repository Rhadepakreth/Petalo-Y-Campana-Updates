class_name SanLutoTerrainRelief
extends RefCounted

# Topographie 3D mexicaine de San Luto (hauts plateaux & contreforts arides) :
# - Maintient un plateau exact à y = 0.0 sous les rues pavées, le Zócalo, les 14 parcelles + parvis,
#   la Parroquia, le Mercado, le Panteón et le sanctuaire ChurchLobby (z = -95).
# - Élève de vraies buttes et talus praticables (+0.35m..+2.10m) dans les îlots terreux du village
#   et déploie une couronne de collines (+2.5m..+16.5m) autour de la vallée (zéro horizon plat).
# - Classifie la nature exacte du sol sous les pieds en 6 catégories SFX/FOOTSTEPS.

const VILLAGE_LOT_CENTERS := [
	Vector2(-12.0, -20.0),
	Vector2(-11.0, -32.0),
	Vector2(11.0, -32.0),
	Vector2(12.0, -20.0),
	Vector2(22.0, -11.0),
	Vector2(31.0, -11.0),
	Vector2(31.0, 11.0),
	Vector2(22.0, 11.0),
	Vector2(12.0, 21.0),
	Vector2(11.0, 33.0),
	Vector2(-11.0, 33.0),
	Vector2(-12.0, 21.0),
	Vector2(-25.0, 11.0),
	Vector2(-25.0, -11.0)
]

static func _box_sdf(px: float, pz: float, cx: float, cz: float, hx: float, hz: float) -> float:
	var dx := maxf(absf(px - cx) - hx, 0.0)
	var dz := maxf(absf(pz - cz) - hz, 0.0)
	return sqrt(dx * dx + dz * dz)

static func flat_mask(x: float, z: float) -> float:
	# 0.0 = zone bâtie/pavée strictement plate à y = 0.0, 1.0 = zone terre/colline libre
	var min_d := 999.0
	# Zócalo & Kiosco
	min_d = minf(min_d, _box_sdf(x, z, 0.0, 0.0, 12.6, 12.6))
	# Calle de la Parroquia & Calle de las Ánimas (axe Nord-Sud)
	min_d = minf(min_d, _box_sdf(x, z, 0.0, -3.0, 4.6, 47.0))
	# Callejón del Mercado & Calle del Panteón (axe Est-Ouest)
	min_d = minf(min_d, _box_sdf(x, z, 6.0, 0.0, 44.0, 4.6))
	# Ruelles transversales en gravier (z = ±29)
	min_d = minf(min_d, _box_sdf(x, z, 0.0, -29.0, 20.5, 2.8))
	min_d = minf(min_d, _box_sdf(x, z, 0.0, 29.0, 20.5, 2.8))
	# Parroquia Nord
	min_d = minf(min_d, _box_sdf(x, z, 0.0, -45.5, 13.0, 12.5))
	# Mercado Ouest
	min_d = minf(min_d, _box_sdf(x, z, -26.5, 0.0, 13.5, 10.5))
	# Panteón Est (élargi pour dégager totalement la chapelle & ses murs jusqu'à x = 59.5)
	min_d = minf(min_d, _box_sdf(x, z, 48.0, 0.0, 11.5, 15.5))
	# Arche Sud & champs de cempasúchil
	min_d = minf(min_d, _box_sdf(x, z, 0.0, 41.5, 12.8, 6.8))

	# 14 parcelles de maisons + parvis & rampe d'entrée intégralement dégagés
	for lot_c in VILLAGE_LOT_CENTERS:
		min_d = minf(min_d, _box_sdf(x, z, lot_c.x, lot_c.y, 5.4, 5.4))

	if min_d <= 0.0:
		return 0.0
	return smoothstep(0.0, 3.6, min_d)

static func _smooth_hill_field(x: float, z: float) -> float:
	# Ondulations organiques multi-échelles typiques des hauts plateaux mexicains
	var n1 := sin(x * 0.115 + 0.4) * cos(z * 0.105 - 0.3)
	var n2 := sin((x * 0.78 + z * 0.62) * 0.17 + 1.2) * 0.55
	var n3 := cos((x * 0.52 - z * 0.85) * 0.29 - 0.7) * 0.30
	return 0.5 + 0.5 * clampf((n1 + n2 + n3) / 1.85, -1.0, 1.0)

static func sample_height(x: float, z: float) -> float:
	# Cuvette profonde (-2.60m) sous l'emprise de ChurchLobby (z = -95) pour supprimer tout z-fighting avec floor_box (y = 0.0)
	var church_d := _box_sdf(x, z, 0.0, -95.0, 11.5, 15.0)
	var church_basin := 1.0 - smoothstep(0.0, 4.5, church_d)
	if church_basin >= 0.9999:
		return -2.60

	var mask := flat_mask(x, z)
	var h := 0.0
	if mask > 0.0001:
		var p := Vector2(x, z)
		var radial := p.length()
		var field := _smooth_hill_field(x, z)

		# 1. Buttes et reliefs terreux praticables à l'intérieur des îlots non pavés du village (+0.25m..+2.15m)
		var inner_relief := pow(field, 1.15) * 2.15 * (1.0 - smoothstep(42.0, 58.0, radial))

		# 2. Contreforts & collines arides ceinturant la vallée de San Luto (dégagés à l'Est derrière la chapelle du Panteón)
		var rim_radial := Vector2((x - 6.0) / 1.18, z).length()
		var rim_t := smoothstep(43.0, 92.0, rim_radial)
		var south_pass := 1.0 - 0.62 * exp(-pow(x / 16.0, 2.0)) * smoothstep(38.0, 62.0, z)
		var rim_ridges := 0.48 + 0.52 * _smooth_hill_field(x * 0.62 + 23.0, z * 0.62 - 17.0)
		var outer_hills := rim_t * (3.2 + 13.4 * rim_ridges) * south_pass
		h = mask * (inner_relief + outer_hills)

	if church_basin > 0.0001:
		h = lerpf(h, -2.60, church_basin)
	return h

static func sample_normal(x: float, z: float) -> Vector3:
	var eps := 0.55
	var hx := sample_height(x + eps, z) - sample_height(x - eps, z)
	var hz := sample_height(x, z + eps) - sample_height(x, z - eps)
	return Vector3(-hx, 2.0 * eps, -hz).normalized()

static func is_indoor_or_elevated_deck(pos: Vector3) -> bool:
	if pos.z < -76.0:
		return true
	var r_xz := Vector2(pos.x, pos.z).length()
	if r_xz < 5.45 and pos.y > 0.30:
		return true
	var th := sample_height(pos.x, pos.z)
	return pos.y > th + 0.18

static func classify_ground_surface(pos: Vector3) -> String:
	# 1. Sanctuaire de départ (Église Paroissiale z = -95)
	if pos.z < -76.0:
		if absf(pos.x) <= 2.35:
			return "tiles"
		return "floor"

	# 2. Estrade & marches en bois du Kiosque central
	var r_xz := Vector2(pos.x, pos.z).length()
	if r_xz <= 5.40 and pos.y > 0.30:
		return "wood"

	# 3. Intérieurs des 14 maisons coloniales (terres cuites / planchers intérieurs)
	var th := sample_height(pos.x, pos.z)
	if pos.y > th + 0.18:
		return "floor"

	# 4. Margelle humide de la fontaine du Zócalo
	if Vector2(pos.x - 8.5, pos.z + 8.0).length() <= 1.85:
		return "water"

	# 5. Zócalo dallé, 4 avenues pavées & parvis de la Parroquia
	var on_zocalo := absf(pos.x) <= 11.2 and absf(pos.z) <= 11.2
	var on_ns_street := absf(pos.x) <= 3.15 and pos.z >= -44.0 and pos.z <= 43.0
	var on_ew_street := absf(pos.z) <= 3.15 and pos.x >= -34.0 and pos.x <= 39.5
	var on_parish_steps := absf(pos.x) <= 7.5 and pos.z >= -40.5 and pos.z <= -34.0
	if on_zocalo or on_ns_street or on_ew_street or on_parish_steps:
		return "tiles"

	# 6. Ruelles transversales de gravier, allée du Panteón & pentes rocailleuses
	var on_cross_gravel := absf(absf(pos.z) - 29.0) <= 1.45 and absf(pos.x) <= 19.5
	var on_panteon_gravel := pos.x >= 38.5 and pos.x <= 53.5 and absf(pos.z) <= 11.5
	if on_cross_gravel or on_panteon_gravel or th > 0.85:
		return "gravel"

	# 7. Terre battue et poussière mexicaine
	return "dirt"

static func build_terrain_mesh(half_extent: float = 96.0, step: float = 1.5) -> ArrayMesh:
	var count := int(round((half_extent * 2.0) / step))
	var verts_per_side := count + 1

	var positions := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()

	positions.resize(verts_per_side * verts_per_side)
	normals.resize(verts_per_side * verts_per_side)
	uvs.resize(verts_per_side * verts_per_side)
	indices.resize(count * count * 6)

	var v_idx := 0
	for iz in range(verts_per_side):
		var wz := -half_extent + float(iz) * step
		for ix in range(verts_per_side):
			var wx := -half_extent + float(ix) * step
			var wy := sample_height(wx, wz)
			positions[v_idx] = Vector3(wx, wy, wz)
			normals[v_idx] = sample_normal(wx, wz)
			uvs[v_idx] = Vector2((wx + half_extent) / (half_extent * 2.0), (wz + half_extent) / (half_extent * 2.0))
			v_idx += 1

	var i_idx := 0
	for iz in range(count):
		for ix in range(count):
			var a := iz * verts_per_side + ix
			var b := a + 1
			var c := a + verts_per_side
			var d := c + 1
			indices[i_idx] = a
			indices[i_idx + 1] = b
			indices[i_idx + 2] = c
			indices[i_idx + 3] = b
			indices[i_idx + 4] = d
			indices[i_idx + 5] = c
			i_idx += 6

	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = positions
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices

	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
