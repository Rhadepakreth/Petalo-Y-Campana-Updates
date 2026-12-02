shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// Shader architectural sobre et précis pour les maisons coloniales & murs à la chaux de San Luto :
// - Respecte chaque matériau natif encodé dans les couleurs de sommets de colonial-house.glb
//   (chaux peinte, soubassement blanc, pierre cantera, menuiseries en bois, fer forgé, vitres).
// - ZÉRO tache aléatoire au milieu des murs, ZÉRO marbrure répétitive :
//   grain minéral velouté subtil + usure naturelle strictement localisée au pied des murs et sous les corniches.

uniform bool use_vertex_color = true;
uniform vec3 paint_color : source_color = vec3(0.79, 0.52, 0.22);
uniform vec3 fallback_stucco : source_color = vec3(0.90, 0.85, 0.76);
uniform vec3 ground_dust_color : source_color = vec3(0.38, 0.29, 0.21);
uniform float plaster_grain_strength : hint_range(0.0, 0.15) = 0.042;
uniform float base_dirt_strength : hint_range(0.0, 0.60) = 0.26;
uniform float base_dirt_height : hint_range(0.15, 1.40) = 0.58;
uniform float floor_y_offset = 0.0;
uniform float window_night_glow : hint_range(0.0, 1.5) = 0.0;

varying vec3 v_world_pos;
varying vec3 v_local_pos;
varying vec3 v_world_nrm;

// Rotation inter-octaves pour briser toute répétition directionnelle
const mat2 OCT_ROT = mat2(vec2(0.80, -0.60), vec2(0.60, 0.80));

float hash21(vec2 p) {
	p = fract(p * vec2(234.17, 567.89));
	p += dot(p, p + 33.41);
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
		p = OCT_ROT * p * 2.03 + vec2(13.7, -7.9);
		a *= 0.5;
	}
	return v;
}

void vertex() {
	v_local_pos = VERTEX;
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_nrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 vcol = COLOR.rgb;
	vec3 col = use_vertex_color ? vcol : fallback_stucco;

	// Détection précise des matériaux encodés dans colonial-house.glb (espace linéaire)
	float is_paint = 0.0;
	float is_iron = 0.0;
	float is_pane = 0.0;
	float is_timber = 0.0;
	float is_stone = 0.0;

	if (use_vertex_color) {
		// Zone 'paint' par défaut (#d94f8c -> linéaire ~ (0.694, 0.078, 0.262))
		is_paint = 1.0 - smoothstep(0.06, 0.20, distance(vcol, vec3(0.694, 0.078, 0.262)));
		// Zone 'iron' (#2a2a30 -> linéaire ~ (0.023, 0.023, 0.028))
		is_iron = 1.0 - smoothstep(0.015, 0.045, distance(vcol, vec3(0.023, 0.023, 0.028)));
		// Zone 'pane' vitres (#1e2a4d -> linéaire ~ (0.013, 0.023, 0.074))
		is_pane = 1.0 - smoothstep(0.018, 0.050, distance(vcol, vec3(0.013, 0.023, 0.074)));
		// Zone 'timber' boiseries/volets (#7a5335 -> linéaire ~ (0.195, 0.084, 0.036))
		is_timber = 1.0 - smoothstep(0.025, 0.075, distance(vcol, vec3(0.195, 0.084, 0.036)));
		// Zone 'trim' / 'stone' cantera (#56504a / #7d7568)
		float d_trim = min(distance(vcol, vec3(0.093, 0.080, 0.068)), distance(vcol, vec3(0.205, 0.178, 0.141)));
		is_stone = 1.0 - smoothstep(0.03, 0.09, d_trim);

		col = mix(col, paint_color, is_paint);
	}

	// Coordonnées triplanaires continues sans étirement
	vec3 bw = pow(abs(v_world_nrm), vec3(5.0));
	bw /= max(0.0001, bw.x + bw.y + bw.z);
	vec2 uv_tri = v_world_pos.zy * bw.x + v_world_pos.xz * bw.y + v_world_pos.xy * bw.z;

	if (is_iron > 0.5) {
		// Fer forgé mat artisanal (balcons, grilles rejas)
		float forge_grain = noise2(uv_tri * 24.0);
		ALBEDO = col * mix(0.92, 1.12, forge_grain);
		METALLIC = 0.35;
		ROUGHNESS = 0.56;
		SPECULAR = 0.35;
	} else if (is_pane > 0.5) {
		// Vitres sombres à reflets doux + lueur intérieure chaude au crépuscule / nuit
		ALBEDO = mix(col, vec3(0.95, 0.62, 0.24), clamp(window_night_glow * 0.45, 0.0, 0.65));
		EMISSION = vec3(1.0, 0.64, 0.22) * window_night_glow * 0.55;
		METALLIC = 0.15;
		ROUGHNESS = 0.18;
		SPECULAR = 0.72;
	} else if (is_timber > 0.5) {
		// Volets, cadres & porte arrière en cèdre ciré à veinage vertical fin
		float grain_v = fbm(vec2(uv_tri.x * 14.0, uv_tri.y * 2.2));
		float plank_line = smoothstep(0.02, 0.06, fract(uv_tri.x * 4.5)) * smoothstep(0.98, 0.94, fract(uv_tri.x * 4.5));
		vec3 wood_col = col * mix(0.84, 1.14, grain_v) * mix(0.72, 1.0, plank_line);
		ALBEDO = wood_col;
		ROUGHNESS = 0.68;
		SPECULAR = 0.26;
		float hx_w = (grain_v - 0.5) * 0.35;
		NORMAL_MAP = normalize(vec3(-hx_w, 0.0, 1.0)) * 0.5 + 0.5;
		NORMAL_MAP_DEPTH = 0.28;
	} else {
		// Chaux mexicaine veloutée (paint / dado / intérieur) & pierre Cantera taillée
		float broad_wash = fbm(uv_tri * 0.55);
		float med_trowel = fbm(uv_tri * 2.4);
		float fine_chalk = noise2(uv_tri * 19.0);

		// Nuance très douce du badigeon à la chaux (±4 % max : aspect artisanal soigné, zéro tache léopard !)
		float grain_amp = mix(plaster_grain_strength, plaster_grain_strength * 0.7, is_stone);
		col *= 1.0 + ((broad_wash - 0.5) * 1.1 + (med_trowel - 0.5) * 0.6 + (fine_chalk - 0.5) * 0.35) * grain_amp * 2.0;

		// Usure naturelle STRICTEMENT LOCALISÉE :
		// 1) Remontée capillaire & poussière d'ocre uniquement au ras du sol / plancher (hauteur monde continue sans raccord CSG) !
		float rel_y = max(0.0, v_world_pos.y - floor_y_offset);
		float irreg_h = base_dirt_height * (0.72 + 0.52 * broad_wash);
		float ground_patina = (1.0 - smoothstep(0.02, irreg_h, rel_y)) * base_dirt_strength;
		// Fin liseré minéral juste à la frange d'humidité basse (rel_y < 0.32m)
		float low_tide_edge = exp(-pow((rel_y - irreg_h * 0.55) / 0.09, 2.0)) * base_dirt_strength * 0.28 * step(0.52, med_trowel);
		col = mix(col, ground_dust_color * mix(0.82, 1.05, med_trowel), clamp(ground_patina + low_tide_edge, 0.0, 0.65));

		// 2) Légère patine sous les corniches hautes et sur les dessus de pierre exposés à la pluie
		float under_eave = smoothstep(2.75, 3.35, rel_y) * (use_vertex_color ? 0.0 : 0.10) * med_trowel;
		float top_dust = smoothstep(0.65, 0.95, v_world_nrm.y) * 0.10;
		col *= (1.0 - under_eave);
		col = mix(col, ground_dust_color * 1.25, top_dust);

		// Micro-relief subtil de chaux brossée / pierre poreuse (jamais granuleux ni baveux)
		float eps = 0.02;
		float h0 = med_trowel * 0.65 + fine_chalk * 0.35;
		float hx = (fbm((uv_tri + vec2(eps, 0.0)) * 2.4) * 0.65 + noise2((uv_tri + vec2(eps, 0.0)) * 19.0) * 0.35) - h0;
		float hy = (fbm((uv_tri + vec2(0.0, eps)) * 2.4) * 0.65 + noise2((uv_tri + vec2(0.0, eps)) * 19.0) * 0.35) - h0;
		NORMAL_MAP = normalize(vec3(-hx * 1.1, -hy * 1.1, 1.0)) * 0.5 + 0.5;
		NORMAL_MAP_DEPTH = mix(0.24, 0.32, is_stone);

		ALBEDO = col;
		ROUGHNESS = clamp(mix(0.88, 0.82, is_stone) + (0.5 - fine_chalk) * 0.08, 0.72, 0.96);
		SPECULAR = 0.16;
	}
}
