class_name SanLutoChurchLobby
extends Node3D

# Espace clos 3D du Salon d'attente : Parroquia Colonial de San Luto.
# Architecture mexicaine riche : retable & grande croix murale face à l'allée centrale,
# 8 fenêtres hautes à vitraux + 2 rosaces, 5 chapelles-alcôves voûtées, lustres & bénitiers.

const KIT_DIR := "res://assets/kit-dia-de-muertos/"
const NAVE_WIDTH := 14.4
const NAVE_LENGTH := 22.0
const NAVE_HEIGHT := 8.6

var spawn_markers: Array[Marker3D] = []

var _mat_lime: Material
var _mat_cantera: Material
var _mat_cantera_dark: Material
var _mat_barro: Material
var _mat_timber: Material
var _mat_tezontle_recess: Material
var _mat_cobalt_recess: Material
var _mat_ochre_recess: Material
var _vitral_shader: Shader
var _beam_shader: Shader

func _ready() -> void:
	add_to_group("church_lobby")
	_init_architectural_materials()
	_build_enclosed_nave()
	_build_church_props()
	_build_spawn_points()

func get_spawn_transform(index: int) -> Transform3D:
	if spawn_markers.is_empty():
		return global_transform.translated(Vector3(0, 0.3, 4.0))
	var m := spawn_markers[posmod(index, spawn_markers.size())]
	return m.global_transform

func _load_kit(part: String) -> PackedScene:
	return load(KIT_DIR + part + ".glb") as PackedScene

func _init_architectural_materials() -> void:
	var stucco_shader := load("res://shaders/colonial_stucco.gdshader") as Shader
	_vitral_shader = load("res://shaders/stained_glass_vitral.gdshader") as Shader

	if stucco_shader:
		var sm := ShaderMaterial.new()
		sm.shader = stucco_shader
		sm.set_shader_parameter("use_vertex_color", false)
		sm.set_shader_parameter("fallback_stucco", Color(0.90, 0.85, 0.76))
		sm.set_shader_parameter("plaster_grain_strength", 0.042)
		sm.set_shader_parameter("base_dirt_strength", 0.24)
		sm.set_shader_parameter("base_dirt_height", 0.72)
		sm.set_shader_parameter("floor_y_offset", 0.0)
		_mat_lime = sm
	else:
		var std := StandardMaterial3D.new()
		std.albedo_color = Color(0.90, 0.85, 0.76)
		std.roughness = 0.9
		_mat_lime = std

	_mat_cantera = SanLutoMaterialLibrary.make_architectural_material(
		3, Color(0.49, 0.43, 0.37), Color(0.35, 0.30, 0.26), Vector2(3.2, 2.2), 0.25
	)
	_mat_cantera_dark = SanLutoMaterialLibrary.make_architectural_material(
		3, Color(0.36, 0.30, 0.26), Color(0.22, 0.17, 0.15), Vector2(2.2, 1.4), 0.85
	)
	_mat_barro = SanLutoMaterialLibrary.make_architectural_material(
		0, Color(0.55, 0.28, 0.18), Color(0.42, 0.30, 0.23), Vector2(4.0, 6.0), 0.25
	)
	_mat_timber = SanLutoMaterialLibrary.make_architectural_material(
		1, Color(0.30, 0.17, 0.09), Color(0.16, 0.09, 0.04), Vector2(3.0, 2.0), 0.25
	)
	_mat_tezontle_recess = SanLutoMaterialLibrary.make_architectural_material(
		2, Color(0.48, 0.16, 0.15), Color(0.30, 0.10, 0.10), Vector2(2.4, 2.4), 0.45
	)
	_mat_cobalt_recess = SanLutoMaterialLibrary.make_architectural_material(
		2, Color(0.15, 0.25, 0.44), Color(0.10, 0.16, 0.30), Vector2(2.4, 2.4), 0.45
	)
	_mat_ochre_recess = SanLutoMaterialLibrary.make_architectural_material(
		2, Color(0.66, 0.40, 0.16), Color(0.44, 0.25, 0.10), Vector2(2.4, 2.4), 0.45
	)

func _place_prop(part: String, pos: Vector3, yaw_deg: float = 0.0, scale_v: float = 1.0, collider_size: Vector3 = Vector3.ZERO) -> Node3D:
	var ps := _load_kit(part)
	if not ps:
		return null
	var inst := ps.instantiate() as Node3D
	add_child(inst)
	inst.position = pos
	inst.rotation_degrees.y = yaw_deg
	if scale_v != 1.0:
		inst.scale = Vector3.ONE * scale_v
	SanLutoMaterialLibrary.apply_kit_materials(inst)

	var ap := inst.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if ap:
		if ap.has_animation("tick"):
			var anim := ap.get_animation("tick")
			if anim:
				anim.loop_mode = Animation.LOOP_LINEAR
			ap.play("tick")
		elif ap.has_animation("Idle"):
			var anim2 := ap.get_animation("Idle")
			if anim2:
				anim2.loop_mode = Animation.LOOP_LINEAR
			ap.play("Idle")
	if collider_size != Vector3.ZERO:
		var sb := StaticBody3D.new()
		sb.collision_layer = 1
		sb.collision_mask = 0
		var cs := CollisionShape3D.new()
		var bx := BoxShape3D.new()
		bx.size = collider_size
		cs.shape = bx
		cs.position = Vector3(0, collider_size.y * 0.5, 0)
		sb.add_child(cs)
		inst.add_child(sb)
	return inst

func _add_box_block(parent: Node, pos: Vector3, sz: Vector3, mat: Material, with_collision: bool = false, node_name: String = "") -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	if not node_name.is_empty():
		mi.name = node_name
	var bx := BoxMesh.new()
	bx.size = sz
	mi.mesh = bx
	mi.position = pos
	mi.material_override = mat
	parent.add_child(mi)

	if with_collision:
		var sb := StaticBody3D.new()
		sb.collision_layer = 1
		sb.collision_mask = 0
		var cs := CollisionShape3D.new()
		var col_bx := BoxShape3D.new()
		col_bx.size = sz
		cs.shape = col_bx
		sb.add_child(cs)
		mi.add_child(sb)
	return mi

func _build_enclosed_nave() -> void:
	# 1. Sol étendu couvrant la nef ET le fond des alcôves latérales / chœur (zéro z-fighting)
	_add_box_block(self, Vector3(0.0, -0.20, -0.2), Vector3(NAVE_WIDTH + 4.2, 0.40, NAVE_LENGTH + 2.8), _mat_barro, true, "ChurchFloor")

	# 2. Plafond sombre en charpente coloniale + solives longitudinales (vigas)
	_add_box_block(self, Vector3(0.0, NAVE_HEIGHT, 0.0), Vector3(NAVE_WIDTH + 3.8, 0.50, NAVE_LENGTH + 2.4), _mat_timber, true, "ChurchCeiling")
	for joist_x in [-5.4, -3.6, -1.8, 1.8, 3.6, 5.4]:
		_add_box_block(self, Vector3(joist_x, NAVE_HEIGHT - 0.30, 0.0), Vector3(0.14, 0.18, NAVE_LENGTH - 0.6), _mat_timber, false)

	# 3. Murs latéraux Est/Ouest découpés en vraies travées (alcôves basses + fenêtres hautes ébrasées)
	var wall_bay_cfg := [
		{"z0": -10.8, "z1": -5.8, "alcove_l": false, "alcove_r": false, "win": true,  "motif": 0},
		{"z0": -5.8,  "z1": -1.2, "alcove_l": true,  "alcove_r": true,  "win": true,  "motif": 1},
		{"z0": -1.2,  "z1": 3.4,  "alcove_l": true,  "alcove_r": true,  "win": true,  "motif": 2},
		{"z0": 3.4,   "z1": 8.0,  "alcove_l": true,  "alcove_r": false, "win": true,  "motif": 0},
		{"z0": 8.0,   "z1": 10.8, "alcove_l": false, "alcove_r": false, "win": false, "motif": 1}
	]
	var chapel_idx := 0
	for side in [-1.0, 1.0]:
		# Enveloppe extérieure fermée derrière les alcôves & baies (sécurité anti-vide)
		_add_box_block(self, Vector3(side * (NAVE_WIDTH * 0.5 + 1.45), NAVE_HEIGHT * 0.5, 0.0), Vector3(0.45, NAVE_HEIGHT, NAVE_LENGTH + 1.2), _mat_lime, true)
		# Corniche longitudinale en pierre cantera séparant registre bas et fenêtres hautes
		_add_box_block(self, Vector3(side * (NAVE_WIDTH * 0.5 - 0.08), 4.30, 0.0), Vector3(0.24, 0.24, NAVE_LENGTH), _mat_cantera, false)
		# Plinthe basse continue en pierre cantera
		_add_box_block(self, Vector3(side * (NAVE_WIDTH * 0.5 - 0.04), 0.14, 0.0), Vector3(0.12, 0.28, NAVE_LENGTH), _mat_cantera_dark, false)

		for bay in wall_bay_cfg:
			var has_alc := bool(bay["alcove_l"]) if side < 0.0 else bool(bay["alcove_r"])
			_build_bay_wall_structure(side, float(bay["z0"]), float(bay["z1"]), has_alc, bool(bay["win"]), int(bay["motif"]), chapel_idx)
			if has_alc:
				chapel_idx += 1

	# 4. Alcôve acoustique du Chantre au Sud-Est (x = +4.95, z = 6.4, Layer 1 intacte pour [Clic Droit] & test d'occlusion !)
	_build_chantre_acoustic_alcove()

	# 5. Mur Nord du Chœur : Estrade Presbiterio + Retable + GRANDE CROIX MEXICAINE + Rosace Haute
	_build_sanctuary_retablo_and_cross()

	# 6. Mur Sud d'Entrée : Grand Portail en cèdre + Bénitiers + Rosace Sud à vitrail
	_build_south_entrance_wall()

	# 7. Arcs doubleaux en pierre cantera & poutres transversales (vigas)
	for z_beam in [-9.8, -5.8, -1.2, 3.4, 8.0]:
		_build_transverse_arch_and_beam(z_beam)

	# 8. Éclairage chaleureux en clair-obscur + 2 grands lustres suspendus
	_build_sanctuary_lighting()
	_build_wrought_iron_chandelier(Vector3(0.0, 5.45, -1.2))
	_build_wrought_iron_chandelier(Vector3(0.0, 5.45, 3.4))

func _build_bay_wall_structure(side: float, z0: float, z1: float, has_alcove: bool, has_window: bool, motif: int, chapel_idx: int) -> void:
	var half_w := NAVE_WIDTH * 0.5 # 7.20
	var z_mid := (z0 + z1) * 0.5
	var bay_len := z1 - z0

	# --- REGISTRE BAS (y = 0.0..4.18) ---
	if has_alcove:
		var alc_w := 2.66
		var alc_h := 3.55
		var alc_depth := 1.15
		var pier_len := (bay_len - alc_w) * 0.5
		var x_recess_center := side * (half_w + alc_depth * 0.5)

		if pier_len > 0.05:
			_add_box_block(self, Vector3(side * (half_w + 0.30), 2.09, z0 + pier_len * 0.5), Vector3(0.60, 4.18, pier_len), _mat_lime, true)
			_add_box_block(self, Vector3(side * (half_w + 0.30), 2.09, z1 - pier_len * 0.5), Vector3(0.60, 4.18, pier_len), _mat_lime, true)
		_add_box_block(self, Vector3(side * (half_w + 0.30), alc_h + 0.315, z_mid), Vector3(0.60, 0.63, alc_w), _mat_lime, true)

		# Caisson intérieur creusé de l'alcôve (parois latérales, plafond, fond peint)
		var back_mat := [_mat_tezontle_recess, _mat_cobalt_recess, _mat_ochre_recess][chapel_idx % 3] as Material
		_add_box_block(self, Vector3(side * (half_w + alc_depth + 0.06), alc_h * 0.5, z_mid), Vector3(0.14, alc_h + 0.1, alc_w + 0.2), back_mat, true)
		_add_box_block(self, Vector3(x_recess_center, alc_h * 0.5, z_mid - alc_w * 0.5 - 0.06), Vector3(alc_depth, alc_h, 0.14), _mat_cantera, true)
		_add_box_block(self, Vector3(x_recess_center, alc_h * 0.5, z_mid + alc_w * 0.5 + 0.06), Vector3(alc_depth, alc_h, 0.14), _mat_cantera, true)
		_add_box_block(self, Vector3(x_recess_center, alc_h + 0.06, z_mid), Vector3(alc_depth, 0.14, alc_w), _mat_timber, false)

		# Encadrement voûté en pierre cantera sur l'ouverture (arc parfaitement jointif sans fente haute)
		var face_x := side * (half_w - 0.06)
		var arch_spring_y := 2.22
		_add_box_block(self, Vector3(face_x, arch_spring_y * 0.5, z_mid - alc_w * 0.5 - 0.10), Vector3(0.24, arch_spring_y, 0.22), _mat_cantera, false)
		_add_box_block(self, Vector3(face_x, arch_spring_y * 0.5, z_mid + alc_w * 0.5 + 0.10), Vector3(0.24, arch_spring_y, 0.22), _mat_cantera, false)
		_build_arch_ring_yz(Vector3(face_x, arch_spring_y, z_mid), alc_w * 0.5 + 0.06, 0.24, 0.26, 8, _mat_cantera)

		_build_side_alcove_interior(side, z_mid, half_w + alc_depth * 0.58, chapel_idx)
	else:
		_add_box_block(self, Vector3(side * (half_w + 0.30), 2.09, z_mid), Vector3(0.60, 4.18, bay_len), _mat_lime, true)

	# --- REGISTRE HAUT : FENÊTRES HAUTES À VITRAUX (y = 4.42..8.35) ---
	if has_window:
		var win_w := 1.66
		var win_y_bot := 4.92
		var win_y_top := 7.45
		var win_h := win_y_top - win_y_bot
		var win_y_mid := (win_y_bot + win_y_top) * 0.5
		var side_len := (bay_len - win_w) * 0.5

		if side_len > 0.05:
			_add_box_block(self, Vector3(side * (half_w + 0.36), 6.38, z0 + side_len * 0.5), Vector3(0.72, 3.94, side_len), _mat_lime, true)
			_add_box_block(self, Vector3(side * (half_w + 0.36), 6.38, z1 - side_len * 0.5), Vector3(0.72, 3.94, side_len), _mat_lime, true)
		_add_box_block(self, Vector3(side * (half_w + 0.36), 4.67, z_mid), Vector3(0.72, 0.50, win_w), _mat_lime, true)
		_add_box_block(self, Vector3(side * (half_w + 0.36), 7.92, z_mid), Vector3(0.72, 0.90, win_w), _mat_lime, true)

		# Ébrasement intérieur profond en pierre cantera + appui de fenêtre
		_add_box_block(self, Vector3(side * (half_w + 0.32), win_y_bot - 0.05, z_mid), Vector3(0.84, 0.14, win_w + 0.24), _mat_cantera, false)
		_add_box_block(self, Vector3(side * (half_w + 0.32), win_y_top + 0.06, z_mid), Vector3(0.80, 0.16, win_w + 0.20), _mat_cantera, false)
		_add_box_block(self, Vector3(side * (half_w + 0.32), win_y_mid, z_mid - win_w * 0.5 - 0.07), Vector3(0.78, win_h, 0.14), _mat_cantera, false)
		_add_box_block(self, Vector3(side * (half_w + 0.32), win_y_mid, z_mid + win_w * 0.5 + 0.07), Vector3(0.78, win_h, 0.14), _mat_cantera, false)
		_build_arch_ring_yz(Vector3(side * (half_w - 0.02), win_y_top - 0.35, z_mid), win_w * 0.5 + 0.05, 0.16, 0.18, 6, _mat_cantera)

		_build_clerestory_window(side, z_mid, win_y_mid, win_w, win_h, half_w + 0.66, motif)
	else:
		_add_box_block(self, Vector3(side * (half_w + 0.36), 6.38, z_mid), Vector3(0.72, 3.94, bay_len), _mat_lime, true)

func _build_side_alcove_interior(side: float, z_mid: float, _x_inside: float, chapel_idx: int) -> void:
	var dir_to_nave := -90.0 if side > 0.0 else 90.0
	var x_ledge := side * (NAVE_WIDTH * 0.5 + 0.68)
	var x_back := side * (NAVE_WIDTH * 0.5 + 1.12)

	# Autel secondaire en pierre cantera dans la chapelle-alcôve
	_add_box_block(self, Vector3(x_ledge, 0.44, z_mid), Vector3(0.86, 0.88, 1.85), _mat_cantera_dark, true)
	_add_box_block(self, Vector3(x_ledge - side * 0.04, 0.90, z_mid), Vector3(0.96, 0.08, 1.98), _mat_cantera, true)

	# Croix murale sculptée en laiton patiné sur le mur peint de l'alcôve (sans bloc blanc encombrant)
	var brass := SanLutoLowPolyCraft.get_antique_brass_mat()
	_add_box_block(self, Vector3(x_back - side * 0.03, 2.38, z_mid), Vector3(0.05, 0.86, 0.10), brass, false)
	_add_box_block(self, Vector3(x_back - side * 0.03, 2.54, z_mid), Vector3(0.05, 0.09, 0.56), brass, false)

	match chapel_idx % 3:
		0:
			_place_prop("capilla-shrine", Vector3(x_ledge, 0.94, z_mid), dir_to_nave, 0.72)
			_place_prop("veladora-votives", Vector3(x_ledge - side * 0.22, 0.94, z_mid - 0.58), dir_to_nave, 1.0)
			_place_prop("cempasuchil-pot", Vector3(x_ledge - side * 0.20, 0.94, z_mid + 0.62), dir_to_nave, 0.75)
		1:
			_place_prop("ofrenda-portrait-frame", Vector3(x_ledge + side * 0.08, 0.94, z_mid), dir_to_nave, 1.05)
			_place_prop("brass-candelabra", Vector3(x_ledge - side * 0.18, 0.94, z_mid - 0.56), dir_to_nave, 0.85)
			_place_prop("veladora-votives", Vector3(x_ledge - side * 0.20, 0.94, z_mid + 0.54), dir_to_nave, 1.0)
		_:
			_place_prop("altar-figurine", Vector3(x_ledge + side * 0.04, 0.94, z_mid), dir_to_nave, 1.25)
			_place_prop("offerings-tray", Vector3(x_ledge - side * 0.16, 0.94, z_mid - 0.52), dir_to_nave, 0.82)
			_place_prop("veladora-votives", Vector3(x_ledge - side * 0.20, 0.94, z_mid + 0.56), dir_to_nave, 1.0)

	# Lumière votive douce dans l'alcôve (zéro ombre coûteuse)
	var alc_light := CandleLightFlicker.new()
	alc_light.position = Vector3(x_ledge - side * 0.26, 2.25, z_mid)
	alc_light.light_color = Color(1.0, 0.68, 0.28)
	alc_light.base_energy = 1.05
	alc_light.flicker_amplitude = 0.14
	alc_light.omni_range = 4.6
	alc_light.omni_attenuation = 1.55
	alc_light.shadow_enabled = false
	add_child(alc_light)

func _build_clerestory_window(side: float, z_mid: float, y_mid: float, win_w: float, win_h: float, x_glass: float, motif: int) -> void:
	var glass := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(win_w - 0.06, win_h - 0.08)
	glass.mesh = pm
	glass.position = Vector3(side * x_glass, y_mid, z_mid)
	glass.rotation_degrees = Vector3(90.0, 0.0, 90.0 if side < 0.0 else -90.0)

	var vmat := ShaderMaterial.new()
	vmat.shader = _vitral_shader
	vmat.set_shader_parameter("motif_id", motif)
	var palettes := [
		[Color(0.98, 0.62, 0.16), Color(0.16, 0.44, 0.88), Color(0.78, 0.18, 0.26)],
		[Color(1.0, 0.72, 0.18), Color(0.68, 0.18, 0.30), Color(0.18, 0.56, 0.50)],
		[Color(0.94, 0.80, 0.36), Color(0.14, 0.36, 0.78), Color(0.46, 0.20, 0.64)]
	]
	var pal: Array = palettes[motif % palettes.size()]
	vmat.set_shader_parameter("tint_primary", pal[0])
	vmat.set_shader_parameter("tint_secondary", pal[1])
	vmat.set_shader_parameter("tint_accent", pal[2])
	vmat.set_shader_parameter("glow_strength", 1.85)
	glass.material_override = vmat
	glass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(glass)

	# Barlotière horizontale & meneau en fer forgé devant le vitrail
	var iron := SanLutoLowPolyCraft.get_wrought_iron_mat()
	_add_box_block(self, Vector3(side * (x_glass - 0.04), y_mid, z_mid), Vector3(0.03, 0.045, win_w - 0.08), iron, false)
	_add_box_block(self, Vector3(side * (x_glass - 0.04), y_mid, z_mid), Vector3(0.03, win_h - 0.10, 0.045), iron, false)

	# Faisceau lumineux doux sans bords nets pénétrant dans la pénombre de la nef
	if not _beam_shader:
		_beam_shader = Shader.new()
		_beam_shader.code = """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled;
uniform vec4 beam_color : source_color = vec4(1.0, 0.72, 0.32, 0.08);
void fragment() {
	float v_fade = smoothstep(0.0, 0.18, UV.y) * pow(clamp(1.0 - UV.y, 0.0, 1.0), 1.65);
	float fres = pow(abs(dot(normalize(NORMAL), normalize(VIEW))), 1.85);
	ALBEDO = beam_color.rgb;
	ALPHA = beam_color.a * v_fade * fres;
}
"""
	var shaft := MeshInstance3D.new()
	var beam_cyl := CylinderMesh.new()
	beam_cyl.radial_segments = 12
	beam_cyl.rings = 1
	beam_cyl.cap_top = false
	beam_cyl.cap_bottom = false
	beam_cyl.top_radius = 0.56
	beam_cyl.bottom_radius = 1.45
	beam_cyl.height = 4.6
	shaft.mesh = beam_cyl
	shaft.position = Vector3(side * (NAVE_WIDTH * 0.5 - 1.45), y_mid - 1.35, z_mid)
	shaft.rotation_degrees = Vector3(0.0, 0.0, side * 36.0)
	var bmat := ShaderMaterial.new()
	bmat.shader = _beam_shader
	var col_p: Color = pal[0] as Color
	bmat.set_shader_parameter("beam_color", Color(col_p.r, col_p.g, col_p.b, 0.11))
	shaft.material_override = bmat
	shaft.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(shaft)

	# Lumière colorée douce sur l'ébrasement de pierre
	var win_l := OmniLight3D.new()
	win_l.position = Vector3(side * (NAVE_WIDTH * 0.5 - 0.25), y_mid - 0.15, z_mid)
	win_l.light_color = (pal[0] as Color).lerp(Color(1.0, 0.88, 0.72), 0.35)
	win_l.light_energy = 0.65
	win_l.omni_range = 4.2
	win_l.omni_attenuation = 1.6
	win_l.shadow_enabled = false
	add_child(win_l)

func _build_chantre_acoustic_alcove() -> void:
	# Cloison acoustique préservée sur Layer 1 pour l'écoute aux parois [Clic Droit]
	_add_box_block(self, Vector3(4.95, 1.60, 6.40), Vector3(0.38, 3.20, 3.20), _mat_cantera, true, "AlcoveDividerWall")
	_add_box_block(self, Vector3(4.95, 3.26, 6.40), Vector3(0.48, 0.12, 3.36), _mat_timber, false)

	var iron := SanLutoLowPolyCraft.get_wrought_iron_mat()
	for iz in [4.95, 5.45, 5.95, 6.45, 6.95, 7.45, 7.85]:
		_add_box_block(self, Vector3(4.95, 3.68, iz), Vector3(0.035, 0.76, 0.035), iron, false)
	_add_box_block(self, Vector3(4.95, 4.06, 6.40), Vector3(0.06, 0.06, 3.15), iron, false)

	_place_prop("veladora-votives", Vector3(6.62, 0.05, 5.15), -90.0, 1.05)
	_place_prop("cempasuchil-pot", Vector3(6.62, 0.05, 7.65), -90.0, 0.90)
	var ch_candle := CandleLightFlicker.new()
	ch_candle.position = Vector3(6.05, 2.20, 6.40)
	ch_candle.light_color = Color(1.0, 0.70, 0.30)
	ch_candle.base_energy = 1.15
	ch_candle.flicker_amplitude = 0.14
	ch_candle.omni_range = 4.6
	ch_candle.shadow_enabled = false
	add_child(ch_candle)

func _build_sanctuary_retablo_and_cross() -> void:
	# 1. Estrade surélevée du Presbiterio (z = -10.90..-6.45, top y = 0.18) + marche d'accès sans accroc
	_add_box_block(self, Vector3(0.0, 0.09, -8.70), Vector3(11.4, 0.18, 4.50), _mat_cantera_dark, true, "PresbiterioDais")
	_add_box_block(self, Vector3(0.0, 0.045, -6.30), Vector3(11.4, 0.09, 0.42), _mat_cantera, true, "PresbiterioStep")

	var north_z := -NAVE_LENGTH * 0.5 # -11.0
	# Enveloppe Nord pleine derrière le renfoncement du retable
	_add_box_block(self, Vector3(0.0, NAVE_HEIGHT * 0.5, north_z - 0.85), Vector3(NAVE_WIDTH + 1.6, NAVE_HEIGHT, 0.45), _mat_tezontle_recess, true)

	# Panneaux latéraux du mur Nord (gauche & droite du grand retable central)
	_add_box_block(self, Vector3(-4.85, NAVE_HEIGHT * 0.5, north_z - 0.18), Vector3(4.80, NAVE_HEIGHT, 0.55), _mat_lime, true)
	_add_box_block(self, Vector3(4.85, NAVE_HEIGHT * 0.5, north_z - 0.18), Vector3(4.80, NAVE_HEIGHT, 0.55), _mat_lime, true)
	# Tympan supérieur au-dessus de l'arche du retable
	_add_box_block(self, Vector3(0.0, 7.55, north_z - 0.22), Vector3(5.00, 2.20, 0.65), _mat_lime, true)
	# Parois latérales du renfoncement central du retable
	_add_box_block(self, Vector3(-2.45, 3.35, north_z - 0.35), Vector3(0.32, 6.60, 0.90), _mat_cantera, true)
	_add_box_block(self, Vector3(2.45, 3.35, north_z - 0.35), Vector3(0.32, 6.60, 0.90), _mat_cantera, true)

	# Colonnes / pilastres doubles dorés & pierre encadrant la croix dans l'axe de l'allée centrale
	var brass := SanLutoLowPolyCraft.get_antique_brass_mat()
	for px in [-2.35, -1.85, 1.85, 2.35]:
		_add_box_block(self, Vector3(px, 3.45, north_z + 0.18), Vector3(0.34, 6.55, 0.34), _mat_cantera, true)
		_add_box_block(self, Vector3(px, 0.42, north_z + 0.18), Vector3(0.46, 0.48, 0.46), _mat_cantera_dark, false)
		_add_box_block(self, Vector3(px, 6.60, north_z + 0.18), Vector3(0.46, 0.22, 0.46), brass, false)

	_add_box_block(self, Vector3(0.0, 6.72, north_z + 0.16), Vector3(5.30, 0.28, 0.44), _mat_cantera, false)
	_build_arch_ring_xy(Vector3(0.0, 5.50, north_z + 0.14), 2.15, 0.28, 0.30, 9, _mat_cantera)

	# Niches latérales pour les anges de pierre (x = ±4.75)
	for side_n: float in [-1.0, 1.0]:
		var nx: float = side_n * 4.75
		_add_box_block(self, Vector3(nx, 1.32, north_z + 0.36), Vector3(1.50, 2.25, 0.48), _mat_cantera_dark, true)
		_add_box_block(self, Vector3(nx, 2.48, north_z + 0.36), Vector3(1.62, 0.10, 0.56), _mat_cantera, false)
		_add_box_block(self, Vector3(nx, 3.72, north_z + 0.22), Vector3(1.45, 2.40, 0.24), _mat_cobalt_recess, false)
		_build_arch_ring_xy(Vector3(nx, 4.55, north_z + 0.28), 0.72, 0.16, 0.22, 6, _mat_cantera)
		_place_prop("stone-grave-angel", Vector3(nx, 2.52, north_z + 0.40), -side_n * 18.0, 0.88)

	# 2. GRANDE CROIX MEXICAINE MONUMENTALE AU MUR FACE À L'ALLÉE CENTRALE
	_build_monumental_altar_cross(Vector3(0.0, 4.72, north_z - 0.52))

	# 3. Rosace Haute du Chœur (Óculo) au-dessus du Retable
	_build_rose_window(Vector3(0.0, 7.62, north_z + 0.12), 0.78, 3, Color(1.0, 0.68, 0.16), false)

func _build_monumental_altar_cross(center_pos: Vector3) -> void:
	var cross_root := Node3D.new()
	cross_root.name = "SanLutoMonumentalCross"
	cross_root.position = center_pos
	add_child(cross_root)

	var brass := SanLutoLowPolyCraft.get_antique_brass_mat()
	var wood_dark := _mat_timber

	# Gloire solaire rayonnante (Resplandor doré de 16 rayons derrière la croisée)
	var pivot_y := 0.52
	for r_i in range(16):
		var ang := TAU * float(r_i) / 16.0
		var ray_len := 1.42 if (r_i % 2 == 0) else 1.02
		var ray_w := 0.075 if (r_i % 2 == 0) else 0.048
		var ray := MeshInstance3D.new()
		var rm := BoxMesh.new()
		rm.size = Vector3(ray_w, ray_len, 0.03)
		ray.mesh = rm
		ray.position = Vector3(sin(ang) * (ray_len * 0.45), pivot_y + cos(ang) * (ray_len * 0.45), -0.05)
		ray.rotation.z = -ang
		ray.material_override = brass
		cross_root.add_child(ray)

	# Montant vertical principal (3.55 m de haut) & traverse horizontale (2.20 m de large) en cèdre foncé
	_add_box_block(cross_root, Vector3(0.0, 0.0, 0.04), Vector3(0.32, 3.55, 0.16), wood_dark, false)
	_add_box_block(cross_root, Vector3(0.0, pivot_y, 0.05), Vector3(2.20, 0.30, 0.16), wood_dark, false)

	# Filets & cabochons en laiton doré aux extrémités des bras (style baroque mexicain)
	_add_box_block(cross_root, Vector3(0.0, 0.0, 0.13), Vector3(0.14, 3.32, 0.03), brass, false)
	_add_box_block(cross_root, Vector3(0.0, pivot_y, 0.14), Vector3(1.98, 0.12, 0.03), brass, false)
	for cap_pos in [
		Vector3(0.0, 1.80, 0.05),
		Vector3(0.0, -1.80, 0.05),
		Vector3(-1.14, pivot_y, 0.05),
		Vector3(1.14, pivot_y, 0.05)
	]:
		_add_box_block(cross_root, cap_pos, Vector3(0.24, 0.24, 0.20), brass, false)

	# Médaillon central rayonnant à la croisée & cartel INRI au sommet
	var medal := MeshInstance3D.new()
	var mcyl := CylinderMesh.new()
	mcyl.radial_segments = 8
	mcyl.top_radius = 0.26
	mcyl.bottom_radius = 0.26
	mcyl.height = 0.08
	medal.mesh = mcyl
	medal.rotation_degrees.x = 90.0
	medal.position = Vector3(0.0, pivot_y, 0.15)
	medal.material_override = brass
	cross_root.add_child(medal)

	_add_box_block(cross_root, Vector3(0.0, 1.24, 0.14), Vector3(0.46, 0.18, 0.04), brass, false)

	# Éclairage chaleureux dédié mettant la grande croix en majesté depuis l'entrée de l'église
	var cross_light := CandleLightFlicker.new()
	cross_light.name = "SanctuaryCrossAccentLight"
	cross_light.position = Vector3(0.0, 0.55, 1.65)
	cross_light.light_color = Color(1.0, 0.78, 0.38)
	cross_light.base_energy = 1.95
	cross_light.flicker_amplitude = 0.08
	cross_light.omni_range = 8.5
	cross_light.omni_attenuation = 1.45
	cross_light.shadow_enabled = false
	cross_root.add_child(cross_light)

func _build_south_entrance_wall() -> void:
	var south_z := NAVE_LENGTH * 0.5 # +11.0
	_add_box_block(self, Vector3(0.0, NAVE_HEIGHT * 0.5, south_z + 0.25), Vector3(NAVE_WIDTH + 0.8, NAVE_HEIGHT, 0.50), _mat_lime, true)
	_build_closed_parish_portal(_mat_cantera)

	# Grande Rosace Occidentale / Sud au-dessus du portail fermé
	_build_rose_window(Vector3(0.0, 6.72, south_z - 0.04), 1.08, 3, Color(0.98, 0.58, 0.16), true)

	# Deux bénitiers de pierre sculptée à droite et à gauche du portail
	for side_s in [-1.0, 1.0]:
		_build_holy_water_stoup(Vector3(side_s * 2.65, 0.0, south_z - 1.15))

func _build_rose_window(pos: Vector3, radius: float, motif: int, glow_tint: Color, face_north: bool) -> void:
	var rose := Node3D.new()
	rose.position = pos
	add_child(rose)

	# Anneau octogonal en pierre cantera + roue en fer forgé
	var segs := 12
	for i in range(segs):
		var a := TAU * float(i) / float(segs)
		var b := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(TAU * radius / float(segs) * 1.18, 0.22, 0.24)
		b.mesh = bm
		b.position = Vector3(cos(a) * radius, sin(a) * radius, 0.0)
		b.rotation.z = a + PI * 0.5
		b.material_override = _mat_cantera
		rose.add_child(b)

	var disc := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2((radius - 0.03) * 2.0, (radius - 0.03) * 2.0)
	disc.mesh = qm
	var vmat := ShaderMaterial.new()
	vmat.shader = _vitral_shader
	vmat.set_shader_parameter("motif_id", motif)
	vmat.set_shader_parameter("is_round_rose", 1.0)
	vmat.set_shader_parameter("tint_primary", glow_tint)
	vmat.set_shader_parameter("tint_secondary", Color(0.14, 0.36, 0.82))
	vmat.set_shader_parameter("tint_accent", Color(0.76, 0.18, 0.28))
	vmat.set_shader_parameter("glow_strength", 2.05)
	disc.material_override = vmat
	disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rose.add_child(disc)

	var light := OmniLight3D.new()
	light.position = Vector3(0.0, 0.0, -0.75 if face_north else 0.75)
	light.light_color = glow_tint.lerp(Color.WHITE, 0.25)
	light.light_energy = 0.90
	light.omni_range = 5.5
	light.shadow_enabled = false
	rose.add_child(light)

func _build_holy_water_stoup(pos: Vector3) -> void:
	var stoup := Node3D.new()
	stoup.position = pos
	add_child(stoup)

	_add_box_block(stoup, Vector3(0.0, 0.10, 0.0), Vector3(0.56, 0.20, 0.56), _mat_cantera_dark, true)
	var col := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.radial_segments = 8
	cm.top_radius = 0.13
	cm.bottom_radius = 0.17
	cm.height = 0.72
	col.mesh = cm
	col.position = Vector3(0.0, 0.56, 0.0)
	col.material_override = _mat_cantera
	stoup.add_child(col)

	var bowl := MeshInstance3D.new()
	var bm := CylinderMesh.new()
	bm.radial_segments = 10
	bm.top_radius = 0.34
	bm.bottom_radius = 0.16
	bm.height = 0.22
	bowl.mesh = bm
	bowl.position = Vector3(0.0, 1.02, 0.0)
	bowl.material_override = _mat_cantera_dark
	stoup.add_child(bowl)

	var water := MeshInstance3D.new()
	var wm := CylinderMesh.new()
	wm.radial_segments = 10
	wm.top_radius = 0.28
	wm.bottom_radius = 0.28
	wm.height = 0.02
	water.mesh = wm
	water.position = Vector3(0.0, 1.125, 0.0)
	var wmat := StandardMaterial3D.new()
	wmat.albedo_color = Color(0.18, 0.34, 0.42)
	wmat.roughness = 0.12
	wmat.metallic = 0.25
	water.material_override = wmat
	stoup.add_child(water)

func _build_transverse_arch_and_beam(z_beam: float) -> void:
	# Poutre maîtresse horizontale en cèdre + pilastres pierre cantera + goussets en escalier
	_add_box_block(self, Vector3(0.0, NAVE_HEIGHT - 0.52, z_beam), Vector3(NAVE_WIDTH, 0.36, 0.38), _mat_timber, false)
	for side: float in [-1.0, 1.0]:
		var px: float = side * (NAVE_WIDTH * 0.5 - 0.32)
		_add_box_block(self, Vector3(px, NAVE_HEIGHT * 0.5, z_beam), Vector3(0.62, NAVE_HEIGHT, 0.62), _mat_cantera, true)
		_add_box_block(self, Vector3(px, 0.32, z_beam), Vector3(0.74, 0.64, 0.74), _mat_cantera_dark, true)
		_add_box_block(self, Vector3(px, 4.30, z_beam), Vector3(0.74, 0.26, 0.74), _mat_cantera_dark, false)
		# Goussets de bois/pierre sculptés sous la poutre
		_add_box_block(self, Vector3(side * (NAVE_WIDTH * 0.5 - 0.92), NAVE_HEIGHT - 0.94, z_beam), Vector3(0.95, 0.54, 0.32), _mat_timber, false)
		_add_box_block(self, Vector3(side * (NAVE_WIDTH * 0.5 - 0.68), NAVE_HEIGHT - 1.38, z_beam), Vector3(0.45, 0.42, 0.30), _mat_cantera_dark, false)

func _build_arch_ring_yz(center: Vector3, radius: float, thickness: float, depth_x: float, steps: int, mat: Material) -> void:
	var seg_len := (PI * radius) / float(steps) * 1.12
	for i in range(steps):
		var a := PI * (float(i) + 0.5) / float(steps)
		var bz := cos(a) * radius
		var by := sin(a) * radius
		var mi := MeshInstance3D.new()
		var bx := BoxMesh.new()
		bx.size = Vector3(depth_x, thickness, seg_len)
		mi.mesh = bx
		mi.position = center + Vector3(0.0, by, bz)
		mi.rotation.x = -(a - PI * 0.5)
		mi.material_override = mat
		add_child(mi)

func _build_arch_ring_xy(center: Vector3, radius: float, thickness: float, depth_z: float, steps: int, mat: Material) -> void:
	var seg_len := (PI * radius) / float(steps) * 1.12
	for i in range(steps):
		var a := PI * (float(i) + 0.5) / float(steps)
		var bx_off := cos(a) * radius
		var by_off := sin(a) * radius
		var mi := MeshInstance3D.new()
		var bx := BoxMesh.new()
		bx.size = Vector3(seg_len, thickness, depth_z)
		mi.mesh = bx
		mi.position = center + Vector3(bx_off, by_off, 0.0)
		mi.rotation.z = a - PI * 0.5
		mi.material_override = mat
		add_child(mi)

func _build_wrought_iron_chandelier(hang_pos: Vector3) -> void:
	var iron := SanLutoLowPolyCraft.get_wrought_iron_mat()
	var wax := SanLutoLowPolyCraft.get_linen_mat()
	var flame := SanLutoMaterialLibrary.get_candle_flame_material()

	var ch := Node3D.new()
	ch.position = hang_pos
	add_child(ch)

	var rod_h := (NAVE_HEIGHT - 0.65) - hang_pos.y
	if rod_h > 0.2:
		_add_box_block(ch, Vector3(0.0, rod_h * 0.5, 0.0), Vector3(0.055, rod_h, 0.055), iron, false)

	var ring_r := 0.96
	for i in range(8):
		var a := TAU * float(i) / 8.0
		var rx := cos(a) * ring_r
		var rz := sin(a) * ring_r
		_add_box_block(ch, Vector3(rx, 0.0, rz), Vector3(0.78, 0.08, 0.08), iron, false).rotation.y = -a + PI * 0.5
		if i % 2 == 0:
			var p_start := Vector3(rx, 0.02, rz)
			var p_end := Vector3(0.0, 0.68, 0.0)
			var delta_v := p_end - p_start
			var spoke := MeshInstance3D.new()
			var s_bx := BoxMesh.new()
			s_bx.size = Vector3(0.024, 0.024, delta_v.length())
			spoke.mesh = s_bx
			spoke.position = (p_start + p_end) * 0.5
			ch.add_child(spoke)
			spoke.look_at(ch.to_global(p_end), Vector3.UP)
			spoke.material_override = iron

		# Cierge & flamme sur chaque sommet de l'octogone
		_add_box_block(ch, Vector3(rx, 0.14, rz), Vector3(0.06, 0.20, 0.06), wax, false)
		var fmesh := MeshInstance3D.new()
		var cone := CylinderMesh.new()
		cone.radial_segments = 5
		cone.top_radius = 0.002
		cone.bottom_radius = 0.024
		cone.height = 0.08
		fmesh.mesh = cone
		fmesh.position = Vector3(rx, 0.28, rz)
		fmesh.material_override = flame
		fmesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ch.add_child(fmesh)

	var ch_light := CandleLightFlicker.new()
	ch_light.position = Vector3(0.0, -0.25, 0.0)
	ch_light.light_color = Color(1.0, 0.72, 0.34)
	ch_light.base_energy = 1.35
	ch_light.flicker_amplitude = 0.15
	ch_light.omni_range = 9.5
	ch_light.omni_attenuation = 1.55
	ch_light.shadow_enabled = false
	ch.add_child(ch_light)

func _build_sanctuary_lighting() -> void:
	var choir_candle := CandleLightFlicker.new()
	choir_candle.name = "ChoirShadowCandle"
	choir_candle.position = Vector3(0.0, 3.6, -7.2)
	choir_candle.light_color = Color(1.0, 0.68, 0.26)
	choir_candle.base_energy = 2.45
	choir_candle.flicker_amplitude = 0.24
	choir_candle.omni_range = 15.5
	choir_candle.omni_attenuation = 1.48
	choir_candle.light_size = 0.34
	choir_candle.shadow_enabled = true
	choir_candle.shadow_blur = 2.40
	choir_candle.shadow_opacity = 0.70
	add_child(choir_candle)

	var lectern_candle := CandleLightFlicker.new()
	lectern_candle.position = Vector3(0.0, 2.05, -5.2)
	lectern_candle.light_color = Color(1.0, 0.74, 0.32)
	lectern_candle.base_energy = 1.25
	lectern_candle.flicker_amplitude = 0.16
	lectern_candle.omni_range = 7.5
	lectern_candle.omni_attenuation = 1.65
	add_child(lectern_candle)

	for side_l in [-1.0, 1.0]:
		var aisle_candle := CandleLightFlicker.new()
		aisle_candle.position = Vector3(side_l * 4.8, 2.6, 2.2)
		aisle_candle.light_color = Color(1.0, 0.66, 0.28)
		aisle_candle.base_energy = 0.95
		aisle_candle.flicker_amplitude = 0.12
		aisle_candle.omni_range = 9.0
		aisle_candle.omni_attenuation = 1.70
		add_child(aisle_candle)

func _build_church_props() -> void:
	# Allée centrale en tapis de sciure (y = 0.020) & dalles latérales de pierre (y = 0.008) — zéro chevauchement !
	for gz in range(-3, 5):
		_place_prop("sawdust-carpet-tile", Vector3(0.0, 0.020, float(gz * 2)), 0.0)
		_place_prop("plaza-flagstone-tile", Vector3(-2.0, 0.008, float(gz * 2)), 0.0)
		_place_prop("plaza-flagstone-tile", Vector3(2.0, 0.008, float(gz * 2)), 0.0)

	# Rangées de bancs d'église (parfaitement alignées dans la nef)
	for row_z in [-3.4, -0.6, 2.2]:
		_place_prop("plaza-bench", Vector3(-3.15, 0.02, row_z), 180.0, 1.05, Vector3(1.9, 0.9, 0.7))
		_place_prop("plaza-bench", Vector3(3.15, 0.02, row_z), 180.0, 1.05, Vector3(1.9, 0.9, 0.7))

	# Chœur sacré sur l'estrade Presbiterio (y = 0.18)
	_place_prop("cempasuchil-arch", Vector3(0.0, 0.18, -7.0), 0.0, 1.25)
	_place_prop("tiered-ofrenda-altar", Vector3(0.0, 0.18, -9.4), 0.0, 1.38, Vector3(2.0, 1.8, 1.3))
	_place_prop("cirio-stand", Vector3(-2.2, 0.18, -8.6), 0.0, 1.15)
	_place_prop("cirio-stand", Vector3(2.2, 0.18, -8.6), 0.0, 1.15)
	_place_prop("copal-burner", Vector3(-1.35, 0.18, -7.5), 0.0, 1.2)
	_place_prop("copal-burner", Vector3(1.35, 0.18, -7.5), 0.0, 1.2)
	_place_prop("veladora-votives", Vector3(-3.4, 0.18, -9.4), 0.0, 1.1)
	_place_prop("veladora-votives", Vector3(3.4, 0.18, -9.4), 0.0, 1.1)

	# Guirlandes de la nef physiquement arrimées par des pitons sous les poutres transversales (z=-1.2 et z=3.4)
	for beam_z in [-1.2, 3.4]:
		_place_prop("papel-picado-string", Vector3(0.0, 3.55, beam_z), 0.0, 1.35)
		for hook_x in [-2.65, 2.65]:
			var iron_hook := MeshInstance3D.new()
			var hk_cyl := CylinderMesh.new()
			hk_cyl.radial_segments = 6
			hk_cyl.top_radius = 0.032
			hk_cyl.bottom_radius = 0.028
			hk_cyl.height = 0.20
			iron_hook.mesh = hk_cyl
			iron_hook.position = Vector3(hook_x, NAVE_HEIGHT - 0.72, beam_z)
			iron_hook.material_override = SanLutoLowPolyCraft.get_wrought_iron_mat()
			add_child(iron_hook)

	# 1. Lutrin / Candélabre de Lancement au pied du Chœur (au-devant de l'estrade)
	_place_prop("brass-candelabra", Vector3(0.0, 0.45, -5.5), 0.0, 1.35, Vector3(0.95, 1.3, 0.95))
	_add_box_block(self, Vector3(0.0, 0.25, -5.5), Vector3(1.1, 0.5, 1.1), _mat_cantera_dark, true, "PlinthStartBell")

	var start_bell := Area3D.new()
	start_bell.name = "ChurchStartAltar"
	start_bell.add_to_group("church_start_bell")
	start_bell.collision_layer = 4
	start_bell.collision_mask = 0
	start_bell.position = Vector3(0.0, 1.15, -5.5)
	var cs := CollisionShape3D.new()
	var bx := BoxShape3D.new()
	bx.size = Vector3(1.9, 2.2, 1.9)
	cs.shape = bx
	start_bell.add_child(cs)
	add_child(start_bell)

	# 2. Chantre Automatique derrière la cloison d'alcôve (Zéro Label3D flottant !)
	var chanter := _place_prop("skeleton-mariachi", Vector3(5.95, 0.05, 6.4), -90.0, 1.0, Vector3(0.8, 1.8, 0.8))
	if chanter:
		var chanter_head := CanadianTalkingHead.new()
		chanter_head.name = "CanadianTalkingHead"
		chanter.add_child(chanter_head)
		chanter_head.setup(chanter, KIT_DIR + "skeleton-mariachi.glb", 999, null, false)
	var voice_tester := Area3D.new()
	voice_tester.name = "ChurchVoiceTester"
	voice_tester.add_to_group("church_voice_tester")
	voice_tester.collision_layer = 4
	voice_tester.collision_mask = 0
	voice_tester.position = Vector3(5.95, 1.0, 6.4)
	var cs2 := CollisionShape3D.new()
	var bx2 := BoxShape3D.new()
	bx2.size = Vector3(1.4, 1.8, 1.4)
	cs2.shape = bx2
	voice_tester.add_child(cs2)
	add_child(voice_tester)

func _build_closed_parish_portal(mat_cantera: Material) -> void:
	var portal := Node3D.new()
	portal.name = "ChurchPortalDoors"
	add_child(portal)

	var cedar_mat := SanLutoMaterialLibrary.get_colonial_door_timber_material()
	var iron := SanLutoLowPolyCraft.get_wrought_iron_mat()
	var brass := SanLutoLowPolyCraft.get_antique_brass_mat()
	var portal_z := NAVE_LENGTH * 0.5 - 0.16 # 10.84m (proprement devant le mur Sud à 11.0m)

	var threshold := MeshInstance3D.new()
	var th_box := BoxMesh.new()
	th_box.size = Vector3(3.86, 0.12, 0.52)
	threshold.mesh = th_box
	threshold.position = Vector3(0.0, 0.06, portal_z - 0.10)
	threshold.material_override = mat_cantera
	portal.add_child(threshold)

	for side in [-1.0, 1.0]:
		var jamb := MeshInstance3D.new()
		var jb_box := BoxMesh.new()
		jb_box.size = Vector3(0.42, 4.24, 0.34)
		jamb.mesh = jb_box
		jamb.position = Vector3(side * 1.66, 2.18, portal_z - 0.04)
		jamb.material_override = mat_cantera
		portal.add_child(jamb)

	var lintel := MeshInstance3D.new()
	var ln_box := BoxMesh.new()
	ln_box.size = Vector3(3.86, 0.44, 0.38)
	lintel.mesh = ln_box
	lintel.position = Vector3(0.0, 4.38, portal_z - 0.04)
	lintel.material_override = mat_cantera
	portal.add_child(lintel)

	var pediment := MeshInstance3D.new()
	var ped_prism := PrismMesh.new()
	ped_prism.size = Vector3(3.10, 0.62, 0.34)
	pediment.mesh = ped_prism
	pediment.position = Vector3(0.0, 4.90, portal_z - 0.04)
	pediment.material_override = mat_cantera
	portal.add_child(pediment)

	for cross_sz in [[Vector3(0.11, 0.42, 0.10), Vector3(0.0, 5.42, portal_z - 0.06)], [Vector3(0.28, 0.09, 0.10), Vector3(0.0, 5.46, portal_z - 0.06)]]:
		var cmesh := MeshInstance3D.new()
		var cbox := BoxMesh.new()
		cbox.size = cross_sz[0]
		cmesh.mesh = cbox
		cmesh.position = cross_sz[1]
		cmesh.material_override = brass
		portal.add_child(cmesh)

	for side in [-1.0, 1.0]:
		var leaf := MeshInstance3D.new()
		var l_box := BoxMesh.new()
		l_box.size = Vector3(1.44, 4.04, 0.10)
		leaf.mesh = l_box
		leaf.position = Vector3(side * 0.725, 2.14, portal_z)
		leaf.material_override = cedar_mat
		portal.add_child(leaf)

		for py in [0.95, 2.12, 3.28]:
			var panel := MeshInstance3D.new()
			var p_box := BoxMesh.new()
			p_box.size = Vector3(1.06, 0.76, 0.028)
			panel.mesh = p_box
			panel.position = Vector3(side * 0.725, py, portal_z - 0.055)
			panel.material_override = cedar_mat
			portal.add_child(panel)

		for strap_y in [0.58, 1.85, 3.68]:
			var strap := MeshInstance3D.new()
			var s_box := BoxMesh.new()
			s_box.size = Vector3(1.30, 0.075, 0.020)
			strap.mesh = s_box
			strap.position = Vector3(side * 0.74, strap_y, portal_z - 0.064)
			strap.material_override = iron
			portal.add_child(strap)

		var knocker := MeshInstance3D.new()
		var kt := TorusMesh.new()
		kt.rings = 8
		kt.ring_segments = 6
		kt.inner_radius = 0.065
		kt.outer_radius = 0.088
		knocker.mesh = kt
		knocker.rotation_degrees.x = 84.0
		knocker.position = Vector3(side * 0.24, 1.56, portal_z - 0.082)
		knocker.material_override = brass
		portal.add_child(knocker)

	var center_batten := MeshInstance3D.new()
	var cb_box := BoxMesh.new()
	cb_box.size = Vector3(0.11, 4.04, 0.045)
	center_batten.mesh = cb_box
	center_batten.position = Vector3(0.0, 2.14, portal_z - 0.062)
	center_batten.material_override = cedar_mat
	portal.add_child(center_batten)

	var bar_beam := MeshInstance3D.new()
	var bb_box := BoxMesh.new()
	bb_box.size = Vector3(2.85, 0.11, 0.075)
	bar_beam.mesh = bb_box
	bar_beam.position = Vector3(0.0, 1.30, portal_z - 0.11)
	bar_beam.material_override = cedar_mat
	portal.add_child(bar_beam)

	for bx in [-1.18, 1.18]:
		var bracket := MeshInstance3D.new()
		var br_box := BoxMesh.new()
		br_box.size = Vector3(0.09, 0.18, 0.11)
		bracket.mesh = br_box
		bracket.position = Vector3(bx, 1.30, portal_z - 0.09)
		bracket.material_override = iron
		portal.add_child(bracket)

	var door_body := StaticBody3D.new()
	door_body.collision_layer = 1
	door_body.collision_mask = 0
	var d_cs := CollisionShape3D.new()
	var d_box := BoxShape3D.new()
	d_box.size = Vector3(3.60, 4.20, 0.36)
	d_cs.shape = d_box
	d_cs.position = Vector3(0.0, 2.10, portal_z - 0.04)
	door_body.add_child(d_cs)
	portal.add_child(door_body)

	var door_area := Area3D.new()
	door_area.name = "ChurchClosedDoorArea"
	door_area.add_to_group("church_closed_door")
	door_area.collision_layer = 4
	door_area.collision_mask = 0
	door_area.position = Vector3(0.0, 1.60, portal_z - 0.16)
	var da_cs := CollisionShape3D.new()
	var da_box := BoxShape3D.new()
	da_box.size = Vector3(2.90, 2.60, 0.45)
	da_cs.shape = da_box
	door_area.add_child(da_cs)
	portal.add_child(door_area)

func _build_spawn_points() -> void:
	var coords := [
		Vector3(0.0, 0.2, 5.8),
		Vector3(-1.5, 0.2, 5.8),
		Vector3(1.5, 0.2, 5.8),
		Vector3(-1.5, 0.2, 3.8),
		Vector3(1.5, 0.2, 3.8),
		Vector3(0.0, 0.2, 3.8),
		Vector3(-1.5, 0.2, 1.2),
		Vector3(1.5, 0.2, 1.2),
		Vector3(0.0, 0.2, 1.2),
		Vector3(-1.8, 0.2, 7.8),
		Vector3(0.0, 0.2, 7.8),
		Vector3(1.8, 0.2, 7.8)
	]
	for i in range(coords.size()):
		var m := Marker3D.new()
		m.name = "ChurchSpawn_%d" % i
		m.position = coords[i]
		add_child(m)
		spawn_markers.append(m)
