shader_type canvas_item;

uniform int u_filled_mode = 0;
uniform vec2 u_rect_size = vec2(420.0, 58.0);
uniform vec4 u_fill_color : source_color = vec4(0.090, 0.078, 0.071, 0.86);
uniform vec4 u_stroke_color : source_color = vec4(0.949, 0.898, 0.812, 1.0);
uniform float u_hover : hint_range(0.0, 1.0) = 0.0;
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
	vec2 sz = max(u_rect_size, vec2(40.0, 24.0));
	vec2 px = UV * sz;
	vec2 half_sz = sz * 0.5;

	// Déformation manuelle façon gouge de linogravure le long des 4 bords
	float n_top = (noise1(px.x * 0.055 + u_seed * 11.3) - 0.5) * 2.2
		+ (noise1(px.x * 0.24 + u_seed * 3.7) - 0.5) * 1.1;
	float n_bot = (noise1(px.x * 0.055 + u_seed * 23.1) - 0.5) * 2.2
		+ (noise1(px.x * 0.24 + u_seed * 9.1) - 0.5) * 1.1;
	float n_left = (noise1(px.y * 0.09 + u_seed * 17.5) - 0.5) * 2.4;
	float n_right = (noise1(px.y * 0.09 + u_seed * 31.2) - 0.5) * 2.4;

	// Entailles franches de ciseau sur les extrémités gauche/droite (clin d'œil à l'illustration)
	float nick_l = exp(-pow((px.y - sz.y * 0.36) * 0.45, 2.0)) * 2.8;
	float nick_r = exp(-pow((px.y - sz.y * 0.64) * 0.45, 2.0)) * 2.8;

	float pad = 4.5;
	float d_left = (px.x - pad) + n_left - nick_l;
	float d_right = (sz.x - pad - px.x) + n_right - nick_r;
	float d_top = (px.y - pad) + n_top;
	float d_bot = (sz.y - pad - px.y) + n_bot;

	// Distance signée intérieure (>0 dedans, <0 dehors)
	float inner_dist = min(min(d_left, d_right), min(d_top, d_bot));
	float outer_mask = smoothstep(-0.9, 0.9, inner_dist);

	// Léger grain de presse typographique
	float grain = noise2(px * 0.42 + u_seed * 5.0);

	if (u_filled_mode == 1) {
		// Tampon plein souci / cempasúchil avec encoches sombres sculptées près des bords
		vec3 col = mix(u_fill_color.rgb, u_fill_color.rgb * 1.16 + vec3(0.05, 0.03, 0.0), u_hover);
		col *= (0.96 + 0.06 * grain);

		// Petites hachures noires gravées horizontales près du bord haut/bas gauche & droite
		float gouge = 0.0;
		float g1 = (1.0 - smoothstep(0.0, 1.4, abs(d_top - 4.0))) * smoothstep(26.0, 28.0, px.x) * (1.0 - smoothstep(68.0, 72.0, px.x));
		float g2 = (1.0 - smoothstep(0.0, 1.3, abs(d_bot - 4.5))) * smoothstep(sz.x - 86.0, sz.x - 82.0, px.x) * (1.0 - smoothstep(sz.x - 30.0, sz.x - 26.0, px.x));
		float g3 = (1.0 - smoothstep(0.0, 1.2, abs(d_top - 7.5))) * smoothstep(sz.x - 54.0, sz.x - 50.0, px.x) * (1.0 - smoothstep(sz.x - 22.0, sz.x - 18.0, px.x));
		gouge = clamp(g1 + g2 + g3, 0.0, 1.0);

		col = mix(col, vec3(0.085, 0.068, 0.056), gouge * 0.85);
		COLOR = vec4(col, u_fill_color.a * outer_mask * base_alpha);
	} else {
		// Tampon encadré : intérieur encre obsidienne + contour gravé crème irrégulier
		float stroke_w = 2.6 + (noise1((px.x + px.y) * 0.14 + u_seed * 4.2) - 0.5) * 0.95;
		float stroke_mask = smoothstep(-0.7, 0.7, inner_dist) * (1.0 - smoothstep(stroke_w - 0.8, stroke_w + 0.8, inner_dist));

		vec3 bg_col = mix(u_fill_color.rgb, vec3(0.24, 0.15, 0.07), u_hover * 0.55);
		vec3 edge_col = mix(u_stroke_color.rgb, vec3(0.922, 0.518, 0.086), u_hover * 0.85);
		edge_col *= (0.95 + 0.06 * grain);

		vec3 col = mix(bg_col, edge_col, stroke_mask);
		float alpha = max(u_fill_color.a * outer_mask, stroke_mask) * base_alpha;
		COLOR = vec4(col, alpha);
	}
}
