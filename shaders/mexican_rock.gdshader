shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// Shader de roche gréseuse et mesas mexicaines (strates chaudes, poussière sur les replats, zéro motif répétitif).

uniform vec3 rock_base_color : source_color = vec3(0.64, 0.41, 0.27);
uniform vec3 rock_strata_color : source_color = vec3(0.49, 0.30, 0.21);
uniform vec3 dust_top_color : source_color = vec3(0.73, 0.56, 0.40);
uniform float strata_scale = 0.85;
uniform float dust_amount = 0.55;

varying vec3 v_world_pos;
varying vec3 v_world_nrm;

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

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_nrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	float grain = noise2(v_world_pos.xz * 0.42 + vec2(v_world_pos.y * 0.21, 0.0));
	float fine = noise2(v_world_pos.xz * 2.4 + vec2(v_world_pos.y * 1.3, 0.0));
	float strata = sin(v_world_pos.y * strata_scale + grain * 3.1) * 0.5 + 0.5;
	strata = smoothstep(0.25, 0.78, strata);

	vec3 col = mix(rock_strata_color, rock_base_color, strata);
	float up_factor = smoothstep(0.48, 0.90, v_world_nrm.y);
	col = mix(col, dust_top_color, up_factor * dust_amount);
	col *= mix(0.92, 1.08, fine * 0.5 + grain * 0.5);

	ALBEDO = col;
	ROUGHNESS = clamp(0.89 + (1.0 - fine) * 0.08, 0.84, 0.98);
	SPECULAR = 0.14;
}
