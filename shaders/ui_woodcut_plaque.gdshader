shader_type canvas_item;

uniform vec2 u_rect_size = vec2(620.0, 440.0);
uniform vec4 u_bg_color : source_color = vec4(0.086, 0.074, 0.066, 0.93);
uniform vec4 u_stroke_color : source_color = vec4(0.949, 0.898, 0.812, 0.92);
uniform float u_center_crease : hint_range(0.0, 1.0) = 0.0;
uniform float u_seed = 1.0;

float hash11(float p) {
	p = fract(p * 0.1031);
	p *= p + 33.33;
	p *= p + p;
	return fract(p);
}

float noise1(float x) {
	float i = floor(x);
	float f = fract(x);
	float u = f * f * (3.0 - 2.0 * f);
	return mix(hash11(i), hash11(i + 1.0), u);
}

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.5);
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

void fragment() {
	float base_alpha = COLOR.a;
	vec2 sz = max(u_rect_size, vec2(64.0, 64.0));
	vec2 px = UV * sz;

	float pad = 6.0;
	float wobble_h1 = (noise1(px.x * 0.032 + u_seed * 7.3) - 0.5) * 3.0 + (noise1(px.x * 0.16 + u_seed * 2.1) - 0.5) * 1.1;
	float wobble_h2 = (noise1(px.x * 0.032 + u_seed * 19.4) - 0.5) * 3.0 + (noise1(px.x * 0.16 + u_seed * 5.9) - 0.5) * 1.1;
	float wobble_v1 = (noise1(px.y * 0.036 + u_seed * 13.7) - 0.5) * 3.0;
	float wobble_v2 = (noise1(px.y * 0.036 + u_seed * 29.5) - 0.5) * 3.0;

	float d_l = (px.x - pad) + wobble_v1;
	float d_r = (sz.x - pad - px.x) + wobble_v2;
	float d_t = (px.y - pad) + wobble_h1;
	float d_b = (sz.y - pad - px.y) + wobble_h2;

	float inner_dist = min(min(d_l, d_r), min(d_t, d_b));
	float outer_mask = smoothstep(-1.0, 1.0, inner_dist);

	// Trait gravé crème à la gouge sur le pourtour extérieur
	float stroke_w = 2.4 + (noise1((px.x + px.y) * 0.09 + u_seed * 3.1) - 0.5) * 0.9;
	float stroke_mask = smoothstep(-0.7, 0.7, inner_dist) * (1.0 - smoothstep(stroke_w - 0.8, stroke_w + 0.8, inner_dist));

	// Grain léger d'encre typographique et pli central optionnel (pour Carnet)
	float grain = noise2(px * 0.28 + u_seed * 4.0);
	vec3 bg = u_bg_color.rgb * (0.94 + 0.09 * grain);
	float spine = u_center_crease * exp(-abs(px.x - sz.x * 0.5) * 0.085) * 0.38;
	bg *= (1.0 - spine);

	vec3 col = mix(bg, u_stroke_color.rgb, stroke_mask * u_stroke_color.a);
	float alpha = max(u_bg_color.a * outer_mask, stroke_mask * u_stroke_color.a) * base_alpha;
	COLOR = vec4(col, alpha);
}
