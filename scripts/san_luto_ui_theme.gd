class_name SanLutoUITheme
extends RefCounted

# Palette Gravure sur Bois Mexicaine (Grabado San Luto) :
# Crème os #F2E5CF · Souci cempasúchil #EB8416 · Encre obsidienne #171412 · Sable #D8C8B0 · Cochenille #C94A38
const BONE_CREAM := Color(0.949, 0.898, 0.812, 1.0)
const BONE_IVORY := BONE_CREAM
const MARIGOLD := Color(0.922, 0.518, 0.086, 1.0)
const CANDLE_GOLD := MARIGOLD
const INK_OBSIDIAN := Color(0.090, 0.078, 0.071, 0.92)
const INK_DARK := INK_OBSIDIAN
const INK_AGED := Color(0.102, 0.086, 0.074, 0.94)
const INK_SOFT := Color(0.075, 0.062, 0.054, 0.64)
const PARC_SAND := Color(0.847, 0.784, 0.690, 1.0)
const WARM_SAND := PARC_SAND
const MUTED_ASH := Color(0.680, 0.620, 0.540, 0.80)
const COCHINEAL_RED := Color(0.788, 0.290, 0.220, 1.0)

const HEX_BONE := "f2e5cf"
const HEX_SAND := "d8c8b0"
const HEX_GOLD := "eb8416"
const HEX_RED := "c94a38"

static var _cached_theme: Theme = null
static var _font_display: Font = null
static var _font_menu: Font = null
static var _font_body: Font = null
static var _font_medium: Font = null
static var _font_italic: Font = null
static var _linocut_btn_shader: Shader = null
static var _woodcut_plaque_shader: Shader = null
static var _ink_shader: Shader = null
static var _icons: Dictionary = {}

static func font_display() -> Font:
	if _font_display == null:
		var sf := SystemFont.new()
		sf.font_names = PackedStringArray(["DIN Condensed", "Avenir Next Condensed", "Impact", "Arial Narrow"])
		sf.font_weight = 700
		sf.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
		var fv := FontVariation.new()
		fv.base_font = sf
		fv.spacing_glyph = 1
		_font_display = fv
	return _font_display

static func font_menu() -> Font:
	if _font_menu == null:
		var sf := SystemFont.new()
		sf.font_names = PackedStringArray(["DIN Condensed", "Avenir Next Condensed", "Impact", "Arial Narrow"])
		sf.font_weight = 700
		sf.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
		var fv := FontVariation.new()
		fv.base_font = sf
		fv.spacing_glyph = 1
		_font_menu = fv
	return _font_menu

static func font_body() -> Font:
	if _font_body == null:
		var sf := SystemFont.new()
		sf.font_names = PackedStringArray(["Avenir Next Condensed", "Seravek", "Avenir Next", "Arial"])
		sf.font_weight = 500
		sf.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
		_font_body = sf
	return _font_body

static func font_medium() -> Font:
	if _font_medium == null:
		var sf := SystemFont.new()
		sf.font_names = PackedStringArray(["Avenir Next Condensed", "Seravek", "Avenir Next", "Arial"])
		sf.font_weight = 600
		sf.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
		_font_medium = sf
	return _font_medium

static func font_italic() -> Font:
	if _font_italic == null:
		var sf := SystemFont.new()
		sf.font_names = PackedStringArray(["Avenir Next Condensed", "Seravek", "Georgia", "Arial"])
		sf.font_italic = true
		sf.font_weight = 500
		sf.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
		_font_italic = sf
	return _font_italic

static func _get_woodcut_block_icon(filled: bool, size: int, col: Color) -> ImageTexture:
	var key := "WC_%s_%d_%s" % ["F" if filled else "H", size, col.to_html(true)]
	if _icons.has(key):
		return _icons[key]
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var center := float(size - 1) * 0.5
	var outer_r := center - 1.2
	var inner_r := outer_r - 2.2
	for y in range(size):
		for x in range(size):
			var d := absf(float(x) - center) + absf(float(y) - center)
			var a := 0.0
			if filled:
				a = clampf((outer_r - d) * 1.25 + 0.5, 0.0, 1.0)
			else:
				var ring := maxf(d - outer_r, inner_r - d)
				a = clampf(0.5 - ring * 1.25, 0.0, 1.0)
			img.set_pixel(x, y, Color(col.r, col.g, col.b, col.a * a))
	var tex := ImageTexture.create_from_image(img)
	_icons[key] = tex
	return tex

static func _get_chevron_icon(size: int, col: Color) -> ImageTexture:
	var key := "CHEV_%d_%s" % [size, col.to_html(true)]
	if _icons.has(key):
		return _icons[key]
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var cx := float(size - 1) * 0.5
	var cy := float(size - 1) * 0.40
	for y in range(size):
		for x in range(size):
			var dx := absf(float(x) - cx)
			var dy := float(y) - cy
			var dist := absf(dy - dx * 0.85)
			var mask := 1.0 if dx <= cx - 1.5 else 0.0
			var a := clampf(1.3 - dist * 1.35, 0.0, 1.0) * mask
			img.set_pixel(x, y, Color(col.r, col.g, col.b, col.a * a))
	var tex := ImageTexture.create_from_image(img)
	_icons[key] = tex
	return tex

static func build_theme() -> Theme:
	if _cached_theme != null:
		return _cached_theme

	var t := Theme.new()
	t.default_font = font_body()
	t.default_font_size = 17

	var empty := StyleBoxEmpty.new()
	var empty_pad := StyleBoxEmpty.new()
	empty_pad.set_content_margin_all(4)

	var empty_btn := StyleBoxEmpty.new()
	empty_btn.content_margin_left = 10
	empty_btn.content_margin_right = 10
	empty_btn.content_margin_top = 6
	empty_btn.content_margin_bottom = 6

	t.set_stylebox("panel", "Panel", empty)
	t.set_stylebox("panel", "PanelContainer", empty)
	t.set_stylebox("panel", "ScrollContainer", empty)
	t.set_stylebox("separator", "HSeparator", empty)

	t.set_font("font", "Label", font_body())
	t.set_font_size("font_size", "Label", 17)
	t.set_color("font_color", "Label", BONE_CREAM)

	t.set_font("normal_font", "RichTextLabel", font_body())
	t.set_font("bold_font", "RichTextLabel", font_medium())
	t.set_font("italics_font", "RichTextLabel", font_italic())
	t.set_font("bold_italics_font", "RichTextLabel", font_italic())
	t.set_font_size("normal_font_size", "RichTextLabel", 17)
	t.set_constant("line_separation", "RichTextLabel", 3)
	t.set_color("default_color", "RichTextLabel", BONE_CREAM)
	t.set_stylebox("normal", "RichTextLabel", empty)
	t.set_stylebox("focus", "RichTextLabel", empty)

	for st in ["normal", "hover", "pressed", "disabled", "focus"]:
		t.set_stylebox(st, "Button", empty_btn)
	t.set_font("font", "Button", font_menu())
	t.set_font_size("font_size", "Button", 22)
	t.set_color("font_color", "Button", BONE_CREAM)
	t.set_color("font_hover_color", "Button", MARIGOLD)
	t.set_color("font_pressed_color", "Button", MARIGOLD)
	t.set_color("font_focus_color", "Button", BONE_CREAM)
	t.set_color("font_disabled_color", "Button", Color(0.55, 0.50, 0.45, 0.45))

	var d_on := _get_woodcut_block_icon(true, 14, MARIGOLD)
	var d_off := _get_woodcut_block_icon(false, 14, PARC_SAND)
	for cls in ["CheckBox", "CheckButton"]:
		for st in ["normal", "hover", "pressed", "disabled", "focus", "hover_pressed"]:
			t.set_stylebox(st, cls, empty_pad)
		t.set_icon("checked", cls, d_on)
		t.set_icon("checked_disabled", cls, d_on)
		t.set_icon("unchecked", cls, d_off)
		t.set_icon("unchecked_disabled", cls, d_off)
		t.set_icon("on", cls, d_on)
		t.set_icon("off", cls, d_off)
		t.set_icon("on_disabled", cls, d_on)
		t.set_icon("off_disabled", cls, d_off)
		t.set_font("font", cls, font_body())
		t.set_font_size("font_size", cls, 17)
		t.set_color("font_color", cls, PARC_SAND)
		t.set_color("font_hover_color", cls, BONE_CREAM)
		t.set_color("font_pressed_color", cls, MARIGOLD)
		t.set_color("font_hover_pressed_color", cls, MARIGOLD)
		t.set_constant("h_separation", cls, 10)

	for st in ["normal", "hover", "pressed", "disabled", "focus"]:
		t.set_stylebox(st, "OptionButton", empty_btn)
	t.set_icon("arrow", "OptionButton", _get_chevron_icon(14, MARIGOLD))
	t.set_font("font", "OptionButton", font_medium())
	t.set_font_size("font_size", "OptionButton", 17)
	t.set_color("font_color", "OptionButton", BONE_CREAM)
	t.set_color("font_hover_color", "OptionButton", MARIGOLD)
	t.set_color("font_pressed_color", "OptionButton", MARIGOLD)
	t.set_color("font_focus_color", "OptionButton", MARIGOLD)

	var pop_bg := StyleBoxFlat.new()
	pop_bg.bg_color = Color(0.088, 0.074, 0.066, 0.98)
	pop_bg.border_color = BONE_CREAM
	pop_bg.set_border_width_all(1)
	pop_bg.set_corner_radius_all(0)
	pop_bg.set_content_margin_all(10)
	var pop_hover := StyleBoxFlat.new()
	pop_hover.bg_color = Color(0.922, 0.518, 0.086, 0.22)
	pop_hover.set_border_width_all(0)
	pop_hover.set_corner_radius_all(0)
	pop_hover.set_content_margin_all(6)
	t.set_stylebox("panel", "PopupMenu", pop_bg)
	t.set_stylebox("hover", "PopupMenu", pop_hover)
	t.set_font("font", "PopupMenu", font_body())
	t.set_font_size("font_size", "PopupMenu", 17)
	t.set_color("font_color", "PopupMenu", BONE_CREAM)
	t.set_color("font_hover_color", "PopupMenu", MARIGOLD)

	var le_norm := StyleBoxFlat.new()
	le_norm.bg_color = Color(0.06, 0.05, 0.045, 0.72)
	le_norm.border_color = Color(0.949, 0.898, 0.812, 0.45)
	le_norm.border_width_bottom = 2
	le_norm.set_corner_radius_all(0)
	le_norm.content_margin_left = 10
	le_norm.content_margin_right = 10
	le_norm.content_margin_top = 6
	le_norm.content_margin_bottom = 6
	var le_focus := StyleBoxFlat.new()
	le_focus.bg_color = Color(0.08, 0.065, 0.055, 0.88)
	le_focus.border_color = MARIGOLD
	le_focus.border_width_bottom = 2
	le_focus.set_corner_radius_all(0)
	le_focus.content_margin_left = 10
	le_focus.content_margin_right = 10
	le_focus.content_margin_top = 6
	le_focus.content_margin_bottom = 6
	t.set_stylebox("normal", "LineEdit", le_norm)
	t.set_stylebox("read_only", "LineEdit", le_norm)
	t.set_stylebox("focus", "LineEdit", le_focus)
	t.set_font("font", "LineEdit", font_medium())
	t.set_font_size("font_size", "LineEdit", 17)
	t.set_color("font_color", "LineEdit", BONE_CREAM)
	t.set_color("font_placeholder_color", "LineEdit", Color(0.847, 0.784, 0.690, 0.46))
	t.set_color("caret_color", "LineEdit", MARIGOLD)

	var te_pad := StyleBoxEmpty.new()
	te_pad.set_content_margin_all(6)
	t.set_stylebox("normal", "TextEdit", te_pad)
	t.set_stylebox("focus", "TextEdit", te_pad)
	t.set_stylebox("read_only", "TextEdit", te_pad)
	t.set_font("font", "TextEdit", font_body())
	t.set_font_size("font_size", "TextEdit", 16)
	t.set_color("font_color", "TextEdit", BONE_CREAM)
	t.set_color("font_placeholder_color", "TextEdit", Color(0.847, 0.784, 0.690, 0.46))
	t.set_color("caret_color", "TextEdit", MARIGOLD)

	var sl_track := StyleBoxFlat.new()
	sl_track.bg_color = Color(0.949, 0.898, 0.812, 0.22)
	sl_track.set_border_width_all(0)
	sl_track.content_margin_top = 2
	sl_track.content_margin_bottom = 2
	var sl_fill := StyleBoxFlat.new()
	sl_fill.bg_color = MARIGOLD
	sl_fill.set_border_width_all(0)
	sl_fill.content_margin_top = 2
	sl_fill.content_margin_bottom = 2
	var grab := _get_woodcut_block_icon(true, 14, MARIGOLD)
	var grab_hi := _get_woodcut_block_icon(true, 16, BONE_CREAM)
	t.set_stylebox("slider", "HSlider", sl_track)
	t.set_stylebox("grabber_area", "HSlider", sl_fill)
	t.set_stylebox("grabber_area_highlight", "HSlider", sl_fill)
	t.set_icon("grabber", "HSlider", grab)
	t.set_icon("grabber_highlight", "HSlider", grab_hi)
	t.set_icon("grabber_disabled", "HSlider", _get_woodcut_block_icon(false, 14, MUTED_ASH))

	var sb_track := StyleBoxEmpty.new()
	var sb_grab := StyleBoxFlat.new()
	sb_grab.bg_color = Color(0.949, 0.898, 0.812, 0.30)
	sb_grab.set_border_width_all(0)
	sb_grab.content_margin_left = 3
	sb_grab.content_margin_right = 3
	t.set_stylebox("scroll", "VScrollBar", sb_track)
	t.set_stylebox("grabber", "VScrollBar", sb_grab)
	t.set_stylebox("grabber_highlight", "VScrollBar", sb_grab)
	t.set_stylebox("grabber_pressed", "VScrollBar", sb_grab)

	_cached_theme = t
	return _cached_theme

static func _get_linocut_btn_shader() -> Shader:
	if _linocut_btn_shader == null:
		_linocut_btn_shader = load("res://shaders/ui_linocut_button.gdshader") as Shader
	return _linocut_btn_shader

static func _get_woodcut_plaque_shader() -> Shader:
	if _woodcut_plaque_shader == null:
		_woodcut_plaque_shader = load("res://shaders/ui_woodcut_plaque.gdshader") as Shader
	return _woodcut_plaque_shader

static func _get_ink_shader() -> Shader:
	if _ink_shader == null:
		_ink_shader = load("res://shaders/ui_ink_wash.gdshader") as Shader
	return _ink_shader

static func make_linocut_button(
	text_str: String,
	filled_primary: bool = false,
	min_size: Vector2 = Vector2(416, 56),
	font_px: int = 25,
	seed_val: float = 1.0,
	existing_btn: Button = null
) -> Button:
	var btn := existing_btn if existing_btn else Button.new()
	btn.text = text_str.to_upper()
	btn.flat = true
	btn.focus_mode = Control.FOCUS_NONE
	btn.alignment = HORIZONTAL_ALIGNMENT_CENTER
	btn.custom_minimum_size = min_size
	btn.add_theme_font_override("font", font_menu())
	btn.add_theme_font_size_override("font_size", font_px)

	if filled_primary:
		btn.add_theme_color_override("font_color", Color(0.085, 0.068, 0.056, 1.0))
		btn.add_theme_color_override("font_hover_color", Color(0.05, 0.04, 0.03, 1.0))
		btn.add_theme_color_override("font_pressed_color", Color(0.05, 0.04, 0.03, 1.0))
	else:
		btn.add_theme_color_override("font_color", BONE_CREAM)
		btn.add_theme_color_override("font_hover_color", MARIGOLD)
		btn.add_theme_color_override("font_pressed_color", MARIGOLD)

	var bg := ColorRect.new()
	bg.name = "LinocutButtonBG"
	bg.color = Color.WHITE
	bg.show_behind_parent = true
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var mat := ShaderMaterial.new()
	mat.shader = _get_linocut_btn_shader()
	mat.set_shader_parameter("u_filled_mode", 1 if filled_primary else 0)
	mat.set_shader_parameter("u_fill_color", MARIGOLD if filled_primary else Color(0.086, 0.074, 0.066, 0.84))
	mat.set_shader_parameter("u_stroke_color", BONE_CREAM)
	mat.set_shader_parameter("u_hover", 0.0)
	mat.set_shader_parameter("u_seed", seed_val)
	mat.set_shader_parameter("u_rect_size", min_size)
	bg.material = mat
	btn.add_child(bg)

	var sync_sz := func() -> void:
		if is_instance_valid(btn) and btn.size.x > 4.0:
			mat.set_shader_parameter("u_rect_size", btn.size)
	btn.resized.connect(sync_sz)
	sync_sz.call_deferred()

	var animate_hover := func(target_v: float) -> void:
		if btn.disabled and target_v > 0.0:
			return
		if btn.is_inside_tree():
			var tw := btn.create_tween()
			tw.tween_method(func(v: float) -> void: mat.set_shader_parameter("u_hover", v), float(mat.get_shader_parameter("u_hover")), target_v, 0.14)
		else:
			mat.set_shader_parameter("u_hover", target_v)

	btn.mouse_entered.connect(func() -> void: animate_hover.call(1.0))
	btn.mouse_exited.connect(func() -> void: animate_hover.call(0.0))
	return btn

static func set_linocut_button_disabled(btn: Button, is_disabled: bool, filled_when_enabled: bool = true) -> void:
	if not btn:
		return
	btn.disabled = is_disabled
	btn.mouse_default_cursor_shape = Control.CURSOR_FORBIDDEN if is_disabled else Control.CURSOR_POINTING_HAND
	var bg := btn.get_node_or_null("LinocutButtonBG") as ColorRect
	var mat := bg.material as ShaderMaterial if bg else null
	if is_disabled:
		btn.add_theme_color_override("font_disabled_color", Color(0.56, 0.53, 0.49, 0.58))
		if mat:
			mat.set_shader_parameter("u_filled_mode", 0)
			mat.set_shader_parameter("u_fill_color", Color(0.13, 0.125, 0.12, 0.54))
			mat.set_shader_parameter("u_stroke_color", Color(0.46, 0.44, 0.41, 0.40))
			mat.set_shader_parameter("u_hover", 0.0)
	else:
		if filled_when_enabled:
			btn.add_theme_color_override("font_color", Color(0.085, 0.068, 0.056, 1.0))
			btn.add_theme_color_override("font_hover_color", Color(0.05, 0.04, 0.03, 1.0))
			btn.add_theme_color_override("font_pressed_color", Color(0.05, 0.04, 0.03, 1.0))
		else:
			btn.add_theme_color_override("font_color", BONE_CREAM)
			btn.add_theme_color_override("font_hover_color", MARIGOLD)
			btn.add_theme_color_override("font_pressed_color", MARIGOLD)
		if mat:
			mat.set_shader_parameter("u_filled_mode", 1 if filled_when_enabled else 0)
			mat.set_shader_parameter("u_fill_color", MARIGOLD if filled_when_enabled else Color(0.086, 0.074, 0.066, 0.84))
			mat.set_shader_parameter("u_stroke_color", BONE_CREAM)

static func make_icon_footer_button(icon_tex: Texture2D, caption: String, icon_px: int = 62, label_px: int = 19) -> Button:
	var btn := Button.new()
	btn.text = ""
	btn.flat = true
	btn.focus_mode = Control.FOCUS_NONE
	btn.custom_minimum_size = Vector2(maxf(88.0, float(icon_px) + 34.0), float(icon_px) + float(label_px) + 18.0)

	var vbox := VBoxContainer.new()
	vbox.set_anchors_preset(Control.PRESET_FULL_RECT)
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_theme_constant_override("separation", 7)
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_child(vbox)

	var tex_rect := TextureRect.new()
	tex_rect.texture = icon_tex
	tex_rect.custom_minimum_size = Vector2(icon_px, icon_px)
	tex_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tex_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tex_rect.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	tex_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(tex_rect)

	var lbl := Label.new()
	lbl.text = caption.to_upper()
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.add_theme_font_override("font", font_menu())
	lbl.add_theme_font_size_override("font_size", label_px)
	lbl.add_theme_color_override("font_color", BONE_CREAM)
	lbl.add_theme_color_override("font_shadow_color", Color(0.05, 0.04, 0.03, 0.85))
	lbl.add_theme_constant_override("shadow_offset_x", 1)
	lbl.add_theme_constant_override("shadow_offset_y", 2)
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(lbl)

	btn.mouse_entered.connect(func() -> void:
		lbl.add_theme_color_override("font_color", MARIGOLD)
		if btn.is_inside_tree():
			var tw := btn.create_tween()
			tw.tween_property(tex_rect, "modulate", Color(1.12, 1.06, 0.96, 1.0), 0.12)
	)
	btn.mouse_exited.connect(func() -> void:
		lbl.add_theme_color_override("font_color", BONE_CREAM)
		if btn.is_inside_tree():
			var tw := btn.create_tween()
			tw.tween_property(tex_rect, "modulate", Color.WHITE, 0.12)
	)
	return btn

static func make_woodcut_plaque(
	pad_x: int = 38,
	pad_y: int = 30,
	header_icon: Texture2D = null,
	center_crease: bool = false,
	seed_val: float = 1.0,
	bg_col: Color = INK_OBSIDIAN
) -> Dictionary:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", StyleBoxEmpty.new())

	var bg := ColorRect.new()
	bg.name = "WoodcutPlaqueBG"
	bg.color = Color.WHITE
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mat := ShaderMaterial.new()
	mat.shader = _get_woodcut_plaque_shader()
	mat.set_shader_parameter("u_bg_color", bg_col)
	mat.set_shader_parameter("u_stroke_color", BONE_CREAM)
	mat.set_shader_parameter("u_center_crease", 1.0 if center_crease else 0.0)
	mat.set_shader_parameter("u_seed", seed_val)
	bg.material = mat
	panel.add_child(bg)

	var sync_size := func() -> void:
		if is_instance_valid(panel) and panel.size.x > 1.0:
			mat.set_shader_parameter("u_rect_size", panel.size)
	panel.resized.connect(sync_size)
	panel.visibility_changed.connect(func() -> void:
		if panel.visible:
			sync_size.call_deferred()
	)
	sync_size.call_deferred()

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", pad_x)
	margin.add_theme_constant_override("margin_right", pad_x)
	margin.add_theme_constant_override("margin_top", pad_y)
	margin.add_theme_constant_override("margin_bottom", pad_y)
	panel.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	margin.add_child(vbox)

	if header_icon != null:
		var emblem := TextureRect.new()
		emblem.texture = header_icon
		emblem.custom_minimum_size = Vector2(48, 48)
		emblem.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		emblem.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		emblem.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		emblem.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vbox.add_child(emblem)

	return {"panel": panel, "vbox": vbox, "margin": margin, "material": mat}

static func make_amate_panel(
	pad_x: int = 38,
	pad_y: int = 30,
	_picado_header: bool = false,
	center_crease: bool = false,
	seed_val: float = 1.0,
	paper_col: Color = INK_OBSIDIAN
) -> Dictionary:
	return make_woodcut_plaque(pad_x, pad_y, null, center_crease, seed_val, paper_col)

static func make_ink_wash_box(
	pad_x: int = 20,
	pad_y: int = 10,
	left_bias: bool = false,
	ink_col: Color = INK_SOFT,
	seed_val: float = 1.0
) -> Dictionary:
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_theme_stylebox_override("panel", StyleBoxEmpty.new())

	var bg := ColorRect.new()
	bg.name = "InkWashBG"
	bg.color = Color.WHITE
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mat := ShaderMaterial.new()
	mat.shader = _get_ink_shader()
	mat.set_shader_parameter("u_ink_color", ink_col)
	mat.set_shader_parameter("u_left_bias", 1.0 if left_bias else 0.0)
	mat.set_shader_parameter("u_seed", seed_val)
	bg.material = mat
	panel.add_child(bg)

	var margin := MarginContainer.new()
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_theme_constant_override("margin_left", pad_x)
	margin.add_theme_constant_override("margin_right", pad_x)
	margin.add_theme_constant_override("margin_top", pad_y)
	margin.add_theme_constant_override("margin_bottom", pad_y)
	panel.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_theme_constant_override("separation", 3)
	margin.add_child(vbox)

	return {"panel": panel, "vbox": vbox, "margin": margin, "material": mat}

static func style_indie_button(btn: Button, primary: bool = false, centered: bool = true, seed_val: float = 1.0, font_px: int = -1) -> Button:
	var sz := font_px if font_px > 0 else (23 if primary else 20)
	return make_linocut_button(btn.text, primary, Vector2(0, 42 if primary else 36), sz, seed_val, btn)

static func make_ornament_rule(parent: VBoxContainer, top_pad: int = 4, bottom_pad: int = 4) -> void:
	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, top_pad + bottom_pad)
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(spacer)

static func style_option_button(opt: OptionButton) -> void:
	opt.flat = true
	opt.focus_mode = Control.FOCUS_NONE
	opt.add_theme_font_override("font", font_medium())
	opt.add_theme_font_size_override("font_size", 17)
	opt.add_theme_color_override("font_color", BONE_CREAM)
	opt.add_theme_color_override("font_hover_color", MARIGOLD)
	var pop := opt.get_popup()
	if pop:
		var pop_bg := StyleBoxFlat.new()
		pop_bg.bg_color = Color(0.088, 0.074, 0.066, 0.98)
		pop_bg.border_color = BONE_CREAM
		pop_bg.set_border_width_all(1)
		pop_bg.set_corner_radius_all(0)
		pop_bg.set_content_margin_all(10)
		pop.add_theme_stylebox_override("panel", pop_bg)

static func build_petal_glyph_strip(delivered: int, required: int) -> String:
	return "%d / %d" % [clampi(delivered, 0, maxi(1, required)), maxi(1, required)]
