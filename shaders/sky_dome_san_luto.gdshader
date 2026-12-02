shader_type spatial;
render_mode unshaded, cull_front, depth_draw_never, shadows_disabled, ambient_light_disabled, fog_disabled;

// Dôme céleste 3D stylisé de San Luto :
// Dégradé atmosphérique dynamique, disque solaire & couronne Mie, Lune ciselée,
// voûte étoilée scintillante, nuages stylisés low-poly et silhouettes de la Sierra Madre dans la brume.

uniform vec3 u_zenith_color : source_color = vec3(0.16, 0.38, 0.74);
uniform vec3 u_mid_sky_color : source_color = vec3(0.42, 0.64, 0.88);
uniform vec3 u_horizon_color : source_color = vec3(0.94, 0.72, 0.48);
uniform vec3 u_ground_mist_color : source_color = vec3(0.68, 0.56, 0.48);
uniform vec3 u_sun_color : source_color = vec3(1.0, 0.86, 0.56);
uniform vec3 u_sun_dir = vec3(0.45, 0.55, -0.70);
uniform vec3 u_moon_dir = vec3(-0.40, 0.62, 0.67);
uniform float u_night_amount : hint_range(0.0, 1.0) = 0.0;
uniform float u_dusk_amount : hint_range(0.0, 1.0) = 0.0;
uniform float u_cloud_speed = 0.012;

varying vec3 v_local_dir;

float hash21(vec2 p) {
	p = fract(p * vec2(234.34, 435.345));
	p += dot(p, p + 34.23);
	return fract(p.x * p.y);
}

float hash31(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.yzx + 33.33);
	return fract((p.x + p.y) * p.z);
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

float fbm2(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		v += a * noise2(p);
		p = p * 2.04 + vec2(7.1, -3.4);
		a *= 0.5;
	}
	return v;
}

void vertex() {
	v_local_dir = VERTEX;
}

void fragment() {
	vec3 dir = normalize(v_local_dir);
	vec3 s_dir = normalize(u_sun_dir);
	vec3 m_dir = normalize(u_moon_dir);

	// 1. Dégradé céleste multi-bandes (horizon -> mi-hauteur -> zénith)
	float h = clamp(dir.y, 0.0, 1.0);
	vec3 sky = mix(u_horizon_color, u_mid_sky_color, smoothstep(0.0, 0.34, h));
	sky = mix(sky, u_zenith_color, smoothstep(0.24, 0.92, pow(h, 0.72)));

	// 2. Diffusion chaude Mie autour du soleil (particulièrement flamboyante à l'aube et au crépuscule)
	float sun_dot = max(dot(dir, s_dir), 0.0);
	float sun_vis = smoothstep(-0.14, 0.06, s_dir.y);
	vec3 mie_col = mix(u_sun_color, vec3(1.0, 0.42, 0.16), u_dusk_amount * 0.75);
	sky += mie_col * pow(sun_dot, 5.0) * (0.28 + u_dusk_amount * 0.42) * sun_vis;
	sky += mie_col * pow(sun_dot, 36.0) * 0.55 * sun_vis;

	// Disque solaire franc (esthétique stylisée propre)
	float sun_disc = smoothstep(0.9968, 0.9984, dot(dir, s_dir)) * smoothstep(-0.04, 0.03, dir.y);
	sky = mix(sky, vec3(1.0, 0.95, 0.80) * 1.45, sun_disc * sun_vis);

	// 3. Voûte étoilée scintillante & Voie Lactée nocturne
	if (u_night_amount > 0.02 && dir.y > 0.01) {
		vec3 star_grid = dir * 92.0;
		vec3 cell = floor(star_grid);
		vec3 f = fract(star_grid) - 0.5;
		float rnd = hash31(cell);
		if (rnd > 0.968) {
			float dist = length(f);
			float twinkle = 0.72 + 0.28 * sin(TIME * (2.2 + rnd * 4.5) + rnd * 40.0);
			float star_i = smoothstep(0.26, 0.04, dist) * twinkle * smoothstep(0.02, 0.22, dir.y);
			vec3 star_tint = mix(vec3(0.82, 0.90, 1.0), vec3(1.0, 0.88, 0.72), fract(rnd * 17.3));
			sky += star_tint * star_i * u_night_amount * 1.35;
		}
		// Légère bande lactée diagonale
		float mw_band = exp(-pow((dir.x * 0.65 + dir.z * 0.42 - dir.y * 0.30) * 3.2, 2.0));
		float mw_tex = fbm2(dir.xz * 4.5 + vec2(dir.y * 2.0));
		sky += vec3(0.14, 0.19, 0.34) * mw_band * mw_tex * u_night_amount * 0.38 * smoothstep(0.08, 0.45, dir.y);
	}

	// 4. Disque lunaire ciselé & halo argenté
	float moon_vis = smoothstep(-0.06, 0.08, m_dir.y) * smoothstep(0.10, 0.65, u_night_amount + u_dusk_amount * 0.4);
	float moon_dot = max(dot(dir, m_dir), 0.0);
	sky += vec3(0.45, 0.58, 0.88) * pow(moon_dot, 22.0) * 0.32 * moon_vis;
	float moon_disc = smoothstep(0.9978, 0.9988, dot(dir, m_dir)) * smoothstep(0.0, 0.04, dir.y);
	float craters = mix(0.82, 1.05, step(0.48, fbm2(dir.xy * 65.0 + dir.z * 35.0)));
	sky = mix(sky, vec3(0.92, 0.95, 1.0) * craters * 1.25, moon_disc * moon_vis);

	// 5. Nuages vaporeux harmonieux (sans anneaux de postérisation artificiels)
	if (dir.y > 0.02) {
		vec2 cloud_uv = (dir.xz / (dir.y + 0.28)) * 0.72 + vec2(TIME * u_cloud_speed, -TIME * u_cloud_speed * 0.45);
		float c_raw = fbm2(cloud_uv);
		float c_detail = fbm2(cloud_uv * 2.3 + vec2(3.4, -1.9));
		float c_shape = smoothstep(0.52, 0.82, c_raw * 0.75 + c_detail * 0.25);
		float horizon_fade = smoothstep(0.03, 0.24, dir.y);
		float cloud_alpha = clamp(c_shape, 0.0, 1.0) * horizon_fade * mix(0.52, 0.22, u_night_amount);

		vec3 cloud_lit = mix(vec3(0.99, 0.96, 0.92), vec3(1.0, 0.60, 0.30), u_dusk_amount);
		cloud_lit = mix(cloud_lit, vec3(0.20, 0.26, 0.42), u_night_amount);
		vec3 cloud_shade = mix(vec3(0.74, 0.80, 0.90), vec3(0.40, 0.26, 0.46), u_dusk_amount);
		cloud_shade = mix(cloud_shade, vec3(0.07, 0.10, 0.18), u_night_amount);
		float sun_side = smoothstep(0.32, 0.78, c_raw + sun_dot * 0.30);
		vec3 cloud_col = mix(cloud_shade, cloud_lit, sun_side);
		sky = mix(sky, cloud_col, cloud_alpha);
	}

	// 6. Silhouettes lointaines de la Sierra Madre fondues dans le brouillard périphérique !
	float az = atan(dir.x, dir.z);
	float ridge_far = 0.055 + 0.048 * abs(sin(az * 3.0 + 0.7) * 0.6 + cos(az * 7.0 - 1.2) * 0.4);
	float ridge_near = 0.028 + 0.036 * abs(cos(az * 4.0 - 0.5) * 0.65 + sin(az * 9.0 + 2.1) * 0.35);

	vec3 mountain_far_col = mix(mix(vec3(0.42, 0.46, 0.62), vec3(0.32, 0.20, 0.36), u_dusk_amount), vec3(0.05, 0.07, 0.14), u_night_amount);
	mountain_far_col = mix(mountain_far_col, u_horizon_color, 0.55);
	vec3 mountain_near_col = mix(mix(vec3(0.30, 0.33, 0.46), vec3(0.22, 0.14, 0.26), u_dusk_amount), vec3(0.03, 0.05, 0.10), u_night_amount);
	mountain_near_col = mix(mountain_near_col, u_ground_mist_color, 0.42);

	float mask_far = 1.0 - smoothstep(ridge_far - 0.008, ridge_far + 0.008, dir.y);
	float mask_near = 1.0 - smoothstep(ridge_near - 0.006, ridge_near + 0.006, dir.y);
	sky = mix(sky, mountain_far_col, mask_far * smoothstep(-0.08, 0.01, dir.y));
	sky = mix(sky, mountain_near_col, mask_near * smoothstep(-0.10, 0.0, dir.y));

	// 7. Nappe de brume basse raccordant l'horizon au brouillard de bordure du village
	float lower_mist = 1.0 - smoothstep(-0.06, 0.075, dir.y);
	sky = mix(sky, u_ground_mist_color, lower_mist * 0.92);

	ALBEDO = sky;
}
