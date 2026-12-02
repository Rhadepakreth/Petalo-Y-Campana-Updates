shader_type canvas_item;

// Réticule 2D diégétique discret :
// - Repos (hover_blend = 0) : minuscule point ivoire translucide quasi-invisible.
// - Survol d'objet interactif (hover_blend = 1) : fin anneau doré chaud naturel, sans texte 3D.

uniform float hover_blend : hint_range(0.0, 1.0) = 0.0;
uniform vec4 idle_color : source_color = vec4(0.98, 0.93, 0.82, 0.50);
uniform vec4 active_gold : source_color = vec4(1.0, 0.78, 0.28, 0.88);

void fragment() {
	vec2 p = (UV - vec2(0.5)) * 2.0; // -1..+1 sur un carré de 26x26 px
	float r = length(p);

	// Point central discret au repos (se réduit légèrement quand l'anneau s'ouvre)
	float dot_r = mix(0.15, 0.08, hover_blend);
	float center_dot = 1.0 - smoothstep(dot_r - 0.05, dot_r + 0.05, r);

	// Anneau doré fin qui s'épanouit au survol d'une interaction
	float ring_radius = mix(0.24, 0.64, hover_blend);
	float ring_half_w = 0.068;
	float ring = 1.0 - smoothstep(ring_half_w - 0.035, ring_half_w + 0.035, abs(r - ring_radius));
	ring *= smoothstep(0.02, 0.25, hover_blend);

	// Halo intérieur imperceptible (chaleur de bougie)
	float soft_glow = exp(-pow((r - ring_radius) * 5.2, 2.0)) * 0.22 * hover_blend;

	vec3 col = mix(idle_color.rgb, active_gold.rgb, clamp(hover_blend * 1.15, 0.0, 1.0));
	float alpha = max(center_dot * mix(idle_color.a, active_gold.a * 0.65, hover_blend), (ring + soft_glow) * active_gold.a);

	COLOR = vec4(col, clamp(alpha, 0.0, 1.0));
}
