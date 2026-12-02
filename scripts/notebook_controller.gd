class_name NotebookController
extends Node3D

@export var notebook_mesh: MeshInstance3D
@export var sub_viewport: SubViewport
@export var text_edit: TextEdit
@export var dropped_notebook_scene: PackedScene

var is_open: bool = false
var current_notes: String = ""
var _overlay_layer: CanvasLayer
var _overlay_panel: PanelContainer
var _suspect_list_vbox: VBoxContainer
var _clue_log_label: RichTextLabel
var _suspect_tags: Dictionary = {} # { peer_id: int (0..3) }
var _auto_clues: Array[String] = []

const TAG_NAMES := ["INCONNU", "INNOCENT", "SUSPECT", "EL NAHUAL"]
const TAG_COLORS := [
	SanLutoUITheme.PARC_SAND,
	SanLutoUITheme.BONE_CREAM,
	SanLutoUITheme.MARIGOLD,
	SanLutoUITheme.COCHINEAL_RED
]

func _ready() -> void:
	if not dropped_notebook_scene:
		dropped_notebook_scene = load("res://scenes/dropped_notebook.tscn")
	if notebook_mesh:
		notebook_mesh.visible = false

	var parent_pc := get_parent() as PlayerController
	var is_human_local := parent_pc != null and not parent_pc.is_bot and is_multiplayer_authority()
	if is_human_local:
		_build_notebook_ui()
		VeladorDirector.local_role_received.connect(_on_local_role_received)
		VeladorDirector.dawn_clue_received.connect(_on_dawn_clue_received)
		VeladorDirector.directory_updated.connect(_rebuild_suspect_rows)
		RoleActionsManager.medaillon_feedback.connect(_on_medaillon_feedback)
		RoleActionsManager.astrolabe_feedback.connect(_on_astrolabe_feedback)

func _build_notebook_ui() -> void:
	_overlay_layer = CanvasLayer.new()
	_overlay_layer.layer = 16
	add_child(_overlay_layer)

	var plaque := SanLutoUITheme.make_woodcut_plaque(44, 32, SanLutoLinocutIcons.grimoire_credits_icon(56), true, 9.1, SanLutoUITheme.INK_AGED)
	_overlay_panel = plaque["panel"] as PanelContainer
	_overlay_panel.visible = false
	_overlay_panel.theme = SanLutoUITheme.build_theme()
	_overlay_panel.set_anchors_preset(Control.PRESET_CENTER)
	_overlay_panel.offset_left = -450
	_overlay_panel.offset_right = 450
	_overlay_panel.offset_top = -290
	_overlay_panel.offset_bottom = 290
	_overlay_layer.add_child(_overlay_panel)

	var main_vbox := plaque["vbox"] as VBoxContainer
	main_vbox.add_theme_constant_override("separation", 8)

	var title := Label.new()
	title.text = "CARNET DE VEILLE"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_override("font", SanLutoUITheme.font_display())
	title.add_theme_font_size_override("font_size", 30)
	title.add_theme_color_override("font_color", SanLutoUITheme.BONE_CREAM)
	main_vbox.add_child(title)

	var columns := HBoxContainer.new()
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	columns.add_theme_constant_override("separation", 42)
	main_vbox.add_child(columns)

	# Page gauche : Liste des habitants
	var left_vbox := VBoxContainer.new()
	left_vbox.custom_minimum_size = Vector2(360, 0)
	left_vbox.add_theme_constant_override("separation", 6)
	columns.add_child(left_vbox)

	var sus_header := Label.new()
	sus_header.text = "HABITANTS"
	sus_header.add_theme_font_override("font", SanLutoUITheme.font_display())
	sus_header.add_theme_font_size_override("font_size", 20)
	sus_header.add_theme_color_override("font_color", SanLutoUITheme.MARIGOLD)
	left_vbox.add_child(sus_header)

	_suspect_list_vbox = VBoxContainer.new()
	_suspect_list_vbox.add_theme_constant_override("separation", 5)
	_suspect_list_vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left_vbox.add_child(_suspect_list_vbox)

	# Page droite : Observations & Notes manuscrites
	var right_vbox := VBoxContainer.new()
	right_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_vbox.add_theme_constant_override("separation", 7)
	columns.add_child(right_vbox)

	var clue_hdr := Label.new()
	clue_hdr.text = "OBSERVATIONS"
	clue_hdr.add_theme_font_override("font", SanLutoUITheme.font_display())
	clue_hdr.add_theme_font_size_override("font_size", 20)
	clue_hdr.add_theme_color_override("font_color", SanLutoUITheme.MARIGOLD)
	right_vbox.add_child(clue_hdr)

	_clue_log_label = RichTextLabel.new()
	_clue_log_label.custom_minimum_size = Vector2(0, 130)
	_clue_log_label.bbcode_enabled = true
	_clue_log_label.add_theme_font_size_override("normal_font_size", 16)
	_clue_log_label.text = "[color=#%s]Vos visions apparaîtront ici.[/color]" % SanLutoUITheme.HEX_SAND
	right_vbox.add_child(_clue_log_label)

	var notes_hdr := Label.new()
	notes_hdr.text = "NOTES"
	notes_hdr.add_theme_font_override("font", SanLutoUITheme.font_display())
	notes_hdr.add_theme_font_size_override("font_size", 20)
	notes_hdr.add_theme_color_override("font_color", SanLutoUITheme.MARIGOLD)
	right_vbox.add_child(notes_hdr)

	text_edit = TextEdit.new()
	text_edit.size_flags_vertical = Control.SIZE_EXPAND_FILL
	text_edit.placeholder_text = "Consignez vos pistes et alibis..."
	text_edit.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	text_edit.add_theme_font_override("font", SanLutoUITheme.font_body())
	text_edit.add_theme_font_size_override("font_size", 16)
	text_edit.text_changed.connect(_on_text_changed)
	right_vbox.add_child(text_edit)

	var close_btn := SanLutoUITheme.make_linocut_button("REFERMER", true, Vector2(0, 44), 22, 9.5)
	close_btn.pressed.connect(toggle_notebook)
	main_vbox.add_child(close_btn)

func _rebuild_suspect_rows() -> void:
	if not _suspect_list_vbox:
		return
	for c in _suspect_list_vbox.get_children():
		c.queue_free()
	_suspect_tags.clear()

	var pids := VeladorDirector.public_directory.keys()
	pids.sort_custom(func(a, b): return int(VeladorDirector.public_directory[a]["house_num"]) < int(VeladorDirector.public_directory[b]["house_num"]))

	var my_id := str(get_parent().name).to_int() if get_parent() else 1
	var row_i := 0
	for pid in pids:
		var info: Dictionary = VeladorDirector.public_directory[pid]
		_suspect_tags[pid] = 0
		var you_tag := " (VOUS)" if int(pid) == my_id else ""
		var base_label := "%s%s" % [str(info["name"]).to_upper(), you_tag]
		var btn := SanLutoUITheme.make_linocut_button("%s  —  %s" % [base_label, TAG_NAMES[0]], false, Vector2(0, 34), 17, 9.6 + float(row_i) * 0.25)
		btn.add_theme_color_override("font_color", TAG_COLORS[0])
		btn.pressed.connect(func() -> void:
			var next_idx := (int(_suspect_tags.get(pid, 0)) + 1) % TAG_NAMES.size()
			_suspect_tags[pid] = next_idx
			btn.text = "%s  —  %s" % [base_label, TAG_NAMES[next_idx]]
			btn.add_theme_color_override("font_color", TAG_COLORS[next_idx])
			_sync_combined_notes()
		)
		_suspect_list_vbox.add_child(btn)
		row_i += 1

func _on_local_role_received(role_app: VeladorDirector.Role) -> void:
	_auto_clues.clear()
	_append_auto_clue("[color=#%s]%s[/color] [color=#%s]— %s[/color]" % [
		SanLutoUITheme.HEX_GOLD,
		VeladorDirector.role_to_string(role_app),
		SanLutoUITheme.HEX_BONE,
		VeladorDirector.role_description(role_app)
	])

func _on_dawn_clue_received(clue_str: String) -> void:
	_append_auto_clue("[color=#%s]Aube :[/color] [color=#%s]%s[/color]" % [SanLutoUITheme.HEX_GOLD, SanLutoUITheme.HEX_BONE, clue_str])
	GreyboxHUD.push_system_toast(clue_str)

func _on_medaillon_feedback(count: int) -> void:
	var desc := "Lueur apaisée (0 voisin du camp Nahual)" if count == 0 else (
		"Lueur ambre (1 voisin vivant du camp Nahual)" if count == 1 else "Lueur brûlante (vos 2 voisins vivants servent El Nahual)"
	)
	_append_auto_clue("[color=#%s]Jour %d · Médaillon :[/color] [color=#%s]%s[/color]" % [SanLutoUITheme.HEX_GOLD, GameStateMachine.day_number, SanLutoUITheme.HEX_BONE, desc])
	GreyboxHUD.push_system_toast("Médaillon d'El Padre : " + desc)

func _on_astrolabe_feedback(is_positive: bool, target_a: int = -1, target_b: int = -1) -> void:
	var pair_txt := ""
	if target_a != -1 and target_b != -1:
		pair_txt = " (%s & %s)" % [VeladorDirector.get_villager_name(target_a), VeladorDirector.get_villager_name(target_b)]
	var desc := "Aiguille troublée — El Nahual (ou le Faux-semblant) est parmi eux" if is_positive else "Ciel calme — aucun des deux n'est El Nahual"
	_append_auto_clue("[color=#%s]Nuit %d · Astrolabe%s :[/color] [color=#%s]%s[/color]" % [SanLutoUITheme.HEX_GOLD, GameStateMachine.day_number, pair_txt, SanLutoUITheme.HEX_BONE, desc])
	GreyboxHUD.push_system_toast("Astrolabe%s : %s" % [pair_txt, desc])

func _append_auto_clue(bbcode_line: String) -> void:
	_auto_clues.append(bbcode_line)
	if _clue_log_label:
		_clue_log_label.text = "\n".join(_auto_clues)
	_sync_combined_notes()

func _unhandled_input(event: InputEvent) -> void:
	var parent_pc := get_parent() as PlayerController
	if not parent_pc or parent_pc.is_bot or not is_multiplayer_authority():
		return
	if GreyboxHUD.is_lobby_visible():
		return

	if event.is_action_pressed("toggle_notebook"):
		toggle_notebook()
		get_viewport().set_input_as_handled()
	elif is_open and event.is_action_pressed("ui_cancel"):
		toggle_notebook()
		get_viewport().set_input_as_handled()

func toggle_notebook() -> void:
	is_open = not is_open
	if is_open and GreyboxHUD:
		GreyboxHUD.close_hud_modals_for_notebook()
	if SanLutoAudio:
		SanLutoAudio.play_paper_notebook_2d(is_open)
	if notebook_mesh:
		notebook_mesh.visible = false
	if _overlay_panel:
		_overlay_panel.visible = is_open
		if is_open:
			_overlay_panel.move_to_front()

	if is_open:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		if text_edit:
			text_edit.grab_focus()
		if get_parent() and get_parent().has_method("set_camera_locked"):
			get_parent().set_camera_locked(true)
	else:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		if text_edit:
			text_edit.release_focus()
		if get_parent() and get_parent().has_method("set_camera_locked"):
			get_parent().set_camera_locked(false)
		_sync_combined_notes()
		_rpc_sync_notes_to_server.rpc_id(1, current_notes)

	if get_parent() and get_parent().has_method("set_notebook_open_visual"):
		get_parent().set_notebook_open_visual(is_open)

func _on_text_changed() -> void:
	_sync_combined_notes()

func _sync_combined_notes() -> void:
	var parts: PackedStringArray = []
	for pid in _suspect_tags:
		var tag_idx := int(_suspect_tags[pid])
		if tag_idx == 2:
			parts.append("Suspect : " + VeladorDirector.get_villager_name(pid))
		elif tag_idx == 3:
			parts.append("Principal suspect : " + VeladorDirector.get_villager_name(pid))
	if text_edit and not text_edit.text.strip_edges().is_empty():
		parts.append(text_edit.text.strip_edges())
	current_notes = "\n".join(parts)

@rpc("any_peer", "call_local", "reliable")
func _rpc_sync_notes_to_server(notes_content: String) -> void:
	if multiplayer.has_multiplayer_peer() and not multiplayer.is_server():
		return
	current_notes = notes_content.left(1500)

func drop_notebook_on_death(death_position: Vector3, owner_name: String) -> void:
	if (multiplayer.has_multiplayer_peer() and not multiplayer.is_server()) or not dropped_notebook_scene:
		return
	var text_to_drop := current_notes if not current_notes.strip_edges().is_empty() else "Aucune note lisible..."
	_rpc_spawn_dropped_notebook.rpc(death_position, owner_name, text_to_drop)

@rpc("authority", "call_local", "reliable")
func _rpc_spawn_dropped_notebook(pos: Vector3, owner_name: String, content: String) -> void:
	var container := get_tree().get_first_node_in_group("dropped_notebooks")
	if not container or not dropped_notebook_scene:
		return
	var pickup := dropped_notebook_scene.instantiate()
	container.add_child(pickup)
	pickup.global_position = Vector3(pos.x, 0.14, pos.z)
	pickup.setup(owner_name, content)
