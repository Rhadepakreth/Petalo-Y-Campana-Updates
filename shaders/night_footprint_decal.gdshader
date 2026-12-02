shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled;

// Empreinte de botte coloniale imprimée dans la poussière du village (zéro bord carré !)
uniform float foot_side = 1.0; // -1.0 pied gauche, +1.0 pied droit
uniform vec3 dust_tint : source_color = vec3(0.11, 0.08, 0.05);
uniform vec3 rim_tint : source_color = vec3(0.56, 0.44, 0.30);
uniform float is_petal_walker : hint_range(0.0, 1.0) = 0.0;

float sd_ellipse(vec2 p, vec2 r) {
	return length(p / r) - 1.0;
}

float boot_sdf(vec2 uv) {
	// Leger galbe anatomique asymétrique gauche/droite
	float arch_curve = sin((uv.y - 0.5) * 3.14159) * 0.032 * foot_side;
	vec2 q = vec2(uv.x - arch_curve, uv.y);

	// Avant-pied (semelle de cuir effilée vers la pointe y=0.14, pincée à la voûte y=0.54)
	float sole_width = mix(0.19, 0.225, smoothstep(0.16, 0.42, q.y));
	sole_width = mix(sole_width, 0.125, smoothstep(0.46, 0.62, q.y));
	float front_sole = sd_ellipse(q - vec2(0.50 + 0.018 * foot_side, 0.36), vec2(sole_width, 0.235));

	// Talon ferré séparé
	float heel = sd_ellipse(q - vec2(0.50 - 0.015 * foot_side, 0.77), vec2(0.165, 0.125));

	return min(front_sole, heel);
}

void fragment() {
	float d = boot_sdf(UV);

	// Silhouette stricte : ALPHA nul partout hors de l'empreinte + fin bourrelet de poussière
	float imprint = 1.0 - smoothstep(-0.08, 0.06, d);
	float displaced_rim = exp(-pow(max(d - 0.05, 0.0) / 0.16, 2.0)) * smoothstep(-0.02, 0.09, d) * 0.56;

	// Stries subtiles de semelle sur la plante
	float tread = 0.85 + 0.15 * sin(UV.y * 46.0);
	vec3 base_col = mix(rim_tint, dust_tint * tread, imprint);
	// Légère poudre d'or/souci incrustée dans le sillage d'El Curandero
	base_col = mix(base_col, vec3(0.88, 0.48, 0.08), is_petal_walker * displaced_rim * 0.72);

	float alpha = clamp(imprint * 0.84 + displaced_rim, 0.0, 0.90);
	if (alpha < 0.015) {
		discard;
	}

	// Micro-normal en creux pour attraper la lune et les réverbères
	float eps = 0.012;
	float hx = boot_sdf(UV + vec2(eps, 0.0)) - d;
	float hy = boot_sdf(UV + vec2(0.0, eps)) - d;
	NORMAL_MAP = normalize(vec3(-hx * 1.4, -hy * 1.4, 1.0)) * 0.5 + 0.5;
	NORMAL_MAP_DEPTH = 0.45;

	ALBEDO = base_col;
	ROUGHNESS = 0.94;
	SPECULAR = 0.08;
	ALPHA = alpha;
}
