shader_type canvas_item;

uniform vec4 u_shadow_color : source_color = vec4(0.065, 0.050, 0.042, 0.78);
uniform vec2 u_shadow_offset_px = vec2(2.5, 3.0);

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.5);
	return fract(p.x * p.y);
}

void fragment() {
	vec4 main_tex = texture(TEXTURE, UV);
	vec2 off_uv = UV - u_shadow_offset_px * TEXTURE_PIXEL_SIZE;
	float sh_a = texture(TEXTURE, off_uv).a * u_shadow_color.a;

	float grain = (hash21(floor(FRAGCOORD.xy * 0.7)) - 0.5) * 0.04;
	vec3 fg_col = main_tex.rgb * (1.0 + grain);
	float fg_a = main_tex.a;

	float out_a = fg_a + sh_a * (1.0 - fg_a);
	vec3 out_col = (fg_col * fg_a + u_shadow_color.rgb * sh_a * (1.0 - fg_a)) / max(out_a, 0.0001);
	COLOR = vec4(out_col, out_a) * COLOR;
}
