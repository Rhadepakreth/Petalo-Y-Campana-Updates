class_name CanadianTalkingHead
extends Node3D

# Découpe horizontale au niveau de la bouche ("Canadiens de South Park") + charnière crânienne
# synchronisée en temps réel sur l'amplitude du chat vocal (VoIP/micro) et la cadence des répliques.

var speaker_peer_id: int = -1
var voice_node: VoiceOcclusion = null
var is_local_player: bool = false

var _upper_hinge: Node3D
var _base_hinge_pos: Vector3 = Vector3.ZERO
var _head_scale: float = 1.0
var _smooth_open: float = 0.0
var _smooth_tilt: float = 0.0
var _test_override_open: float = -1.0

func _make_black_cut_material() -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.0, 0.0, 0.0, 1.0)
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	return mat

static func get_cut_height_for_model(model_path: String, mouth_rest_y: float) -> float:
	var m := model_path.to_lower()
	if "el-catrin" in m:
		return 1.519
	if "flower-vendor" in m:
		return 1.509
	if "grandmother-rebozo" in m:
		return 1.464
	if "la-catrina" in m:
		return 1.571
	if "skeleton-mariachi" in m:
		return 1.570
	if "calavera-child" in m:
		return 1.009
	return mouth_rest_y - 0.003

func setup(avatar_inst: Node3D, model_path: String, p_speaker_id: int, p_voice: VoiceOcclusion = null, p_local: bool = false) -> bool:
	speaker_peer_id = p_speaker_id
	voice_node = p_voice
	is_local_player = p_local

	var skel := avatar_inst.find_child("Skeleton3D", true, false) as Skeleton3D
	if not skel:
		return false
	var head_idx := skel.find_bone("Head")
	if head_idx == -1:
		return false

	var head_rest: Transform3D = skel.get_bone_global_rest(head_idx)
	var mouth_idx := skel.find_bone("Face_MouthL")
	var mouth_y: float = skel.get_bone_global_rest(mouth_idx).origin.y if mouth_idx != -1 else (head_rest.origin.y + 0.004)
	var cut_y := get_cut_height_for_model(model_path, mouth_y)

	var is_child := "calavera-child" in model_path.to_lower()
	_head_scale = 0.72 if is_child else 1.0
	var hinge_back_offset := 0.036 if is_child else 0.050
	var hinge_world := Vector3(0.0, cut_y, head_rest.origin.z - hinge_back_offset)
	var hinge_basis_inv: Basis = head_rest.basis.inverse()

	# Attachement au bone Head : suit exactement Idle / Walk / Run / Ragdoll
	var head_att := BoneAttachment3D.new()
	head_att.name = "HeadSplitAttachment"
	head_att.bone_name = "Head"
	skel.add_child(head_att)

	_upper_hinge = Node3D.new()
	_upper_hinge.name = "UpperHeadHinge"
	_upper_hinge.transform = Transform3D(Basis.IDENTITY, head_rest.affine_inverse() * hinge_world)
	_base_hinge_pos = _upper_hinge.position
	head_att.add_child(_upper_hinge)

	# Collecter tous les maillages du crâne avant modification
	var target_meshes: Array[MeshInstance3D] = []
	for mi_v in skel.find_children("*", "MeshInstance3D", true, false):
		var mi := mi_v as MeshInstance3D
		if mi and mi.name in ["body", "attach-hair-mesh", "attach-eyes-mesh", "attach-face-mesh", "attach-hat-mesh"]:
			target_meshes.append(mi)

	var slice_segments_by_mesh: Array[Array] = []

	for mi in target_meshes:
		var mname := String(mi.name)
		if mname in ["attach-hat-mesh", "attach-eyes-mesh"]:
			_move_whole_mesh_to_upper_hinge(mi, hinge_world, hinge_basis_inv)
			continue
		if mname == "attach-face-mesh":
			var aabb := mi.mesh.get_aabb() if mi.mesh else AABB()
			if aabb.position.y >= cut_y - 0.004:
				_move_whole_mesh_to_upper_hinge(mi, hinge_world, hinge_basis_inv)
				continue
		var mesh_segs: Array[PackedVector2Array] = []
		_split_mesh_horizontally(mi, cut_y, hinge_world, hinge_basis_inv, mesh_segs)
		if not mesh_segs.is_empty():
			slice_segments_by_mesh.append(mesh_segs)

	# 2 nouvelles faces internes noires hermétiques à l'endroit exact de la coupe (bas + haut de la tête)
	_build_head_cut_faces(head_att, head_rest, cut_y, hinge_world, hinge_basis_inv, slice_segments_by_mesh, is_child)
	return true

func set_test_mouth_open(amount: float) -> void:
	_test_override_open = amount

func _process(delta: float) -> void:
	if not _upper_hinge or not is_instance_valid(_upper_hinge):
		return

	var target_open := 0.0
	var target_tilt := 0.0
	if _test_override_open >= 0.0:
		target_open = clampf(_test_override_open, 0.0, 1.0)
		target_tilt = 1.0 if int(Time.get_ticks_msec() / 180) % 2 == 0 else -1.0
	elif speaker_peer_id != -1:
		var st: Dictionary = VoiceChatSystem.get_speaker_mouth_open(speaker_peer_id, voice_node, is_local_player)
		target_open = float(st.get("open", 0.0))
		target_tilt = float(st.get("tilt_sign", 0.0))

	var rate := 28.0 if target_open > _smooth_open else 22.0
	_smooth_open = lerpf(_smooth_open, target_open, minf(1.0, delta * rate))
	_smooth_tilt = lerpf(_smooth_tilt, target_tilt, minf(1.0, delta * 18.0))
	if _smooth_open < 0.004 and target_open < 0.004:
		_smooth_open = 0.0

	# Bascule en arrière (-X en espace .glb/+Z face avant) + bond vertical typique Canadiens de South Park
	_upper_hinge.rotation.x = -deg_to_rad(35.0) * _smooth_open
	_upper_hinge.rotation.z = deg_to_rad(4.6) * _smooth_open * _smooth_tilt
	_upper_hinge.position.y = _base_hinge_pos.y + 0.026 * _head_scale * _smooth_open

func _move_whole_mesh_to_upper_hinge(mi: MeshInstance3D, hinge_world: Vector3, hinge_basis_inv: Basis) -> void:
	var src_mesh := mi.mesh
	if not src_mesh:
		return
	var dst_mesh := ArrayMesh.new()
	for s in range(src_mesh.get_surface_count()):
		var arr := src_mesh.surface_get_arrays(s)
		var verts := arr[Mesh.ARRAY_VERTEX] as PackedVector3Array
		if not verts or verts.is_empty():
			continue
		var norms := (arr[Mesh.ARRAY_NORMAL] as PackedVector3Array) if arr[Mesh.ARRAY_NORMAL] != null else PackedVector3Array()
		var cols := (arr[Mesh.ARRAY_COLOR] as PackedColorArray) if arr[Mesh.ARRAY_COLOR] != null else PackedColorArray()
		var uvs := (arr[Mesh.ARRAY_TEX_UV] as PackedVector2Array) if arr[Mesh.ARRAY_TEX_UV] != null else PackedVector2Array()
		var indices := (arr[Mesh.ARRAY_INDEX] as PackedInt32Array) if arr[Mesh.ARRAY_INDEX] != null else PackedInt32Array()

		var out_v := PackedVector3Array()
		var out_n := PackedVector3Array()
		var out_c := PackedColorArray()
		var out_uv := PackedVector2Array()

		var tri_count := indices.size() / 3 if (indices and not indices.is_empty()) else verts.size() / 3
		for t in range(tri_count):
			var i0 := indices[t * 3] if (indices and not indices.is_empty()) else t * 3
			var i1 := indices[t * 3 + 1] if (indices and not indices.is_empty()) else t * 3 + 1
			var i2 := indices[t * 3 + 2] if (indices and not indices.is_empty()) else t * 3 + 2
			for idx in [i0, i1, i2]:
				out_v.append(hinge_basis_inv * (verts[idx] - hinge_world))
				if not norms.is_empty() and idx < norms.size():
					out_n.append((hinge_basis_inv * norms[idx]).normalized())
				if not cols.is_empty() and idx < cols.size():
					out_c.append(cols[idx])
				if not uvs.is_empty() and idx < uvs.size():
					out_uv.append(uvs[idx])

		if not out_v.is_empty():
			var new_arr: Array = []
			new_arr.resize(Mesh.ARRAY_MAX)
			new_arr[Mesh.ARRAY_VERTEX] = out_v
			if not out_n.is_empty():
				new_arr[Mesh.ARRAY_NORMAL] = out_n
			if not out_c.is_empty():
				new_arr[Mesh.ARRAY_COLOR] = out_c
			if not out_uv.is_empty():
				new_arr[Mesh.ARRAY_TEX_UV] = out_uv
			dst_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, new_arr)
			var smat := src_mesh.surface_get_material(s)
			if smat:
				dst_mesh.surface_set_material(dst_mesh.get_surface_count() - 1, smat)

	if dst_mesh.get_surface_count() > 0:
		var upper_mi := MeshInstance3D.new()
		upper_mi.name = String(mi.name) + "_Upper"
		upper_mi.mesh = dst_mesh
		upper_mi.material_override = mi.material_override
		upper_mi.cast_shadow = mi.cast_shadow
		_upper_hinge.add_child(upper_mi)

	mi.visible = false
	if mi.get_parent():
		mi.get_parent().remove_child(mi)
	mi.queue_free()

func _split_mesh_horizontally(
	mi: MeshInstance3D,
	cut_y: float,
	hinge_world: Vector3,
	hinge_basis_inv: Basis,
	out_cut_segments: Array[PackedVector2Array]
) -> void:
	var src_mesh := mi.mesh
	if not src_mesh:
		return

	var lower_mesh := ArrayMesh.new()
	var upper_mesh := ArrayMesh.new()
	var had_upper := false

	for s in range(src_mesh.get_surface_count()):
		var arr := src_mesh.surface_get_arrays(s)
		var verts := arr[Mesh.ARRAY_VERTEX] as PackedVector3Array
		if not verts or verts.is_empty():
			continue
		var norms := (arr[Mesh.ARRAY_NORMAL] as PackedVector3Array) if arr[Mesh.ARRAY_NORMAL] != null else PackedVector3Array()
		var cols := (arr[Mesh.ARRAY_COLOR] as PackedColorArray) if arr[Mesh.ARRAY_COLOR] != null else PackedColorArray()
		var uvs := (arr[Mesh.ARRAY_TEX_UV] as PackedVector2Array) if arr[Mesh.ARRAY_TEX_UV] != null else PackedVector2Array()
		var bones := (arr[Mesh.ARRAY_BONES] as PackedInt32Array) if arr[Mesh.ARRAY_BONES] != null else PackedInt32Array()
		var weights := (arr[Mesh.ARRAY_WEIGHTS] as PackedFloat32Array) if arr[Mesh.ARRAY_WEIGHTS] != null else PackedFloat32Array()
		var indices := (arr[Mesh.ARRAY_INDEX] as PackedInt32Array) if arr[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
		var has_skin := not bones.is_empty() and weights.size() == bones.size()

		var low_v := PackedVector3Array()
		var low_n := PackedVector3Array()
		var low_c := PackedColorArray()
		var low_uv := PackedVector2Array()
		var low_b := PackedInt32Array()
		var low_w := PackedFloat32Array()

		var up_v := PackedVector3Array()
		var up_n := PackedVector3Array()
		var up_c := PackedColorArray()
		var up_uv := PackedVector2Array()

		var tri_count := indices.size() / 3 if (indices and not indices.is_empty()) else verts.size() / 3
		for t in range(tri_count):
			var i0 := indices[t * 3] if (indices and not indices.is_empty()) else t * 3
			var i1 := indices[t * 3 + 1] if (indices and not indices.is_empty()) else t * 3 + 1
			var i2 := indices[t * 3 + 2] if (indices and not indices.is_empty()) else t * 3 + 2

			var v0 := verts[i0]
			var v1 := verts[i1]
			var v2 := verts[i2]
			var max_y := maxf(v0.y, maxf(v1.y, v2.y))
			var min_y := minf(v0.y, minf(v1.y, v2.y))
			var max_abs_x := maxf(absf(v0.x), maxf(absf(v1.x), absf(v2.x)))

			# Garder intact tout ce qui est hors de la zone crânienne (bras, épaules, cou, longues tresses basses)
			if max_y <= cut_y or max_abs_x > 0.25:
				_append_tri_vertices(
					[ _make_vrec(i0, verts, norms, cols, uvs, bones, weights, has_skin),
					  _make_vrec(i1, verts, norms, cols, uvs, bones, weights, has_skin),
					  _make_vrec(i2, verts, norms, cols, uvs, bones, weights, has_skin) ],
					low_v, low_n, low_c, low_uv, low_b, low_w, has_skin, Vector3.ZERO, Basis.IDENTITY
				)
				continue

			if min_y >= cut_y:
				had_upper = true
				_append_tri_vertices(
					[ _make_vrec(i0, verts, norms, cols, uvs, bones, weights, false),
					  _make_vrec(i1, verts, norms, cols, uvs, bones, weights, false),
					  _make_vrec(i2, verts, norms, cols, uvs, bones, weights, false) ],
					up_v, up_n, up_c, up_uv, PackedInt32Array(), PackedFloat32Array(), false, hinge_world, hinge_basis_inv
				)
				continue

			# Triangle traversant exactement le plan horizontal y = cut_y : découpe Sutherland-Hodgman
			had_upper = true
			var poly: Array[Dictionary] = [
				_make_vrec(i0, verts, norms, cols, uvs, bones, weights, has_skin),
				_make_vrec(i1, verts, norms, cols, uvs, bones, weights, has_skin),
				_make_vrec(i2, verts, norms, cols, uvs, bones, weights, has_skin)
			]
			var cut_edge_pts: Array[Vector2] = []
			var unused_edge_pts: Array[Vector2] = []
			var lower_poly := _clip_poly_plane(poly, cut_y, false, cut_edge_pts)
			var upper_poly := _clip_poly_plane(poly, cut_y, true, unused_edge_pts)
			if cut_edge_pts.size() >= 2:
				var p_a := cut_edge_pts[0]
				var p_b := cut_edge_pts[1]
				if p_a.distance_squared_to(p_b) > 0.00000004:
					out_cut_segments.append(PackedVector2Array([p_a, p_b]))

			_fan_triangulate_poly(lower_poly, low_v, low_n, low_c, low_uv, low_b, low_w, has_skin, Vector3.ZERO, Basis.IDENTITY)
			_fan_triangulate_poly(upper_poly, up_v, up_n, up_c, up_uv, PackedInt32Array(), PackedFloat32Array(), false, hinge_world, hinge_basis_inv)

		var smat := src_mesh.surface_get_material(s)
		if not low_v.is_empty():
			var l_arr: Array = []
			l_arr.resize(Mesh.ARRAY_MAX)
			l_arr[Mesh.ARRAY_VERTEX] = low_v
			if not low_n.is_empty():
				l_arr[Mesh.ARRAY_NORMAL] = low_n
			if not low_c.is_empty():
				l_arr[Mesh.ARRAY_COLOR] = low_c
			if not low_uv.is_empty():
				l_arr[Mesh.ARRAY_TEX_UV] = low_uv
			if has_skin and not low_b.is_empty():
				l_arr[Mesh.ARRAY_BONES] = low_b
				l_arr[Mesh.ARRAY_WEIGHTS] = low_w
			lower_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, l_arr)
			if smat:
				lower_mesh.surface_set_material(lower_mesh.get_surface_count() - 1, smat)

		if not up_v.is_empty():
			var u_arr: Array = []
			u_arr.resize(Mesh.ARRAY_MAX)
			u_arr[Mesh.ARRAY_VERTEX] = up_v
			if not up_n.is_empty():
				u_arr[Mesh.ARRAY_NORMAL] = up_n
			if not up_c.is_empty():
				u_arr[Mesh.ARRAY_COLOR] = up_c
			if not up_uv.is_empty():
				u_arr[Mesh.ARRAY_TEX_UV] = up_uv
			upper_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, u_arr)
			if smat:
				upper_mesh.surface_set_material(upper_mesh.get_surface_count() - 1, smat)

	if not had_upper:
		return

	if lower_mesh.get_surface_count() > 0:
		mi.mesh = lower_mesh
	else:
		mi.visible = false

	if upper_mesh.get_surface_count() > 0:
		var upper_mi := MeshInstance3D.new()
		upper_mi.name = String(mi.name) + "_Upper"
		upper_mi.mesh = upper_mesh
		upper_mi.material_override = mi.material_override
		upper_mi.cast_shadow = mi.cast_shadow
		_upper_hinge.add_child(upper_mi)

func _make_vrec(
	idx: int,
	verts: PackedVector3Array,
	norms: PackedVector3Array,
	cols: PackedColorArray,
	uvs: PackedVector2Array,
	bones: PackedInt32Array,
	weights: PackedFloat32Array,
	has_skin: bool
) -> Dictionary:
	var rec: Dictionary = {
		"v": verts[idx],
		"has_n": not norms.is_empty() and idx < norms.size(),
		"n": norms[idx] if (not norms.is_empty() and idx < norms.size()) else Vector3.UP,
		"has_c": not cols.is_empty() and idx < cols.size(),
		"c": cols[idx] if (not cols.is_empty() and idx < cols.size()) else Color.WHITE,
		"has_uv": not uvs.is_empty() and idx < uvs.size(),
		"uv": uvs[idx] if (not uvs.is_empty() and idx < uvs.size()) else Vector2.ZERO,
		"b": [0, 0, 0, 0],
		"w": [1.0, 0.0, 0.0, 0.0]
	}
	if has_skin:
		var base := idx * 4
		if base + 3 < bones.size():
			rec["b"] = [bones[base], bones[base + 1], bones[base + 2], bones[base + 3]]
			rec["w"] = [weights[base], weights[base + 1], weights[base + 2], weights[base + 3]]
	return rec

func _interp_vrec(a: Dictionary, b: Dictionary, cut_y: float) -> Dictionary:
	var va: Vector3 = a["v"]
	var vb: Vector3 = b["v"]
	var dy: float = vb.y - va.y
	var t: float = clampf((cut_y - va.y) / dy, 0.0, 1.0) if absf(dy) > 0.00001 else 0.5
	var v_new := va.lerp(vb, t)
	v_new.y = cut_y
	var n_new: Vector3 = (a["n"] as Vector3).lerp(b["n"] as Vector3, t).normalized()
	var c_new: Color = (a["c"] as Color).lerp(b["c"] as Color, t)
	var uv_new: Vector2 = (a["uv"] as Vector2).lerp(b["uv"] as Vector2, t)
	var src_bw: Dictionary = a if va.y <= vb.y else b
	return {
		"v": v_new,
		"has_n": bool(a["has_n"]),
		"n": n_new,
		"has_c": bool(a["has_c"]),
		"c": c_new,
		"has_uv": bool(a["has_uv"]),
		"uv": uv_new,
		"b": (src_bw["b"] as Array).duplicate(),
		"w": (src_bw["w"] as Array).duplicate()
	}

func _clip_poly_plane(poly: Array[Dictionary], cut_y: float, keep_upper: bool, out_inter_xz: Array[Vector2]) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var count := poly.size()
	for i in range(count):
		var cur: Dictionary = poly[i]
		var nxt: Dictionary = poly[(i + 1) % count]
		var vc: Vector3 = cur["v"]
		var vn: Vector3 = nxt["v"]
		var cur_in := (vc.y >= cut_y) if keep_upper else (vc.y <= cut_y)
		var nxt_in := (vn.y >= cut_y) if keep_upper else (vn.y <= cut_y)

		if cur_in:
			out.append(cur)
		if cur_in != nxt_in:
			var inter := _interp_vrec(cur, nxt, cut_y)
			var iv: Vector3 = inter["v"]
			out_inter_xz.append(Vector2(iv.x, iv.z))
			out.append(inter)
	return out

func _fan_triangulate_poly(
	poly: Array[Dictionary],
	out_v: PackedVector3Array,
	out_n: PackedVector3Array,
	out_c: PackedColorArray,
	out_uv: PackedVector2Array,
	out_b: PackedInt32Array,
	out_w: PackedFloat32Array,
	has_skin: bool,
	offset: Vector3,
	basis_inv: Basis
) -> void:
	if poly.size() < 3:
		return
	for k in range(1, poly.size() - 1):
		_append_tri_vertices(
			[poly[0], poly[k], poly[k + 1]],
			out_v, out_n, out_c, out_uv, out_b, out_w, has_skin, offset, basis_inv
		)

func _append_tri_vertices(
	tri: Array,
	out_v: PackedVector3Array,
	out_n: PackedVector3Array,
	out_c: PackedColorArray,
	out_uv: PackedVector2Array,
	out_b: PackedInt32Array,
	out_w: PackedFloat32Array,
	has_skin: bool,
	offset: Vector3,
	basis_inv: Basis
) -> void:
	for rec_v in tri:
		var rec: Dictionary = rec_v
		var v: Vector3 = rec["v"]
		out_v.append(basis_inv * (v - offset) if offset != Vector3.ZERO else v)
		if bool(rec["has_n"]):
			var n: Vector3 = rec["n"]
			out_n.append((basis_inv * n).normalized() if offset != Vector3.ZERO else n)
		if bool(rec["has_c"]):
			out_c.append(rec["c"] as Color)
		if bool(rec["has_uv"]):
			out_uv.append(rec["uv"] as Vector2)
		if has_skin:
			var barr: Array = rec["b"]
			var warr: Array = rec["w"]
			for j in range(4):
				out_b.append(int(barr[j]))
				out_w.append(float(warr[j]))

func _build_head_cut_faces(
	head_att: BoneAttachment3D,
	head_rest: Transform3D,
	cut_y: float,
	hinge_world: Vector3,
	hinge_basis_inv: Basis,
	slice_segments_by_mesh: Array[Array],
	is_child: bool
) -> void:
	var triangles_2d := PackedVector2Array()
	for raw_segs in slice_segments_by_mesh:
		var segs: Array[PackedVector2Array] = []
		for seg_v in raw_segs:
			if seg_v is PackedVector2Array:
				segs.append(seg_v as PackedVector2Array)
		if segs.is_empty():
			continue
		var loops := _build_section_loops_2d(segs)
		var mesh_tris_added := false
		for loop_poly in loops:
			if loop_poly.size() < 3:
				continue
			var contracted := _slightly_inset_polygon(loop_poly, 0.0004)
			var tri_indices := Geometry2D.triangulate_polygon(contracted)
			if tri_indices.is_empty():
				var hull := Geometry2D.convex_hull(contracted)
				if hull.size() >= 3:
					tri_indices = Geometry2D.triangulate_polygon(hull)
					contracted = hull
			if tri_indices.size() >= 3:
				mesh_tris_added = true
				for idx in tri_indices:
					triangles_2d.append(contracted[idx])
		if not mesh_tris_added:
			var all_pts := PackedVector2Array()
			for sg in segs:
				all_pts.append(sg[0])
				all_pts.append(sg[1])
			var hull_fb := Geometry2D.convex_hull(all_pts)
			if hull_fb.size() >= 3:
				var inset_fb := _slightly_inset_polygon(hull_fb, 0.0005)
				var tri_fb := Geometry2D.triangulate_polygon(inset_fb)
				for idx in tri_fb:
					triangles_2d.append(inset_fb[idx])

	# Repli géométrique de sécurité si aucune arête tranchée n'a été générée
	if triangles_2d.is_empty():
		var rx := 0.056 if is_child else 0.078
		var rz := 0.056 if is_child else 0.080
		var cz := head_rest.origin.z + (0.012 if is_child else 0.014)
		var fallback_loop := PackedVector2Array()
		for i in range(12):
			var a := TAU * float(i) / 12.0
			fallback_loop.append(Vector2(cos(a) * rx, cz + sin(a) * rz))
		var tri_fb2 := Geometry2D.triangulate_polygon(fallback_loop)
		for idx in tri_fb2:
			triangles_2d.append(fallback_loop[idx])

	var black_mat := _make_black_cut_material()
	var head_rest_inv := head_rest.affine_inverse()

	# 1. Face interne noire fermant le haut du BAS de la tête (mâchoire inférieure)
	var lower_face := MeshInstance3D.new()
	lower_face.name = "LowerHeadCutFace"
	lower_face.mesh = _build_cut_cap_mesh(triangles_2d, cut_y - 0.0004, head_rest_inv, true)
	lower_face.material_override = black_mat
	lower_face.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	head_att.add_child(lower_face)

	# 2. Face interne noire fermant le dessous du HAUT de la tête (crâne basculant)
	var hinge_inv_xf := Transform3D(hinge_basis_inv, -(hinge_basis_inv * hinge_world))
	var upper_face := MeshInstance3D.new()
	upper_face.name = "UpperHeadCutFace"
	upper_face.mesh = _build_cut_cap_mesh(triangles_2d, cut_y + 0.0004, hinge_inv_xf, false)
	upper_face.material_override = black_mat
	upper_face.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_upper_hinge.add_child(upper_face)

func _build_section_loops_2d(segments: Array[PackedVector2Array]) -> Array[PackedVector2Array]:
	var unused: Array[PackedVector2Array] = segments.duplicate()
	var loops: Array[PackedVector2Array] = []
	const SNAP_EPS_SQ := 0.0012 * 0.0012

	while not unused.is_empty():
		var first: PackedVector2Array = unused.pop_back()
		var chain: Array[Vector2] = [first[0], first[1]]
		var progress := true
		while progress:
			progress = false
			var tail := chain[chain.size() - 1]
			if chain.size() >= 3 and tail.distance_squared_to(chain[0]) <= SNAP_EPS_SQ:
				break
			var best_idx := -1
			var best_dist := SNAP_EPS_SQ
			var flip := false
			for i in range(unused.size()):
				var sg := unused[i]
				var d0 := tail.distance_squared_to(sg[0])
				if d0 < best_dist:
					best_dist = d0
					best_idx = i
					flip = false
				var d1 := tail.distance_squared_to(sg[1])
				if d1 < best_dist:
					best_dist = d1
					best_idx = i
					flip = true
			if best_idx != -1:
				var chosen: PackedVector2Array = unused[best_idx]
				unused.remove_at(best_idx)
				var next_pt := chosen[0] if flip else chosen[1]
				if next_pt.distance_squared_to(chain[chain.size() - 1]) > 0.0000001:
					chain.append(next_pt)
				progress = true

		# Fermer si l'autre bout touche encore le début
		var head := chain[0]
		var tail := chain[chain.size() - 1]
		if chain.size() >= 3 and tail.distance_squared_to(head) <= SNAP_EPS_SQ * 4.0:
			if tail.distance_squared_to(head) <= SNAP_EPS_SQ:
				chain.pop_back()
			if chain.size() >= 3:
				loops.append(PackedVector2Array(chain))
		elif chain.size() >= 3:
			var hull := Geometry2D.convex_hull(PackedVector2Array(chain))
			if hull.size() >= 3:
				loops.append(hull)

	return loops

func _slightly_inset_polygon(poly: PackedVector2Array, amount: float) -> PackedVector2Array:
	if poly.size() < 3 or amount <= 0.0:
		return poly
	var centroid := Vector2.ZERO
	for p in poly:
		centroid += p
	centroid /= float(poly.size())
	var out := PackedVector2Array()
	out.resize(poly.size())
	for i in range(poly.size()):
		var dir := centroid - poly[i]
		var len := dir.length()
		if len > amount * 2.0:
			out[i] = poly[i] + (dir / len) * amount
		else:
			out[i] = poly[i].lerp(centroid, 0.2)
	return out

func _build_cut_cap_mesh(triangles_2d: PackedVector2Array, plane_y: float, to_local_xf: Transform3D, face_up: bool) -> ArrayMesh:
	var am := ArrayMesh.new()
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	var n_local := (to_local_xf.basis * (Vector3.UP if face_up else Vector3.DOWN)).normalized()
	var black := Color(0.0, 0.0, 0.0, 1.0)

	var tri_count := triangles_2d.size() / 3
	for t in range(tri_count):
		var a2 := triangles_2d[t * 3]
		var b2 := triangles_2d[t * 3 + 1]
		var c2 := triangles_2d[t * 3 + 2]
		var va := to_local_xf * Vector3(a2.x, plane_y, a2.y)
		var vb := to_local_xf * Vector3(b2.x, plane_y, b2.y)
		var vc := to_local_xf * Vector3(c2.x, plane_y, c2.y)
		var cross_up := ((vb - va).cross(vc - va)).dot(n_local) >= 0.0
		if cross_up:
			verts.append_array([va, vb, vc])
		else:
			verts.append_array([va, vc, vb])
		norms.append_array([n_local, n_local, n_local])
		cols.append_array([black, black, black])

	var arr: Array = []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	arr[Mesh.ARRAY_COLOR] = cols
	if not verts.is_empty():
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return am
