class_name SanLutoLinocutIcons
extends RefCounted

# Bibliothèque d'icônes gravées (style linogravure / grabado Posada) en 3 tons cohérents :
# Crème os #F2E5CF · Souci #EB8416 · Encre obsidienne #171412

static var _cache: Dictionary = {}

static func _render_svg(key: String, svg_body: String, target_px: int, base_dim: float = 128.0) -> Texture2D:
	var cache_k := "%s_%d" % [key, target_px]
	if _cache.has(cache_k):
		return _cache[cache_k] as Texture2D

	var img := Image.new()
	var scale := maxf(1.0, float(target_px) / base_dim)
	var err := img.load_svg_from_string(svg_body, scale)
	if err != OK or img.is_empty():
		img = Image.create(target_px, target_px, false, Image.FORMAT_RGBA8)
		img.fill(Color(0.922, 0.518, 0.086, 1.0))
	var tex := ImageTexture.create_from_image(img)
	_cache[cache_k] = tex
	return tex

static func bell_title_icon(size_px: int = 72) -> Texture2D:
	var svg := """<svg xmlns="http://www.w3.org/2000/svg" width="128" height="128" viewBox="0 0 128 128">
  <circle cx="64" cy="18" r="9" fill="none" stroke="#F2E5CF" stroke-width="7"/>
  <path d="M64 25 C42 25 32 45 30 74 L21 96 L107 96 L98 74 C96 45 86 25 64 25 Z" fill="#F2E5CF" stroke="#171412" stroke-width="3"/>
  <path d="M47 84 C49 52 54 38 64 38 C74 38 79 52 81 84 Z" fill="#171412"/>
  <path d="M64 44 L58 84 L70 84 Z" fill="#F2E5CF"/>
  <path d="M24 91 L104 91" stroke="#171412" stroke-width="4" stroke-linecap="round"/>
  <circle cx="64" cy="109" r="9" fill="#F2E5CF" stroke="#171412" stroke-width="3"/>
</svg>"""
	return _render_svg("bell_title", svg, size_px)

static func petal_title_icon(size_px: int = 48) -> Texture2D:
	var svg := """<svg xmlns="http://www.w3.org/2000/svg" width="128" height="128" viewBox="0 0 128 128">
  <g transform="rotate(-28 64 64)">
    <path d="M64 14 C86 30 96 62 84 94 C78 108 69 116 64 118 C59 116 50 108 44 94 C32 62 42 30 64 14 Z" fill="#EB8416" stroke="#171412" stroke-width="3"/>
    <path d="M64 14 L56 26 L64 23 L72 28 Z" fill="#171412"/>
    <path d="M64 34 C61 58 62 84 64 110" fill="none" stroke="#171412" stroke-width="4.5" stroke-linecap="round"/>
    <path d="M51 52 C55 68 58 86 61 102" fill="none" stroke="#171412" stroke-width="3.5" stroke-linecap="round"/>
    <path d="M77 56 C73 72 70 88 67 102" fill="none" stroke="#171412" stroke-width="3.5" stroke-linecap="round"/>
  </g>
</svg>"""
	return _render_svg("petal_title", svg, size_px)

static func sun_settings_icon(size_px: int = 64) -> Texture2D:
	var svg := """<svg xmlns="http://www.w3.org/2000/svg" width="128" height="128" viewBox="0 0 128 128">
  <polygon points="64,6 72,24 85,10 86,29 103,20 96,38 115,36 102,51 121,55 104,64 121,73 102,77 115,92 96,90 103,108 86,99 85,118 72,104 64,122 56,104 43,118 42,99 25,108 32,90 13,92 26,77 7,73 24,64 7,55 26,51 13,36 32,38 25,20 42,29 43,10 56,24" fill="#EB8416" stroke="#171412" stroke-width="2.5"/>
  <circle cx="64" cy="64" r="34" fill="#EB8416" stroke="#171412" stroke-width="5"/>
  <path d="M46 53 C50 48 56 48 59 52" fill="none" stroke="#171412" stroke-width="3.2" stroke-linecap="round"/>
  <path d="M69 52 C72 48 78 48 82 53" fill="none" stroke="#171412" stroke-width="3.2" stroke-linecap="round"/>
  <ellipse cx="53" cy="59" rx="4.5" ry="3" fill="#171412"/>
  <ellipse cx="75" cy="59" rx="4.5" ry="3" fill="#171412"/>
  <path d="M64 56 L62 69 L66 71" fill="none" stroke="#171412" stroke-width="2.8" stroke-linecap="round"/>
  <path d="M55 78 C60 82 68 82 73 78" fill="none" stroke="#171412" stroke-width="3" stroke-linecap="round"/>
</svg>"""
	return _render_svg("sun_settings", svg, size_px)

static func grimoire_credits_icon(size_px: int = 64) -> Texture2D:
	var svg := """<svg xmlns="http://www.w3.org/2000/svg" width="128" height="128" viewBox="0 0 128 128">
  <polygon points="62,100 56,120 65,114 73,120 71,100" fill="#EB8416" stroke="#171412" stroke-width="2"/>
  <path d="M26 24 L36 16 L98 16 L98 98 L88 106 L26 106 Z" fill="#F2E5CF" stroke="#171412" stroke-width="3.5"/>
  <path d="M36 16 L36 98 L98 98" fill="none" stroke="#171412" stroke-width="3.5"/>
  <path d="M26 36 L36 28 M26 54 L36 46 M26 72 L36 64 M26 90 L36 82" stroke="#171412" stroke-width="3.5"/>
  <rect x="43" y="24" width="48" height="66" fill="none" stroke="#171412" stroke-width="2.5"/>
  <circle cx="67" cy="52" r="14" fill="#171412"/>
  <rect x="59" y="61" width="16" height="9" rx="2" fill="#171412"/>
  <circle cx="62" cy="51" r="3.2" fill="#F2E5CF"/>
  <circle cx="72" cy="51" r="3.2" fill="#F2E5CF"/>
  <path d="M67 55 L65 59 L69 59 Z" fill="#F2E5CF"/>
  <path d="M62 65 L62 70 M67 65 L67 70 M72 65 L72 70" stroke="#F2E5CF" stroke-width="1.8"/>
</svg>"""
	return _render_svg("grimoire_credits", svg, size_px)

static func gates_quit_icon(size_px: int = 64) -> Texture2D:
	var svg := """<svg xmlns="http://www.w3.org/2000/svg" width="128" height="128" viewBox="0 0 128 128">
  <path d="M12 104 C16 86 22 76 26 72 C24 86 24 96 26 104 Z" fill="#F2E5CF"/>
  <path d="M116 104 C112 86 106 76 102 72 C104 86 104 96 102 104 Z" fill="#F2E5CF"/>
  <path d="M22 104 L22 36 C28 24 44 20 56 28 L56 104 Z" fill="none" stroke="#F2E5CF" stroke-width="5"/>
  <path d="M33 26 L33 104 M44 24 L44 104" stroke="#F2E5CF" stroke-width="3.5"/>
  <path d="M22 66 L56 66 M22 96 L56 96" stroke="#F2E5CF" stroke-width="4.5"/>
  <path d="M72 104 L72 28 C84 20 100 24 106 36 L106 104 Z" fill="none" stroke="#F2E5CF" stroke-width="5"/>
  <path d="M84 24 L84 104 M95 26 L95 104" stroke="#F2E5CF" stroke-width="3.5"/>
  <path d="M72 66 L106 66 M72 96 L106 96" stroke="#F2E5CF" stroke-width="4.5"/>
  <polygon points="33,16 30,24 36,24" fill="#F2E5CF"/>
  <polygon points="44,14 41,22 47,22" fill="#F2E5CF"/>
  <polygon points="84,14 81,22 87,22" fill="#F2E5CF"/>
  <polygon points="95,16 92,24 98,24" fill="#F2E5CF"/>
  <circle cx="52" cy="60" r="4" fill="#EB8416"/>
  <circle cx="76" cy="60" r="4" fill="#EB8416"/>
</svg>"""
	return _render_svg("gates_quit", svg, size_px)

static func candle_vela_icon(size_px: int = 48) -> Texture2D:
	var svg := """<svg xmlns="http://www.w3.org/2000/svg" width="128" height="128" viewBox="0 0 128 128">
  <path d="M64 12 C75 26 78 38 72 46 C69 50 59 50 56 46 C50 38 53 26 64 12 Z" fill="#EB8416" stroke="#171412" stroke-width="2.5"/>
  <path d="M64 26 C68 33 67 40 64 43 C61 40 60 33 64 26 Z" fill="#F2E5CF"/>
  <line x1="64" y1="48" x2="64" y2="55" stroke="#171412" stroke-width="3.5"/>
  <path d="M44 56 L84 56 L84 110 L44 110 Z" fill="#F2E5CF" stroke="#171412" stroke-width="3.5"/>
  <path d="M52 56 L52 74 C52 78 57 78 57 74 L57 62 M71 56 L71 80 C71 84 76 84 76 80 L76 62" fill="none" stroke="#171412" stroke-width="3" stroke-linecap="round"/>
  <path d="M36 112 L92 112" stroke="#F2E5CF" stroke-width="6" stroke-linecap="round"/>
  <path d="M42 22 L49 27 M86 22 L79 27 M38 38 L46 39 M90 38 L82 39" stroke="#EB8416" stroke-width="3.5" stroke-linecap="round"/>
</svg>"""
	return _render_svg("candle_vela", svg, size_px)

static func speech_scroll_icon(size_px: int = 48) -> Texture2D:
	var svg := """<svg xmlns="http://www.w3.org/2000/svg" width="128" height="128" viewBox="0 0 128 128">
  <path d="M24 94 C22 72 34 46 60 34 C84 23 106 32 108 54 C110 74 96 90 78 88 C66 86 60 76 64 66 C68 58 78 58 80 64" fill="none" stroke="#F2E5CF" stroke-width="11" stroke-linecap="round"/>
  <path d="M24 94 C22 72 34 46 60 34 C84 23 106 32 108 54 C110 74 96 90 78 88" fill="none" stroke="#171412" stroke-width="3" stroke-linecap="round"/>
  <circle cx="80" cy="64" r="7" fill="#EB8416" stroke="#171412" stroke-width="2.5"/>
  <polygon points="18,98 34,86 38,104" fill="#EB8416"/>
</svg>"""
	return _render_svg("speech_scroll", svg, size_px)

static func moon_night_icon(size_px: int = 48) -> Texture2D:
	var svg := """<svg xmlns="http://www.w3.org/2000/svg" width="128" height="128" viewBox="0 0 128 128">
  <path d="M74 18 C46 22 26 46 28 74 C30 100 54 116 82 110 C60 106 48 86 50 64 C52 44 62 28 74 18 Z" fill="#F2E5CF" stroke="#171412" stroke-width="3"/>
  <polygon points="88,34 93,48 107,48 96,56 100,70 88,61 76,70 80,56 69,48 83,48" fill="#EB8416" stroke="#171412" stroke-width="2"/>
  <circle cx="96" cy="90" r="4" fill="#F2E5CF"/>
  <circle cx="68" cy="36" r="3" fill="#F2E5CF"/>
</svg>"""
	return _render_svg("moon_night", svg, size_px)

static func ofrenda_petal_icon(size_px: int = 32) -> Texture2D:
	var svg := """<svg xmlns="http://www.w3.org/2000/svg" width="128" height="128" viewBox="0 0 128 128">
  <path d="M64 16 C82 32 88 58 76 88 L64 110 L52 88 C40 58 46 32 64 16 Z" fill="#EB8416" stroke="#171412" stroke-width="3"/>
  <path d="M36 42 C52 50 58 72 58 102 L42 92 C26 76 24 56 36 42 Z" fill="#EB8416" stroke="#171412" stroke-width="3"/>
  <path d="M92 42 C104 56 102 76 86 92 L70 102 C70 72 76 50 92 42 Z" fill="#EB8416" stroke="#171412" stroke-width="3"/>
  <path d="M64 38 L64 102" stroke="#171412" stroke-width="4" stroke-linecap="round"/>
</svg>"""
	return _render_svg("ofrenda_petal", svg, size_px)

static func ca_monogram_icon(height_px: int = 184) -> Texture2D:
	# Grand "C" gravé à panse ouverte encadrant un petit "A" bien centré avec marge d'air tout autour
	var svg := """<svg xmlns="http://www.w3.org/2000/svg" width="116" height="164" viewBox="0 0 116 164">
  <g transform="translate(3.5 5.5)" fill="#0E0B08" fill-opacity="0.90">
    <path d="M97 19 L95 41 C79 33 61 31 47 38 C34 45 31 59 31 82 C31 105 34 119 47 126 C61 133 79 131 95 123 L97 145 C75 152 49 151 33 140 C15 127 10 108 10 82 C10 56 15 37 33 24 C49 13 75 12 97 19 Z"/>
    <path fill-rule="evenodd" d="M63 51 L75 51 L91 110 L79 110 L75 96 L63 96 L59 110 L47 110 Z M69 65 L65 85 L73 85 Z"/>
  </g>
  <g fill="#F2E5CF">
    <path d="M97 19 L95 41 C79 33 61 31 47 38 C34 45 31 59 31 82 C31 105 34 119 47 126 C61 133 79 131 95 123 L97 145 C75 152 49 151 33 140 C15 127 10 108 10 82 C10 56 15 37 33 24 C49 13 75 12 97 19 Z"/>
    <path fill-rule="evenodd" d="M63 51 L75 51 L91 110 L79 110 L75 96 L63 96 L59 110 L47 110 Z M69 65 L65 85 L73 85 Z"/>
  </g>
</svg>"""
	return _render_svg("ca_monogram", svg, height_px, 164.0)

static func emote_icon(emote_id: int, size_px: int = 58) -> Texture2D:
	var body_svg := ""
	match emote_id:
		0:
			# Double doigt d'honneur stylisé linogravure
			body_svg = """<rect x="44" y="64" width="40" height="44" rx="8" fill="#FFFFFF"/><rect x="57" y="18" width="14" height="52" rx="6" fill="#FFFFFF"/><rect x="42" y="54" width="13" height="20" rx="5" fill="#FFFFFF"/><rect x="73" y="54" width="13" height="20" rx="5" fill="#FFFFFF"/>"""
		1:
			# Bras d'honneur à l'équerre + main qui claque le coude
			body_svg = """<path d="M26 88 L70 88 L70 28 L86 28 L86 104 L26 104 Z" fill="#FFFFFF"/><circle cx="78" cy="24" r="11" fill="#FFFFFF"/><polygon points="56,64 40,50 48,42 64,58" fill="#FFFFFF"/>"""
		2:
			# Twerk macabre (bassin oscillant + flèches rythmiques)
			body_svg = """<path d="M40 34 C58 24 72 24 88 34 L94 74 C76 86 52 86 34 74 Z" fill="#FFFFFF"/><path d="M20 56 L32 46 L32 66 Z M108 56 L96 46 L96 66 Z" fill="#FFFFFF"/><rect x="44" y="82" width="12" height="28" rx="4" fill="#FFFFFF"/><rect x="72" y="82" width="12" height="28" rx="4" fill="#FFFFFF"/>"""
		3:
			# Poule possédée
			body_svg = """<path d="M36 74 C36 46 56 30 82 36 L98 28 L92 48 C100 66 90 94 64 96 C44 96 36 86 36 74 Z" fill="#FFFFFF"/><polygon points="94,38 112,44 94,50" fill="#FFFFFF"/><polygon points="58,28 66,14 74,26 82,16 84,32" fill="#FFFFFF"/>"""
		4:
			# Pied de nez (profil moqueur + éventail de main)
			body_svg = """<circle cx="38" cy="64" r="20" fill="#FFFFFF"/><polygon points="54,58 72,62 56,70" fill="#FFFFFF"/><path d="M68 62 L106 38 L108 46 L72 64 L110 56 L110 64 L72 68 L108 76 L104 84 L68 70 Z" fill="#FFFFFF"/>"""
		5:
			# Mort de Telenovela (pâmoison + croix de cœur théâtrale)
			body_svg = """<path d="M24 88 L56 44 L86 58 L104 88 L24 88 Z" fill="#FFFFFF"/><circle cx="38" cy="40" r="14" fill="#FFFFFF"/><path d="M84 22 L92 22 L92 32 L102 32 L102 40 L92 40 L92 50 L84 50 L84 40 L74 40 L74 32 L84 32 Z" fill="#FFFFFF"/>"""
		6:
			# Ver tubulaire ondulant
			body_svg = """<path d="M40 108 C24 84 68 74 44 50 C26 32 70 22 64 14" fill="none" stroke="#FFFFFF" stroke-width="14" stroke-linecap="round"/><path d="M88 108 C104 84 60 74 84 50 C102 32 58 22 64 14" fill="none" stroke="#FFFFFF" stroke-width="14" stroke-linecap="round"/>"""
		_:
			# Crachat de mépris
			body_svg = """<circle cx="36" cy="54" r="18" fill="#FFFFFF"/><path d="M58 58 Q82 52 102 82" fill="none" stroke="#FFFFFF" stroke-width="7" stroke-dasharray="9 6" stroke-linecap="round"/><circle cx="106" cy="96" r="9" fill="#FFFFFF"/><circle cx="92" cy="102" r="5" fill="#FFFFFF"/>"""
	var svg := """<svg xmlns="http://www.w3.org/2000/svg" width="128" height="128" viewBox="0 0 128 128">%s</svg>""" % body_svg
	return _render_svg("emote_%d" % emote_id, svg, size_px)
