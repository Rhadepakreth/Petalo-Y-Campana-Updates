shader_type spatial;
render_mode unshaded, cull_disabled;

// Vitrail colonial mexicain à réseau de plomb (emplomado), facettes polychromes et éclat chaud
// motif_id: 0 = Croix rayonnante, 1 = Soleil Cempasúchil, 2 = Étoile mariale, 3 = Rosace circulaire
uniform int motif_id = 0;
uniform vec3 tint_primary : source_color = vec3(0.96, 0.56, 0.12);
uniform vec3 tint_secondary : source_color = vec3(0.14, 0.42, 0.86);
uniform vec3 tint_accent : source_color = vec3(0.76, 0.16, 0.24);
uniform float glow_strength : hint_range(0.5, 3.5) = 1.75;
uniform float is_round_rose : hint_range(0.0, 1.0) = 0.0;

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.23);
	return fract(p.x * p.y);
}

void fragment() {
	vec2 uv = UV;
	vec2 p = uv * 2.0 - 1.0; // -1..1 centré

	// Grille losange pour l'emplomado du vitrail
	vec2 rot_p = vec2(p.x * 0.7071 - p.y * 0.7071, p.x * 0.7071 + p.y * 0.7071) * 4.5;
	vec2 cell = floor(rot_p);
	vec2 f = fract(rot_p);
	float d_lead = min(min(f.x, 1.0 - f.x), min(f.y, 1.0 - f.y));
	float lead_line = 1.0 - smoothstep(0.045, 0.085, d_lead);

	float h = hash21(cell + float(motif_id) * 13.7);
	vec3 glass_col = mix(tint_secondary, vec3(0.12, 0.54, 0.46), step(0.45, h));
	glass_col = mix(glass_col, tint_accent, step(0.75, h));

	float r = length(p);
	float ang = atan(p.y, p.x);

	if (is_round_rose > 0.5 || motif_id == 3) {
		// Rosace à 12 pétales & anneaux de plomb concentriques
		float sectors = abs(sin(ang * 6.0));
		float spoke_lead = 1.0 - smoothstep(0.03, 0.08, sectors);
		float ring1 = 1.0 - smoothstep(0.025, 0.05, abs(r - 0.34));
		float ring2 = 1.0 - smoothstep(0.025, 0.05, abs(r - 0.68));
		float ring_outer = 1.0 - smoothstep(0.035, 0.06, abs(r - 0.94));
		lead_line = max(lead_line * 0.75, max(max(spoke_lead, ring_outer), max(ring1, ring2)));

		float petal_mask = smoothstep(0.35, 0.85, sectors);
		glass_col = mix(glass_col, tint_primary, smoothstep(0.40, 0.10, r));
		glass_col = mix(glass_col, mix(tint_primary, tint_accent, 0.35), petal_mask * smoothstep(0.30, 0.75, r));
		if (r > 0.96) {
			discard;
		}
	} else if (motif_id == 0) {
		// Croix centrale lumineuse dorée entourée de verres cobalt/cochenille
		float arm_v = (1.0 - step(0.15, abs(p.x))) * (1.0 - step(0.68, abs(p.y + 0.05)));
		float arm_h = (1.0 - step(0.52, abs(p.x))) * (1.0 - step(0.13, abs(p.y + 0.14)));
		float cross_mask = clamp(arm_v + arm_h, 0.0, 1.0);
		float cross_border = max(
			(1.0 - smoothstep(0.018, 0.04, abs(abs(p.x) - 0.15))) * step(abs(p.y + 0.05), 0.70),
			(1.0 - smoothstep(0.018, 0.04, abs(abs(p.y + 0.14) - 0.13))) * step(abs(p.x), 0.54)
		);
		lead_line = max(lead_line, cross_border);
		glass_col = mix(glass_col, tint_primary * 1.18, cross_mask);
	} else if (motif_id == 1) {
		// Soleil Cempasúchil rayonnant
		float rays = smoothstep(0.2, 0.85, cos(ang * 8.0));
		float sun_core = 1.0 - smoothstep(0.28, 0.33, r);
		float sun_ring = 1.0 - smoothstep(0.02, 0.05, abs(r - 0.31));
		lead_line = max(lead_line, sun_ring);
		glass_col = mix(glass_col, mix(tint_accent, tint_primary, rays), smoothstep(0.85, 0.25, r));
		glass_col = mix(glass_col, tint_primary * 1.25, sun_core);
	} else {
		// Étoile mariale à 8 branches
		float star = cos(ang * 4.0);
		float star_rad = 0.26 + 0.34 * abs(star);
		float in_star = 1.0 - smoothstep(star_rad - 0.03, star_rad + 0.03, r);
		float star_edge = 1.0 - smoothstep(0.02, 0.05, abs(r - star_rad));
		lead_line = max(lead_line, star_edge);
		glass_col = mix(glass_col, mix(tint_primary, vec3(0.98, 0.90, 0.68), 0.4), in_star);
	}

	// Bordure arquée en fer noir en haut de la baie
	float arch_edge = max(1.0 - smoothstep(0.0, 0.07, 1.0 - abs(p.x)), 1.0 - smoothstep(0.0, 0.07, 1.0 - abs(p.y)));
	lead_line = max(lead_line, arch_edge);

	// Halo central doux imitant la lumière solaire filtrant à travers le vitrail
	float backlight = 0.72 + 0.58 * exp(-r * r * 1.35) + 0.14 * (0.5 - h);
	vec3 lead_col = vec3(0.04, 0.035, 0.03);
	vec3 final_col = mix(glass_col * backlight * glow_strength, lead_col, clamp(lead_line, 0.0, 1.0));

	ALBEDO = final_col;
}
