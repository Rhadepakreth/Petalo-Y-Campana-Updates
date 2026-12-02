class_name DynamicSkyDome
extends Node3D

# Contrôleur de Dôme Céleste 3D & d'Éclairage Dynamique Continu de San Luto :
# - Fait évoluer en temps réel la course du Soleil, de la Lune, des ombres portées,
#   des couleurs du dôme céleste et de la brume périphérique selon l'avancement des phases.

var sun_light: DirectionalLight3D
var rim_light: DirectionalLight3D
var world_env: WorldEnvironment
var fog_boundary: VillageFogBoundary

var dome_mesh: MeshInstance3D
var dome_material: ShaderMaterial

# État lissé pour des transitions organiques sans saccade
var _cur_zenith := Color(0.18, 0.42, 0.76)
var _cur_mid := Color(0.44, 0.66, 0.88)
var _cur_horizon := Color(0.92, 0.72, 0.48)
var _cur_mist := Color(0.76, 0.65, 0.56)
var _cur_sun_col := Color(1.0, 0.86, 0.66)
var _cur_sun_energy := 1.32
var _cur_ambient_energy := 0.24
var _cur_night := 0.0
var _cur_dusk := 0.15
var _cur_sun_dir := Vector3(0.42, 0.58, -0.69).normalized()
var _cur_moon_dir := Vector3(-0.38, 0.64, 0.66).normalized()

func setup(
	p_sun: DirectionalLight3D,
	p_rim: DirectionalLight3D,
	p_env: WorldEnvironment,
	p_fog_boundary: VillageFogBoundary
) -> void:
	sun_light = p_sun
	rim_light = p_rim
	world_env = p_env
	fog_boundary = p_fog_boundary

func _ready() -> void:
	name = "DynamicSkyDome"
	add_to_group("dynamic_sky_dome")
	_build_sky_dome_mesh()
	_evaluate_and_apply(1.0)

func _build_sky_dome_mesh() -> void:
	dome_mesh = MeshInstance3D.new()
	dome_mesh.name = "SkyDomeSphere"
	dome_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	dome_mesh.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	dome_mesh.extra_cull_margin = 16000.0

	var sphere := SphereMesh.new()
	sphere.radius = 138.0
	sphere.height = 276.0
	sphere.radial_segments = 48
	sphere.rings = 24
	dome_mesh.mesh = sphere

	var sh := load("res://shaders/sky_dome_san_luto.gdshader") as Shader
	dome_material = ShaderMaterial.new()
	dome_material.shader = sh
	dome_mesh.material_override = dome_material
	add_child(dome_mesh)

func _process(delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam and dome_mesh:
		# Le dôme céleste suit horizontalement le joueur (tout en restant masqué dans l'enceinte close de l'Église !)
		var in_church := LanLobby != null and LanLobby.is_in_church_lobby
		dome_mesh.visible = not in_church
		dome_mesh.global_position = Vector3(cam.global_position.x, 0.0, cam.global_position.z)

	_evaluate_and_apply(clampf(delta * 2.6, 0.02, 1.0))

func _evaluate_and_apply(blend: float) -> void:
	var state := _compute_target_atmosphere()

	_cur_zenith = _cur_zenith.lerp(state["zenith"] as Color, blend)
	_cur_mid = _cur_mid.lerp(state["mid"] as Color, blend)
	_cur_horizon = _cur_horizon.lerp(state["horizon"] as Color, blend)
	_cur_mist = _cur_mist.lerp(state["mist"] as Color, blend)
	_cur_sun_col = _cur_sun_col.lerp(state["key_col"] as Color, blend)
	_cur_sun_energy = lerpf(_cur_sun_energy, float(state["key_energy"]), blend)
	_cur_ambient_energy = lerpf(_cur_ambient_energy, float(state["ambient_energy"]), blend)
	_cur_night = lerpf(_cur_night, float(state["night"]), blend)
	_cur_dusk = lerpf(_cur_dusk, float(state["dusk"]), blend)
	_cur_sun_dir = _cur_sun_dir.slerp((state["sun_dir"] as Vector3).normalized(), blend).normalized()
	_cur_moon_dir = _cur_moon_dir.slerp((state["moon_dir"] as Vector3).normalized(), blend).normalized()

	if dome_material:
		dome_material.set_shader_parameter("u_zenith_color", _cur_zenith)
		dome_material.set_shader_parameter("u_mid_sky_color", _cur_mid)
		dome_material.set_shader_parameter("u_horizon_color", _cur_horizon)
		dome_material.set_shader_parameter("u_ground_mist_color", _cur_mist)
		dome_material.set_shader_parameter("u_sun_color", _cur_sun_col)
		dome_material.set_shader_parameter("u_sun_dir", _cur_sun_dir)
		dome_material.set_shader_parameter("u_moon_dir", _cur_moon_dir)
		dome_material.set_shader_parameter("u_night_amount", _cur_night)
		dome_material.set_shader_parameter("u_dusk_amount", _cur_dusk)

	# Orienter la DirectionalLight3D principale selon l'astre dominant (Soleil le jour/crépuscule, Lune la nuit !)
	if sun_light:
		var active_celestial_dir := _cur_sun_dir if _cur_night < 0.72 else _cur_moon_dir
		if active_celestial_dir.y < 0.08:
			active_celestial_dir.y = 0.08
			active_celestial_dir = active_celestial_dir.normalized()
		sun_light.look_at_from_position(active_celestial_dir * 40.0, Vector3.ZERO, Vector3.UP)
		sun_light.light_color = _cur_sun_col
		sun_light.light_energy = _cur_sun_energy
		sun_light.shadow_enabled = true
		var softness := maxf(_cur_dusk, _cur_night)
		sun_light.light_angular_distance = lerpf(1.8, 4.5, softness)
		sun_light.shadow_blur = lerpf(1.75, 2.85, softness)
		sun_light.shadow_opacity = lerpf(0.84, 0.64, maxf(_cur_dusk * 0.85, _cur_night * 0.65))

	if rim_light:
		rim_light.light_energy = lerpf(0.13, 0.04, _cur_night)

	# Synchroniser le WorldEnvironment + densifier subtilement la brume si le joueur entre dans la frange du mur de brouillard !
	var proximity_fog_boost := 0.0
	var cam := get_viewport().get_camera_3d()
	if cam and fog_boundary and not (LanLobby != null and LanLobby.is_in_church_lobby):
		var norm_r := fog_boundary.get_normalized_ellipse_distance(cam.global_position)
		proximity_fog_boost = smoothstep(0.92, 1.02, norm_r) * 0.026

	if world_env and world_env.environment:
		var env := world_env.environment
		env.ambient_light_color = _cur_horizon.lerp(Color(0.65, 0.72, 0.92), _cur_night * 0.6)
		env.ambient_light_energy = _cur_ambient_energy
		env.volumetric_fog_albedo = _cur_mist
		var base_fog_d := lerpf(0.0016, 0.014, maxf(_cur_dusk * 0.55, _cur_night))
		env.volumetric_fog_density = base_fog_d + proximity_fog_boost
		if env.sky and env.sky.sky_material is ProceduralSkyMaterial:
			var psky := env.sky.sky_material as ProceduralSkyMaterial
			psky.sky_top_color = _cur_zenith
			psky.sky_horizon_color = _cur_horizon
			psky.ground_horizon_color = _cur_mist

	if fog_boundary:
		var highlight := _cur_sun_col.lerp(_cur_horizon, 0.5)
		fog_boundary.update_fog_atmosphere(_cur_mist, highlight, 1.0 + _cur_night * 0.35)

func _dir_from_angles(elev_deg: float, azim_deg: float) -> Vector3:
	var el := deg_to_rad(elev_deg)
	var az := deg_to_rad(azim_deg)
	return Vector3(cos(el) * sin(az), sin(el), cos(el) * cos(az)).normalized()

func _compute_target_atmosphere() -> Dictionary:
	if not GameStateMachine or not GameStateMachine.match_active:
		# Salon / Accueil : fin d'après-midi dorée mexicaine chaleureuse
		return {
			"zenith": Color(0.18, 0.42, 0.76),
			"mid": Color(0.48, 0.66, 0.86),
			"horizon": Color(0.95, 0.72, 0.45),
			"mist": Color(0.80, 0.66, 0.52),
			"key_col": Color(1.0, 0.84, 0.62),
			"key_energy": 1.30,
			"ambient_energy": 0.22,
			"night": 0.0,
			"dusk": 0.28,
			"sun_dir": _dir_from_angles(26.0, -38.0),
			"moon_dir": _dir_from_angles(-20.0, 140.0)
		}

	var phase := GameStateMachine.current_phase
	match phase:
		GameStateMachine.Phase.DAY:
			var dur := maxf(1.0, GameStateMachine.duration_day)
			var p := clampf(1.0 - (GameStateMachine.phase_timer / dur), 0.0, 1.0)
			# Le soleil parcourt dynamiquement le ciel d'Est (-52°) vers l'Ouest (+38°), de 46° à 18° d'élévation !
			var elev := lerpf(46.0, 18.0, p)
			var azim := lerpf(-52.0, 38.0, p)
			var late_gold := smoothstep(0.55, 1.0, p)
			return {
				"zenith": Color(0.16, 0.42, 0.78).lerp(Color(0.20, 0.34, 0.68), late_gold),
				"mid": Color(0.44, 0.68, 0.90).lerp(Color(0.64, 0.56, 0.74), late_gold),
				"horizon": Color(0.90, 0.78, 0.62).lerp(Color(0.98, 0.62, 0.34), late_gold),
				"mist": Color(0.78, 0.70, 0.60).lerp(Color(0.82, 0.56, 0.42), late_gold),
				"key_col": Color(1.0, 0.90, 0.74).lerp(Color(1.0, 0.72, 0.42), late_gold),
				"key_energy": lerpf(1.38, 1.08, late_gold),
				"ambient_energy": lerpf(0.24, 0.19, late_gold),
				"night": 0.0,
				"dusk": late_gold * 0.48,
				"sun_dir": _dir_from_angles(elev, azim),
				"moon_dir": _dir_from_angles(-15.0 + p * 18.0, 135.0)
			}

		GameStateMachine.Phase.TRANSITION_TRIAL, GameStateMachine.Phase.TRIAL:
			var dur_t := maxf(1.0, GameStateMachine.duration_trial)
			var pt := 0.0 if phase == GameStateMachine.Phase.TRANSITION_TRIAL else clampf(1.0 - (GameStateMachine.phase_timer / dur_t), 0.0, 1.0)
			var elev_t := lerpf(15.0, 4.0, pt)
			var azim_t := lerpf(42.0, 68.0, pt)
			return {
				"zenith": Color(0.14, 0.17, 0.40).lerp(Color(0.07, 0.09, 0.24), pt),
				"mid": Color(0.46, 0.26, 0.48).lerp(Color(0.26, 0.16, 0.34), pt),
				"horizon": Color(0.98, 0.48, 0.20).lerp(Color(0.78, 0.28, 0.22), pt),
				"mist": Color(0.66, 0.40, 0.36).lerp(Color(0.36, 0.24, 0.34), pt),
				"key_col": Color(1.0, 0.52, 0.22).lerp(Color(0.92, 0.38, 0.24), pt),
				"key_energy": lerpf(0.78, 0.36, pt),
				"ambient_energy": lerpf(0.15, 0.09, pt),
				"night": lerpf(0.18, 0.55, pt),
				"dusk": lerpf(0.85, 1.0, pt),
				"sun_dir": _dir_from_angles(elev_t, azim_t),
				"moon_dir": _dir_from_angles(lerpf(12.0, 28.0, pt), -125.0)
			}

		_:
			# Phase.TRANSITION_NIGHT & Phase.NIGHT (avec lueur d'aube dans les 18 derniers % de la nuit !)
			var dur_n := maxf(1.0, GameStateMachine.duration_night)
			var pn := 0.0 if phase == GameStateMachine.Phase.TRANSITION_NIGHT else clampf(1.0 - (GameStateMachine.phase_timer / dur_n), 0.0, 1.0)
			var dawn_k := smoothstep(0.82, 1.0, pn)
			var moon_el := 28.0 + sin(pn * PI) * 16.0
			var moon_az := lerpf(-120.0, -55.0, pn)
			return {
				"zenith": Color(0.02, 0.04, 0.10).lerp(Color(0.14, 0.24, 0.48), dawn_k),
				"mid": Color(0.05, 0.08, 0.18).lerp(Color(0.38, 0.36, 0.54), dawn_k),
				"horizon": Color(0.09, 0.13, 0.25).lerp(Color(0.88, 0.56, 0.42), dawn_k),
				"mist": Color(0.10, 0.13, 0.22).lerp(Color(0.58, 0.46, 0.44), dawn_k),
				"key_col": Color(0.52, 0.66, 0.96).lerp(Color(1.0, 0.72, 0.52), dawn_k),
				"key_energy": lerpf(0.16, 0.52, dawn_k),
				"ambient_energy": lerpf(0.05, 0.14, dawn_k),
				"night": lerpf(1.0, 0.25, dawn_k),
				"dusk": dawn_k * 0.65,
				"sun_dir": _dir_from_angles(lerpf(-18.0, 7.0, dawn_k), -58.0),
				"moon_dir": _dir_from_angles(moon_el, moon_az)
			}
