class_name SanLutoMaterialLibrary
extends RefCounted

# Bibliothèque centralisée de matériaux cohérents avec la DA low-poly :
# - Sépare proprement les bâtiments/décors (.glb) des personnages/offrandes (couleurs franches sans salissure).
# - Bois massif dédié pour les portes coloniales (jamais confondu avec l'enduit des murs !).

static var _kit_weathered_mat: ShaderMaterial
static var _kit_clean_character_mat: ShaderMaterial
static var _colonial_door_timber_mat: ShaderMaterial
static var _candle_flame_mat: ShaderMaterial
static var _stucco_shader: Shader
static var _arch_shader: Shader

static func get_kit_weathered_material() -> ShaderMaterial:
	if not _kit_weathered_mat:
		var sh := load("res://shaders/kit_weathered_vertex.gdshader") as Shader
		_kit_weathered_mat = ShaderMaterial.new()
		_kit_weathered_mat.shader = sh
		_kit_weathered_mat.set_shader_parameter("grain_amount", 0.038)
		_kit_weathered_mat.set_shader_parameter("ground_wear_amount", 0.14)
		_kit_weathered_mat.set_shader_parameter("normal_depth", 0.16)
	return _kit_weathered_mat

static func get_kit_character_material() -> ShaderMaterial:
	if not _kit_clean_character_mat:
		var sh := load("res://shaders/kit_weathered_vertex.gdshader") as Shader
		_kit_clean_character_mat = ShaderMaterial.new()
		_kit_clean_character_mat.shader = sh
		_kit_clean_character_mat.set_shader_parameter("grain_amount", 0.015)
		_kit_clean_character_mat.set_shader_parameter("ground_wear_amount", 0.0)
		_kit_clean_character_mat.set_shader_parameter("normal_depth", 0.05)
		_kit_clean_character_mat.set_shader_parameter("roughness_base", 0.78)
	return _kit_clean_character_mat

static func get_colonial_door_timber_material() -> ShaderMaterial:
	if not _colonial_door_timber_mat:
		_colonial_door_timber_mat = make_architectural_material(
			1,
			Color(0.36, 0.21, 0.11), # Cèdre rouge/brun chaud ciré
			Color(0.20, 0.11, 0.06), # Fibres profondes noyer
			Color(0.14, 0.14, 0.16),
			0.32
		)
	return _colonial_door_timber_mat

static func get_kit_material() -> ShaderMaterial:
	return get_kit_weathered_material()

static func get_candle_flame_material() -> ShaderMaterial:
	if not _candle_flame_mat:
		var sh := load("res://shaders/candle_flame.gdshader") as Shader
		_candle_flame_mat = ShaderMaterial.new()
		_candle_flame_mat.shader = sh
	return _candle_flame_mat

static func apply_kit_materials(root: Node, clean_character_mode: bool = false) -> void:
	if not root:
		return
	var base_mat := get_kit_character_material() if clean_character_mode else get_kit_weathered_material()
	var flame_mat := get_candle_flame_material()
	_apply_recursive(root, base_mat, flame_mat)

static func _apply_recursive(n: Node, base_mat: ShaderMaterial, flame_mat: ShaderMaterial) -> void:
	if n is MeshInstance3D:
		var mi := n as MeshInstance3D
		var lname := mi.name.to_lower()
		if "flame" in lname or "ember" in lname:
			mi.material_override = flame_mat
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		else:
			mi.material_override = base_mat
	for c in n.get_children():
		_apply_recursive(c, base_mat, flame_mat)

static func make_stucco_material(paint_col: Color, use_vcol: bool, dirt_strength: float = 0.24) -> ShaderMaterial:
	if not _stucco_shader:
		_stucco_shader = load("res://shaders/colonial_stucco.gdshader") as Shader
	var mat := ShaderMaterial.new()
	mat.shader = _stucco_shader
	mat.set_shader_parameter("use_vertex_color", use_vcol)
	mat.set_shader_parameter("paint_color", paint_col)
	mat.set_shader_parameter("fallback_stucco", paint_col)
	mat.set_shader_parameter("base_dirt_strength", dirt_strength)
	return mat

static func make_architectural_material(
	style: int,
	primary: Color,
	secondary: Color,
	extra_or_accent: Variant = Color(0.14, 0.26, 0.58),
	wear_val: float = 0.35
) -> ShaderMaterial:
	if not _arch_shader:
		_arch_shader = load("res://shaders/colonial_wood_tile.gdshader") as Shader
	var mat := ShaderMaterial.new()
	mat.shader = _arch_shader
	mat.set_shader_parameter("surface_style", style)
	mat.set_shader_parameter("primary_color", primary)
	mat.set_shader_parameter("secondary_color", secondary)
	if extra_or_accent is Color:
		mat.set_shader_parameter("accent_color", extra_or_accent)
	else:
		mat.set_shader_parameter("accent_color", Color(0.14, 0.26, 0.58))
	mat.set_shader_parameter("wear_amount", clampf(wear_val, 0.05, 0.85))
	return mat
