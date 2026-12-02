shader_type canvas_item;

uniform vec4 u_center_color : source_color = vec4(0.055, 0.042, 0.034, 0.40);

void fragment() {
	vec2 p = (UV - vec2(0.5, 0.50)) * vec2(1.12, 0.98);
	float r = length(p);
	float w = 1.0 - smoothstep(0.20, 0.72, r);
	COLOR = vec4(u_center_color.rgb, u_center_color.a * w * COLOR.a);
}
