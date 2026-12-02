shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// Matériaux architecturaux mexicains fins & cohérents avec la DA low-poly :
// 0 = Terre cuite artisanale (Barro cocido) à joints fins de chaux-sable chauds (zéro quadrillage noir agressif !)
// 1 = Menuiserie en cèdre mexicain ciré (Portes, poutres vigas, mobilier : bois chaud noble, zéro tache blanche !)
// 2 = Faïence émaillée Talavera (Plaques nominatives de maisons et de cierges)
// 3 = Pierre volcanique Cantera taillée à joints fins (Piliers d'église, soubassements, socle d'Ofrenda)

uniform int surface_style : hint_range(0, 3) = 0;
uniform vec3 primary_color : source_color = vec3(0.56, 0.28, 0.18);
uniform vec3 secondary_color : source_color = vec3(0.42, 0.31, 0.24);
uniform vec3 accent_color : source_color = vec3(0.14, 0.26, 0.58);
uniform float wear_amount : hint_range(0.0, 1.0) = 0.35;

varying vec3 v_world_pos;
varying vec3 v_local_pos;
varying vec3 v_world_nrm;
varying vec3 v_local_nrm;
varying vec2 v_uv;

const mat2 OCT_ROT = mat2(vec2(0.80, -0.60), vec2(0.60, 0.80));

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 19.19);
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
	for (int i = 0; i < 3; i++) {
		v += a * noise2(p);
		p = OCT_ROT * p * 2.07 + vec2(5.3, -3.1);
		a *= 0.5;
	}
	return v;
}

void vertex() {
	v_local_pos = VERTEX;
	v_local_nrm = NORMAL;
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_nrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	v_uv = UV;
}

void fragment() {
	if (surface_style == 0) {
		// Dalles de terre cuite (Barro) chaudes en quinconce doux, joints fins sablés (proches en valeur !)
		vec2 uv = v_world_pos.xz * 1.45;
		float row = floor(uv.y);
		vec2 tuv = vec2(uv.x + mod(row, 2.0) * 0.5, uv.y);
		vec2 cid = floor(tuv);
		vec2 f = fract(tuv);

		float edge = min(min(f.x, 1.0 - f.x), min(f.y, 1.0 - f.y));
		float tile_mask = smoothstep(0.018, 0.042, edge);

		float rnd = hash21(cid);
		float warm_shift = hash21(cid + vec2(17.0, 9.0));
		float cloud_patina = fbm(v_world_pos.xz * 0.45);

		// Variations subtiles de cuisson argileuse (ocre cuit, sienne, terre rosée)
		vec3 clay_a = primary_color * mix(0.90, 1.08, rnd);
		vec3 clay_b = mix(primary_color, vec3(0.64, 0.36, 0.21), 0.35) * mix(0.92, 1.06, warm_shift);
		vec3 tile_col = mix(clay_a, clay_b, step(0.5, warm_shift));
		// Légère patine satinée de passage au centre des pièces
		tile_col *= mix(0.93, 1.04, cloud_patina);

		// Mortier de chaux-sable doux (jamais noir !)
		vec3 mortar_col = mix(primary_color * 0.76, secondary_color, 0.55);
		vec3 col = mix(mortar_col, tile_col, tile_mask);

		float bx = (smoothstep(0.015, 0.055, f.x) - smoothstep(0.945, 0.985, f.x)) * 0.35;
		float by = (smoothstep(0.015, 0.055, f.y) - smoothstep(0.945, 0.985, f.y)) * 0.35;
		NORMAL_MAP = normalize(vec3(-bx, -by, 1.0)) * 0.5 + 0.5;
		NORMAL_MAP_DEPTH = 0.32;

		ALBEDO = col;
		ROUGHNESS = mix(0.88, mix(0.56, 0.72, cloud_patina), tile_mask);
		SPECULAR = 0.25;

	} else if (surface_style == 1) {
		// Bois colonial massif en coordonnées LOCALES de l'objet (suit la rotation des portes qui s'ouvrent !)
		vec2 luv = abs(v_local_nrm.y) > 0.5
			? vec2(v_local_pos.x * 2.2, v_local_pos.z * 0.8)
			: vec2((v_local_pos.x + v_local_pos.z) * 3.2, v_local_pos.y * 1.15);

		float plank_id = floor(luv.x);
		float pf = fract(luv.x);
		// Rainure fine et discrète entre lames de cèdre
		float groove = smoothstep(0.0, 0.025, pf) * smoothstep(1.0, 0.975, pf);

		// Veinage longitudinal doux et naturel sans zébrures agressives
		float wave = fbm(vec2(luv.x * 2.2, luv.y * 1.6));
		float grain = sin((luv.y * 14.0 + wave * 3.8 + hash21(vec2(plank_id, 4.0)) * 6.28)) * 0.5 + 0.5;
		float fine = noise2(vec2(luv.x * 22.0, luv.y * 5.5));

		vec3 wood = mix(secondary_color, primary_color, 0.35 + 0.52 * (grain * 0.65 + fine * 0.35));
		wood *= mix(0.92, 1.06, hash21(vec2(plank_id, 11.0)));
		wood *= mix(0.68, 1.0, groove);

		// Légère patine plus chaude à hauteur de main / bas de porte
		float lower_rub = (1.0 - smoothstep(0.0, 0.45, max(0.0, v_world_pos.y - 0.28))) * wear_amount * 0.18;
		wood = mix(wood, wood * 0.76, lower_rub);

		float nx = (grain - 0.5) * 0.28 + (1.0 - groove) * 0.45;
		NORMAL_MAP = normalize(vec3(-nx, 0.0, 1.0)) * 0.5 + 0.5;
		NORMAL_MAP_DEPTH = 0.28;

		ALBEDO = wood;
		ROUGHNESS = mix(0.84, 0.58 + (0.5 - grain) * 0.12, groove);
		SPECULAR = 0.28;

	} else if (surface_style == 2) {
		// Faïence Talavera émaillée propre à filet bleu cobalt & ocre
		vec2 uv = v_uv;
		vec2 border = min(uv, 1.0 - uv);
		float edge_d = min(border.x, border.y);
		float glaze_var = fbm(uv * 5.0);

		vec3 col = primary_color * mix(0.96, 1.03, glaze_var);
		if (edge_d < 0.065) {
			col = accent_color;
		} else if (edge_d > 0.085 && edge_d < 0.105) {
			col = secondary_color;
		}

		ALBEDO = col;
		ROUGHNESS = 0.28;
		SPECULAR = 0.52;

	} else {
		// Pierre de taille Cantera à joints fins et grain volcanique doux (zéro brique cartoon !)
		vec3 bw = pow(abs(v_world_nrm), vec3(5.0));
		bw /= max(0.0001, bw.x + bw.y + bw.z);
		vec2 suv = (v_world_pos.zy * bw.x + v_world_pos.xz * bw.y + v_world_pos.xy * bw.z) * vec2(1.15, 1.85);

		float row = floor(suv.y);
		suv.x += mod(row, 2.0) * 0.5;
		vec2 cid = floor(suv);
		vec2 f = fract(suv);

		float jx = smoothstep(0.012, 0.032, f.x) * smoothstep(0.988, 0.968, f.x);
		float jy = smoothstep(0.016, 0.040, f.y) * smoothstep(0.984, 0.960, f.y);
		float block_mask = jx * jy;

		float stone_grain = fbm(suv * 4.5);
		float fine_pores = noise2(suv * 18.0);
		vec3 stone = primary_color * mix(0.92, 1.07, hash21(cid)) * mix(0.94, 1.06, stone_grain);

		float low_patina = (1.0 - smoothstep(0.0, 0.55, max(0.0, v_world_pos.y))) * 0.18;
		stone = mix(stone, stone * 0.78, low_patina);

		vec3 joint_col = mix(primary_color * 0.80, secondary_color, 0.45);
		vec3 col = mix(joint_col, stone, block_mask);

		float nx = (fine_pores - 0.5) * 0.25 + (1.0 - jx) * 0.40;
		float ny = (stone_grain - 0.5) * 0.25 + (1.0 - jy) * 0.40;
		NORMAL_MAP = normalize(vec3(-nx, -ny, 1.0)) * 0.5 + 0.5;
		NORMAL_MAP_DEPTH = 0.30;

		ALBEDO = col;
		ROUGHNESS = clamp(0.84 + (0.5 - fine_pores) * 0.10, 0.74, 0.95);
		SPECULAR = 0.18;
	}
}
