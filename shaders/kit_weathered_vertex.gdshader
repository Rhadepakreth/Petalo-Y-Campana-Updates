shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// Shader respectueux de la DA low-poly pour les modèles .glb du kit Día de los Muertos :
// - Restaure fidèlement les couleurs par sommet (COLOR.rgb) sans les salir ni bruiter les visages/personnages.
// - Ajoute un micro-grain mat velouté subtil et une patine de poussière douce uniquement à la base des parois verticales.

uniform float grain_amount : hint_range(0.0, 0.15) = 0.038;
uniform float ground_wear_amount : hint_range(0.0, 0.35) = 0.14;
uniform float roughness_base : hint_range(0.3, 1.0) = 0.82;
uniform float normal_depth : hint_range(0.0, 0.5) = 0.16;

varying vec3 v_world_pos;
varying vec3 v_world_nrm;

const mat2 OCT_ROT = mat2(vec2(0.80, -0.60), vec2(0.60, 0.80));

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.23);
	return fract(p.x * p.y);
}

float noise2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(hash21(i), hash21(i + vec2(1.0, 0.0)), u.x),
		mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), u.x),
		u.y
	);
}

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 3; i++) {
		v += a * noise2(p);
		p = OCT_ROT * p * 2.09 + vec2(8.3, -4.7);
		a *= 0.5;
	}
	return v;
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_nrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 blend_w = pow(abs(v_world_nrm), vec3(4.0));
	blend_w /= max(0.0001, blend_w.x + blend_w.y + blend_w.z);

	vec2 uv_tri = v_world_pos.xz * blend_w.y + v_world_pos.xy * blend_w.z + v_world_pos.zy * blend_w.x;
	float tex_macro = fbm(uv_tri * 1.8);
	float tex_fine = noise2(uv_tri * 14.0);

	vec3 base_col = COLOR.rgb;
	base_col *= 1.0 + ((tex_macro - 0.5) * 1.1 + (tex_fine - 0.5) * 0.5) * grain_amount;

	// Patine d'ocre douce UNIQUEMENT au pied des surfaces verticales (murs, socles, murets) :
	// ne salit jamais les dalles horizontales, tapis de sciure ni les personnages !
	float vertical_mask = 1.0 - smoothstep(0.35, 0.70, abs(v_world_nrm.y));
	float low_dust = (1.0 - smoothstep(0.02, 0.42, max(0.0, v_world_pos.y))) * ground_wear_amount * vertical_mask;
	base_col = mix(base_col, mix(base_col * 0.72, vec3(0.36, 0.27, 0.19), 0.45), low_dust * (0.65 + 0.35 * tex_macro));

	float hx = noise2((uv_tri + vec2(0.03, 0.0)) * 12.0) - noise2((uv_tri - vec2(0.03, 0.0)) * 12.0);
	float hy = noise2((uv_tri + vec2(0.0, 0.03)) * 12.0) - noise2((uv_tri - vec2(0.0, 0.03)) * 12.0);
	NORMAL_MAP = normalize(vec3(-hx * 0.65, -hy * 0.65, 1.0)) * 0.5 + 0.5;
	NORMAL_MAP_DEPTH = normal_depth;

	ALBEDO = base_col;
	ROUGHNESS = clamp(roughness_base + (0.5 - tex_fine) * 0.10, 0.55, 0.95);
	SPECULAR = 0.20;
}
