shader_type canvas_item;

uniform vec4 u_ink_color : source_color = vec4(0.065, 0.052, 0.044, 0.56);
uniform vec4 u_warm_glow : source_color = vec4(0.910, 0.612, 0.220, 0.20);
uniform float u_hover : hint_range(0.0, 1.0) = 0.0;
uniform float u_left_bias : hint_range(0.0, 1.0) = 0.0;
uniform float u_seed = 1.0;

float hash21(vec2 p) {
	p = fract(p * vec2(234.34, 435.345));
	p += dot(p, p + 34.23);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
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
	// Doux lavis d'encre organique : aucun contour, aucun bord droit, aucune tache pincée
	float edge_x = 1.0 - smoothstep(0.18, 0.50, abs(UV.x - mix(0.5, 0.34, u_left_bias)));
	float edge_y = 1.0 - smoothstep(0.12, 0.50, abs(UV.y - 0.5));
	float n = (vnoise(UV * vec2(5.5, 3.8) + vec2(u_seed * 4.1, 1.9)) - 0.5) * 0.14;
	float brush = clamp(edge_x * edge_y + n * edge_x * edge_y, 0.0, 1.0);
	brush = smoothstep(0.04, 0.88, brush);

	float hover_grad = smoothstep(1.0, 0.05, UV.x) * (1.0 - smoothstep(0.14, 0.50, abs(UV.y - 0.5)));
	float hover_alpha = u_hover * u_warm_glow.a * hover_grad * (0.88 + 0.12 * n);

	float ink_alpha = u_ink_color.a * brush;
	float total_alpha = clamp(ink_alpha + hover_alpha, 0.0, 0.90);
	vec3 col = mix(u_ink_color.rgb, u_warm_glow.rgb, clamp(hover_alpha / max(total_alpha, 0.001), 0.0, 1.0));

	COLOR = vec4(col, total_alpha * base_alpha);
}
