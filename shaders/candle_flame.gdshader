shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, unshaded;

// Flamme vivante de veladora / cierge mexicain avec oscillation thermique et cœur incandescent
uniform vec3 flame_core : source_color = vec3(1.0, 0.95, 0.76);
uniform vec3 flame_outer : source_color = vec3(1.0, 0.48, 0.08);
uniform float emission_boost : hint_range(1.0, 6.0) = 2.6;

varying float v_height_factor;

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float phase = wp.x * 3.7 + wp.z * 5.3;
	float h = clamp(VERTEX.y * 8.0 + 0.5, 0.0, 1.0);
	v_height_factor = h;
	float sway_x = sin(TIME * 5.4 + phase) * 0.008 * h + sin(TIME * 11.3 + phase * 1.7) * 0.004 * h;
	float sway_z = cos(TIME * 4.8 + phase * 1.3) * 0.008 * h;
	VERTEX.x += sway_x;
	VERTEX.z += sway_z;
	VERTEX.y *= 0.94 + 0.10 * sin(TIME * 7.8 + phase);
}

void fragment() {
	float pulse = 0.88 + 0.12 * sin(TIME * 9.5 + v_height_factor * 4.0);
	vec3 col = mix(flame_core, flame_outer, clamp(v_height_factor * 0.85, 0.0, 1.0));
	ALBEDO = col * emission_boost * pulse;
}
