class_name SanLutoEmoteWheel
extends Control

# Roue radiale d'émotes gravée sur bois (*grabado*), 100 % diégétique (zéro CSS web).
# Maintenir [B] ou [T], viser le quartier à la souris et relâcher (ou cliquer / presser [1..8]).

signal emote_chosen(emote_id: int)
signal wheel_cancelled()

const OUTER_RADIUS := 248.0
const INNER_RADIUS := 86.0
const ICON_RADIUS := 170.0
const SECTORS := 8

var selected_index: int = -1
var _icons: Array[Texture2D] = []
var _is_open: bool = false

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	for i in range(SECTORS):
		_icons.append(SanLutoLinocutIcons.emote_icon(i, 58))

func open_wheel() -> void:
	_is_open = true
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	size = get_viewport_rect().size
	position = Vector2.ZERO
	visible = true
	selected_index = -1
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var center := get_viewport_rect().size * 0.5
	get_viewport().warp_mouse(center)
	move_to_front()
	queue_redraw()

func close_and_commit() -> void:
	if not _is_open:
		return
	var chosen := selected_index
	_is_open = false
	visible = false
	selected_index = -1
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if chosen >= 0 and chosen < SECTORS:
		emote_chosen.emit(chosen)
	else:
		wheel_cancelled.emit()

func close_cancel() -> void:
	if not _is_open:
		return
	_is_open = false
	visible = false
	selected_index = -1
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	wheel_cancelled.emit()

func is_wheel_open() -> bool:
	return _is_open

func _input(event: InputEvent) -> void:
	if not _is_open:
		return
	if event is InputEventMouseMotion:
		_update_selection_from_mouse((event as InputEventMouseMotion).position)
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed:
			if mb.button_index == MOUSE_BUTTON_LEFT:
				_update_selection_from_mouse(mb.position)
				close_and_commit()
				get_viewport().set_input_as_handled()
			elif mb.button_index == MOUSE_BUTTON_RIGHT:
				close_cancel()
				get_viewport().set_input_as_handled()
	elif event is InputEventKey:
		var ek := event as InputEventKey
		if ek.pressed and not ek.echo:
			if ek.keycode == KEY_ESCAPE:
				close_cancel()
				get_viewport().set_input_as_handled()
			elif ek.keycode >= KEY_1 and ek.keycode <= KEY_8:
				selected_index = int(ek.keycode - KEY_1)
				close_and_commit()
				get_viewport().set_input_as_handled()

func _update_selection_from_mouse(mpos: Vector2) -> void:
	var center := get_viewport_rect().size * 0.5
	var dv := mpos - center
	var dist := dv.length()
	var prev := selected_index
	if dist < INNER_RADIUS * 0.62:
		selected_index = -1
	else:
		var ang := atan2(dv.y, dv.x) + PI * 0.5 + (TAU / float(SECTORS)) * 0.5
		ang = fposmod(ang, TAU)
		selected_index = clampi(int(floor(ang / (TAU / float(SECTORS)))), 0, SECTORS - 1)
	if prev != selected_index:
		queue_redraw()

func _draw() -> void:
	if not _is_open:
		return
	var vp_sz := get_viewport_rect().size
	var c := vp_sz * 0.5
	var step := TAU / float(SECTORS)

	# Voile sombre radial discret derrière la roue
	draw_circle(c, OUTER_RADIUS + 24.0, Color(0.05, 0.04, 0.03, 0.52))

	# Couronne gravée octogonale (8 quartiers)
	for i in range(SECTORS):
		var a0 := -PI * 0.5 + (float(i) - 0.5) * step
		var a1 := a0 + step
		var is_sel := (i == selected_index)
		var fill_col := Color(0.92, 0.52, 0.09, 0.94) if is_sel else Color(0.09, 0.075, 0.065, 0.90)
		var r_out := OUTER_RADIUS + (10.0 if is_sel else 0.0)
		var r_in := INNER_RADIUS - (4.0 if is_sel else 0.0)

		var pts := PackedVector2Array()
		var sub_steps := 5
		for s in range(sub_steps + 1):
			var a := lerpf(a0, a1, float(s) / float(sub_steps))
			var j := 1.0 + (0.018 if s % 2 == 0 else -0.010)
			pts.append(c + Vector2(cos(a), sin(a)) * r_out * j)
		for s in range(sub_steps, -1, -1):
			var a := lerpf(a0, a1, float(s) / float(sub_steps))
			pts.append(c + Vector2(cos(a), sin(a)) * r_in)

		draw_colored_polygon(pts, fill_col)
		var border_col := SanLutoUITheme.BONE_CREAM if is_sel else Color(0.95, 0.90, 0.81, 0.34)
		draw_polyline(pts + PackedVector2Array([pts[0]]), border_col, 2.4 if is_sel else 1.4, true)

		# Icône gravée + numéro [1..8] + label court du quartier
		var mid_a := -PI * 0.5 + float(i) * step
		var icon_center := c + Vector2(cos(mid_a), sin(mid_a)) * (ICON_RADIUS + (6.0 if is_sel else 0.0))
		if i < _icons.size() and _icons[i]:
			var tex := _icons[i]
			var isz := Vector2(46, 46) if is_sel else Vector2(40, 40)
			var mod_c := Color(0.08, 0.06, 0.05, 1.0) if is_sel else SanLutoUITheme.BONE_CREAM
			draw_texture_rect(tex, Rect2(icon_center - isz * 0.5 - Vector2(0, 10), isz), false, mod_c)

		var info := SanLutoEmoteSystem.get_emote_info(i)
		var short_txt := "[%d] %s" % [i + 1, str(info["short"])]
		var font := SanLutoUITheme.font_display()
		var txt_col := Color(0.08, 0.06, 0.05, 1.0) if is_sel else SanLutoUITheme.BONE_CREAM
		var t_sz := font.get_string_size(short_txt, HORIZONTAL_ALIGNMENT_CENTER, -1, 13)
		draw_string(font, icon_center + Vector2(-t_sz.x * 0.5, 29.0), short_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, txt_col)

	# Médaillon central sombre & titre de l'émote active
	draw_circle(c, INNER_RADIUS - 6.0, Color(0.07, 0.058, 0.05, 0.96))
	draw_arc(c, INNER_RADIUS - 6.0, 0.0, TAU, 32, SanLutoUITheme.BONE_CREAM, 2.2, true)

	var disp_font := SanLutoUITheme.font_display()
	var body_font := SanLutoUITheme.font_body()
	if selected_index >= 0:
		var sel_info := SanLutoEmoteSystem.get_emote_info(selected_index)
		var title := str(sel_info["title"])
		var sub := str(sel_info["sub"])
		draw_string(disp_font, c + Vector2(-74.0, -4.0), title, HORIZONTAL_ALIGNMENT_CENTER, 148, 14, SanLutoUITheme.MARIGOLD)
		draw_string(body_font, c + Vector2(-74.0, 17.0), sub, HORIZONTAL_ALIGNMENT_CENTER, 148, 10, SanLutoUITheme.BONE_CREAM)
	else:
		draw_string(disp_font, c + Vector2(-58.0, -4.0), "ÉMOTES", HORIZONTAL_ALIGNMENT_CENTER, 116, 20, SanLutoUITheme.BONE_CREAM)
		draw_string(body_font, c + Vector2(-62.0, 18.0), "Viser + Relâcher [B]", HORIZONTAL_ALIGNMENT_CENTER, 124, 12, SanLutoUITheme.PARC_SAND)
