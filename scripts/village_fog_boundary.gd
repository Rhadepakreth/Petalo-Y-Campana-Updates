class_name VillageFogBoundary
extends Node3D

# Couronne de brouillard périphérique + Mur physique invisible ceinturant le village de San Luto :
# - Englobe intégralement le Zócalo, les 14 parcelles, la Parroquia (parvis Nord), l'Arche Sud et le Panteón Est.
# - Le mur invisible (StaticBody3D sur layers 1 & 8 = valeur 9) est noyé AU CŒUR de la nappe de brouillard.

const BOUNDARY_CENTER := Vector3(6.0, 0.0, 1.5)
const RADIUS_X := 43.8
const RADIUS_Z := 42.2
const WALL_SEGMENTS := 36
const WALL_HEIGHT := 16.0

var _mist_materials: Array[ShaderMaterial] = []
var _fog_volume_mat: FogMaterial

func _ready() -> void:
	name = "VillageFogBoundary"
	add_to_group("village_fog_boundary")
	_build_invisible_boundary_wall()
	_build_layered_mist_curtains()
	_build_volumetric_fog_volumes()

func get_normalized_ellipse_distance(world_pos: Vector3) -> float:
	var dx := (world_pos.x - BOUNDARY_CENTER.x) / RADIUS_X
	var dz := (world_pos.z - BOUNDARY_CENTER.z) / RADIUS_Z
	return sqrt(dx * dx + dz * dz)

func update_fog_atmosphere(fog_base: Color, fog_highlight: Color, density_scale: float = 1.0) -> void:
	for i in range(_mist_materials.size()):
		var sm := _mist_materials[i]
		if sm:
			sm.set_shader_parameter("u_fog_color", fog_base)
			sm.set_shader_parameter("u_fog_highlight", fog_highlight)
	if _fog_volume_mat:
		_fog_volume_mat.albedo = fog_base
		_fog_volume_mat.emission = fog_highlight * 0.16
		_fog_volume_mat.density = 0.24 * density_scale

func _build_invisible_boundary_wall() -> void:
	var wall_body := StaticBody3D.new()
	wall_body.name = "InvisibleFogWallBody"
	# Layer 1 (vivants) + Layer 4/bit3=8 (retient aussi les esprits du Mictlán à l'intérieur du village !)
	wall_body.collision_layer = 9
	wall_body.collision_mask = 0
	add_child(wall_body)

	for i in range(WALL_SEGMENTS):
		var a0 := TAU * float(i) / float(WALL_SEGMENTS)
		var a1 := TAU * float(i + 1) / float(WALL_SEGMENTS)
		var p0 := Vector3(BOUNDARY_CENTER.x + cos(a0) * RADIUS_X, 0.0, BOUNDARY_CENTER.z + sin(a0) * RADIUS_Z)
		var p1 := Vector3(BOUNDARY_CENTER.x + cos(a1) * RADIUS_X, 0.0, BOUNDARY_CENTER.z + sin(a1) * RADIUS_Z)
		var mid := (p0 + p1) * 0.5
		var chord := p1 - p0
		var seg_len := chord.length() + 0.95 # Léger recouvrement garantissant zéro interstice !
		var yaw := atan2(chord.x, chord.z)

		var cs := CollisionShape3D.new()
		cs.name = "FogWallSeg_%02d" % i
		var box := BoxShape3D.new()
		box.size = Vector3(1.35, WALL_HEIGHT, seg_len)
		cs.shape = box
		cs.position = Vector3(mid.x, WALL_HEIGHT * 0.5 - 0.5, mid.z)
		cs.rotation.y = yaw
		wall_body.add_child(cs)

func _build_layered_mist_curtains() -> void:
	var sh := load("res://shaders/village_boundary_fog.gdshader") as Shader
	if not sh:
		return

	# 3 rideaux concentriques encadrant le mur invisible avec large fondu au sol et en incidence rasante
	var shells := [
		{"scale": 0.97, "height": 12.0, "opacity": 0.36, "speed": 0.06, "soft": 4.2},
		{"scale": 1.04, "height": 15.0, "opacity": 0.68, "speed": -0.05, "soft": 3.8},
		{"scale": 1.13, "height": 18.5, "opacity": 0.94, "speed": 0.04, "soft": 3.4}
	]
	for idx in range(shells.size()):
		var cfg: Dictionary = shells[idx]
		var s_factor := float(cfg["scale"])
		var h_val := float(cfg["height"])

		var mi := MeshInstance3D.new()
		mi.name = "BoundaryMistCurtain_%d" % idx
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.mesh = _create_elliptical_curtain_mesh(RADIUS_X * s_factor, RADIUS_Z * s_factor, h_val, 56)

		var smat := ShaderMaterial.new()
		smat.shader = sh
		smat.render_priority = idx - 2
		smat.set_shader_parameter("u_layer_opacity", float(cfg["opacity"]))
		smat.set_shader_parameter("u_wind_speed", float(cfg["speed"]))
		smat.set_shader_parameter("u_soft_depth_distance", float(cfg["soft"]))
		mi.material_override = smat
		add_child(mi)
		_mist_materials.append(smat)

func _create_elliptical_curtain_mesh(rx: float, rz: float, height: float, segs: int) -> ArrayMesh:
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()

	for i in range(segs + 1):
		var u := float(i) / float(segs)
		var ang := u * TAU
		var px := BOUNDARY_CENTER.x + cos(ang) * rx
		var pz := BOUNDARY_CENTER.z + sin(ang) * rz
		var inward := Vector3(-cos(ang), 0.0, -sin(ang)).normalized()

		verts.append(Vector3(px, -0.6, pz))
		norms.append(inward)
		uvs.append(Vector2(u, 0.0))

		verts.append(Vector3(px, height, pz))
		norms.append(inward)
		uvs.append(Vector2(u, 1.0))

	for i in range(segs):
		var b := i * 2
		indices.append(b)
		indices.append(b + 1)
		indices.append(b + 2)
		indices.append(b + 2)
		indices.append(b + 1)
		indices.append(b + 3)

	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	arr[Mesh.ARRAY_TEX_UV] = uvs
	arr[Mesh.ARRAY_INDEX] = indices
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return am

func _build_volumetric_fog_volumes() -> void:
	# Couronne de vrais FogVolume 3D diffusant les rayons du soleil et des réverbères dans la brume frontière !
	_fog_volume_mat = FogMaterial.new()
	_fog_volume_mat.density = 0.22
	_fog_volume_mat.albedo = Color(0.84, 0.75, 0.66)
	_fog_volume_mat.edge_fade = 0.68

	var count := 24
	for i in range(count):
		var ang := TAU * float(i) / float(count)
		var fv := FogVolume.new()
		fv.name = "PerimeterFogVol_%02d" % i
		fv.shape = RenderingServer.FOG_VOLUME_SHAPE_BOX
		fv.size = Vector3(13.5, 13.0, 15.5)
		fv.material = _fog_volume_mat
		fv.position = Vector3(
			BOUNDARY_CENTER.x + cos(ang) * (RADIUS_X * 1.01),
			5.5,
			BOUNDARY_CENTER.z + sin(ang) * (RADIUS_Z * 1.01)
		)
		fv.rotation.y = -ang
		add_child(fv)
