class_name CharacterArmsRig
extends Node3D

# Bras 1ère personne personnalisés pour chaque habitant de San Luto + poseur procédural 3ème personne
# pour la tenue de tous les items (offrandes, accessoires de rôles, carnet) et l'animation de gifle.

enum HoldStyle {
	NONE = 0,
	TWO_HAND_OFFERING = 1,
	ONE_HAND_PROP = 2,
	REVOLVER = 3,
	TWO_HAND_PROP = 4,
	NOTEBOOK = 5
}

const SLAP_GIVE_DURATION := 0.44

var fps_item_mount: Node3D
var _left_arm: Node3D
var _right_arm: Node3D
var _left_sleeve_mesh: MeshInstance3D
var _right_sleeve_mesh: MeshInstance3D
var _left_fingers_box: MeshInstance3D
var _right_fingers_box: MeshInstance3D
var _left_middle_finger: MeshInstance3D
var _right_middle_finger: MeshInstance3D
var _left_meshes: Array[MeshInstance3D] = []
var _right_meshes: Array[MeshInstance3D] = []
var _arm_scale: float = 1.0

var _hold_style: HoldStyle = HoldStyle.NONE
var _equip_blend: float = 0.0
var _slap_timer: float = -1.0
var _slap_hit_flag: bool = false
var _ragdoll_push_amt: float = 0.0
var _active_emote_id: int = -1
var _active_emote_time: float = 0.0
var _active_emote_dur: float = 1.0
var _walk_phase: float = 0.0
var _sway_offset: Vector2 = Vector2.ZERO
var _mictlan_mat: Material = null

static func get_style_for_model(model_path: String) -> Dictionary:
	var m := model_path.to_lower()
	if "grandmother-rebozo" in m:
		return {
			"sleeve": Color(0.09, 0.14, 0.28),
			"cuff": Color(0.72, 0.24, 0.42),
			"hand": Color(0.62, 0.35, 0.15),
			"skeletal": false,
			"scale": 0.94
		}
	if "flower-vendor" in m:
		return {
			"sleeve": Color(0.84, 0.69, 0.58),
			"cuff": Color(0.58, 0.36, 0.16),
			"hand": Color(0.58, 0.30, 0.16),
			"skeletal": false,
			"scale": 1.0
		}
	if "la-catrina" in m:
		return {
			"sleeve": Color(0.36, 0.05, 0.11),
			"cuff": Color(0.11, 0.09, 0.11),
			"hand": Color(0.86, 0.80, 0.68),
			"skeletal": true,
			"scale": 0.94
		}
	if "skeleton-mariachi" in m:
		return {
			"sleeve": Color(0.06, 0.06, 0.08),
			"cuff": Color(0.76, 0.78, 0.82),
			"hand": Color(0.86, 0.80, 0.68),
			"skeletal": true,
			"scale": 1.0
		}
	if "calavera-child" in m:
		return {
			"sleeve": Color(0.58, 0.37, 0.37),
			"cuff": Color(0.92, 0.58, 0.16),
			"hand": Color(0.62, 0.35, 0.15),
			"skeletal": false,
			"scale": 0.78
		}
	# el-catrin par défaut
	return {
		"sleeve": Color(0.06, 0.06, 0.07),
		"cuff": Color(0.90, 0.88, 0.84),
		"hand": Color(0.69, 0.45, 0.27),
		"skeletal": false,
		"scale": 1.0
	}

static func resolve_hold_style(role_prop_id: int, prep_kind: int, notebook_open: bool) -> HoldStyle:
	if role_prop_id != -1:
		match role_prop_id:
			VeladorDirector.Role.CHARRO:
				return HoldStyle.REVOLVER
			VeladorDirector.Role.ADIVINA, VeladorDirector.Role.LAVANDERA, VeladorDirector.Role.PANADERO:
				return HoldStyle.TWO_HAND_PROP
			_:
				return HoldStyle.ONE_HAND_PROP
	if prep_kind != -1:
		return HoldStyle.TWO_HAND_OFFERING
	if notebook_open:
		return HoldStyle.NOTEBOOK
	return HoldStyle.NONE

static func build_notebook_3d_visual() -> Node3D:
	var root := Node3D.new()
	var leather_mat := StandardMaterial3D.new()
	leather_mat.albedo_color = Color(0.32, 0.16, 0.09)
	leather_mat.roughness = 0.82

	var paper_mat := StandardMaterial3D.new()
	paper_mat.albedo_color = Color(0.93, 0.87, 0.74)
	paper_mat.roughness = 0.90

	var ink_mat := StandardMaterial3D.new()
	ink_mat.albedo_color = Color(0.14, 0.10, 0.08)

	for side in [-1.0, 1.0]:
		var cover := MeshInstance3D.new()
		var cb := BoxMesh.new()
		cb.size = Vector3(0.115, 0.014, 0.155)
		cover.mesh = cb
		cover.position = Vector3(side * 0.059, 0.0, 0.0)
		cover.rotation_degrees.z = -side * 12.0
		cover.material_override = leather_mat
		root.add_child(cover)

		var page := MeshInstance3D.new()
		var pb := BoxMesh.new()
		pb.size = Vector3(0.104, 0.012, 0.142)
		page.mesh = pb
		page.position = Vector3(0.0, 0.012, 0.0)
		page.material_override = paper_mat
		cover.add_child(page)

		for l in range(3):
			var line := MeshInstance3D.new()
			var lb := BoxMesh.new()
			lb.size = Vector3(0.072, 0.003, 0.008)
			line.mesh = lb
			line.position = Vector3(0.0, 0.008, -0.04 + float(l) * 0.032)
			line.material_override = ink_mat
			page.add_child(line)

	var spine := MeshInstance3D.new()
	var sb := CylinderMesh.new()
	sb.radial_segments = 6
	sb.top_radius = 0.010
	sb.bottom_radius = 0.010
	sb.height = 0.155
	spine.mesh = sb
	spine.rotation_degrees.x = 90.0
	spine.position = Vector3(0.0, -0.004, 0.0)
	spine.material_override = leather_mat
	root.add_child(spine)
	return root

func build_for_model(model_path: String) -> void:
	for c in get_children():
		c.queue_free()
	_left_meshes.clear()
	_right_meshes.clear()

	var style := get_style_for_model(model_path)
	_arm_scale = float(style["scale"])
	var sleeve_col: Color = style["sleeve"]
	var cuff_col: Color = style["cuff"]
	var hand_col: Color = style["hand"]
	var is_skeletal: bool = bool(style["skeletal"])

	_left_arm = _build_single_arm(-1.0, sleeve_col, cuff_col, hand_col, is_skeletal, _left_meshes)
	_right_arm = _build_single_arm(1.0, sleeve_col, cuff_col, hand_col, is_skeletal, _right_meshes)
	add_child(_left_arm)
	add_child(_right_arm)

	_left_sleeve_mesh = _build_continuous_sleeve(sleeve_col, _left_meshes)
	_right_sleeve_mesh = _build_continuous_sleeve(sleeve_col, _right_meshes)
	add_child(_left_sleeve_mesh)
	add_child(_right_sleeve_mesh)

	fps_item_mount = Node3D.new()
	fps_item_mount.name = "FPSItemMount"
	add_child(fps_item_mount)

	_left_arm.visible = false
	_right_arm.visible = false
	_left_sleeve_mesh.visible = false
	_right_sleeve_mesh.visible = false
	fps_item_mount.visible = false

func _build_continuous_sleeve(sleeve_col: Color, mesh_list: Array[MeshInstance3D]) -> MeshInstance3D:
	var sleeve := MeshInstance3D.new()
	var sm := CylinderMesh.new()
	sm.radial_segments = 7
	sm.top_radius = 0.037 * _arm_scale
	sm.bottom_radius = 0.056 * _arm_scale
	sm.height = 0.45
	sleeve.mesh = sm
	var mat_sleeve := StandardMaterial3D.new()
	mat_sleeve.albedo_color = sleeve_col
	mat_sleeve.roughness = 0.84
	sleeve.material_override = mat_sleeve
	sleeve.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mesh_list.append(sleeve)
	return sleeve

func _orient_sleeve_between(sleeve_mi: MeshInstance3D, shoulder_pos: Vector3, wrist_pos: Vector3) -> void:
	if not sleeve_mi:
		return
	var diff := wrist_pos - shoulder_pos
	var dist := diff.length()
	if dist < 0.04:
		sleeve_mi.visible = false
		return
	var cyl := sleeve_mi.mesh as CylinderMesh
	if cyl:
		cyl.height = dist + 0.03 * _arm_scale
	var y_ax := diff / dist
	var ref := Vector3.UP if absf(y_ax.dot(Vector3.UP)) < 0.92 else Vector3.FORWARD
	var x_ax := y_ax.cross(ref).normalized()
	var z_ax := x_ax.cross(y_ax).normalized()
	sleeve_mi.transform = Transform3D(Basis(x_ax, y_ax, z_ax), (shoulder_pos + wrist_pos) * 0.5)

func _build_single_arm(
	side_sign: float,
	sleeve_col: Color,
	cuff_col: Color,
	hand_col: Color,
	is_skeletal: bool,
	mesh_list: Array[MeshInstance3D]
) -> Node3D:
	var arm_root := Node3D.new()
	arm_root.name = "LeftFPSArm" if side_sign < 0.0 else "RightFPSArm"
	arm_root.scale = Vector3.ONE * _arm_scale

	var mat_sleeve := StandardMaterial3D.new()
	mat_sleeve.albedo_color = sleeve_col
	mat_sleeve.roughness = 0.84

	var mat_cuff := StandardMaterial3D.new()
	mat_cuff.albedo_color = cuff_col
	mat_cuff.roughness = 0.62

	var mat_hand := StandardMaterial3D.new()
	mat_hand.albedo_color = hand_col
	mat_hand.roughness = 0.72

	# L'axe local -Z du bras pointe depuis le poignet vers la paume / l'avant de la caméra (la manche est reliée à l'épaule)
	var cuff := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.radial_segments = 7
	cm.top_radius = 0.034
	cm.bottom_radius = 0.039
	cm.height = 0.042
	cuff.mesh = cm
	cuff.rotation_degrees.x = 90.0
	cuff.position = Vector3(0.0, 0.0, 0.015)
	cuff.material_override = mat_cuff
	cuff.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	arm_root.add_child(cuff)
	mesh_list.append(cuff)

	# Poignet & Paume ciselée
	var palm := MeshInstance3D.new()
	var pm := BoxMesh.new()
	pm.size = Vector3(0.058, 0.026, 0.082)
	palm.mesh = pm
	palm.position = Vector3(0.0, 0.0, -0.042)
	palm.material_override = mat_hand
	palm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	arm_root.add_child(palm)
	mesh_list.append(palm)

	# Détail osseux métacarpien pour La Catrina / Mariachi
	if is_skeletal:
		var dark_bone := StandardMaterial3D.new()
		dark_bone.albedo_color = Color(0.18, 0.15, 0.14)
		for f in [-1, 0, 1]:
			var rib := MeshInstance3D.new()
			var rb := BoxMesh.new()
			rb.size = Vector3(0.006, 0.008, 0.056)
			rib.mesh = rb
			rib.position = Vector3(float(f) * 0.015, 0.012, -0.044)
			rib.material_override = dark_bone
			rib.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			arm_root.add_child(rib)
			mesh_list.append(rib)

	# Doigts regroupés facettés + Pouce opposable vers l'intérieur
	var fingers := MeshInstance3D.new()
	var fm := BoxMesh.new()
	fm.size = Vector3(0.052, 0.020, 0.056)
	fingers.mesh = fm
	fingers.position = Vector3(0.0, -0.005, -0.102)
	fingers.rotation_degrees.x = -14.0
	fingers.material_override = mat_hand
	fingers.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	arm_root.add_child(fingers)
	mesh_list.append(fingers)

	# Majeur articulé (caché par défaut, dressé uniquement pour l'émote DOIGT_D_HONNEUR)
	var mid_f := MeshInstance3D.new()
	var mf_box := BoxMesh.new()
	mf_box.size = Vector3(0.017, 0.088, 0.018)
	mid_f.mesh = mf_box
	mid_f.position = Vector3(0.0, 0.044, -0.072)
	mid_f.material_override = mat_hand
	mid_f.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mid_f.visible = false
	arm_root.add_child(mid_f)
	mesh_list.append(mid_f)
	if side_sign < 0.0:
		_left_fingers_box = fingers
		_left_middle_finger = mid_f
	else:
		_right_fingers_box = fingers
		_right_middle_finger = mid_f

	var thumb := MeshInstance3D.new()
	var tm := BoxMesh.new()
	tm.size = Vector3(0.018, 0.018, 0.048)
	thumb.mesh = tm
	thumb.position = Vector3(-side_sign * 0.032, 0.008, -0.048)
	thumb.rotation_degrees = Vector3(-10.0, side_sign * 28.0, 0.0)
	thumb.material_override = mat_hand
	thumb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	arm_root.add_child(thumb)
	mesh_list.append(thumb)

	return arm_root

func set_hold_style(style: HoldStyle) -> void:
	_hold_style = style

func trigger_slap(hit: bool) -> void:
	_slap_timer = 0.0
	_slap_hit_flag = hit

func set_ragdoll_standup_push(amt: float) -> void:
	_ragdoll_push_amt = clampf(amt, 0.0, 1.0)

func set_active_emote(emote_id: int, emote_t: float, emote_dur: float) -> void:
	_active_emote_id = emote_id
	_active_emote_time = emote_t
	_active_emote_dur = maxf(0.1, emote_dur)

func add_look_sway(delta_xy: Vector2) -> void:
	_sway_offset = (_sway_offset + delta_xy * 0.0005).clamp(Vector2(-0.025, -0.025), Vector2(0.025, 0.025))

func apply_mictlan_material(mat: Material) -> void:
	_mictlan_mat = mat
	for m in _left_meshes + _right_meshes:
		if is_instance_valid(m):
			m.material_override = mat

func update_fps(delta: float, horiz_speed: float, is_alive: bool, is_peeking: bool) -> void:
	if not _left_arm or not _right_arm or not fps_item_mount:
		return

	if not is_alive or is_peeking:
		_left_arm.visible = false
		_right_arm.visible = false
		if _left_sleeve_mesh: _left_sleeve_mesh.visible = false
		if _right_sleeve_mesh: _right_sleeve_mesh.visible = false
		fps_item_mount.visible = false
		return

	var slapping := _slap_timer >= 0.0
	if slapping:
		_slap_timer += delta
		if _slap_timer >= SLAP_GIVE_DURATION:
			_slap_timer = -1.0
			slapping = false

	var pushing := _ragdoll_push_amt > 0.01
	var emoting := _active_emote_id != -1
	var active_item := _hold_style != HoldStyle.NONE
	var target_blend := 1.0 if (active_item or slapping or pushing or emoting) else 0.0
	_equip_blend = lerpf(_equip_blend, target_blend, minf(1.0, delta * (18.0 if target_blend > 0.5 else 14.0)))

	if _left_middle_finger: _left_middle_finger.visible = false
	if _right_middle_finger: _right_middle_finger.visible = false
	if _left_fingers_box:
		_left_fingers_box.rotation_degrees.x = -14.0
		_left_fingers_box.position = Vector3(0.0, -0.005, -0.102)
	if _right_fingers_box:
		_right_fingers_box.rotation_degrees.x = -14.0
		_right_fingers_box.position = Vector3(0.0, -0.005, -0.102)

	if _equip_blend < 0.02:
		_left_arm.visible = false
		_right_arm.visible = false
		if _left_sleeve_mesh: _left_sleeve_mesh.visible = false
		if _right_sleeve_mesh: _right_sleeve_mesh.visible = false
		fps_item_mount.visible = false
		return

	if horiz_speed > 0.4:
		_walk_phase += delta * clampf(horiz_speed * 1.9, 4.0, 12.0)
	_sway_offset = _sway_offset.lerp(Vector2.ZERO, minf(1.0, delta * 9.0))
	var bob_x := cos(_walk_phase * 0.5) * 0.011 * clampf(horiz_speed / 5.0, 0.0, 1.0)
	var bob_y := absf(sin(_walk_phase)) * 0.012 * clampf(horiz_speed / 5.0, 0.0, 1.0)
	var sway_v := Vector3(-_sway_offset.x + bob_x, _sway_offset.y - bob_y, 0.0)

	var hidden_offset := Vector3(0.0, -0.36, 0.14) * (1.0 - _equip_blend)
	var l_pos := Vector3(-0.24, -0.46, -0.34)
	var l_rot := Vector3(12.0, -18.0, 14.0)
	var r_pos := Vector3(0.24, -0.24, -0.40)
	var r_rot := Vector3(6.0, 10.0, -10.0)
	var item_pos := Vector3(0.22, -0.21, -0.48)
	var item_rot := Vector3.ZERO
	var show_left := false
	var show_right := true
	var show_item := active_item and not slapping and not pushing

	match _hold_style:
		HoldStyle.TWO_HAND_OFFERING:
			show_left = true
			l_pos = Vector3(-0.122, -0.225, -0.42)
			l_rot = Vector3(8.0, -22.0, -44.0)
			r_pos = Vector3(0.122, -0.225, -0.42)
			r_rot = Vector3(8.0, 22.0, 44.0)
			item_pos = Vector3(0.0, -0.215, -0.49)
			item_rot = Vector3(4.0, 12.0, 0.0)
		HoldStyle.TWO_HAND_PROP, HoldStyle.NOTEBOOK:
			show_left = true
			l_pos = Vector3(-0.120, -0.235, -0.40)
			l_rot = Vector3(14.0, -20.0, -36.0)
			r_pos = Vector3(0.120, -0.235, -0.40)
			r_rot = Vector3(14.0, 20.0, 36.0)
			item_pos = Vector3(0.0, -0.20, -0.48)
			item_rot = Vector3(18.0 if _hold_style == HoldStyle.NOTEBOOK else 6.0, 0.0, 0.0)
		HoldStyle.REVOLVER:
			show_left = true
			l_pos = Vector3(-0.08, -0.34, -0.36)
			l_rot = Vector3(22.0, -34.0, -34.0)
			r_pos = Vector3(0.205, -0.225, -0.39)
			r_rot = Vector3(2.0, 8.0, 6.0)
			item_pos = Vector3(0.20, -0.192, -0.48)
			item_rot = Vector3(0.0, 2.0, 0.0)
		HoldStyle.ONE_HAND_PROP:
			show_left = true
			l_pos = Vector3(-0.23, -0.39, -0.35)
			l_rot = Vector3(14.0, -18.0, -16.0)
			r_pos = Vector3(0.205, -0.230, -0.39)
			r_rot = Vector3(8.0, 14.0, 12.0)
			item_pos = Vector3(0.205, -0.185, -0.48)
			item_rot = Vector3(0.0, -12.0, 0.0)

	if slapping:
		var t := clampf(_slap_timer / SLAP_GIVE_DURATION, 0.0, 1.0)
		show_right = true
		if t < 0.26:
			# Armement vers la droite, main ouverte prête à gifler
			var u := ease(t / 0.26, 0.6)
			r_pos = Vector3(0.32, -0.19, -0.32).lerp(Vector3(0.45, -0.11, -0.28), u)
			r_rot = Vector3(-6.0, -26.0, -48.0) * u + Vector3(0.0, 10.0, -24.0) * (1.0 - u)
		elif t < 0.56:
			# Fouetté transversal éclair de droite à gauche, paume ouverte visible !
			var u := ease((t - 0.26) / 0.30, 0.45)
			r_pos = Vector3(0.45, -0.11, -0.28).lerp(Vector3(-0.20, -0.11, -0.45), u)
			r_rot = Vector3(-6.0, -26.0, -48.0).lerp(Vector3(-18.0, 48.0, 24.0), u)
		else:
			# Retour souple
			var u := ease((t - 0.56) / 0.44, 0.5)
			r_pos = Vector3(-0.20, -0.11, -0.45).lerp(Vector3(0.24, -0.38, -0.36), u)
			r_rot = Vector3(-18.0, 48.0, 24.0).lerp(Vector3(8.0, 10.0, -10.0), u)
		if show_left:
			l_pos += Vector3(-0.04, -0.05, 0.04)

	elif pushing:
		show_left = true
		show_right = true
		var p := sin(_ragdoll_push_amt * PI)
		l_pos = Vector3(-0.18, -0.34 + 0.14 * p, -0.42)
		l_rot = Vector3(-42.0 * p, -16.0, -40.0)
		r_pos = Vector3(0.18, -0.34 + 0.14 * p, -0.42)
		r_rot = Vector3(-42.0 * p, 16.0, 40.0)

	elif emoting:
		show_item = false
		var t_e := _active_emote_time
		match _active_emote_id:
			SanLutoEmoteSystem.EmoteId.DOIGT_D_HONNEUR:
				show_left = true
				show_right = true
				var pump := sin(t_e * 25.0)
				l_pos = Vector3(-0.14, -0.18 + 0.045 * pump, -0.42)
				l_rot = Vector3(-22.0 + 10.0 * pump, -10.0, 8.0)
				r_pos = Vector3(0.14, -0.18 + 0.045 * pump, -0.42)
				r_rot = Vector3(-22.0 + 10.0 * pump, 10.0, -8.0)
				if _left_fingers_box:
					_left_fingers_box.rotation_degrees.x = -95.0
					_left_fingers_box.position = Vector3(0.0, -0.020, -0.072)
				if _right_fingers_box:
					_right_fingers_box.rotation_degrees.x = -95.0
					_right_fingers_box.position = Vector3(0.0, -0.020, -0.072)
				if _left_middle_finger: _left_middle_finger.visible = true
				if _right_middle_finger: _right_middle_finger.visible = true
			SanLutoEmoteSystem.EmoteId.BRAS_D_HONNEUR:
				show_left = true
				show_right = true
				var snap := smoothstep(0.14, 0.24, t_e)
				var bump := sin(maxf(0.0, t_e - 0.30) * 18.0) * smoothstep(0.30, 0.50, t_e)
				r_pos = Vector3(0.12, -0.16 + 0.04 * bump, -0.42)
				r_rot = Vector3(68.0 * snap, 18.0, 12.0)
				l_pos = Vector3(-0.14 + 0.22 * snap, -0.29 + 0.04 * bump, -0.36)
				l_rot = Vector3(-8.0, -52.0 * snap, -22.0)
				if _right_fingers_box:
					_right_fingers_box.rotation_degrees.x = -95.0
					_right_fingers_box.position = Vector3(0.0, -0.020, -0.072)
			SanLutoEmoteSystem.EmoteId.TWERK_MACABRE:
				show_left = true
				show_right = true
				var bounce := sin(t_e * 48.0)
				l_pos = Vector3(-0.17, -0.29 + 0.02 * bounce, -0.38)
				l_rot = Vector3(-24.0, -18.0, -28.0)
				r_pos = Vector3(0.17, -0.29 - 0.02 * bounce, -0.38)
				r_rot = Vector3(-24.0, 18.0, 28.0)
			SanLutoEmoteSystem.EmoteId.POULE_POSSEDEE:
				show_left = true
				show_right = true
				var flap := sin(t_e * 42.0)
				l_pos = Vector3(-0.26, -0.22 + 0.08 * flap, -0.30)
				l_rot = Vector3(-12.0, -68.0, -34.0 + 26.0 * flap)
				r_pos = Vector3(0.26, -0.22 - 0.08 * flap, -0.30)
				r_rot = Vector3(-12.0, 68.0, 34.0 - 26.0 * flap)
			SanLutoEmoteSystem.EmoteId.PIED_DE_NEZ:
				show_left = true
				show_right = false
				var wag := sin(t_e * 22.0)
				l_pos = Vector3(-0.04, -0.10 + 0.015 * wag, -0.26)
				l_rot = Vector3(68.0 + 12.0 * wag, -78.0, 24.0)
			SanLutoEmoteSystem.EmoteId.FAUSSE_AGONIE:
				show_left = true
				show_right = true
				if t_e < 0.72:
					var k := smoothstep(0.0, 0.72, t_e)
					l_pos = Vector3(-0.16, -0.22, -0.36).lerp(Vector3(-0.08, 0.08, -0.22), k)
					l_rot = Vector3(36.0 * k, -42.0 * k, -52.0 * k)
					r_pos = Vector3(0.16, -0.24, -0.36).lerp(Vector3(0.05, -0.22, -0.28), k)
					r_rot = Vector3(-18.0 * k, 46.0 * k, 32.0 * k)
				elif t_e < 2.35:
					l_pos = Vector3(-0.22, -0.28, -0.38)
					l_rot = Vector3(-18.0, -24.0, -36.0)
					r_pos = Vector3(0.22, -0.28, -0.38)
					r_rot = Vector3(-18.0, 24.0, 36.0)
				else:
					var u2 := smoothstep(2.35, _active_emote_dur, t_e)
					l_pos = Vector3(-0.18, -0.32 + 0.10 * sin(u2 * PI), -0.40)
					r_pos = Vector3(0.18, -0.32 + 0.10 * sin(u2 * PI), -0.40)
			SanLutoEmoteSystem.EmoteId.DANSE_LOMBRIC:
				show_left = true
				show_right = true
				var w1 := sin(t_e * 8.5)
				var w2 := cos(t_e * 11.0)
				l_pos = Vector3(-0.19 + 0.06 * w1, -0.02 + 0.10 * w2, -0.38)
				l_rot = Vector3(64.0, -20.0 * w1, -42.0 + 28.0 * w2)
				r_pos = Vector3(0.19 + 0.06 * w1, -0.02 - 0.10 * w2, -0.38)
				r_rot = Vector3(64.0, 20.0 * w1, 42.0 + 28.0 * w2)
			SanLutoEmoteSystem.EmoteId.CRACHAT_MEPRIS:
				show_left = true
				show_right = true
				if t_e < 0.72:
					l_pos = Vector3(-0.24, -0.42, -0.34)
					r_pos = Vector3(0.24, -0.42, -0.34)
				else:
					var brush := sin((t_e - 0.72) * 26.0)
					l_pos = Vector3(-0.08 + 0.03 * brush, -0.21, -0.40 + 0.05 * brush)
					l_rot = Vector3(8.0, -38.0, -54.0)
					r_pos = Vector3(0.08 - 0.03 * brush, -0.21, -0.40 - 0.05 * brush)
					r_rot = Vector3(8.0, 38.0, 54.0)

	_left_arm.visible = show_left
	_right_arm.visible = show_right
	fps_item_mount.visible = show_item

	_left_arm.position = l_pos + sway_v + hidden_offset
	_left_arm.rotation_degrees = l_rot
	_right_arm.position = r_pos + sway_v + hidden_offset
	_right_arm.rotation_degrees = r_rot
	fps_item_mount.position = item_pos + sway_v + hidden_offset
	fps_item_mount.rotation_degrees = item_rot

	# Relier continûment chaque manche depuis l'ancre d'épaule hors-champ jusqu'au poignet (zéro bras flottant en gifle !)
	if _left_sleeve_mesh:
		_left_sleeve_mesh.visible = show_left
		if show_left:
			var l_shoulder := Vector3(-0.36, -0.38, 0.14) + hidden_offset
			var l_wrist := _left_arm.position + _left_arm.transform.basis * Vector3(0.0, 0.0, 0.025)
			_orient_sleeve_between(_left_sleeve_mesh, l_shoulder, l_wrist)
	if _right_sleeve_mesh:
		_right_sleeve_mesh.visible = show_right
		if show_right:
			var r_shoulder := Vector3(0.36, -0.38, 0.14) + hidden_offset
			var r_wrist := _right_arm.position + _right_arm.transform.basis * Vector3(0.0, 0.0, 0.025)
			_orient_sleeve_between(_right_sleeve_mesh, r_shoulder, r_wrist)

# === CONTRÔLE DES BRAS 3ÈME PERSONNE SUR SKELETON3D (appelé depuis mixer_applied) ===

static func apply_third_person_arm_poses(
	skel: Skeleton3D,
	hold_style: HoldStyle,
	slap_timer: float,
	hold_blend: float,
	two_hand_socket: Node3D
) -> void:
	if not skel:
		return
	var r_sh := skel.find_bone("RightShoulder")
	var r_arm := skel.find_bone("RightArm")
	var r_fore := skel.find_bone("RightForeArm")
	var r_hand := skel.find_bone("RightHand")
	var l_sh := skel.find_bone("LeftShoulder")
	var l_arm := skel.find_bone("LeftArm")
	var l_fore := skel.find_bone("LeftForeArm")
	var l_hand := skel.find_bone("LeftHand")
	var spine2 := skel.find_bone("Spine2")

	# 1. Pose de port d'objet (1 main ou 2 mains)
	if hold_blend > 0.01 and hold_style != HoldStyle.NONE:
		var use_both := hold_style in [HoldStyle.TWO_HAND_OFFERING, HoldStyle.TWO_HAND_PROP, HoldStyle.NOTEBOOK]
		var arm_q_r: Quaternion
		var fore_q_r: Quaternion
		var hand_q_r: Quaternion

		if hold_style == HoldStyle.REVOLVER:
			# Bras droit tendu vers l'avant (+Z dans .glb) pour viser avec le revolver
			arm_q_r = Quaternion.from_euler(Vector3(deg_to_rad(4.0), deg_to_rad(82.0), deg_to_rad(6.0)))
			fore_q_r = Quaternion.from_euler(Vector3(deg_to_rad(2.0), deg_to_rad(10.0), deg_to_rad(2.0)))
			hand_q_r = Quaternion.from_euler(Vector3(0.0, 0.0, 0.0))
		elif use_both:
			# Deux bras bien avancés devant le buste pour tenir pots, plateaux et carnet sans toucher la veste
			arm_q_r = Quaternion.from_euler(Vector3(deg_to_rad(12.0), deg_to_rad(62.0), deg_to_rad(32.0)))
			fore_q_r = Quaternion.from_euler(Vector3(deg_to_rad(16.0), deg_to_rad(56.0), deg_to_rad(10.0)))
			hand_q_r = Quaternion.from_euler(Vector3(deg_to_rad(-16.0), deg_to_rad(10.0), deg_to_rad(6.0)))
		else:
			# Objet à 1 main brandi devant l'épaule/poitrine (médaillon, encensoir, fiole, totem)
			arm_q_r = Quaternion.from_euler(Vector3(deg_to_rad(-14.0), deg_to_rad(72.0), deg_to_rad(18.0)))
			fore_q_r = Quaternion.from_euler(Vector3(deg_to_rad(14.0), deg_to_rad(74.0), deg_to_rad(18.0)))
			hand_q_r = Quaternion.from_euler(Vector3(deg_to_rad(-10.0), deg_to_rad(4.0), deg_to_rad(4.0)))

		_slerp_bone(skel, r_arm, arm_q_r, hold_blend)
		_slerp_bone(skel, r_fore, fore_q_r, hold_blend)
		_slerp_bone(skel, r_hand, hand_q_r, hold_blend)
		if r_sh != -1:
			_slerp_bone(skel, r_sh, Quaternion.from_euler(Vector3(0.0, deg_to_rad(10.0), 0.0)), hold_blend)

		if use_both:
			var arm_q_l := Quaternion.from_euler(Vector3(deg_to_rad(12.0), deg_to_rad(-62.0), deg_to_rad(-32.0)))
			var fore_q_l := Quaternion.from_euler(Vector3(deg_to_rad(16.0), deg_to_rad(-56.0), deg_to_rad(-10.0)))
			var hand_q_l := Quaternion.from_euler(Vector3(deg_to_rad(-16.0), deg_to_rad(-10.0), deg_to_rad(-6.0)))
			_slerp_bone(skel, l_arm, arm_q_l, hold_blend)
			_slerp_bone(skel, l_fore, fore_q_l, hold_blend)
			_slerp_bone(skel, l_hand, hand_q_l, hold_blend)
			if l_sh != -1:
				_slerp_bone(skel, l_sh, Quaternion.from_euler(Vector3(0.0, deg_to_rad(-10.0), 0.0)), hold_blend)

	# 2. Surcouche animation de Gifle Donnée en 3ème personne
	if slap_timer >= 0.0 and slap_timer < SLAP_GIVE_DURATION:
		var t := clampf(slap_timer / SLAP_GIVE_DURATION, 0.0, 1.0)
		var weight := sin(minf(t * 4.5, 1.0) * PI * 0.5) if t < 0.72 else clampf((1.0 - t) / 0.28, 0.0, 1.0)
		var arm_q := Quaternion.IDENTITY
		var fore_q := Quaternion.IDENTITY
		var spine_yaw := 0.0
		if t < 0.26:
			var u := ease(t / 0.26, 0.6)
			arm_q = Quaternion.from_euler(Vector3(0.0, deg_to_rad(-34.0 * u), deg_to_rad(8.0)))
			fore_q = Quaternion.from_euler(Vector3(0.0, deg_to_rad(28.0), 0.0))
			spine_yaw = deg_to_rad(-24.0 * u)
		elif t < 0.56:
			var u := ease((t - 0.26) / 0.30, 0.4)
			arm_q = Quaternion.from_euler(Vector3(0.0, deg_to_rad(lerpf(-34.0, 108.0, u)), deg_to_rad(lerpf(8.0, -4.0, u))))
			fore_q = Quaternion.from_euler(Vector3(0.0, deg_to_rad(lerpf(28.0, 12.0, u)), 0.0))
			spine_yaw = deg_to_rad(lerpf(-24.0, 32.0, u))
		else:
			var u := ease((t - 0.56) / 0.44, 0.5)
			arm_q = Quaternion.from_euler(Vector3(0.0, deg_to_rad(lerpf(108.0, 10.0, u)), deg_to_rad(lerpf(-4.0, 48.0, u))))
			fore_q = Quaternion.from_euler(Vector3(0.0, deg_to_rad(lerpf(12.0, 35.0, u)), 0.0))
			spine_yaw = deg_to_rad(lerpf(32.0, 0.0, u))

		_slerp_bone(skel, r_arm, arm_q, weight)
		_slerp_bone(skel, r_fore, fore_q, weight)
		if spine2 != -1:
			_slerp_bone(skel, spine2, Quaternion.from_euler(Vector3(deg_to_rad(10.0), spine_yaw, 0.0)), weight * 0.85)

	# 3. Positionner exactement TwoHandCarrySocket entre les deux paumes si deux mains utilisées
	if two_hand_socket and is_instance_valid(two_hand_socket) and r_hand != -1 and l_hand != -1:
		var gp_r := skel.get_bone_global_pose(r_hand).origin
		var gp_l := skel.get_bone_global_pose(l_hand).origin
		two_hand_socket.position = (gp_r + gp_l) * 0.5 + Vector3(0.0, 0.035, 0.055)

static func _slerp_bone(skel: Skeleton3D, bone_idx: int, target_q: Quaternion, blend: float) -> void:
	if bone_idx == -1 or blend <= 0.001:
		return
	var cur_q := skel.get_bone_pose_rotation(bone_idx)
	skel.set_bone_pose_rotation(bone_idx, cur_q.slerp(target_q, clampf(blend, 0.0, 1.0)))
