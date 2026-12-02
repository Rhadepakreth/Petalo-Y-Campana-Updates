shader_type canvas_item;

// POV Optique du Judas des portes coloniales de San Luto :
// - Lentille circulaire en verre bombé (distorsion fisheye barillet)
// - Anneau de laiton ciselé entourant le cercle
// - Légère aberration chromatique sur les bords et vignettage nocturne

uniform sampler2D screen_tex : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform float lens_radius : hint_range(0.25, 0.48) = 0.41;
uniform float barrel_strength : hint_range(0.2, 1.8) = 0.88;
uniform float chroma_shift : hint_range(0.0, 0.02) = 0.0045;

void fragment() {
	vec2 res = 1.0 / SCREEN_PIXEL_SIZE;
	float aspect = res.x / max(1.0, res.y);

	// Coordonnées centrées corrigées du ratio d'écran -> cercle géométrique parfait !
	vec2 centered = UV - vec2(0.5);
	vec2 metric = vec2(centered.x * aspect, centered.y);
	float dist = length(metric);

	float outer_brass = lens_radius + 0.032;

	if (dist > outer_brass) {
		// Extérieur du judas : obscurité de la porte en bois massif
		float wood_grain = 0.025 + 0.012 * sin(UV.y * 190.0 + sin(UV.x * 24.0) * 2.0);
		COLOR = vec4(vec3(wood_grain, wood_grain * 0.68, wood_grain * 0.42), 1.0);
	} else if (dist > lens_radius) {
		// Anneau biseauté en laiton vieilli autour de la lentille
		float rim_t = (dist - lens_radius) / (outer_brass - lens_radius);
		float bevel = sin(rim_t * 3.14159);
		vec2 norm_dir = normalize(metric + vec2(0.0001));
		float spec_light = clamp(dot(norm_dir, normalize(vec2(-0.6, -0.75))) * 0.5 + 0.5, 0.0, 1.0);
		vec3 brass_dark = vec3(0.18, 0.12, 0.05);
		vec3 brass_bright = vec3(0.82, 0.62, 0.24);
		vec3 ring_col = mix(brass_dark, brass_bright, bevel * (0.45 + 0.55 * pow(spec_light, 2.0)));
		// 4 petits rivets cardinaux sur la monture du judas
		vec2 r_pos = abs(metric);
		float rivet = 1.0 - smoothstep(0.006, 0.011, min(
			distance(r_pos, vec2(lens_radius + 0.016, 0.0)),
			distance(r_pos, vec2(0.0, lens_radius + 0.016))
		));
		ring_col = mix(ring_col, vec3(0.95, 0.78, 0.38), rivet * 0.65);
		COLOR = vec4(ring_col, 1.0);
	} else {
		// Intérieur du cercle optique : distorsion fisheye grand-angle
		float rn = dist / lens_radius; // 0 au centre -> 1 au bord du cercle
		float fisheye_curve = mix(0.58, 1.0 + barrel_strength * 0.28, rn * rn);
		vec2 warped_metric = metric * fisheye_curve;
		vec2 sample_uv = vec2(0.5) + vec2(warped_metric.x / aspect, warped_metric.y);
		sample_uv = clamp(sample_uv, vec2(0.002), vec2(0.998));

		// Dispersion chromatique radiale sur la périphérie du verre épais
		vec2 disp = (metric / max(0.001, lens_radius)) * chroma_shift * (rn * rn);
		float r_ch = texture(screen_tex, clamp(sample_uv + disp, vec2(0.002), vec2(0.998))).r;
		float g_ch = texture(screen_tex, sample_uv).g;
		float b_ch = texture(screen_tex, clamp(sample_uv - disp, vec2(0.002), vec2(0.998))).b;
		vec3 view_col = vec3(r_ch, g_ch, b_ch);

		// Léger reflet courbe sur le verre bombé + vignettage optique doux près de la monture
		float glass_arc = smoothstep(0.72, 0.96, rn) * (1.0 - smoothstep(0.96, 1.0, rn))
			* clamp(dot(normalize(metric + vec2(0.0001)), normalize(vec2(-0.5, -0.8))), 0.0, 1.0);
		view_col += vec3(0.14, 0.13, 0.10) * glass_arc;

		float inner_shadow = 1.0 - smoothstep(0.74, 1.0, rn) * 0.58;
		view_col *= inner_shadow;

		COLOR = vec4(view_col, 1.0);
	}
}
