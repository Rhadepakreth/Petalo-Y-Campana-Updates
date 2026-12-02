shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// Sol sculpté de San Luto : terre battue mexicaine dans les cours plates,
// strates de grès, caliche et pierraille aride dès que le terrain prend de la pente et de l'altitude !

uniform vec3 col_earth : source_color = vec3(0.60, 0.43, 0.28);
uniform vec3 col_warm_dust : source_color = vec3(0.72, 0.55, 0.38);
uniform vec3 col_compacted : source_color = vec3(0.45, 0.32, 0.21);
uniform vec3 col_gravel_tint : source_color = vec3(0.54, 0.48, 0.41);
uniform vec3 col_slope_sandstone : source_color = vec3(0.68, 0.47, 0.30);
uniform vec3 col_high_ridge : source_color = vec3(0.55, 0.36, 0.24);

varying vec3 v_world_pos;
varying vec3 v_world_normal;

const mat2 OCT_ROT = mat2(vec2(0.80, -0.60), vec2(0.60, 0.80));

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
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
	for (int i = 0; i < 4; i++) {
		v += a * noise2(p);
		p = OCT_ROT * p * 2.05 + vec2(9.1, -6.3);
		a *= 0.5;
	}
	return v;
}

float ground_micro_height(vec2 xz) {
	float broad = fbm(xz * 0.32);
	float med = fbm(xz * 1.45);
	float sand = noise2(xz * 11.0);
	return broad * 0.55 + med * 0.32 + sand * 0.13;
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec2 xz = v_world_pos.xz;
	float macro = fbm(xz * 0.055);
	float mid = fbm(xz * 0.28 + vec2(14.2, -8.7));
	float detail = fbm(xz * 1.65 - vec2(5.1, 11.4));
	float fine_sand = noise2(xz * 14.5);

	vec3 base_col = mix(col_compacted, col_earth, smoothstep(0.25, 0.75, macro));
	base_col = mix(base_col, col_warm_dust, smoothstep(0.45, 0.85, mid) * 0.42);

	// Abords des rues pavées
	float street_near = max(
		1.0 - smoothstep(2.5, 6.8, abs(xz.x)),
		1.0 - smoothstep(2.5, 6.8, abs(xz.y))
	) * (1.0 - smoothstep(36.0, 48.0, length(xz)));
	base_col = mix(base_col, col_gravel_tint, street_near * 0.38 * detail);

	// Strates rocheuses de grès et d'éboulis sur les pentes et collines
	float slope = clamp(1.0 - v_world_normal.y, 0.0, 1.0);
	float slope_mask = smoothstep(0.03, 0.20, slope);
	float strata = sin(v_world_pos.y * 2.8 + macro * 3.4) * 0.5 + 0.5;
	vec3 rock_col = mix(col_slope_sandstone, col_high_ridge, strata * 0.65 + detail * 0.25);
	base_col = mix(base_col, rock_col, clamp(slope_mask * 0.82 + smoothstep(1.2, 8.5, v_world_pos.y) * 0.42, 0.0, 0.88));

	// Grain sablonneux très fin et homogène
	base_col *= mix(0.94, 1.06, fine_sand * 0.55 + detail * 0.45);

	float eps = 0.06;
	float h0 = ground_micro_height(xz);
	float hx = ground_micro_height(xz + vec2(eps, 0.0)) - h0;
	float hz = ground_micro_height(xz + vec2(0.0, eps)) - h0;
	NORMAL_MAP = normalize(vec3(-hx * (1.35 + slope_mask * 0.85), -hz * (1.35 + slope_mask * 0.85), 1.0)) * 0.5 + 0.5;
	NORMAL_MAP_DEPTH = 0.32 + slope_mask * 0.16;

	ALBEDO = base_col;
	ROUGHNESS = clamp(0.93 - street_near * 0.05 + (0.5 - fine_sand) * 0.05, 0.84, 0.98);
	SPECULAR = 0.12;
}
