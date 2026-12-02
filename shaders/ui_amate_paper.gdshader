shader_type canvas_item;

uniform vec2 u_rect_size = vec2(520.0, 420.0);
uniform vec4 u_paper_color : source_color = vec4(0.082, 0.066, 0.056, 0.95);
uniform vec4 u_fiber_tint : source_color = vec4(0.145, 0.115, 0.092, 1.0);
uniform float u_deckle_px : hint_range(2.0, 24.0) = 9.0;
uniform float u_picado_header : hint_range(0.0, 1.0) = 0.0;
uniform float u_center_crease : hint_range(0.0, 1.0) = 0.0;
uniform float u_seed = 1.0;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		v += a * vnoise(p);
		p = p * 2.07 + vec2(17.3, 9.2);
		a *= 0.5;
	}
	return v;
}

void fragment() {
	float base_alpha = COLOR.a;
	vec2 px = UV * max(u_rect_size, vec2(32.0));
	vec2 half_sz = u_rect_size * 0.5;
	vec2 q = abs(px - half_sz) - (half_sz - vec2(u_deckle_px + 3.0));

	// Rounded organic corner field (signed distance inside box < 0)
	float corner_r = 10.0;
	float box_sdf = length(max(q + vec2(corner_r), vec2(0.0))) + min(max(q.x + corner_r, q.y + corner_r), 0.0) - corner_r;

	// Multi-scale deckle tear strictly inside quad bounds
	float n_macro = (fbm(px * 0.038 + vec2(u_seed * 13.7, u_seed * 5.3)) - 0.5) * 2.0;
	float n_micro = (fbm(px * 0.19 + vec2(u_seed * 29.1, 3.7)) - 0.5) * 2.0;
	float tear = (n_macro * 0.65 + n_micro * 0.35) * (u_deckle_px * 0.82);

	// Optional subtle book spine notch at center top/bottom
	float spine_dist = abs(px.x - half_sz.x);
	float spine_notch = u_center_crease * exp(-spine_dist * 0.09) * 3.5;

	float edge_sdf = box_sdf - tear + spine_notch;
	float paper_mask = 1.0 - smoothstep(-2.2, 2.2, edge_sdf);

	// Delicate Papel Picado perforation frieze near top edge
	float picado_mask = 1.0;
	if (u_picado_header > 0.5 && px.x > 40.0 && px.x < (u_rect_size.x - 40.0)) {
		float frieze_y = px.y - (u_deckle_px + 16.0);
		if (abs(frieze_y) < 10.0) {
			float cell = 28.0;
			float local_x = mod(px.x - half_sz.x + cell * 0.5, cell) - cell * 0.5;
			float diamond = abs(local_x) + abs(frieze_y);
			float cut_main = 1.0 - smoothstep(2.9, 3.7, diamond);
			float pinhole_l = 1.0 - smoothstep(1.1, 1.7, length(vec2(local_x + 9.0, frieze_y)));
			float pinhole_r = 1.0 - smoothstep(1.1, 1.7, length(vec2(local_x - 9.0, frieze_y)));
			float cut = clamp(cut_main + pinhole_l * 0.85 + pinhole_r * 0.85, 0.0, 1.0);
			picado_mask = 1.0 - cut * 0.88;
		}
	}

	// Amate bark fiber texture (warm horizontal + diagonal cotton fibers)
	float fiber_h = fbm(vec2(px.x * 0.06, px.y * 0.32) + u_seed * 7.1);
	float fiber_d = fbm(vec2((px.x + px.y) * 0.14, (px.x - px.y) * 0.04) + 11.4);
	float grain = clamp(fiber_h * 0.65 + fiber_d * 0.35, 0.0, 1.0);

	vec3 col = mix(u_paper_color.rgb, u_fiber_tint.rgb, grain * 0.24);
	// Soft smoked edge vignette (no border line, purely tonal warmth)
	float inner_vig = smoothstep(-36.0, -2.0, edge_sdf);
	col *= mix(1.0, 0.82, inner_vig);

	// Center spine fold shading when open as a 2-page notebook
	float crease_shade = u_center_crease * exp(-spine_dist * 0.075) * 0.32;
	col *= (1.0 - crease_shade);

	COLOR = vec4(col, u_paper_color.a * paper_mask * picado_mask * base_alpha);
}
