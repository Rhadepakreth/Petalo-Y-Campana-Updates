shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded, fog_disabled;

// Rideau de brouillard périphérique animé entourant San Luto et matérialisant la limite du monde :
// Fondu de profondeur doux (zéro coupure franche avec le sol ou les murs) + volutes d'encens de copal & brume de vallée.

uniform sampler2D depth_texture : hint_depth_texture, repeat_disable, filter_nearest;

uniform vec3 u_fog_color : source_color = vec3(0.82, 0.74, 0.66);
uniform vec3 u_fog_highlight : source_color = vec3(0.96, 0.84, 0.68);
uniform float u_layer_opacity : hint_range(0.05, 1.0) = 0.68;
uniform float u_soft_depth_distance = 2.4;
uniform float u_wind_speed = 0.08;

varying vec3 v_world_pos;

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

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		v += a * noise2(p);
		p = p * 2.03 + vec2(4.2, -2.7);
		a *= 0.5;
	}
	return v;
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	// Légère ondulation organique des nappes de brume
	float sway = sin(TIME * 0.55 + v_world_pos.x * 0.09 + v_world_pos.z * 0.09) * 0.55;
	VERTEX.x += NORMAL.x * sway;
	VERTEX.z += NORMAL.z * sway;
}

void fragment() {
	// Coordonnées cylindriques autour du village pour des volutes continues sans couture
	float ang = atan(v_world_pos.z - 1.5, v_world_pos.x - 6.0);
	vec2 mist_uv = vec2(ang * 5.5 + TIME * u_wind_speed, v_world_pos.y * 0.16 - TIME * 0.03);
	float billow_a = fbm(mist_uv);
	float billow_b = fbm(mist_uv * 2.1 - vec2(TIME * u_wind_speed * 1.4, 0.0));
	float density = mix(0.55, 1.0, billow_a * 0.65 + billow_b * 0.35);

	// Plus dense près du sol (0..5m), s'effilochant doucement en hauteur et au ras du sol (zéro ligne géométrique !)
	float height_norm = clamp(UV.y, 0.0, 1.0); // UV.y : 0 en bas, 1 en haut
	float vertical_fade = (1.0 - smoothstep(0.28, 0.96, height_norm)) * smoothstep(0.02, 0.16, height_norm);

	// Fondu d'incidence rasante : élimine à 100 % toute silhouette tangentielle droite du cylindre de brume !
	float grazing_fade = smoothstep(0.05, 0.55, abs(dot(normalize(NORMAL), normalize(VIEW))));

	// Soft-depth fade large avec le décor (sol, arbres, murs) : aucune intersection dure !
	float raw_depth = texture(depth_texture, SCREEN_UV).r;
	vec4 upos = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, raw_depth, 1.0);
	float scene_z = -upos.z / max(upos.w, 0.0001);
	float frag_z = -VERTEX.z;
	float depth_fade = smoothstep(0.0, max(u_soft_depth_distance, 0.2), scene_z - frag_z);

	vec3 col = mix(u_fog_color, u_fog_highlight, smoothstep(0.42, 0.82, billow_a) * 0.45);
	ALBEDO = col;
	ALPHA = clamp(u_layer_opacity * density * vertical_fade * grazing_fade * depth_fade, 0.0, 0.96);
}
