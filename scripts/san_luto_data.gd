class_name SanLutoData
extends RefCounted

# 12 identités complètes pour couvrir les parties de 5 à 12 joueurs
const VILLAGERS := [
	{
		"name": "Don Mateo",
		"title": "L'Horloger",
		"model": "res://assets/kit-dia-de-muertos/el-catrin.glb",
		"color": Color(0.90, 0.68, 0.30),
		"house_color": "ocre",
		"personality": "methodique"
	},
	{
		"name": "Doña Remedios",
		"title": "L'Herboriste",
		"model": "res://assets/kit-dia-de-muertos/grandmother-rebozo.glb",
		"color": Color(0.86, 0.42, 0.62),
		"house_color": "rosa",
		"personality": "prudente"
	},
	{
		"name": "Jacinto",
		"title": "Le Fleuriste",
		"model": "res://assets/kit-dia-de-muertos/flower-vendor.glb",
		"color": Color(0.96, 0.56, 0.14),
		"house_color": "cempasuchil",
		"personality": "sociable"
	},
	{
		"name": "Valentina",
		"title": "La Dame en Deuil",
		"model": "res://assets/kit-dia-de-muertos/la-catrina.glb",
		"color": Color(0.68, 0.45, 0.92),
		"house_color": "anil",
		"personality": "intuitive"
	},
	{
		"name": "Aurelio",
		"title": "Le Musicien",
		"model": "res://assets/kit-dia-de-muertos/skeleton-mariachi.glb",
		"color": Color(0.35, 0.78, 0.62),
		"house_color": "verde",
		"personality": "audacieux"
	},
	{
		"name": "Lupita",
		"title": "La Porteuse de Cierges",
		"model": "res://assets/kit-dia-de-muertos/calavera-child.glb",
		"color": Color(0.42, 0.72, 0.96),
		"house_color": "cielo",
		"personality": "observatrice"
	},
	{
		"name": "Don Prudencio",
		"title": "Le Notaire",
		"model": "res://assets/kit-dia-de-muertos/el-catrin.glb",
		"color": Color(0.92, 0.44, 0.38),
		"house_color": "tezontle",
		"personality": "soupconneux"
	},
	{
		"name": "Catalina",
		"title": "La Tisserande",
		"model": "res://assets/kit-dia-de-muertos/la-catrina.glb",
		"color": Color(0.95, 0.82, 0.45),
		"house_color": "marfil",
		"personality": "sociable"
	},
	{
		"name": "Braulio",
		"title": "Le Maraîcher",
		"model": "res://assets/kit-dia-de-muertos/flower-vendor.glb",
		"color": Color(0.58, 0.84, 0.44),
		"house_color": "manta",
		"personality": "methodique"
	},
	{
		"name": "Doña Soledad",
		"title": "La Gardienne",
		"model": "res://assets/kit-dia-de-muertos/grandmother-rebozo.glb",
		"color": Color(0.80, 0.62, 0.88),
		"house_color": "luto",
		"personality": "prudente"
	},
	{
		"name": "Rodrigo",
		"title": "Le Violoniste",
		"model": "res://assets/kit-dia-de-muertos/skeleton-mariachi.glb",
		"color": Color(0.96, 0.64, 0.42),
		"house_color": "cantera",
		"personality": "audacieux"
	},
	{
		"name": "Marisol",
		"title": "La Veilleuse d'Autel",
		"model": "res://assets/kit-dia-de-muertos/calavera-child.glb",
		"color": Color(0.52, 0.90, 0.82),
		"house_color": "cal",
		"personality": "intuitive"
	}
]

const FIESTA_TASKS := [
	{
		"id": "altar_ofrenda",
		"title": "Garnir la Grande Ofrenda",
		"prompt": "[E] Déposer des fleurs sur la Grande Ofrenda",
		"speech": "Je dispose des œillets d'Inde sur la Grande Ofrenda pour honorer nos défunts."
	},
	{
		"id": "copal_incense",
		"title": "Raviver l'encens de Copal",
		"prompt": "[E] Raviver le brûleur de copal",
		"speech": "La fumée de copal guidera les âmes jusqu'à la place ce soir."
	},
	{
		"id": "pan_de_muerto",
		"title": "Préparer le Pan de Muerto",
		"prompt": "[E] Disposer les pains des morts au marché",
		"speech": "J'arrange le pan de muerto et les calaveras en sucre sur l'étal."
	},
	{
		"id": "veladoras_chapel",
		"title": "Allumer les Veladoras",
		"prompt": "[E] Allumer les cierges de la chapelle",
		"speech": "J'allume des veladoras près du sanctuaire pour protéger le village."
	},
	{
		"id": "carroza_fiesta",
		"title": "Orner le Char de Procession",
		"prompt": "[E] Décorer le char de la fête",
		"speech": "Le char de la procession sera splendide si nous survivons jusqu'à la fête !"
	}
]

static func get_villager_profile(index: int) -> Dictionary:
	return VILLAGERS[posmod(index, VILLAGERS.size())]

static func get_morphology_for_model(model_path: String) -> String:
	var m := model_path.to_lower()
	if "calavera-child" in m:
		return "child_light"
	if "grandmother-rebozo" in m or "la-catrina" in m:
		return "medium_soft"
	if "el-catrin" in m or "flower-vendor" in m:
		return "heavy"
	if "skeleton-mariachi" in m:
		return "medium_boot"
	return "medium_boot"

# Calculateur du temps total estimé de la partie (en secondes) :
# - Un cycle complet = Jour + Transition Procès (1.6s) + Procès + Rituel Campana (3.0s) + Nuit
# - La partie s'achève au plus tard lorsqu'il ne reste plus que 2 survivants (N - 2 éliminations).
#   * Valeur moyenne : ~1.65 élimination par cycle (meurtre nocturne + vote majoritaire certains jours, ou découverte anticipée du Nahual)
#   * Valeur haute (terme complet) : la partie va jusqu'au duel final à 3/2 survivants avec protections/abstentions (~1 élimination/cycle, soit N - 2 cycles complets)
static func estimate_match_durations(player_count: int, day_sec: float, trial_sec: float, night_sec: float) -> Dictionary:
	var n := maxi(5, player_count)
	var cycle_sec := day_sec + 1.6 + trial_sec + 3.0 + night_sec
	var max_cycles := float(maxi(2, n - 2))
	var avg_cycles := clampf(float(n - 2) / 1.65, 1.8, max_cycles)
	var avg_total_sec := avg_cycles * cycle_sec
	var max_total_sec := max_cycles * cycle_sec
	return {
		"cycle_sec": cycle_sec,
		"avg_cycles": avg_cycles,
		"max_cycles": max_cycles,
		"avg_seconds": avg_total_sec,
		"max_seconds": max_total_sec
	}

static func format_duration_minutes(total_seconds: float) -> String:
	var mins := int(floor(total_seconds / 60.0))
	var secs := int(round(fmod(total_seconds, 60.0)))
	if secs == 60:
		mins += 1
		secs = 0
	return "%d min %02d s" % [mins, secs]
