extends CanvasLayer

@export var lobby: LanLobby
@export var state_machine: GameStateMachine
@export var trial_manager: TrialManager

# Références UI principales
@export var lobby_panel: Control
@export var ip_input: LineEdit
@export var btn_host: Button
@export var btn_join: Button
@export var btn_start: Button
@export var players_count_label: Label
@export var fade_rect: ColorRect
@export var prompt_label: Label
@export var vote_label: Label
@export var reader_panel: PanelContainer
@export var reader_text: RichTextLabel
@export var btn_close_reader: Button

# Configurateur de Salon (Nom joueur + Nombre de joueurs + Durées + Estimateur)
var title_radial_vignette: ColorRect
var credits_panel: PanelContainer
var player_name_input: LineEdit
var player_count_slider: HSlider
var player_count_val_label: Label
var day_dur_slider: HSlider
var day_dur_val_label: Label
var trial_dur_slider: HSlider
var trial_dur_val_label: Label
var night_dur_slider: HSlider
var night_dur_val_label: Label
var duration_estimate_rtf: RichTextLabel
var mode_selector: OptionButton
var status_label: Label
var judas_fisheye_rect: ColorRect

# HUD gravure sur bois intégré
var ingame_hud_layer: Control
var modal_dim_backdrop: ColorRect
var phase_icon_rect: TextureRect
var phase_label: Label
var timer_label: Label
var fiesta_bar: ProgressBar
var fiesta_label: Label
var fiesta_rtf: RichTextLabel
var role_label: Label
var role_hint_label: Label
var controls_label: Label
var controls_pill: PanelContainer
var emote_wheel: SanLutoEmoteWheel
var prompt_pill: PanelContainer
var crosshair: ColorRect
var _reticle_mat: ShaderMaterial
var _reticle_target_hover: float = 0.0
var _reticle_cur_hover: float = 0.0

# Salon d'Église & Paramètres/Volumes [M]
var church_hud_banner: PanelContainer
var church_banner_label: Label
var church_codes_box: VBoxContainer
var church_local_code_lbl: Label
var church_internet_code_lbl: Label
var church_net_note_lbl: Label
var novice_guide_card: PanelContainer
var novice_guide_rtf: RichTextLabel
var trial_status_card: PanelContainer
var trial_status_rtf: RichTextLabel
var audio_mixer_panel: PanelContainer
var master_vol_slider: HSlider
var voice_vol_slider: HSlider
var sfx_vol_slider: HSlider
var btn_mixer_launch: Button
var mixer_name_input: LineEdit
var mic_mode_selector: OptionButton
var mic_level_bar: ProgressBar
var btn_mic_loopback: Button
var mixer_codes_box: VBoxContainer
var mixer_local_code_lbl: Label
var mixer_internet_code_lbl: Label

# Sous-plaques de création / liste publique / code privé
var create_salon_panel: PanelContainer
var create_btn_public: Button
var create_btn_private: Button
var create_visibility_desc: Label
var _create_is_public: bool = true
var public_salons_panel: PanelContainer
var public_salons_list_vbox: VBoxContainer
var public_salons_status_label: Label
var public_name_input: LineEdit
var private_join_panel: PanelContainer
var private_name_input: LineEdit
var code_join_input: LineEdit
var private_join_status_label: Label

# Édition (Complet / Bêta) & Auto-Updater GitHub
var title_version_bar: PanelContainer
var title_version_label: Label
var btn_check_updates: Button
var update_panel: PanelContainer
var update_title_label: Label
var update_notes_rtf: RichTextLabel
var update_progress_bar: ProgressBar
var update_status_label: Label
var btn_update_action: Button
var btn_update_later: Button

# Révélation du Rôle & des Objectifs (Début de partie & touche [H])
var role_reveal_panel: PanelContainer
var reveal_identity_label: Label
var reveal_role_title: Label
var reveal_camp_label: Label
var reveal_body_rtf: RichTextLabel
var _last_apparent_role: VeladorDirector.Role = VeladorDirector.Role.PADRE
var _last_dawn_clue: String = ""
var _has_role_assigned: bool = false

# Flux de notifications du chat vocal spatialisé
var voice_feed_vbox: VBoxContainer

# Modale de prise de parole [C]
var talk_panel: PanelContainer
var talk_whisper_check: CheckButton
var talk_role_option: OptionButton
var talk_suspect_option: OptionButton
var talk_custom_input: LineEdit

# Modale d'accusation au procès [R]
var nominate_panel: PanelContainer
var nominate_list_vbox: VBoxContainer

# Carte Stellaire interactive de l'Astrolabe (La Adivina)
var astrolabe_panel: PanelContainer
var astrolabe_list_vbox: VBoxContainer
var astrolabe_status_label: Label
var btn_astrolabe_confirm: Button
var _astrolabe_selected_ids: Array[int] = []

# Écran final de révélation d'El Libro de Almas (Grimoire)
var grimoire_panel: PanelContainer
var grimoire_title: Label
var grimoire_reason: Label
var grimoire_rows_vbox: VBoxContainer

const MAX_VOICE_CARDS := 5

func _ready() -> void:
	layer = 10
	if not lobby:
		lobby = LanLobby
	if not state_machine:
		state_machine = GameStateMachine

	_build_studio_ui()

	fade_rect.modulate.a = 0.0
	fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	prompt_label.text = ""
	vote_label.text = ""
	reader_panel.visible = false
	talk_panel.visible = false
	nominate_panel.visible = false
	grimoire_panel.visible = false
	audio_mixer_panel.visible = false
	credits_panel.visible = false
	role_reveal_panel.visible = false
	astrolabe_panel.visible = false
	church_hud_banner.visible = false
	create_salon_panel.visible = false
	public_salons_panel.visible = false
	private_join_panel.visible = false
	if update_panel:
		update_panel.visible = false
	_sync_host_button_edition_state()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

	btn_host.pressed.connect(_open_create_salon_panel)
	btn_join.pressed.connect(_on_join_pressed)
	btn_close_reader.pressed.connect(_close_reader)

	if SanLutoAutoUpdater:
		SanLutoAutoUpdater.status_changed.connect(_on_updater_status_changed)
		SanLutoAutoUpdater.update_available.connect(_on_updater_available)
		SanLutoAutoUpdater.download_progress.connect(_on_updater_progress)
		SanLutoAutoUpdater.update_ready_to_restart.connect(_on_updater_ready_to_restart)
		SanLutoAutoUpdater.update_error.connect(_on_updater_error)
		_refresh_title_version_badge(SanLutoAutoUpdater.current_status_text)

	if lobby:
		lobby.player_list_changed.connect(_on_player_list_changed)
		lobby.lobby_entered.connect(_on_church_lobby_entered)
		lobby.lobby_settings_synced.connect(_on_lobby_settings_synced)
		lobby.salon_codes_updated.connect(_on_salon_codes_updated)
		lobby.join_rejected.connect(_on_join_rejected)
		lobby.join_status_changed.connect(_on_join_status_changed)
		lobby.connection_failed.connect(_on_connection_failed)
		lobby.match_started.connect(_on_match_started)
		if lobby.discovery:
			lobby.discovery.public_salons_updated.connect(_on_public_salons_updated)
	if VoiceChatSystem:
		VoiceChatSystem.local_voip_state_changed.connect(_on_local_voip_state_changed)
	if state_machine:
		state_machine.fade_requested.connect(_on_fade_requested)
		state_machine.phase_changed.connect(_on_phase_changed)
		state_machine.dawn_report.connect(_on_dawn_report)
	if VeladorDirector:
		VeladorDirector.local_role_received.connect(_on_local_role_received)
		VeladorDirector.dawn_clue_received.connect(_on_dawn_clue_cached)
		VeladorDirector.fiesta_progress_changed.connect(_on_fiesta_changed)
		VeladorDirector.ofrenda_prep_updated.connect(_on_ofrenda_prep_updated)
		VeladorDirector.directory_updated.connect(_refresh_player_dropdowns)
	if VoiceChatSystem:
		VoiceChatSystem.hud_voice_notification.connect(_on_voice_notification)
	if trial_manager:
		bind_trial_manager(trial_manager)

	_refresh_duration_estimate()

func bind_trial_manager(tm: TrialManager) -> void:
	trial_manager = tm
	if not trial_manager:
		return
	if not trial_manager.nomination_started.is_connected(_on_nomination_started):
		trial_manager.nomination_started.connect(_on_nomination_started)
	if not trial_manager.vote_updated.is_connected(_on_vote_updated):
		trial_manager.vote_updated.connect(_on_vote_updated)
	if not trial_manager.execution_resolved.is_connected(_on_execution_resolved):
		trial_manager.execution_resolved.connect(_on_execution_resolved)

func is_lobby_visible() -> bool:
	return (lobby_panel != null and lobby_panel.visible) or (grimoire_panel != null and grimoire_panel.visible)

func _is_local_notebook_open() -> bool:
	var lp := get_tree().get_first_node_in_group("local_player") as PlayerController
	return lp != null and lp.notebook != null and lp.notebook.is_open

func _close_local_notebook_if_open() -> void:
	var lp := get_tree().get_first_node_in_group("local_player") as PlayerController
	if lp and lp.notebook and lp.notebook.is_open:
		lp.notebook.toggle_notebook()

func close_hud_modals_for_notebook() -> void:
	for modal in [astrolabe_panel, role_reveal_panel, audio_mixer_panel, credits_panel, talk_panel, nominate_panel]:
		if modal and modal.visible:
			modal.visible = false
	if reader_panel and reader_panel.visible:
		reader_panel.visible = false
	if emote_wheel and emote_wheel.is_wheel_open():
		emote_wheel.close_cancel()

func is_any_modal_open() -> bool:
	return (
		is_lobby_visible()
		or _is_local_notebook_open()
		or (emote_wheel != null and emote_wheel.is_wheel_open())
		or (reader_panel != null and reader_panel.visible)
		or (talk_panel != null and talk_panel.visible)
		or (nominate_panel != null and nominate_panel.visible)
		or (astrolabe_panel != null and astrolabe_panel.visible)
		or (audio_mixer_panel != null and audio_mixer_panel.visible)
		or (credits_panel != null and credits_panel.visible)
		or (role_reveal_panel != null and role_reveal_panel.visible)
		or (create_salon_panel != null and create_salon_panel.visible)
		or (public_salons_panel != null and public_salons_panel.visible)
		or (private_join_panel != null and private_join_panel.visible)
		or (update_panel != null and update_panel.visible)
	)

func close_top_modal() -> bool:
	if emote_wheel and emote_wheel.is_wheel_open():
		emote_wheel.close_cancel()
		return true
	if _is_local_notebook_open():
		_close_local_notebook_if_open()
		return true
	for modal in [update_panel, create_salon_panel, public_salons_panel, private_join_panel, astrolabe_panel, role_reveal_panel, audio_mixer_panel, credits_panel, talk_panel, nominate_panel]:
		if modal and modal.visible:
			modal.visible = false
			_restore_mouse_mode_after_modal()
			return true
	if reader_panel and reader_panel.visible:
		_close_reader()
		return true
	return false

func _restore_mouse_mode_after_modal() -> void:
	if is_any_modal_open():
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	else:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _is_typing_in_text_field() -> bool:
	var focus_owner := get_viewport().gui_get_focus_owner()
	return focus_owner is LineEdit or focus_owner is TextEdit

func _input(event: InputEvent) -> void:
	if emote_wheel and emote_wheel.is_wheel_open() and event.is_action_released("emote_wheel"):
		emote_wheel.close_and_commit()
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("salon_audio_menu") and not _is_typing_in_text_field():
		_toggle_audio_mixer_panel()
		get_viewport().set_input_as_handled()

func _unhandled_input(event: InputEvent) -> void:
	if is_lobby_visible():
		return

	var in_church := lobby != null and lobby.is_in_church_lobby
	var in_match := state_machine != null and state_machine.match_active

	if not in_church and not in_match:
		return

	if event.is_action_pressed("emote_wheel") and not event.is_echo() and not _is_typing_in_text_field():
		if not is_any_modal_open():
			var lp_em := get_tree().get_first_node_in_group("local_player") as PlayerController
			if lp_em and lp_em.is_alive and not lp_em.is_ragdolled() and not lp_em.is_peeking and emote_wheel:
				emote_wheel.open_wheel()
				get_viewport().set_input_as_handled()
		return

	if event.is_action_pressed("talk_menu"):
		_toggle_talk_panel()
		get_viewport().set_input_as_handled()
	elif in_church and event.is_action_pressed("quick_launch_match"):
		if multiplayer.is_server():
			audio_mixer_panel.visible = false
			lobby.launch_from_lobby()
			get_viewport().set_input_as_handled()
	elif in_match and event.is_action_pressed("role_help_menu"):
		_toggle_role_reveal_panel()
		get_viewport().set_input_as_handled()
	elif in_match and event.is_action_pressed("vote_shortcut"):
		if state_machine.current_phase == GameStateMachine.Phase.TRIAL:
			var lp := get_tree().get_first_node_in_group("local_player") as PlayerController
			if lp:
				lp._rpc_request_vote_toggle.rpc_id(1)
				get_viewport().set_input_as_handled()
	elif in_match and event.is_action_pressed("nominate_menu"):
		if state_machine.current_phase == GameStateMachine.Phase.TRIAL:
			_toggle_nominate_panel()
			get_viewport().set_input_as_handled()
		else:
			push_system_toast("Les accusations autour de La Ofrenda ont lieu pendant le procès.")
	elif in_match and event.is_action_pressed("skip_phase"):
		if multiplayer.is_server():
			state_machine.skip_current_phase_server()
			push_system_toast("Passage vers la phase suivante...")

func _to_roman(n: int) -> String:
	match n:
		1: return "I"
		2: return "II"
		3: return "III"
		4: return "IV"
		5: return "V"
		6: return "VI"
		_: return str(n)

func _build_studio_ui() -> void:
	var root := Control.new()
	root.name = "HUDRoot"
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = SanLutoUITheme.build_theme()
	add_child(root)

	# --- 1. COUCHE HUD EN PARTIE ---
	ingame_hud_layer = Control.new()
	ingame_hud_layer.name = "InGameHUDLayer"
	ingame_hud_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	ingame_hud_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(ingame_hud_layer)

	# Angle supérieur gauche : Icône gravée de phase + Phase/Temps + Offrande + Guidage
	var tl_wash := SanLutoUITheme.make_ink_wash_box(24, 14, true, Color(0.06, 0.048, 0.04, 0.56), 1.1)
	var tl_box := tl_wash["panel"] as PanelContainer
	tl_box.set_anchors_preset(Control.PRESET_TOP_LEFT)
	tl_box.offset_left = 18
	tl_box.offset_top = 14
	tl_box.custom_minimum_size = Vector2(540, 0)
	ingame_hud_layer.add_child(tl_box)

	var tl_vbox := tl_wash["vbox"] as VBoxContainer
	tl_vbox.add_theme_constant_override("separation", 4)

	var phase_row := HBoxContainer.new()
	phase_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	phase_row.add_theme_constant_override("separation", 12)
	tl_vbox.add_child(phase_row)

	phase_icon_rect = TextureRect.new()
	phase_icon_rect.texture = SanLutoLinocutIcons.sun_settings_icon(40)
	phase_icon_rect.custom_minimum_size = Vector2(32, 32)
	phase_icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	phase_icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	phase_icon_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	phase_row.add_child(phase_icon_rect)

	phase_label = Label.new()
	phase_label.text = "PARROQUIA DE SAN LUTO"
	phase_label.add_theme_font_override("font", SanLutoUITheme.font_display())
	phase_label.add_theme_font_size_override("font_size", 26)
	phase_label.add_theme_color_override("font_color", SanLutoUITheme.BONE_CREAM)
	phase_row.add_child(phase_label)

	timer_label = Label.new()
	timer_label.text = ""
	timer_label.add_theme_font_override("font", SanLutoUITheme.font_display())
	timer_label.add_theme_font_size_override("font_size", 24)
	timer_label.add_theme_color_override("font_color", SanLutoUITheme.MARIGOLD)
	phase_row.add_child(timer_label)

	var ofrenda_row := HBoxContainer.new()
	ofrenda_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ofrenda_row.add_theme_constant_override("separation", 8)
	tl_vbox.add_child(ofrenda_row)

	var ofrenda_ico := TextureRect.new()
	ofrenda_ico.texture = SanLutoLinocutIcons.ofrenda_petal_icon(24)
	ofrenda_ico.custom_minimum_size = Vector2(18, 18)
	ofrenda_ico.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ofrenda_ico.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ofrenda_ico.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ofrenda_row.add_child(ofrenda_ico)

	fiesta_rtf = RichTextLabel.new()
	fiesta_rtf.bbcode_enabled = true
	fiesta_rtf.fit_content = true
	fiesta_rtf.scroll_active = false
	fiesta_rtf.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fiesta_rtf.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fiesta_rtf.add_theme_font_size_override("normal_font_size", 16)
	fiesta_rtf.text = "[color=#%s]La Ofrenda (Autel du Kiosque) · 0 / 8[/color]" % SanLutoUITheme.HEX_SAND
	ofrenda_row.add_child(fiesta_rtf)

	fiesta_label = Label.new()
	fiesta_label.visible = false
	tl_vbox.add_child(fiesta_label)
	fiesta_bar = ProgressBar.new()
	fiesta_bar.visible = false
	fiesta_bar.max_value = 100.0
	tl_vbox.add_child(fiesta_bar)

	var guide_wash := SanLutoUITheme.make_ink_wash_box(22, 10, true, Color(0.06, 0.048, 0.04, 0.48), 2.4)
	novice_guide_card = guide_wash["panel"] as PanelContainer
	novice_guide_card.visible = false
	novice_guide_card.set_anchors_preset(Control.PRESET_TOP_LEFT)
	novice_guide_card.offset_left = 18
	novice_guide_card.offset_top = 88
	novice_guide_card.offset_right = 540
	ingame_hud_layer.add_child(novice_guide_card)

	novice_guide_rtf = RichTextLabel.new()
	novice_guide_rtf.bbcode_enabled = true
	novice_guide_rtf.fit_content = true
	novice_guide_rtf.scroll_active = false
	novice_guide_rtf.mouse_filter = Control.MOUSE_FILTER_IGNORE
	novice_guide_rtf.add_theme_font_size_override("normal_font_size", 16)
	(guide_wash["vbox"] as VBoxContainer).add_child(novice_guide_rtf)

	# Angle supérieur droit : Cierge & Rôle
	var tr_wash := SanLutoUITheme.make_ink_wash_box(24, 12, false, Color(0.06, 0.048, 0.04, 0.52), 3.1)
	var tr_box := tr_wash["panel"] as PanelContainer
	tr_box.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	tr_box.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	tr_box.offset_right = -18
	tr_box.offset_top = 14
	ingame_hud_layer.add_child(tr_box)

	var tr_vbox := tr_wash["vbox"] as VBoxContainer
	tr_vbox.add_theme_constant_override("separation", 3)

	var role_hdr_row := HBoxContainer.new()
	role_hdr_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	role_hdr_row.alignment = BoxContainer.ALIGNMENT_END
	role_hdr_row.add_theme_constant_override("separation", 8)
	tr_vbox.add_child(role_hdr_row)

	var candle_ico := TextureRect.new()
	candle_ico.texture = SanLutoLinocutIcons.candle_vela_icon(26)
	candle_ico.custom_minimum_size = Vector2(20, 20)
	candle_ico.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	candle_ico.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	candle_ico.mouse_filter = Control.MOUSE_FILTER_IGNORE
	role_hdr_row.add_child(candle_ico)

	role_label = Label.new()
	role_label.text = ""
	role_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	role_label.add_theme_font_override("font", SanLutoUITheme.font_display())
	role_label.add_theme_font_size_override("font_size", 22)
	role_label.add_theme_color_override("font_color", SanLutoUITheme.BONE_CREAM)
	role_hdr_row.add_child(role_label)

	role_hint_label = Label.new()
	role_hint_label.text = "[H] RÔLE   ·   [TAB] CARNET   ·   [B] ÉMOTES   ·   [M] PARAMÈTRES"
	role_hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	role_hint_label.add_theme_font_size_override("font_size", 13)
	role_hint_label.add_theme_color_override("font_color", Color(0.847, 0.784, 0.690, 0.78))
	tr_vbox.add_child(role_hint_label)

	# Bandeau d'état du Procès (plaque gravée compacte centre haut)
	var trial_plaque := SanLutoUITheme.make_woodcut_plaque(24, 10, null, false, 4.2, Color(0.086, 0.074, 0.066, 0.88))
	trial_status_card = trial_plaque["panel"] as PanelContainer
	trial_status_card.visible = false
	trial_status_card.set_anchors_preset(Control.PRESET_CENTER_TOP)
	trial_status_card.grow_horizontal = Control.GROW_DIRECTION_BOTH
	trial_status_card.offset_left = -300
	trial_status_card.offset_right = 300
	trial_status_card.offset_top = 14
	ingame_hud_layer.add_child(trial_status_card)

	trial_status_rtf = RichTextLabel.new()
	trial_status_rtf.bbcode_enabled = true
	trial_status_rtf.fit_content = true
	trial_status_rtf.scroll_active = false
	trial_status_rtf.mouse_filter = Control.MOUSE_FILTER_IGNORE
	trial_status_rtf.add_theme_font_size_override("normal_font_size", 16)
	(trial_plaque["vbox"] as VBoxContainer).add_child(trial_status_rtf)

	# Bannière d'Église (salon paroissial + codes Local/Internet)
	var church_wash := SanLutoUITheme.make_ink_wash_box(22, 12, false, Color(0.06, 0.048, 0.04, 0.68), 5.3)
	church_hud_banner = church_wash["panel"] as PanelContainer
	church_hud_banner.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	church_hud_banner.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	church_hud_banner.offset_left = -460
	church_hud_banner.offset_right = -18
	church_hud_banner.offset_top = 80
	ingame_hud_layer.add_child(church_hud_banner)

	var church_vbox := church_wash["vbox"] as VBoxContainer
	church_vbox.add_theme_constant_override("separation", 6)

	church_banner_label = Label.new()
	church_banner_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	church_banner_label.autowrap_mode = TextServer.AUTOWRAP_WORD
	church_banner_label.custom_minimum_size = Vector2(410, 0)
	church_banner_label.add_theme_font_size_override("font_size", 15)
	church_banner_label.add_theme_color_override("font_color", SanLutoUITheme.PARC_SAND)
	church_vbox.add_child(church_banner_label)

	church_codes_box = VBoxContainer.new()
	church_codes_box.visible = false
	church_codes_box.add_theme_constant_override("separation", 4)
	church_vbox.add_child(church_codes_box)

	var row_loc := HBoxContainer.new()
	row_loc.alignment = BoxContainer.ALIGNMENT_END
	row_loc.add_theme_constant_override("separation", 8)
	church_codes_box.add_child(row_loc)

	church_local_code_lbl = Label.new()
	church_local_code_lbl.text = "CODE LOCAL : -----"
	church_local_code_lbl.add_theme_font_override("font", SanLutoUITheme.font_display())
	church_local_code_lbl.add_theme_font_size_override("font_size", 19)
	church_local_code_lbl.add_theme_color_override("font_color", SanLutoUITheme.MARIGOLD)
	row_loc.add_child(church_local_code_lbl)

	var btn_cp_loc := SanLutoUITheme.make_linocut_button("COPIER", false, Vector2(88, 28), 14, 5.4)
	btn_cp_loc.pressed.connect(func() -> void: _copy_salon_code(true))
	row_loc.add_child(btn_cp_loc)

	var row_inet := HBoxContainer.new()
	row_inet.alignment = BoxContainer.ALIGNMENT_END
	row_inet.add_theme_constant_override("separation", 8)
	church_codes_box.add_child(row_inet)

	church_internet_code_lbl = Label.new()
	church_internet_code_lbl.text = "INTERNET : ----"
	church_internet_code_lbl.add_theme_font_override("font", SanLutoUITheme.font_medium())
	church_internet_code_lbl.add_theme_font_size_override("font_size", 15)
	church_internet_code_lbl.add_theme_color_override("font_color", SanLutoUITheme.BONE_CREAM)
	row_inet.add_child(church_internet_code_lbl)

	var btn_cp_inet := SanLutoUITheme.make_linocut_button("COPIER", false, Vector2(88, 28), 14, 5.6)
	btn_cp_inet.pressed.connect(func() -> void: _copy_salon_code(false))
	row_inet.add_child(btn_cp_inet)

	church_net_note_lbl = Label.new()
	church_net_note_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	church_net_note_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD
	church_net_note_lbl.add_theme_font_size_override("font_size", 12)
	church_net_note_lbl.add_theme_color_override("font_color", Color(0.847, 0.784, 0.690, 0.78))
	church_codes_box.add_child(church_net_note_lbl)

	vote_label = Label.new()
	vote_label.visible = false
	ingame_hud_layer.add_child(vote_label)

	# --- 2. FLUX DE PAROLES & ÉVÉNEMENTS (bas gauche) ---
	voice_feed_vbox = VBoxContainer.new()
	voice_feed_vbox.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	voice_feed_vbox.offset_left = 24
	voice_feed_vbox.offset_top = -470
	voice_feed_vbox.offset_right = 590
	voice_feed_vbox.offset_bottom = -52
	voice_feed_vbox.alignment = BoxContainer.ALIGNMENT_END
	voice_feed_vbox.add_theme_constant_override("separation", 4)
	voice_feed_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ingame_hud_layer.add_child(voice_feed_vbox)

	# --- 3. JUDAS OPTIQUE & RÉTICULE DIÉGÉTIQUE ---
	judas_fisheye_rect = ColorRect.new()
	judas_fisheye_rect.name = "JudasFisheyeOverlay"
	judas_fisheye_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	judas_fisheye_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	judas_fisheye_rect.visible = false
	var judas_shader := load("res://shaders/judas_fisheye.gdshader") as Shader
	if judas_shader:
		var jmat := ShaderMaterial.new()
		jmat.shader = judas_shader
		judas_fisheye_rect.material = jmat
	ingame_hud_layer.add_child(judas_fisheye_rect)

	crosshair = ColorRect.new()
	crosshair.name = "DiegeticReticle"
	crosshair.color = Color.WHITE
	crosshair.custom_minimum_size = Vector2(24, 24)
	crosshair.set_anchors_preset(Control.PRESET_CENTER)
	crosshair.offset_left = -12
	crosshair.offset_top = -12
	crosshair.offset_right = 12
	crosshair.offset_bottom = 12
	crosshair.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var ret_sh := load("res://shaders/reticle_ring.gdshader") as Shader
	if ret_sh:
		_reticle_mat = ShaderMaterial.new()
		_reticle_mat.shader = ret_sh
		crosshair.material = _reticle_mat
	ingame_hud_layer.add_child(crosshair)

	var prompt_wash := SanLutoUITheme.make_ink_wash_box(28, 8, false, Color(0.06, 0.048, 0.04, 0.64), 6.1)
	prompt_pill = prompt_wash["panel"] as PanelContainer
	prompt_pill.visible = false
	prompt_pill.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	prompt_pill.grow_horizontal = Control.GROW_DIRECTION_BOTH
	prompt_pill.offset_left = -360
	prompt_pill.offset_right = 360
	prompt_pill.offset_top = -84
	prompt_pill.offset_bottom = -40
	ingame_hud_layer.add_child(prompt_pill)

	prompt_label = Label.new()
	prompt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	prompt_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	prompt_label.add_theme_font_override("font", SanLutoUITheme.font_medium())
	prompt_label.add_theme_font_size_override("font_size", 18)
	prompt_label.add_theme_color_override("font_color", SanLutoUITheme.BONE_CREAM)
	prompt_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	(prompt_wash["vbox"] as VBoxContainer).add_child(prompt_label)

	var ctrl_wash := SanLutoUITheme.make_ink_wash_box(28, 6, false, Color(0.06, 0.048, 0.04, 0.48), 6.5)
	controls_pill = ctrl_wash["panel"] as PanelContainer
	controls_pill.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	controls_pill.grow_horizontal = Control.GROW_DIRECTION_BOTH
	controls_pill.offset_left = -420
	controls_pill.offset_right = 420
	controls_pill.offset_top = -38
	controls_pill.offset_bottom = -8
	ingame_hud_layer.add_child(controls_pill)

	controls_label = Label.new()
	controls_label.text = "[E] AUTEL   ·   [C] PARLER   ·   [X] GIFLER   ·   [B] ÉMOTES   ·   [M] PARAMÈTRES   ·   [F6] LANCER"
	controls_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	controls_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	controls_label.add_theme_font_size_override("font_size", 14)
	controls_label.add_theme_color_override("font_color", Color(0.949, 0.898, 0.812, 0.80))
	controls_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	(ctrl_wash["vbox"] as VBoxContainer).add_child(controls_label)

	# --- 4. VOILE DOUX POUR MODALES ---
	modal_dim_backdrop = ColorRect.new()
	modal_dim_backdrop.name = "ModalDimBackdrop"
	modal_dim_backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	modal_dim_backdrop.color = Color(0.04, 0.032, 0.026, 0.52)
	modal_dim_backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	modal_dim_backdrop.visible = false
	root.add_child(modal_dim_backdrop)

	# --- 5. ÉCRAN-TITRE GRAVURE SUR BOIS (SUR FOND 3D DYNAMIQUE) & MODALES ---
	_build_lobby_setup_panel(root)
	_build_title_version_bar(root)
	_build_create_salon_panel(root)
	_build_public_salons_panel(root)
	_build_private_join_panel(root)
	_build_update_panel(root)
	_build_audio_mixer_panel(root)
	_build_credits_panel(root)
	_build_role_reveal_panel(root)
	_build_talk_panel(root)
	_build_nominate_panel(root)
	_build_astrolabe_panel(root)
	_build_reader_panel(root)
	_build_grimoire_panel(root)

	emote_wheel = SanLutoEmoteWheel.new()
	emote_wheel.name = "SanLutoEmoteWheel"
	emote_wheel.emote_chosen.connect(_on_emote_chosen)
	root.add_child(emote_wheel)

	fade_rect = ColorRect.new()
	fade_rect.name = "FadeRect"
	fade_rect.color = Color(0.03, 0.025, 0.02, 1.0)
	fade_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(fade_rect)

# === ÉCRAN-TITRE GRAVURE MEXICAINE SUR LE VILLAGE DYNAMIQUE ===

func _make_title_relief_label(txt: String, font_px: int, col: Color = SanLutoUITheme.BONE_CREAM) -> Label:
	var lbl := Label.new()
	lbl.text = txt
	lbl.add_theme_font_override("font", SanLutoUITheme.font_display())
	lbl.add_theme_font_size_override("font_size", font_px)
	lbl.add_theme_color_override("font_color", col)
	lbl.add_theme_color_override("font_shadow_color", Color(0.055, 0.042, 0.032, 0.90))
	lbl.add_theme_constant_override("shadow_offset_x", 2)
	lbl.add_theme_constant_override("shadow_offset_y", 4)
	return lbl

func _build_lobby_setup_panel(root: Control) -> void:
	# Halos subtils centrés (AUCUN fond noir opaque : le village vivant orbite derrière !)
	title_radial_vignette = ColorRect.new()
	title_radial_vignette.name = "TitleRadialVignette"
	title_radial_vignette.set_anchors_preset(Control.PRESET_FULL_RECT)
	title_radial_vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var vig_sh := load("res://shaders/ui_radial_vignette.gdshader") as Shader
	if vig_sh:
		var vmat := ShaderMaterial.new()
		vmat.shader = vig_sh
		vmat.set_shader_parameter("u_center_color", Color(0.055, 0.042, 0.034, 0.50))
		title_radial_vignette.material = vmat
	else:
		title_radial_vignette.color = Color(0.05, 0.04, 0.03, 0.25)
	root.add_child(title_radial_vignette)

	var panel := PanelContainer.new()
	panel.name = "LobbyPanel"
	panel.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	panel.custom_minimum_size = Vector2(780, 0)
	root.add_child(panel)
	lobby_panel = panel

	var vbox := VBoxContainer.new()
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_theme_constant_override("separation", 0)
	panel.add_child(vbox)

	# --- TITRE GRAVÉ MONUMENTAL : PÉTALO [Cloche] / [Pétale] Y [CA]MPANA ---
	var row1 := HBoxContainer.new()
	row1.alignment = BoxContainer.ALIGNMENT_CENTER
	row1.add_theme_constant_override("separation", 22)
	vbox.add_child(row1)

	var lbl_petalo := _make_title_relief_label("PÉTALO", 168)
	lbl_petalo.add_theme_constant_override("shadow_offset_x", 4)
	lbl_petalo.add_theme_constant_override("shadow_offset_y", 6)
	row1.add_child(lbl_petalo)

	var bell_tex := TextureRect.new()
	bell_tex.texture = SanLutoLinocutIcons.bell_title_icon(184)
	bell_tex.custom_minimum_size = Vector2(138, 148)
	bell_tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	bell_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bell_tex.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row1.add_child(bell_tex)

	var row2_margin := MarginContainer.new()
	row2_margin.add_theme_constant_override("margin_top", -38)
	vbox.add_child(row2_margin)

	var row2 := HBoxContainer.new()
	row2.alignment = BoxContainer.ALIGNMENT_CENTER
	row2.add_theme_constant_override("separation", 6)
	row2_margin.add_child(row2)

	var petal_tex := TextureRect.new()
	petal_tex.texture = SanLutoLinocutIcons.petal_title_icon(132)
	petal_tex.custom_minimum_size = Vector2(98, 106)
	petal_tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	petal_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	petal_tex.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row2.add_child(petal_tex)

	var y_box := VBoxContainer.new()
	y_box.alignment = BoxContainer.ALIGNMENT_CENTER
	y_box.add_theme_constant_override("separation", -20)
	row2.add_child(y_box)
	var lbl_y := _make_title_relief_label("Y", 148)
	lbl_y.add_theme_constant_override("shadow_offset_x", 4)
	lbl_y.add_theme_constant_override("shadow_offset_y", 6)
	y_box.add_child(lbl_y)
	var y_bar := ColorRect.new()
	y_bar.custom_minimum_size = Vector2(48, 7)
	y_bar.color = SanLutoUITheme.BONE_CREAM
	y_bar.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	y_box.add_child(y_bar)

	# Monogramme CA gravé sur mesure (aligné sur la ligne de base de Y et MPANA)
	var ca_margin := MarginContainer.new()
	ca_margin.add_theme_constant_override("margin_top", -20)
	ca_margin.add_theme_constant_override("margin_bottom", 14)
	ca_margin.add_theme_constant_override("margin_left", 12)
	ca_margin.add_theme_constant_override("margin_right", -12)
	row2.add_child(ca_margin)

	var ca_tex := TextureRect.new()
	ca_tex.name = "CAMonogramTex"
	ca_tex.texture = SanLutoLinocutIcons.ca_monogram_icon(184)
	ca_tex.custom_minimum_size = Vector2(96, 136)
	ca_tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ca_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ca_tex.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ca_margin.add_child(ca_tex)

	var lbl_mpana := _make_title_relief_label("MPANA", 152)
	lbl_mpana.add_theme_constant_override("shadow_offset_x", 4)
	lbl_mpana.add_theme_constant_override("shadow_offset_y", 6)
	row2.add_child(lbl_mpana)

	var sub_margin := MarginContainer.new()
	sub_margin.add_theme_constant_override("margin_top", -6)
	sub_margin.add_theme_constant_override("margin_bottom", 26)
	vbox.add_child(sub_margin)

	var subtitle := Label.new()
	subtitle.text = "Jeu de rôle caché & déduction"
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.add_theme_font_override("font", SanLutoUITheme.font_medium())
	subtitle.add_theme_font_size_override("font_size", 32)
	subtitle.add_theme_color_override("font_color", SanLutoUITheme.BONE_CREAM)
	subtitle.add_theme_color_override("font_shadow_color", Color(0.05, 0.04, 0.03, 0.88))
	subtitle.add_theme_constant_override("shadow_offset_x", 2)
	subtitle.add_theme_constant_override("shadow_offset_y", 3)
	sub_margin.add_child(subtitle)

	# --- 3 BOUTONS LINOGRAVURE EMPILÉS ---
	var btn_stack := VBoxContainer.new()
	btn_stack.alignment = BoxContainer.ALIGNMENT_CENTER
	btn_stack.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	btn_stack.add_theme_constant_override("separation", 16)
	vbox.add_child(btn_stack)

	btn_host = SanLutoUITheme.make_linocut_button("CRÉER UN SALON", true, Vector2(620, 80), 37, 1.1)
	btn_stack.add_child(btn_host)
	_sync_host_button_edition_state()

	var btn_public_salons := SanLutoUITheme.make_linocut_button("VOIR LES SALONS PUBLICS", false, Vector2(620, 72), 32, 1.9)
	btn_public_salons.pressed.connect(_open_public_salons_panel)
	btn_stack.add_child(btn_public_salons)

	var join_toggle := SanLutoUITheme.make_linocut_button("REJOINDRE UNE PARTIE PRIVÉE", false, Vector2(620, 72), 32, 2.7)
	join_toggle.pressed.connect(_open_private_join_panel)
	btn_stack.add_child(join_toggle)

	# Champ rétrocompatible caché (piloté via private_join_panel)
	ip_input = LineEdit.new()
	ip_input.visible = false
	ip_input.text = "127.0.0.1"
	btn_stack.add_child(ip_input)

	btn_join = Button.new()
	btn_join.visible = false
	btn_stack.add_child(btn_join)

	SanLutoUITheme.make_ornament_rule(vbox, 20, 16)

	# --- 3 ICÔNES FOLKLORIQUES EN BAS (PARAMÈTRES · CRÉDITS · QUITTER) ---
	var icons_hbox := HBoxContainer.new()
	icons_hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	icons_hbox.add_theme_constant_override("separation", 74)
	vbox.add_child(icons_hbox)

	var btn_params := SanLutoUITheme.make_icon_footer_button(SanLutoLinocutIcons.sun_settings_icon(120), "PARAMÈTRES", 92, 24)
	btn_params.pressed.connect(func() -> void: _toggle_audio_mixer_panel())
	icons_hbox.add_child(btn_params)

	var btn_credits := SanLutoUITheme.make_icon_footer_button(SanLutoLinocutIcons.grimoire_credits_icon(120), "CRÉDITS", 92, 24)
	btn_credits.pressed.connect(func() -> void: _toggle_credits_panel())
	icons_hbox.add_child(btn_credits)

	var btn_quit := SanLutoUITheme.make_icon_footer_button(SanLutoLinocutIcons.gates_quit_icon(120), "QUITTER", 92, 24)
	btn_quit.pressed.connect(func() -> void: get_tree().quit(0))
	icons_hbox.add_child(btn_quit)

	players_count_label = Label.new()
	players_count_label.visible = false
	vbox.add_child(players_count_label)

	btn_start = Button.new()
	btn_start.visible = false
	vbox.add_child(btn_start)

	status_label = Label.new()
	status_label.text = ""
	status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD
	status_label.add_theme_font_size_override("font_size", 16)
	status_label.add_theme_color_override("font_color", SanLutoUITheme.MARIGOLD)
	vbox.add_child(status_label)

func _create_slider_row(parent: VBoxContainer, label_txt: String, min_v: float, max_v: float, step_v: float, default_v: float) -> Dictionary:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	parent.add_child(row)

	var lbl := Label.new()
	lbl.text = label_txt
	lbl.custom_minimum_size = Vector2(180, 0)
	lbl.add_theme_font_size_override("font_size", 17)
	lbl.add_theme_color_override("font_color", SanLutoUITheme.PARC_SAND)
	row.add_child(lbl)

	var slider := HSlider.new()
	slider.min_value = min_v
	slider.max_value = max_v
	slider.step = step_v
	slider.value = default_v
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(slider)

	var val_lbl := Label.new()
	val_lbl.custom_minimum_size = Vector2(62, 0)
	val_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	val_lbl.add_theme_font_override("font", SanLutoUITheme.font_medium())
	val_lbl.add_theme_font_size_override("font_size", 17)
	val_lbl.add_theme_color_override("font_color", SanLutoUITheme.BONE_CREAM)
	row.add_child(val_lbl)

	return {"slider": slider, "value_label": val_lbl}

func _refresh_duration_estimate() -> void:
	if not player_count_slider or not day_dur_slider or not trial_dur_slider or not night_dur_slider:
		return
	var pcount := int(round(player_count_slider.value))
	var d_sec := day_dur_slider.value
	var t_sec := trial_dur_slider.value
	var n_sec := night_dur_slider.value

	player_count_val_label.text = "%d" % pcount
	day_dur_val_label.text = "%ds" % int(d_sec)
	trial_dur_val_label.text = "%ds" % int(t_sec)
	night_dur_val_label.text = "%ds" % int(n_sec)

	if pcount > 7 and mode_selector and mode_selector.selected == 0:
		mode_selector.select(1)

	var est := SanLutoData.estimate_match_durations(pcount, d_sec, t_sec, n_sec)
	var avg_str := SanLutoData.format_duration_minutes(float(est["avg_seconds"]))
	duration_estimate_rtf.text = "[center][color=#%s]Veillée estimée à %s  ·  %d habitants[/color][/center]" % [
		SanLutoUITheme.HEX_SAND, avg_str, pcount
	]

# === PLAQUE CRÉATION DE SALON (PUBLIC / PRIVÉ & PARAMÈTRES) ===

func _sync_all_player_names(new_text: String, source: LineEdit) -> void:
	var fields := [player_name_input, public_name_input, private_name_input, mixer_name_input]
	for f in fields:
		if f and f != source and f.text != new_text:
			f.text = new_text

func _set_create_visibility(p_is_public: bool) -> void:
	_create_is_public = p_is_public
	if create_btn_public and create_btn_private:
		if p_is_public:
			create_btn_public.add_theme_color_override("font_color", SanLutoUITheme.MARIGOLD)
			create_btn_private.add_theme_color_override("font_color", SanLutoUITheme.PARC_SAND)
			create_btn_public.text = "● SALON PUBLIC"
			create_btn_private.text = "○ SALON PRIVÉ"
		else:
			create_btn_public.add_theme_color_override("font_color", SanLutoUITheme.PARC_SAND)
			create_btn_private.add_theme_color_override("font_color", SanLutoUITheme.MARIGOLD)
			create_btn_public.text = "○ SALON PUBLIC"
			create_btn_private.text = "● SALON PRIVÉ"
	if create_visibility_desc:
		if p_is_public:
			create_visibility_desc.text = "Visible de tous dans « Salons Publics » tant que des places restent libres et que la partie n'a pas débuté. Un Code Local (5 car.) et un Code Internet sont aussi générés."
		else:
			create_visibility_desc.text = "Masqué de la liste publique. Connexion uniquement via votre Code Local (5 chiffres/lettres) ou votre Code Internet."

func _open_create_salon_panel() -> void:
	if SanLutoBuildInfo.is_beta_edition():
		if status_label:
			status_label.text = "Édition Bêta : création de salon désactivée (rejoindre uniquement)."
		return
	for modal in [public_salons_panel, private_join_panel, audio_mixer_panel, credits_panel, update_panel]:
		if modal:
			modal.visible = false
	_set_create_visibility(_create_is_public)
	_refresh_duration_estimate()
	create_salon_panel.visible = true
	create_salon_panel.move_to_front()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _open_public_salons_panel() -> void:
	for modal in [create_salon_panel, private_join_panel, audio_mixer_panel, credits_panel, update_panel]:
		if modal:
			modal.visible = false
	public_salons_panel.visible = true
	public_salons_panel.move_to_front()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if lobby and lobby.discovery:
		lobby.discovery.refresh_now()
		_on_public_salons_updated(lobby.discovery.get_public_salons())

func _open_private_join_panel() -> void:
	for modal in [create_salon_panel, public_salons_panel, audio_mixer_panel, credits_panel]:
		if modal:
			modal.visible = false
	if private_join_status_label:
		private_join_status_label.text = ""
	private_join_panel.visible = true
	private_join_panel.move_to_front()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if code_join_input:
		code_join_input.grab_focus()

func _build_create_salon_panel(root: Control) -> void:
	var plaque := SanLutoUITheme.make_woodcut_plaque(44, 28, SanLutoLinocutIcons.bell_title_icon(64), false, 1.8)
	create_salon_panel = plaque["panel"] as PanelContainer
	create_salon_panel.set_anchors_preset(Control.PRESET_CENTER)
	create_salon_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	create_salon_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	create_salon_panel.custom_minimum_size = Vector2(620, 0)
	root.add_child(create_salon_panel)

	var vbox := plaque["vbox"] as VBoxContainer
	vbox.add_theme_constant_override("separation", 9)

	var hdr := Label.new()
	hdr.text = "OUVRIR UN SALON À SAN LUTO"
	hdr.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hdr.add_theme_font_override("font", SanLutoUITheme.font_display())
	hdr.add_theme_font_size_override("font_size", 30)
	hdr.add_theme_color_override("font_color", SanLutoUITheme.BONE_CREAM)
	vbox.add_child(hdr)

	var vis_hbox := HBoxContainer.new()
	vis_hbox.add_theme_constant_override("separation", 12)
	vbox.add_child(vis_hbox)

	create_btn_public = SanLutoUITheme.make_linocut_button("● SALON PUBLIC", false, Vector2(0, 48), 21, 1.9)
	create_btn_public.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	create_btn_public.pressed.connect(func() -> void: _set_create_visibility(true))
	vis_hbox.add_child(create_btn_public)

	create_btn_private = SanLutoUITheme.make_linocut_button("○ SALON PRIVÉ", false, Vector2(0, 48), 21, 2.1)
	create_btn_private.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	create_btn_private.pressed.connect(func() -> void: _set_create_visibility(false))
	vis_hbox.add_child(create_btn_private)

	create_visibility_desc = Label.new()
	create_visibility_desc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	create_visibility_desc.autowrap_mode = TextServer.AUTOWRAP_WORD
	create_visibility_desc.add_theme_font_size_override("font_size", 14)
	create_visibility_desc.add_theme_color_override("font_color", SanLutoUITheme.PARC_SAND)
	vbox.add_child(create_visibility_desc)

	SanLutoUITheme.make_ornament_rule(vbox, 4, 2)

	var name_hbox := HBoxContainer.new()
	name_hbox.add_theme_constant_override("separation", 12)
	vbox.add_child(name_hbox)
	var name_lbl := Label.new()
	name_lbl.text = "Nom sur votre plaque"
	name_lbl.custom_minimum_size = Vector2(190, 0)
	name_lbl.add_theme_color_override("font_color", SanLutoUITheme.PARC_SAND)
	name_hbox.add_child(name_lbl)
	player_name_input = LineEdit.new()
	player_name_input.text = "Don Mateo"
	player_name_input.placeholder_text = "Gravé sur votre maison"
	player_name_input.max_length = 24
	player_name_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	player_name_input.text_changed.connect(func(t: String) -> void: _sync_all_player_names(t, player_name_input))
	name_hbox.add_child(player_name_input)

	var pcount_row := _create_slider_row(vbox, "Habitants", 5, 12, 1, 7)
	player_count_slider = pcount_row["slider"]
	player_count_val_label = pcount_row["value_label"]
	player_count_slider.value_changed.connect(func(_v: float) -> void: _refresh_duration_estimate())

	var mode_hbox := HBoxContainer.new()
	mode_hbox.add_theme_constant_override("separation", 12)
	vbox.add_child(mode_hbox)
	var mode_lbl := Label.new()
	mode_lbl.text = "Distribution des rôles"
	mode_lbl.custom_minimum_size = Vector2(190, 0)
	mode_lbl.add_theme_color_override("font_color", SanLutoUITheme.PARC_SAND)
	mode_hbox.add_child(mode_lbl)
	mode_selector = OptionButton.new()
	mode_selector.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mode_selector.add_item("Standard 10 rôles (Recommandé)", 0)
	mode_selector.add_item("Complet étendu (15 rôles)", 1)
	SanLutoUITheme.style_option_button(mode_selector)
	mode_hbox.add_child(mode_selector)

	var day_row := _create_slider_row(vbox, "Durée du Jour", 60, 420, 15, 210)
	day_dur_slider = day_row["slider"]
	day_dur_val_label = day_row["value_label"]
	day_dur_slider.value_changed.connect(func(_v: float) -> void: _refresh_duration_estimate())

	var trial_row := _create_slider_row(vbox, "Durée du Procès", 45, 240, 15, 120)
	trial_dur_slider = trial_row["slider"]
	trial_dur_val_label = trial_row["value_label"]
	trial_dur_slider.value_changed.connect(func(_v: float) -> void: _refresh_duration_estimate())

	var night_row := _create_slider_row(vbox, "Durée de la Nuit", 30, 180, 15, 75)
	night_dur_slider = night_row["slider"]
	night_dur_val_label = night_row["value_label"]
	night_dur_slider.value_changed.connect(func(_v: float) -> void: _refresh_duration_estimate())

	duration_estimate_rtf = RichTextLabel.new()
	duration_estimate_rtf.bbcode_enabled = true
	duration_estimate_rtf.fit_content = true
	duration_estimate_rtf.scroll_active = false
	duration_estimate_rtf.add_theme_font_size_override("normal_font_size", 15)
	vbox.add_child(duration_estimate_rtf)

	SanLutoUITheme.make_ornament_rule(vbox, 4, 2)

	var btn_open := SanLutoUITheme.make_linocut_button("OUVRIR LA PAROISSE", true, Vector2(0, 52), 25, 2.2)
	btn_open.pressed.connect(_on_create_salon_pressed)
	vbox.add_child(btn_open)

	var sub_btns := HBoxContainer.new()
	sub_btns.add_theme_constant_override("separation", 12)
	vbox.add_child(sub_btns)

	var btn_solo_quick := SanLutoUITheme.make_linocut_button("PARTIE RAPIDE SOLO (IA)", false, Vector2(0, 44), 19, 2.3)
	btn_solo_quick.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_solo_quick.pressed.connect(_on_solo_pressed)
	sub_btns.add_child(btn_solo_quick)

	var btn_back := SanLutoUITheme.make_linocut_button("RETOUR", false, Vector2(160, 44), 19, 2.4)
	btn_back.pressed.connect(func() -> void:
		create_salon_panel.visible = false
		_restore_mouse_mode_after_modal()
	)
	sub_btns.add_child(btn_back)

	_set_create_visibility(true)

func _build_public_salons_panel(root: Control) -> void:
	var plaque := SanLutoUITheme.make_woodcut_plaque(44, 30, SanLutoLinocutIcons.speech_scroll_icon(64), false, 3.1)
	public_salons_panel = plaque["panel"] as PanelContainer
	public_salons_panel.set_anchors_preset(Control.PRESET_CENTER)
	public_salons_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	public_salons_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	public_salons_panel.custom_minimum_size = Vector2(640, 420)
	root.add_child(public_salons_panel)

	var vbox := plaque["vbox"] as VBoxContainer
	vbox.add_theme_constant_override("separation", 10)

	var hdr := Label.new()
	hdr.text = "SALONS PUBLICS OUVERTS"
	hdr.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hdr.add_theme_font_override("font", SanLutoUITheme.font_display())
	hdr.add_theme_font_size_override("font_size", 30)
	hdr.add_theme_color_override("font_color", SanLutoUITheme.BONE_CREAM)
	vbox.add_child(hdr)

	var name_hbox := HBoxContainer.new()
	name_hbox.add_theme_constant_override("separation", 12)
	vbox.add_child(name_hbox)
	var name_lbl := Label.new()
	name_lbl.text = "Votre nom"
	name_lbl.custom_minimum_size = Vector2(120, 0)
	name_lbl.add_theme_color_override("font_color", SanLutoUITheme.PARC_SAND)
	name_hbox.add_child(name_lbl)
	public_name_input = LineEdit.new()
	public_name_input.text = "Don Mateo"
	public_name_input.max_length = 24
	public_name_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	public_name_input.text_changed.connect(func(t: String) -> void: _sync_all_player_names(t, public_name_input))
	name_hbox.add_child(public_name_input)

	SanLutoUITheme.make_ornament_rule(vbox, 2, 2)

	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0, 220)
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vbox.add_child(scroll)

	public_salons_list_vbox = VBoxContainer.new()
	public_salons_list_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	public_salons_list_vbox.add_theme_constant_override("separation", 8)
	scroll.add_child(public_salons_list_vbox)

	public_salons_status_label = Label.new()
	public_salons_status_label.text = ""
	public_salons_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	public_salons_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD
	public_salons_status_label.add_theme_font_size_override("font_size", 15)
	public_salons_status_label.add_theme_color_override("font_color", SanLutoUITheme.MARIGOLD)
	vbox.add_child(public_salons_status_label)

	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 12)
	vbox.add_child(footer)

	var btn_refresh := SanLutoUITheme.make_linocut_button("ACTUALISER", false, Vector2(0, 44), 20, 3.2)
	btn_refresh.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_refresh.pressed.connect(func() -> void:
		if lobby and lobby.discovery:
			lobby.discovery.refresh_now()
			_on_public_salons_updated(lobby.discovery.get_public_salons())
	)
	footer.add_child(btn_refresh)

	var btn_back := SanLutoUITheme.make_linocut_button("RETOUR", false, Vector2(180, 44), 20, 3.3)
	btn_back.pressed.connect(func() -> void:
		public_salons_panel.visible = false
		_restore_mouse_mode_after_modal()
	)
	footer.add_child(btn_back)

func _build_private_join_panel(root: Control) -> void:
	var plaque := SanLutoUITheme.make_woodcut_plaque(44, 30, SanLutoLinocutIcons.candle_vela_icon(64), false, 3.6)
	private_join_panel = plaque["panel"] as PanelContainer
	private_join_panel.set_anchors_preset(Control.PRESET_CENTER)
	private_join_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	private_join_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	private_join_panel.custom_minimum_size = Vector2(580, 0)
	root.add_child(private_join_panel)

	var vbox := plaque["vbox"] as VBoxContainer
	vbox.add_theme_constant_override("separation", 10)

	var hdr := Label.new()
	hdr.text = "REJOINDRE AVEC UN CODE"
	hdr.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hdr.add_theme_font_override("font", SanLutoUITheme.font_display())
	hdr.add_theme_font_size_override("font_size", 30)
	hdr.add_theme_color_override("font_color", SanLutoUITheme.BONE_CREAM)
	vbox.add_child(hdr)

	var help_lbl := Label.new()
	help_lbl.text = "Entrez le Code Local (5 caractères, ex. K7M4P) sur votre réseau local\nou le Code Internet partagé par l'hôte (ex. XXXX-XXXX-XXXX-XXXX)."
	help_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	help_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD
	help_lbl.add_theme_font_size_override("font_size", 15)
	help_lbl.add_theme_color_override("font_color", SanLutoUITheme.PARC_SAND)
	vbox.add_child(help_lbl)

	var name_hbox := HBoxContainer.new()
	name_hbox.add_theme_constant_override("separation", 12)
	vbox.add_child(name_hbox)
	var name_lbl := Label.new()
	name_lbl.text = "Votre nom"
	name_lbl.custom_minimum_size = Vector2(120, 0)
	name_lbl.add_theme_color_override("font_color", SanLutoUITheme.PARC_SAND)
	name_hbox.add_child(name_lbl)
	private_name_input = LineEdit.new()
	private_name_input.text = "Don Mateo"
	private_name_input.max_length = 24
	private_name_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	private_name_input.text_changed.connect(func(t: String) -> void: _sync_all_player_names(t, private_name_input))
	name_hbox.add_child(private_name_input)

	var code_hbox := HBoxContainer.new()
	code_hbox.add_theme_constant_override("separation", 10)
	vbox.add_child(code_hbox)

	code_join_input = LineEdit.new()
	code_join_input.placeholder_text = "Code Local (5 car.) ou Code Internet"
	code_join_input.alignment = HORIZONTAL_ALIGNMENT_CENTER
	code_join_input.max_length = 34
	code_join_input.custom_minimum_size = Vector2(0, 52)
	code_join_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	code_join_input.add_theme_font_override("font", SanLutoUITheme.font_display())
	code_join_input.add_theme_font_size_override("font_size", 24)
	code_join_input.text_submitted.connect(func(_t: String) -> void: _on_join_with_code_pressed())
	code_hbox.add_child(code_join_input)

	var btn_paste := SanLutoUITheme.make_linocut_button("COLLER", false, Vector2(115, 52), 18, 3.7)
	btn_paste.pressed.connect(func() -> void:
		var clip := DisplayServer.clipboard_get().strip_edges()
		if not clip.is_empty():
			code_join_input.text = clip
	)
	code_hbox.add_child(btn_paste)

	private_join_status_label = Label.new()
	private_join_status_label.text = ""
	private_join_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	private_join_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD
	private_join_status_label.add_theme_font_size_override("font_size", 15)
	private_join_status_label.add_theme_color_override("font_color", SanLutoUITheme.MARIGOLD)
	vbox.add_child(private_join_status_label)

	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 12)
	vbox.add_child(footer)

	var btn_enter := SanLutoUITheme.make_linocut_button("ENTRER DANS LA PAROISSE", true, Vector2(0, 50), 22, 3.8)
	btn_enter.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_enter.pressed.connect(_on_join_with_code_pressed)
	footer.add_child(btn_enter)

	var btn_back := SanLutoUITheme.make_linocut_button("RETOUR", false, Vector2(150, 50), 20, 3.9)
	btn_back.pressed.connect(func() -> void:
		if lobby and lobby.discovery:
			lobby.discovery.cancel_code_lookup()
		private_join_panel.visible = false
		_restore_mouse_mode_after_modal()
	)
	footer.add_child(btn_back)

# === MODALE PARAMÈTRES, VOLUMES & CHAT VOCAL [M] (PLAQUE BOIS GRAVÉE + SOLEIL) ===

func _build_audio_mixer_panel(root: Control) -> void:
	var plaque := SanLutoUITheme.make_woodcut_plaque(42, 30, SanLutoLinocutIcons.sun_settings_icon(64), false, 2.3)
	audio_mixer_panel = plaque["panel"] as PanelContainer
	audio_mixer_panel.set_anchors_preset(Control.PRESET_CENTER)
	audio_mixer_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	audio_mixer_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	audio_mixer_panel.custom_minimum_size = Vector2(580, 0)
	root.add_child(audio_mixer_panel)

	var vbox := plaque["vbox"] as VBoxContainer
	vbox.add_theme_constant_override("separation", 9)

	var hdr := Label.new()
	hdr.text = "PARAMÈTRES, AUDIO & VOIX"
	hdr.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hdr.add_theme_font_override("font", SanLutoUITheme.font_display())
	hdr.add_theme_font_size_override("font_size", 30)
	hdr.add_theme_color_override("font_color", SanLutoUITheme.BONE_CREAM)
	vbox.add_child(hdr)

	var name_hbox := HBoxContainer.new()
	name_hbox.add_theme_constant_override("separation", 12)
	vbox.add_child(name_hbox)
	var name_lbl := Label.new()
	name_lbl.text = "Nom sur votre plaque"
	name_lbl.custom_minimum_size = Vector2(180, 0)
	name_lbl.add_theme_color_override("font_color", SanLutoUITheme.PARC_SAND)
	name_hbox.add_child(name_lbl)
	mixer_name_input = LineEdit.new()
	mixer_name_input.text = "Don Mateo"
	mixer_name_input.max_length = 24
	mixer_name_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mixer_name_input.text_changed.connect(func(t: String) -> void:
		_sync_all_player_names(t, mixer_name_input)
		if lobby and lobby.is_in_church_lobby:
			lobby.set_local_player_name(t)
			if multiplayer.has_multiplayer_peer() and not (multiplayer.multiplayer_peer is OfflineMultiplayerPeer):
				lobby._rpc_register_client_name.rpc_id(1, t)
	)
	name_hbox.add_child(mixer_name_input)

	var mic_hbox := HBoxContainer.new()
	mic_hbox.add_theme_constant_override("separation", 12)
	vbox.add_child(mic_hbox)
	var mic_lbl := Label.new()
	mic_lbl.text = "Microphone"
	mic_lbl.custom_minimum_size = Vector2(180, 0)
	mic_lbl.add_theme_color_override("font_color", SanLutoUITheme.PARC_SAND)
	mic_hbox.add_child(mic_lbl)
	mic_mode_selector = OptionButton.new()
	mic_mode_selector.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mic_mode_selector.add_item("Micro ouvert (détection vocale douce)", 0)
	mic_mode_selector.add_item("Appuyer pour parler [V]", 1)
	mic_mode_selector.add_item("Micro coupé", 2)
	SanLutoUITheme.style_option_button(mic_mode_selector)
	mic_mode_selector.item_selected.connect(func(idx: int) -> void:
		VoiceChatSystem.set_mic_mode(idx as VoiceChatSystem.MicMode)
	)
	mic_hbox.add_child(mic_mode_selector)

	var level_hbox := HBoxContainer.new()
	level_hbox.add_theme_constant_override("separation", 12)
	vbox.add_child(level_hbox)
	var lvl_lbl := Label.new()
	lvl_lbl.text = "Niveau micro"
	lvl_lbl.custom_minimum_size = Vector2(180, 0)
	lvl_lbl.add_theme_color_override("font_color", SanLutoUITheme.PARC_SAND)
	level_hbox.add_child(lvl_lbl)
	mic_level_bar = ProgressBar.new()
	mic_level_bar.max_value = 100.0
	mic_level_bar.value = 0.0
	mic_level_bar.show_percentage = false
	mic_level_bar.custom_minimum_size = Vector2(0, 18)
	mic_level_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mic_level_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	level_hbox.add_child(mic_level_bar)

	btn_mic_loopback = SanLutoUITheme.make_linocut_button("ÉCOUTER MON MICRO : OFF", false, Vector2(210, 34), 15, 2.4)
	btn_mic_loopback.pressed.connect(func() -> void:
		var next_state := not VoiceChatSystem.mic_loopback_test
		VoiceChatSystem.set_mic_loopback_test(next_state)
		btn_mic_loopback.text = "ÉCOUTER MON MICRO : ON" if next_state else "ÉCOUTER MON MICRO : OFF"
		btn_mic_loopback.add_theme_color_override("font_color", SanLutoUITheme.MARIGOLD if next_state else SanLutoUITheme.BONE_CREAM)
	)
	level_hbox.add_child(btn_mic_loopback)

	SanLutoUITheme.make_ornament_rule(vbox, 4, 2)

	var m_row := _create_slider_row(vbox, "Volume général", 0, 150, 5, 100)
	master_vol_slider = m_row["slider"]
	m_row["value_label"].text = "100%"
	master_vol_slider.value_changed.connect(func(v: float) -> void:
		m_row["value_label"].text = "%d%%" % int(v)
		SanLutoAudio.set_bus_linear_volume("Master", v / 100.0)
	)

	var v_row := _create_slider_row(vbox, "Voix & Murmures", 0, 150, 5, 100)
	voice_vol_slider = v_row["slider"]
	v_row["value_label"].text = "100%"
	voice_vol_slider.value_changed.connect(func(v: float) -> void:
		v_row["value_label"].text = "%d%%" % int(v)
		SanLutoAudio.set_bus_linear_volume("VoiceChat", v / 100.0)
	)

	var s_row := _create_slider_row(vbox, "Cloches & Ambiance", 0, 150, 5, 100)
	sfx_vol_slider = s_row["slider"]
	s_row["value_label"].text = "100%"
	sfx_vol_slider.value_changed.connect(func(v: float) -> void:
		s_row["value_label"].text = "%d%%" % int(v)
		SanLutoAudio.set_bus_linear_volume("SFX", v / 100.0)
	)

	# Codes du salon actif (affichés si dans l'Église)
	mixer_codes_box = VBoxContainer.new()
	mixer_codes_box.visible = false
	mixer_codes_box.add_theme_constant_override("separation", 6)
	vbox.add_child(mixer_codes_box)

	SanLutoUITheme.make_ornament_rule(mixer_codes_box, 2, 2)

	var mix_loc_row := HBoxContainer.new()
	mix_loc_row.add_theme_constant_override("separation", 10)
	mixer_codes_box.add_child(mix_loc_row)
	mixer_local_code_lbl = Label.new()
	mixer_local_code_lbl.text = "Code Local : -----"
	mixer_local_code_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mixer_local_code_lbl.add_theme_font_override("font", SanLutoUITheme.font_display())
	mixer_local_code_lbl.add_theme_font_size_override("font_size", 20)
	mixer_local_code_lbl.add_theme_color_override("font_color", SanLutoUITheme.MARIGOLD)
	mix_loc_row.add_child(mixer_local_code_lbl)
	var btn_mix_cp1 := SanLutoUITheme.make_linocut_button("COPIER LOCAL", false, Vector2(150, 34), 15, 2.5)
	btn_mix_cp1.pressed.connect(func() -> void: _copy_salon_code(true))
	mix_loc_row.add_child(btn_mix_cp1)

	var mix_inet_row := HBoxContainer.new()
	mix_inet_row.add_theme_constant_override("separation", 10)
	mixer_codes_box.add_child(mix_inet_row)
	mixer_internet_code_lbl = Label.new()
	mixer_internet_code_lbl.text = "Code Internet : ----"
	mixer_internet_code_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mixer_internet_code_lbl.add_theme_font_size_override("font_size", 16)
	mixer_internet_code_lbl.add_theme_color_override("font_color", SanLutoUITheme.BONE_CREAM)
	mix_inet_row.add_child(mixer_internet_code_lbl)
	var btn_mix_cp2 := SanLutoUITheme.make_linocut_button("COPIER INTERNET", false, Vector2(150, 34), 15, 2.6)
	btn_mix_cp2.pressed.connect(func() -> void: _copy_salon_code(false))
	mix_inet_row.add_child(btn_mix_cp2)

	SanLutoUITheme.make_ornament_rule(vbox, 4, 2)

	var test_hbox := HBoxContainer.new()
	test_hbox.add_theme_constant_override("separation", 12)
	vbox.add_child(test_hbox)

	var btn_test_voice := SanLutoUITheme.make_linocut_button("TESTER LA VOIX", false, Vector2(0, 42), 20, 2.5)
	btn_test_voice.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_test_voice.pressed.connect(func() -> void:
		var lp := get_tree().get_first_node_in_group("local_player") as Node3D
		var my_id := str(lp.name).to_int() if lp else 1
		VoiceChatSystem.emit_speech(my_id, "Un, deux... m'entendez-vous clairement sous la voûte de l'église ?", false, {"tag": "mic_check"})
	)
	test_hbox.add_child(btn_test_voice)

	var btn_test_bell := SanLutoUITheme.make_linocut_button("LA CAMPANA", false, Vector2(0, 42), 20, 2.7)
	btn_test_bell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_test_bell.pressed.connect(func() -> void:
		SanLutoAudio._play_global(null, 196.0, 1.4, "bell", -4.0)
	)
	test_hbox.add_child(btn_test_bell)

	btn_mixer_launch = SanLutoUITheme.make_linocut_button("SONNER LE DÉPART", true, Vector2(0, 48), 23, 2.9)
	btn_mixer_launch.pressed.connect(func() -> void:
		audio_mixer_panel.visible = false
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		lobby.launch_from_lobby()
	)
	vbox.add_child(btn_mixer_launch)

	var btn_close_mix := SanLutoUITheme.make_linocut_button("VALIDER & REFERMER", true, Vector2(0, 46), 22, 3.0)
	btn_close_mix.pressed.connect(func() -> void:
		audio_mixer_panel.visible = false
		_restore_mouse_mode_after_modal()
	)
	vbox.add_child(btn_close_mix)

func _toggle_audio_mixer_panel() -> void:
	audio_mixer_panel.visible = not audio_mixer_panel.visible
	if audio_mixer_panel.visible:
		_close_local_notebook_if_open()
		for modal in [create_salon_panel, public_salons_panel, private_join_panel, talk_panel, nominate_panel, role_reveal_panel, astrolabe_panel, credits_panel]:
			if modal:
				modal.visible = false
		btn_mixer_launch.visible = (lobby != null and lobby.is_in_church_lobby and multiplayer.is_server())
		if mixer_codes_box:
			mixer_codes_box.visible = (lobby != null and lobby.is_in_church_lobby and not lobby.salon_local_code.is_empty())
		audio_mixer_panel.move_to_front()
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	else:
		_restore_mouse_mode_after_modal()

# === MODALE CRÉDITS & FOLKLORE ===

func _build_credits_panel(root: Control) -> void:
	var plaque := SanLutoUITheme.make_woodcut_plaque(44, 34, SanLutoLinocutIcons.grimoire_credits_icon(64), false, 3.8)
	credits_panel = plaque["panel"] as PanelContainer
	credits_panel.set_anchors_preset(Control.PRESET_CENTER)
	credits_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	credits_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	credits_panel.custom_minimum_size = Vector2(540, 0)
	root.add_child(credits_panel)

	var vbox := plaque["vbox"] as VBoxContainer
	vbox.add_theme_constant_override("separation", 10)

	var hdr := Label.new()
	hdr.text = "PÉTALO Y CAMPANA — CRÉDITS"
	hdr.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hdr.add_theme_font_override("font", SanLutoUITheme.font_display())
	hdr.add_theme_font_size_override("font_size", 30)
	hdr.add_theme_color_override("font_color", SanLutoUITheme.BONE_CREAM)
	vbox.add_child(hdr)

	var body := RichTextLabel.new()
	body.bbcode_enabled = true
	body.fit_content = true
	body.scroll_active = false
	body.add_theme_font_size_override("normal_font_size", 17)
	body.text = (
		"[center][color=#%s]Un huis clos de déduction sociale au cœur du pueblo de San Luto,\n" % SanLutoUITheme.HEX_BONE
		+ "inspiré des veillées du Día de los Muertos et des grands jeux à rôles cachés.[/color]\n\n"
		+ "[color=#%s]LA OFRENDA[/color]  [color=#%s]— Autel central du Kiosque où reposent cierges et offrandes.[/color]\n" % [SanLutoUITheme.HEX_GOLD, SanLutoUITheme.HEX_SAND]
		+ "[color=#%s]CEMPASÚCHIL[/color]  [color=#%s]— Pétale d'or déposé pour condamner un suspect au procès.[/color]\n" % [SanLutoUITheme.HEX_GOLD, SanLutoUITheme.HEX_SAND]
		+ "[color=#%s]EL NAHUAL[/color]  [color=#%s]— Créature nocturne dissimulée parmi les habitants.[/color]\n\n" % [SanLutoUITheme.HEX_RED, SanLutoUITheme.HEX_SAND]
		+ "[color=#%s]Moteur Godot 4.7 Forward+  ·  Audio spatialisé & Gravure San Luto[/color][/center]" % SanLutoUITheme.HEX_SAND
	)
	vbox.add_child(body)

	var btn_close := SanLutoUITheme.make_linocut_button("REFERMER", true, Vector2(0, 46), 22, 3.9)
	btn_close.pressed.connect(func() -> void:
		credits_panel.visible = false
		_restore_mouse_mode_after_modal()
	)
	vbox.add_child(btn_close)

# === CARTOUCHE ÉDITION / VERSION & PLAQUE D'AUTO-UPDATE ===

func _sync_host_button_edition_state() -> void:
	if not btn_host:
		return
	if SanLutoBuildInfo.is_beta_edition():
		SanLutoUITheme.set_linocut_button_disabled(btn_host, true, true)
		btn_host.tooltip_text = "Indisponible dans l'Édition Bêta — rejoignez un salon public ou privé."
	else:
		SanLutoUITheme.set_linocut_button_disabled(btn_host, false, true)
		btn_host.tooltip_text = ""

func _build_title_version_bar(root: Control) -> void:
	var wash := SanLutoUITheme.make_ink_wash_box(16, 8, false, Color(0.06, 0.048, 0.04, 0.72), 4.7)
	title_version_bar = wash["panel"] as PanelContainer
	title_version_bar.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	title_version_bar.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	title_version_bar.grow_vertical = Control.GROW_DIRECTION_BEGIN
	title_version_bar.offset_right = -24
	title_version_bar.offset_bottom = -20
	root.add_child(title_version_bar)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 10)
	hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	(wash["vbox"] as VBoxContainer).add_child(hbox)

	title_version_label = Label.new()
	title_version_label.add_theme_font_override("font", SanLutoUITheme.font_medium())
	title_version_label.add_theme_font_size_override("font_size", 14)
	title_version_label.add_theme_color_override("font_color", SanLutoUITheme.PARC_SAND)
	hbox.add_child(title_version_label)

	btn_check_updates = SanLutoUITheme.make_linocut_button("MÀJ", false, Vector2(108, 30), 14, 4.9)
	btn_check_updates.pressed.connect(func() -> void:
		if SanLutoAutoUpdater:
			if SanLutoAutoUpdater.update_ready or not SanLutoAutoUpdater.latest_remote_info.is_empty():
				_open_update_panel(SanLutoAutoUpdater.latest_remote_info)
			else:
				SanLutoAutoUpdater.check_for_updates(false)
	)
	hbox.add_child(btn_check_updates)
	_refresh_title_version_badge("")

func _refresh_title_version_badge(updater_status: String) -> void:
	if not title_version_label:
		return
	var ver := SanLutoAutoUpdater.effective_version if SanLutoAutoUpdater else SanLutoBuildInfo.VERSION
	var ed := SanLutoBuildInfo.get_edition_label()
	var tail := updater_status if not updater_status.is_empty() else "Prêt"
	title_version_label.text = "v%s  ·  %s  ·  %s" % [ver, ed, tail]

func _build_update_panel(root: Control) -> void:
	var plaque := SanLutoUITheme.make_woodcut_plaque(44, 30, SanLutoLinocutIcons.candle_vela_icon(64), false, 6.2)
	update_panel = plaque["panel"] as PanelContainer
	update_panel.set_anchors_preset(Control.PRESET_CENTER)
	update_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	update_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	update_panel.custom_minimum_size = Vector2(560, 0)
	root.add_child(update_panel)

	var vbox := plaque["vbox"] as VBoxContainer
	vbox.add_theme_constant_override("separation", 10)

	update_title_label = Label.new()
	update_title_label.text = "MISE À JOUR DISPONIBLE"
	update_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	update_title_label.add_theme_font_override("font", SanLutoUITheme.font_display())
	update_title_label.add_theme_font_size_override("font_size", 30)
	update_title_label.add_theme_color_override("font_color", SanLutoUITheme.MARIGOLD)
	vbox.add_child(update_title_label)

	update_notes_rtf = RichTextLabel.new()
	update_notes_rtf.bbcode_enabled = true
	update_notes_rtf.fit_content = true
	update_notes_rtf.scroll_active = false
	update_notes_rtf.custom_minimum_size = Vector2(460, 64)
	update_notes_rtf.add_theme_font_size_override("normal_font_size", 16)
	vbox.add_child(update_notes_rtf)

	update_progress_bar = ProgressBar.new()
	update_progress_bar.min_value = 0.0
	update_progress_bar.max_value = 100.0
	update_progress_bar.value = 0.0
	update_progress_bar.custom_minimum_size = Vector2(0, 22)
	update_progress_bar.visible = false
	vbox.add_child(update_progress_bar)

	update_status_label = Label.new()
	update_status_label.text = ""
	update_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	update_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD
	update_status_label.add_theme_font_size_override("font_size", 15)
	update_status_label.add_theme_color_override("font_color", SanLutoUITheme.PARC_SAND)
	vbox.add_child(update_status_label)

	var btn_row := HBoxContainer.new()
	btn_row.add_theme_constant_override("separation", 12)
	vbox.add_child(btn_row)

	btn_update_action = SanLutoUITheme.make_linocut_button("METTRE À JOUR", true, Vector2(0, 46), 21, 6.4)
	btn_update_action.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_update_action.pressed.connect(func() -> void:
		if not SanLutoAutoUpdater:
			return
		if SanLutoAutoUpdater.update_ready:
			SanLutoAutoUpdater.restart_to_apply_update()
		elif not SanLutoAutoUpdater.is_downloading:
			btn_update_action.disabled = true
			update_progress_bar.visible = true
			update_progress_bar.value = 0.0
			update_status_label.add_theme_color_override("font_color", SanLutoUITheme.MARIGOLD)
			update_status_label.text = "Connexion au dépôt GitHub..."
			SanLutoAutoUpdater.start_download_update()
	)
	btn_row.add_child(btn_update_action)

	btn_update_later = SanLutoUITheme.make_linocut_button("PLUS TARD", false, Vector2(180, 46), 20, 6.5)
	btn_update_later.pressed.connect(func() -> void:
		update_panel.visible = false
		_restore_mouse_mode_after_modal()
	)
	btn_row.add_child(btn_update_later)

func _open_update_panel(info: Dictionary) -> void:
	if not update_panel:
		return
	for modal in [create_salon_panel, public_salons_panel, private_join_panel, audio_mixer_panel, credits_panel]:
		if modal:
			modal.visible = false
	var ver := str(info.get("version", ""))
	var notes := str(info.get("release_notes", "Corrections, optimisations réseau et nouveautés de San Luto."))
	update_title_label.text = "MISE À JOUR v%s" % ver if not ver.is_empty() else "MISE À JOUR DU JEU"
	update_notes_rtf.text = "[center][color=#%s]%s — Version actuelle v%s[/color]\n\n[color=#%s]%s[/color][/center]" % [
		SanLutoUITheme.HEX_SAND,
		SanLutoBuildInfo.get_edition_label(),
		SanLutoAutoUpdater.effective_version if SanLutoAutoUpdater else SanLutoBuildInfo.VERSION,
		SanLutoUITheme.HEX_BONE,
		notes
	]
	if SanLutoAutoUpdater and SanLutoAutoUpdater.update_ready:
		update_progress_bar.visible = true
		update_progress_bar.value = 100.0
		btn_update_action.text = "REDÉMARRER POUR APPLIQUER"
		btn_update_action.disabled = false
		update_status_label.text = "Mise à jour vérifiée (SHA-256 valide). Prête au redémarrage."
	else:
		update_progress_bar.visible = false
		btn_update_action.text = "METTRE À JOUR"
		btn_update_action.disabled = false
		update_status_label.text = "Téléchargement sécurisé depuis GitHub avec contrôle SHA-256."
	update_panel.visible = true
	update_panel.move_to_front()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _on_updater_status_changed(state_text: String) -> void:
	_refresh_title_version_badge(state_text)
	if status_label and is_lobby_visible() and status_label.text.begins_with("Vérification"):
		status_label.text = state_text

func _on_updater_available(info: Dictionary) -> void:
	var ver := str(info.get("version", ""))
	_refresh_title_version_badge("Nouvelle v%s !" % ver)
	if btn_check_updates:
		btn_check_updates.text = "MÀJ v%s" % ver
	if lobby_panel and lobby_panel.visible and not (create_salon_panel and create_salon_panel.visible) and not (public_salons_panel and public_salons_panel.visible) and not (private_join_panel and private_join_panel.visible):
		_open_update_panel(info)

func _on_updater_progress(percent: float, detail: String) -> void:
	if update_progress_bar:
		update_progress_bar.visible = true
		update_progress_bar.value = percent
	if update_status_label:
		update_status_label.add_theme_color_override("font_color", SanLutoUITheme.MARIGOLD)
		update_status_label.text = detail

func _on_updater_ready_to_restart(new_version: String) -> void:
	if update_progress_bar:
		update_progress_bar.visible = true
		update_progress_bar.value = 100.0
	if update_status_label:
		update_status_label.add_theme_color_override("font_color", SanLutoUITheme.MARIGOLD)
		update_status_label.text = "v%s prête et vérifiée (SHA-256 OK). Redémarrez pour appliquer !" % new_version
	if btn_update_action:
		btn_update_action.disabled = false
		btn_update_action.text = "REDÉMARRER MAINTENANT"
	_refresh_title_version_badge("Prêt : v%s" % new_version)

func _on_updater_error(message: String) -> void:
	if update_status_label and update_panel and update_panel.visible:
		update_status_label.add_theme_color_override("font_color", SanLutoUITheme.COCHINEAL_RED)
		update_status_label.text = message
	if btn_update_action:
		btn_update_action.disabled = false
	if status_label and is_lobby_visible():
		status_label.text = message

func _toggle_credits_panel() -> void:
	credits_panel.visible = not credits_panel.visible
	if credits_panel.visible:
		_close_local_notebook_if_open()
		for modal in [create_salon_panel, public_salons_panel, private_join_panel, talk_panel, nominate_panel, role_reveal_panel, astrolabe_panel, audio_mixer_panel]:
			if modal:
				modal.visible = false
		credits_panel.move_to_front()
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	else:
		_restore_mouse_mode_after_modal()

# === ÉCRAN SOLENNEL DE RÉVÉLATION DU RÔLE [H] ===

func _build_role_reveal_panel(root: Control) -> void:
	var plaque := SanLutoUITheme.make_woodcut_plaque(48, 32, SanLutoLinocutIcons.candle_vela_icon(64), false, 3.1)
	role_reveal_panel = plaque["panel"] as PanelContainer
	role_reveal_panel.set_anchors_preset(Control.PRESET_CENTER)
	role_reveal_panel.offset_left = -465
	role_reveal_panel.offset_right = 465
	role_reveal_panel.offset_top = -380
	role_reveal_panel.offset_bottom = 380
	root.add_child(role_reveal_panel)

	var vbox := plaque["vbox"] as VBoxContainer
	vbox.add_theme_constant_override("separation", 6)

	reveal_identity_label = Label.new()
	reveal_identity_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	reveal_identity_label.add_theme_font_override("font", SanLutoUITheme.font_medium())
	reveal_identity_label.add_theme_font_size_override("font_size", 17)
	reveal_identity_label.add_theme_color_override("font_color", SanLutoUITheme.PARC_SAND)
	vbox.add_child(reveal_identity_label)

	reveal_role_title = Label.new()
	reveal_role_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	reveal_role_title.add_theme_font_override("font", SanLutoUITheme.font_display())
	reveal_role_title.add_theme_font_size_override("font_size", 36)
	vbox.add_child(reveal_role_title)

	reveal_camp_label = Label.new()
	reveal_camp_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	reveal_camp_label.add_theme_font_override("font", SanLutoUITheme.font_medium())
	reveal_camp_label.add_theme_font_size_override("font_size", 17)
	vbox.add_child(reveal_camp_label)

	SanLutoUITheme.make_ornament_rule(vbox, 4, 4)

	reveal_body_rtf = RichTextLabel.new()
	reveal_body_rtf.bbcode_enabled = true
	reveal_body_rtf.size_flags_vertical = Control.SIZE_EXPAND_FILL
	reveal_body_rtf.scroll_active = true
	reveal_body_rtf.add_theme_font_size_override("normal_font_size", 16)
	vbox.add_child(reveal_body_rtf)

	var btn_ack := SanLutoUITheme.make_linocut_button("ENTRER À SAN LUTO", true, Vector2(0, 50), 24, 3.4)
	btn_ack.pressed.connect(func() -> void:
		role_reveal_panel.visible = false
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	)
	vbox.add_child(btn_ack)

func _populate_and_show_role_reveal() -> void:
	if not _has_role_assigned:
		return
	var lp := get_tree().get_first_node_in_group("local_player") as Node3D
	var my_id := str(lp.name).to_int() if lp else 1
	var my_name := VeladorDirector.get_villager_name(my_id)
	var my_house := VeladorDirector.get_villager_house_num(my_id)

	var brief := VeladorDirector.build_role_reveal_briefing(
		_last_apparent_role,
		_last_dawn_clue,
		state_machine.duration_day,
		state_machine.duration_trial,
		state_machine.duration_night,
		lobby.configured_player_count
	)

	reveal_identity_label.text = "MAISON %d  ·  %s" % [my_house, my_name.to_upper()]
	reveal_role_title.text = str(brief["role_name"]).to_upper()
	var is_evil := bool(brief["is_evil"])
	reveal_role_title.add_theme_color_override("font_color", SanLutoUITheme.COCHINEAL_RED if is_evil else SanLutoUITheme.MARIGOLD)
	reveal_camp_label.text = str(brief["camp_name"]).to_upper()
	reveal_camp_label.add_theme_color_override("font_color", SanLutoUITheme.COCHINEAL_RED if is_evil else SanLutoUITheme.PARC_SAND)

	var clue_block := ""
	var raw_clue := str(brief.get("dawn_clue", ""))
	if not raw_clue.is_empty():
		clue_block = "\n[color=#%s]%s[/color]\n" % [SanLutoUITheme.HEX_GOLD, raw_clue]

	reveal_body_rtf.text = (
		"[color=#%s]%s[/color]\n" % [SanLutoUITheme.HEX_BONE, str(brief["objective"])]
		+ clue_block
		+ "\n[color=#%s]JOUR  —  %s\n" % [SanLutoUITheme.HEX_SAND, str(brief["phase_day"])]
		+ "PROCÈS  —  %s\n" % str(brief["phase_trial"])
		+ "NUIT  —  %s[/color]\n\n" % str(brief["phase_night"])
		+ "[color=#%s]%s[/color]" % [SanLutoUITheme.HEX_BONE, str(brief["win_conditions"])]
	)

	role_reveal_panel.visible = true
	role_reveal_panel.move_to_front()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _toggle_role_reveal_panel() -> void:
	if role_reveal_panel.visible:
		role_reveal_panel.visible = false
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	else:
		_populate_and_show_role_reveal()

# === DIALOGUE, ACCUSATION, ASTROLABE, CARNET & GRIMOIRE ===

func _build_talk_panel(root: Control) -> void:
	var plaque := SanLutoUITheme.make_woodcut_plaque(42, 30, SanLutoLinocutIcons.speech_scroll_icon(56), false, 4.2)
	talk_panel = plaque["panel"] as PanelContainer
	talk_panel.set_anchors_preset(Control.PRESET_CENTER)
	talk_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	talk_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	talk_panel.custom_minimum_size = Vector2(530, 0)
	root.add_child(talk_panel)

	var vbox := plaque["vbox"] as VBoxContainer
	vbox.add_theme_constant_override("separation", 10)

	var hdr := Label.new()
	hdr.text = "PRENDRE LA PAROLE"
	hdr.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hdr.add_theme_font_override("font", SanLutoUITheme.font_display())
	hdr.add_theme_font_size_override("font_size", 28)
	hdr.add_theme_color_override("font_color", SanLutoUITheme.BONE_CREAM)
	vbox.add_child(hdr)

	talk_whisper_check = CheckButton.new()
	talk_whisper_check.text = "Murmurer à voix basse (2,5 m)"
	vbox.add_child(talk_whisper_check)

	var btn_ask := SanLutoUITheme.make_linocut_button("INTERROGER SUR SON RÔLE", false, Vector2(0, 42), 20, 4.3)
	btn_ask.pressed.connect(func() -> void:
		var aimed := _get_aimed_villager()
		var who := VeladorDirector.get_villager_name(aimed) if aimed != -1 else "mes amis"
		_emit_player_speech(
			"Dites-moi %s, quel est votre rôle et qu'avez-vous remarqué aujourd'hui ?" % who,
			{"tag": "ask_role", "addressed_id": aimed}
		)
	)
	vbox.add_child(btn_ask)

	var claim_hbox := HBoxContainer.new()
	claim_hbox.add_theme_constant_override("separation", 10)
	vbox.add_child(claim_hbox)

	talk_role_option = OptionButton.new()
	talk_role_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var claimable := [
		VeladorDirector.Role.PADRE, VeladorDirector.Role.CURANDERO,
		VeladorDirector.Role.ADIVINA, VeladorDirector.Role.CHARRO,
		VeladorDirector.Role.LAVANDERA, VeladorDirector.Role.ALGUACIL,
		VeladorDirector.Role.PANADERO, VeladorDirector.Role.VETERANO,
		VeladorDirector.Role.ALCALDE, VeladorDirector.Role.NOVICIA
	]
	for r in claimable:
		talk_role_option.add_item(VeladorDirector.role_to_string(r), int(r))
	SanLutoUITheme.style_option_button(talk_role_option)
	claim_hbox.add_child(talk_role_option)

	var btn_claim := SanLutoUITheme.make_linocut_button("SE DÉCLARER", false, Vector2(150, 40), 19, 4.5)
	btn_claim.pressed.connect(func() -> void:
		var role_id := talk_role_option.get_selected_id()
		var rname := VeladorDirector.role_to_string(role_id as VeladorDirector.Role)
		_emit_player_speech(
			"Écoutez-moi : je suis %s et je cherche à protéger San Luto." % rname,
			{"tag": "claim_role", "claimed_role": role_id}
		)
	)
	claim_hbox.add_child(btn_claim)

	var sus_hbox := HBoxContainer.new()
	sus_hbox.add_theme_constant_override("separation", 10)
	vbox.add_child(sus_hbox)

	talk_suspect_option = OptionButton.new()
	talk_suspect_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	SanLutoUITheme.style_option_button(talk_suspect_option)
	sus_hbox.add_child(talk_suspect_option)

	var btn_sus := SanLutoUITheme.make_linocut_button("SOUPÇONNER", false, Vector2(150, 40), 19, 4.7)
	btn_sus.pressed.connect(func() -> void:
		if talk_suspect_option.item_count == 0:
			return
		var tid := talk_suspect_option.get_selected_id()
		_emit_player_speech(
			"Méfiez-vous de %s, son alibi me paraît douteux." % VeladorDirector.get_villager_name(tid),
			{"tag": "accuse_hint", "accuse_id": tid}
		)
	)
	sus_hbox.add_child(btn_sus)

	var custom_hbox := HBoxContainer.new()
	custom_hbox.add_theme_constant_override("separation", 10)
	vbox.add_child(custom_hbox)

	talk_custom_input = LineEdit.new()
	talk_custom_input.placeholder_text = "Écrire une réplique..."
	talk_custom_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	talk_custom_input.text_submitted.connect(func(txt_sub: String) -> void:
		var clean_t := txt_sub.strip_edges()
		if not clean_t.is_empty():
			talk_custom_input.text = ""
			_emit_player_speech(clean_t, {"tag": "free_chat"})
	)
	custom_hbox.add_child(talk_custom_input)

	var btn_send := SanLutoUITheme.make_linocut_button("DIRE", true, Vector2(110, 42), 20, 4.9)
	btn_send.pressed.connect(func() -> void:
		var t := talk_custom_input.text.strip_edges()
		if not t.is_empty():
			talk_custom_input.text = ""
			_emit_player_speech(t, {"tag": "free_chat"})
	)
	custom_hbox.add_child(btn_send)

func _build_nominate_panel(root: Control) -> void:
	var plaque := SanLutoUITheme.make_woodcut_plaque(42, 30, SanLutoLinocutIcons.candle_vela_icon(56), false, 5.1)
	nominate_panel = plaque["panel"] as PanelContainer
	nominate_panel.set_anchors_preset(Control.PRESET_CENTER)
	nominate_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	nominate_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	nominate_panel.custom_minimum_size = Vector2(460, 0)
	root.add_child(nominate_panel)

	var vbox := plaque["vbox"] as VBoxContainer
	vbox.add_theme_constant_override("separation", 8)

	var hdr := Label.new()
	hdr.text = "DÉSIGNER UN CIERGE"
	hdr.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hdr.add_theme_font_override("font", SanLutoUITheme.font_display())
	hdr.add_theme_font_size_override("font_size", 28)
	hdr.add_theme_color_override("font_color", SanLutoUITheme.BONE_CREAM)
	vbox.add_child(hdr)

	nominate_list_vbox = VBoxContainer.new()
	nominate_list_vbox.add_theme_constant_override("separation", 7)
	vbox.add_child(nominate_list_vbox)

func _build_astrolabe_panel(root: Control) -> void:
	var plaque := SanLutoUITheme.make_woodcut_plaque(42, 32, SanLutoLinocutIcons.moon_night_icon(56), false, 6.4)
	astrolabe_panel = plaque["panel"] as PanelContainer
	astrolabe_panel.set_anchors_preset(Control.PRESET_CENTER)
	astrolabe_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	astrolabe_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	astrolabe_panel.custom_minimum_size = Vector2(460, 0)
	root.add_child(astrolabe_panel)

	var vbox := plaque["vbox"] as VBoxContainer
	vbox.add_theme_constant_override("separation", 8)

	var hdr := Label.new()
	hdr.text = "ASTROLABE"
	hdr.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hdr.add_theme_font_override("font", SanLutoUITheme.font_display())
	hdr.add_theme_font_size_override("font_size", 28)
	hdr.add_theme_color_override("font_color", SanLutoUITheme.MARIGOLD)
	vbox.add_child(hdr)

	astrolabe_status_label = Label.new()
	astrolabe_status_label.text = "Choisissez deux habitants vivants"
	astrolabe_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	astrolabe_status_label.add_theme_font_size_override("font_size", 16)
	astrolabe_status_label.add_theme_color_override("font_color", SanLutoUITheme.PARC_SAND)
	vbox.add_child(astrolabe_status_label)

	astrolabe_list_vbox = VBoxContainer.new()
	astrolabe_list_vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	astrolabe_list_vbox.add_theme_constant_override("separation", 5)
	vbox.add_child(astrolabe_list_vbox)

	btn_astrolabe_confirm = SanLutoUITheme.make_linocut_button("SONDER CES DEUX HABITANTS", true, Vector2(0, 44), 21, 6.6)
	btn_astrolabe_confirm.disabled = true
	btn_astrolabe_confirm.pressed.connect(_confirm_astrolabe_selection)
	vbox.add_child(btn_astrolabe_confirm)

	var btn_cancel := SanLutoUITheme.make_linocut_button("REFERMER", false, Vector2(0, 40), 19, 6.8)
	btn_cancel.pressed.connect(func() -> void:
		astrolabe_panel.visible = false
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	)
	vbox.add_child(btn_cancel)

func open_astrolabe_selector(preselected_id: int = -1) -> void:
	if RoleActionsManager.local_night_action_used:
		push_system_toast("Vous avez déjà lu les étoiles cette nuit.")
		return
	for modal in [talk_panel, nominate_panel, audio_mixer_panel, credits_panel, role_reveal_panel]:
		if modal:
			modal.visible = false

	_astrolabe_selected_ids.clear()
	if preselected_id != -1 and VeladorDirector.is_player_alive(preselected_id):
		_astrolabe_selected_ids.append(preselected_id)

	for c in astrolabe_list_vbox.get_children():
		c.queue_free()

	var lp := get_tree().get_first_node_in_group("local_player") as PlayerController
	var my_id := str(lp.name).to_int() if lp else 1

	var pids := VeladorDirector.public_directory.keys()
	pids.sort_custom(func(a, b): return int(VeladorDirector.public_directory[a]["house_num"]) < int(VeladorDirector.public_directory[b]["house_num"]))

	for pid_var in pids:
		var tid := int(pid_var)
		if tid == my_id or not VeladorDirector.is_player_alive(tid):
			continue
		var cb := CheckBox.new()
		cb.text = "%s  (Maison %d)" % [VeladorDirector.get_villager_name(tid), VeladorDirector.get_villager_house_num(tid)]
		cb.button_pressed = (tid in _astrolabe_selected_ids)
		cb.toggled.connect(func(pressed: bool) -> void:
			if pressed:
				if tid not in _astrolabe_selected_ids:
					if _astrolabe_selected_ids.size() >= 2:
						var removed_id := _astrolabe_selected_ids[0]
						_astrolabe_selected_ids.remove_at(0)
						for other_cb in astrolabe_list_vbox.get_children():
							if other_cb is CheckBox and int(other_cb.get_meta("tid", -1)) == removed_id:
								(other_cb as CheckBox).set_pressed_no_signal(false)
					_astrolabe_selected_ids.append(tid)
			else:
				_astrolabe_selected_ids.erase(tid)
			_refresh_astrolabe_confirm_state()
		)
		cb.set_meta("tid", tid)
		astrolabe_list_vbox.add_child(cb)

	_refresh_astrolabe_confirm_state()
	astrolabe_panel.visible = true
	astrolabe_panel.move_to_front()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _refresh_astrolabe_confirm_state() -> void:
	var n := _astrolabe_selected_ids.size()
	astrolabe_status_label.text = "%d / 2 sélectionnés" % n
	btn_astrolabe_confirm.disabled = (n != 2)
	if n == 2:
		btn_astrolabe_confirm.text = ("SONDER %s ET %s" % [
			VeladorDirector.get_villager_name(_astrolabe_selected_ids[0]),
			VeladorDirector.get_villager_name(_astrolabe_selected_ids[1])
		]).to_upper()
	else:
		btn_astrolabe_confirm.text = ("CHOISISSEZ ENCORE %d ÂME(S)" % (2 - n))

func _confirm_astrolabe_selection() -> void:
	if _astrolabe_selected_ids.size() != 2:
		return
	var a := _astrolabe_selected_ids[0]
	var b := _astrolabe_selected_ids[1]
	_astrolabe_selected_ids.clear()
	astrolabe_panel.visible = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	var lp := get_tree().get_first_node_in_group("local_player") as PlayerController
	if lp:
		lp._adivina_first_target = -1
		lp.request_draw_role_prop.rpc_id(1, VeladorDirector.Role.ADIVINA, false)
	RoleActionsManager.request_adivina_check.rpc_id(1, a, b)

func _build_reader_panel(root: Control) -> void:
	var plaque := SanLutoUITheme.make_woodcut_plaque(42, 32, SanLutoLinocutIcons.grimoire_credits_icon(52), false, 7.2, SanLutoUITheme.INK_AGED)
	reader_panel = plaque["panel"] as PanelContainer
	reader_panel.name = "ReaderPanel"
	reader_panel.set_anchors_preset(Control.PRESET_CENTER)
	reader_panel.offset_left = -280
	reader_panel.offset_right = 280
	reader_panel.offset_top = -205
	reader_panel.offset_bottom = 205
	root.add_child(reader_panel)

	var reader_vbox := plaque["vbox"] as VBoxContainer
	reader_vbox.add_theme_constant_override("separation", 10)

	reader_text = RichTextLabel.new()
	reader_text.bbcode_enabled = true
	reader_text.size_flags_vertical = Control.SIZE_EXPAND_FILL
	reader_text.add_theme_font_size_override("normal_font_size", 17)
	reader_vbox.add_child(reader_text)

	btn_close_reader = SanLutoUITheme.make_linocut_button("REFERMER", false, Vector2(0, 42), 20, 7.4)
	reader_vbox.add_child(btn_close_reader)

func _build_grimoire_panel(root: Control) -> void:
	var plaque := SanLutoUITheme.make_woodcut_plaque(48, 34, SanLutoLinocutIcons.grimoire_credits_icon(64), false, 8.5)
	grimoire_panel = plaque["panel"] as PanelContainer
	grimoire_panel.set_anchors_preset(Control.PRESET_CENTER)
	grimoire_panel.offset_left = -390
	grimoire_panel.offset_right = 390
	grimoire_panel.offset_top = -285
	grimoire_panel.offset_bottom = 285
	root.add_child(grimoire_panel)

	var vbox := plaque["vbox"] as VBoxContainer
	vbox.add_theme_constant_override("separation", 8)

	grimoire_title = Label.new()
	grimoire_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	grimoire_title.add_theme_font_override("font", SanLutoUITheme.font_display())
	grimoire_title.add_theme_font_size_override("font_size", 34)
	vbox.add_child(grimoire_title)

	grimoire_reason = Label.new()
	grimoire_reason.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	grimoire_reason.autowrap_mode = TextServer.AUTOWRAP_WORD
	grimoire_reason.add_theme_font_size_override("font_size", 17)
	grimoire_reason.add_theme_color_override("font_color", SanLutoUITheme.PARC_SAND)
	vbox.add_child(grimoire_reason)

	var sub := Label.new()
	sub.text = "EL LIBRO DE ALMAS"
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_font_override("font", SanLutoUITheme.font_display())
	sub.add_theme_font_size_override("font_size", 18)
	sub.add_theme_color_override("font_color", SanLutoUITheme.MARIGOLD)
	vbox.add_child(sub)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(scroll)

	grimoire_rows_vbox = VBoxContainer.new()
	grimoire_rows_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grimoire_rows_vbox.add_theme_constant_override("separation", 8)
	scroll.add_child(grimoire_rows_vbox)

	var btn_replay := SanLutoUITheme.make_linocut_button("NOUVELLE VEILLÉE", true, Vector2(0, 48), 23, 8.9)
	btn_replay.pressed.connect(func() -> void:
		grimoire_panel.visible = false
		lobby_panel.visible = true
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	)
	vbox.add_child(btn_replay)

# === GESTION DES NOTIFICATIONS VOCALES DE PROXIMITÉ ===

func _on_voice_notification(entry: Dictionary) -> void:
	if not voice_feed_vbox:
		return
	while voice_feed_vbox.get_child_count() >= MAX_VOICE_CARDS:
		var oldest := voice_feed_vbox.get_child(0)
		voice_feed_vbox.remove_child(oldest)
		oldest.queue_free()

	var mode := str(entry.get("mode", "normal"))
	var sname := str(entry.get("speaker_name", "Habitant"))
	var txt := str(entry.get("text", ""))
	var dist := float(entry.get("distance", 0.0))

	var badge := "à %.0f m" % dist if dist > 0.1 else ""
	match mode:
		"whisper":
			badge = "murmure"
		"eavesdrop":
			badge = "à travers la porte"
		"muffled":
			badge = "étouffé"
		"hint":
			badge = "au loin"
		"trial":
			badge = ""
		"ghost":
			badge = "souffle du Mictlán"

	var line_wash := SanLutoUITheme.make_ink_wash_box(18, 6, true, Color(0.06, 0.048, 0.04, 0.56), float(randf() * 10.0))
	var card := line_wash["panel"] as PanelContainer

	var rtf := RichTextLabel.new()
	rtf.bbcode_enabled = true
	rtf.fit_content = true
	rtf.scroll_active = false
	rtf.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rtf.add_theme_font_size_override("normal_font_size", 16)

	if mode == "toast":
		rtf.text = "[color=#%s]%s[/color]" % [SanLutoUITheme.HEX_GOLD, txt]
	elif mode == "hint":
		rtf.text = "[color=#%s]%s[/color]  [color=#%s][i]%s[/i][/color]" % [SanLutoUITheme.HEX_BONE, sname, SanLutoUITheme.HEX_SAND, txt]
	else:
		var speaker_col := SanLutoUITheme.HEX_GOLD if (mode == "whisper" or mode == "eavesdrop") else SanLutoUITheme.HEX_BONE
		var badge_part := "  [color=#%s][i](%s)[/i][/color]" % [SanLutoUITheme.HEX_SAND, badge] if not badge.is_empty() else ""
		rtf.text = "[color=#%s][b]%s[/b][/color]%s\n[color=#%s]« %s »[/color]" % [
			speaker_col, sname, badge_part, SanLutoUITheme.HEX_BONE, txt
		]

	(line_wash["vbox"] as VBoxContainer).add_child(rtf)
	voice_feed_vbox.add_child(card)

	var tw := create_tween()
	tw.tween_interval(10.0)
	tw.tween_property(card, "modulate:a", 0.0, 1.2)
	tw.tween_callback(card.queue_free)

func push_system_toast(msg: String) -> void:
	VoiceChatSystem.hud_voice_notification.emit({
		"speaker_name": "San Luto",
		"color": SanLutoUITheme.MARIGOLD,
		"text": msg,
		"distance": 0.0,
		"mode": "toast"
	})

# === GESTION DES ÉVÉNEMENTS DE SALON, D'ÉGLISE ET DE PARTIE ===

func _selected_game_mode() -> VeladorDirector.GameMode:
	if int(round(player_count_slider.value)) > 7:
		return VeladorDirector.GameMode.EXTENDED_BIBLE
	if mode_selector and mode_selector.selected == 1:
		return VeladorDirector.GameMode.EXTENDED_BIBLE
	return VeladorDirector.GameMode.CLASSIC_7

func _on_create_salon_pressed() -> void:
	if SanLutoBuildInfo.is_beta_edition():
		if status_label:
			status_label.text = "Édition Bêta : création de salon désactivée (rejoindre uniquement)."
		return
	if player_name_input:
		lobby.set_local_player_name(player_name_input.text)
	var pcount := int(round(player_count_slider.value))
	var d_sec := day_dur_slider.value
	var t_sec := trial_dur_slider.value
	var n_sec := night_dur_slider.value
	lobby.create_salon(pcount, d_sec, t_sec, n_sec, _selected_game_mode(), true, LanLobby.DEFAULT_PORT, _create_is_public)

func _on_solo_pressed() -> void:
	if SanLutoBuildInfo.is_beta_edition():
		if status_label:
			status_label.text = "Édition Bêta : partie solo hôte désactivée."
		return
	if player_name_input:
		lobby.set_local_player_name(player_name_input.text)
	lobby_panel.visible = false
	if create_salon_panel:
		create_salon_panel.visible = false
	grimoire_panel.visible = false
	lobby.start_solo_game(int(round(player_count_slider.value)), _selected_game_mode())

func _on_join_pressed() -> void:
	if player_name_input:
		lobby.set_local_player_name(player_name_input.text)
	var ip := ip_input.text.strip_edges()
	if ip.is_empty():
		ip = "127.0.0.1"
	if lobby.join_game(ip) == OK:
		btn_host.disabled = true
		btn_join.disabled = true
		ip_input.editable = false
		status_label.text = "Connexion à la Parroquia (%s)..." % ip

func _on_join_with_code_pressed() -> void:
	if private_name_input:
		lobby.set_local_player_name(private_name_input.text)
	var raw_code := code_join_input.text.strip_edges() if code_join_input else ""
	if raw_code.is_empty():
		if private_join_status_label:
			private_join_status_label.text = "Saisissez un Code Local (5 car.) ou un Code Internet."
		return
	if private_join_status_label:
		private_join_status_label.add_theme_color_override("font_color", SanLutoUITheme.MARIGOLD)
		private_join_status_label.text = "Vérification du code en cours..."
	lobby.join_by_code(raw_code)

func _on_public_salons_updated(salons: Array[Dictionary]) -> void:
	if not public_salons_list_vbox:
		return
	for c in public_salons_list_vbox.get_children():
		c.queue_free()

	if salons.is_empty():
		var empty_lbl := Label.new()
		empty_lbl.text = "Aucun salon public en attente pour l'instant.\nCréez un Salon Public ou cliquez sur Actualiser."
		empty_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		empty_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD
		empty_lbl.add_theme_font_size_override("font_size", 16)
		empty_lbl.add_theme_color_override("font_color", SanLutoUITheme.PARC_SAND)
		public_salons_list_vbox.add_child(empty_lbl)
		return

	var idx := 0
	for s in salons:
		var host_n := str(s.get("host", "Hôte"))
		var cur_p := int(s.get("players", 1))
		var max_p := int(s.get("max", 7))
		var mode_i := int(s.get("mode", 0))
		var mode_str := "Complet (15)" if mode_i == 1 else "Standard (10)"
		var s_ip := str(s.get("ip", "127.0.0.1"))
		var s_port := int(s.get("port", LanLobby.DEFAULT_PORT))

		var row_wash := SanLutoUITheme.make_ink_wash_box(16, 8, false, Color(0.08, 0.064, 0.052, 0.72), 4.0 + float(idx) * 0.2)
		var row_panel := row_wash["panel"] as PanelContainer
		var hbox := HBoxContainer.new()
		hbox.add_theme_constant_override("separation", 12)
		(row_wash["vbox"] as VBoxContainer).add_child(hbox)

		var info_lbl := Label.new()
		info_lbl.text = "Salon de %s  ·  %d / %d habitants  ·  %s" % [host_n, cur_p, max_p, mode_str]
		info_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info_lbl.add_theme_font_size_override("font_size", 17)
		info_lbl.add_theme_color_override("font_color", SanLutoUITheme.BONE_CREAM)
		hbox.add_child(info_lbl)

		var btn_ent := SanLutoUITheme.make_linocut_button("REJOINDRE", true, Vector2(150, 38), 18, 4.2 + float(idx) * 0.2)
		btn_ent.pressed.connect(func() -> void:
			if public_name_input:
				lobby.set_local_player_name(public_name_input.text)
			if public_salons_status_label:
				public_salons_status_label.add_theme_color_override("font_color", SanLutoUITheme.MARIGOLD)
				public_salons_status_label.text = "Connexion au salon de %s..." % host_n
			lobby.join_public_salon(s_ip, s_port)
		)
		hbox.add_child(btn_ent)
		public_salons_list_vbox.add_child(row_panel)
		idx += 1

func _on_salon_codes_updated(local_code: String, internet_code: String, p_is_public: bool, status_note: String) -> void:
	_refresh_codes_labels(local_code, internet_code, p_is_public, status_note)

func _refresh_codes_labels(local_code: String, internet_code: String, p_is_public: bool, status_note: String) -> void:
	var has_codes := not local_code.is_empty()
	if church_codes_box:
		church_codes_box.visible = has_codes
	if church_local_code_lbl:
		church_local_code_lbl.text = "CODE LOCAL (5 CAR.) : %s" % local_code
	if church_internet_code_lbl:
		church_internet_code_lbl.text = "INTERNET : %s" % internet_code
	if church_net_note_lbl:
		church_net_note_lbl.text = status_note if not status_note.is_empty() else ("Salon Public visible sur le réseau" if p_is_public else "Salon Privé (accès par code)")

	if mixer_codes_box:
		mixer_codes_box.visible = has_codes and lobby != null and lobby.is_in_church_lobby
	if mixer_local_code_lbl:
		mixer_local_code_lbl.text = "Code Local (5 car.) : %s" % local_code
	if mixer_internet_code_lbl:
		mixer_internet_code_lbl.text = "Internet : %s" % internet_code

func _copy_salon_code(local_only: bool) -> void:
	if not lobby:
		return
	var txt := lobby.salon_local_code if local_only else lobby.salon_internet_code
	if txt.is_empty():
		return
	DisplayServer.clipboard_set(txt)
	if local_only:
		push_system_toast("Code Local copié : %s" % txt)
	else:
		push_system_toast("Code Internet copié : %s" % txt)

func _on_local_voip_state_changed(is_tx: bool, level: float) -> void:
	if mic_level_bar:
		mic_level_bar.value = clampf(level * 100.0, 0.0, 100.0)
		mic_level_bar.modulate = Color(1.0, 0.85, 0.45) if is_tx else Color(0.75, 0.72, 0.68)

func _on_join_status_changed(status_text: String) -> void:
	if status_label:
		status_label.text = status_text
	if private_join_status_label and private_join_panel and private_join_panel.visible:
		private_join_status_label.add_theme_color_override("font_color", SanLutoUITheme.MARIGOLD)
		private_join_status_label.text = status_text
	if public_salons_status_label and public_salons_panel and public_salons_panel.visible:
		public_salons_status_label.add_theme_color_override("font_color", SanLutoUITheme.MARIGOLD)
		public_salons_status_label.text = status_text

func _on_join_rejected(reason: String) -> void:
	_sync_host_button_edition_state()
	btn_join.disabled = false
	ip_input.editable = true
	if lobby_panel:
		lobby_panel.visible = true
	if church_hud_banner:
		church_hud_banner.visible = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if status_label:
		status_label.text = reason
	if private_join_status_label and private_join_panel and private_join_panel.visible:
		private_join_status_label.add_theme_color_override("font_color", SanLutoUITheme.COCHINEAL_RED)
		private_join_status_label.text = reason
	if public_salons_status_label and public_salons_panel and public_salons_panel.visible:
		public_salons_status_label.add_theme_color_override("font_color", SanLutoUITheme.COCHINEAL_RED)
		public_salons_status_label.text = reason

func _on_church_lobby_entered(is_host: bool, target_players: int) -> void:
	lobby_panel.visible = false
	if create_salon_panel:
		create_salon_panel.visible = false
	if public_salons_panel:
		public_salons_panel.visible = false
	if private_join_panel:
		private_join_panel.visible = false
	if update_panel:
		update_panel.visible = false
	grimoire_panel.visible = false
	role_reveal_panel.visible = false
	credits_panel.visible = false
	audio_mixer_panel.visible = false
	church_hud_banner.visible = true
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	phase_label.text = "PARROQUIA DE SAN LUTO"
	timer_label.text = ""
	if phase_icon_rect:
		phase_icon_rect.texture = SanLutoLinocutIcons.bell_title_icon(40)
	_refresh_contextual_controls_bar()
	_refresh_codes_labels(lobby.salon_local_code, lobby.salon_internet_code, lobby.is_public_salon, lobby.upnp_status_text)
	_update_church_banner(lobby._get_human_peer_ids().size(), target_players, is_host)
	push_system_toast("Paroisse ouverte. Approchez de l'autel [E] pour sonner le départ.")

func _on_lobby_settings_synced(target_players: int, _day_s: float, _trial_s: float, _night_s: float) -> void:
	_update_church_banner(lobby._get_human_peer_ids().size(), target_players, multiplayer.is_server())

func _on_player_list_changed(peer_ids: Array[int]) -> void:
	if lobby and lobby.is_in_church_lobby:
		_update_church_banner(peer_ids.size(), lobby.configured_player_count, multiplayer.is_server())

func _update_church_banner(humans_present: int, target_total: int, is_host: bool) -> void:
	var bots_needed := maxi(0, target_total - humans_present)
	var vis_str := "SALON PUBLIC" if (lobby and lobby.is_public_salon) else "SALON PRIVÉ"
	role_label.text = "%s · %d / %d" % [vis_str, humans_present, target_total]
	var launch_txt := (
		"Autel [E] ou [F6] pour sonner le départ"
		if is_host else "En attente du signal à l'autel"
	)
	church_banner_label.text = "%d humains · %d âmes IA\n%s" % [humans_present, bots_needed, launch_txt]

func _on_match_started() -> void:
	lobby_panel.visible = false
	if create_salon_panel:
		create_salon_panel.visible = false
	if public_salons_panel:
		public_salons_panel.visible = false
	if private_join_panel:
		private_join_panel.visible = false
	if update_panel:
		update_panel.visible = false
	grimoire_panel.visible = false
	church_hud_banner.visible = false
	audio_mixer_panel.visible = false
	credits_panel.visible = false

func _on_connection_failed() -> void:
	_sync_host_button_edition_state()
	btn_join.disabled = false
	ip_input.editable = true
	lobby_panel.visible = true
	church_hud_banner.visible = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	status_label.text = "Connexion impossible à l'hôte."

func _on_dawn_clue_cached(clue_str: String) -> void:
	_last_dawn_clue = clue_str
	if role_reveal_panel and role_reveal_panel.visible:
		_populate_and_show_role_reveal()

func _on_local_role_received(apparent_role: VeladorDirector.Role) -> void:
	_last_apparent_role = apparent_role
	_last_dawn_clue = ""
	_has_role_assigned = true
	role_label.text = VeladorDirector.role_to_string(apparent_role).to_upper()
	role_hint_label.text = "[H] RÔLE   ·   [TAB] CARNET   ·   [B] ÉMOTES   ·   [M] PARAMÈTRES"
	call_deferred("_populate_and_show_role_reveal")

func _refresh_player_dropdowns() -> void:
	if not talk_suspect_option:
		return
	talk_suspect_option.clear()
	var lp := get_tree().get_first_node_in_group("local_player") as Node3D
	var my_id := str(lp.name).to_int() if lp else 1
	for pid in VeladorDirector.public_directory:
		if int(pid) != my_id:
			talk_suspect_option.add_item(VeladorDirector.get_villager_name(int(pid)), int(pid))

func _toggle_talk_panel() -> void:
	talk_panel.visible = not talk_panel.visible
	if talk_panel.visible:
		_close_local_notebook_if_open()
		for modal in [nominate_panel, astrolabe_panel, audio_mixer_panel, credits_panel, role_reveal_panel]:
			if modal:
				modal.visible = false
		talk_whisper_check.button_pressed = Input.is_action_pressed("whisper")
		talk_panel.move_to_front()
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	else:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _emit_player_speech(txt: String, meta: Dictionary) -> void:
	var local_p := get_tree().get_first_node_in_group("local_player") as PlayerController
	var my_id := str(local_p.name).to_int() if local_p else 1
	var whisper := talk_whisper_check.button_pressed
	talk_panel.visible = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	VoiceChatSystem.emit_speech(my_id, txt, whisper, meta)

func _get_aimed_villager() -> int:
	var local_p := get_tree().get_first_node_in_group("local_player") as PlayerController
	if local_p:
		return local_p.get_aimed_villager_id()
	return -1

func _toggle_nominate_panel() -> void:
	nominate_panel.visible = not nominate_panel.visible
	if not nominate_panel.visible:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		return

	_close_local_notebook_if_open()
	for modal in [talk_panel, astrolabe_panel, audio_mixer_panel, credits_panel, role_reveal_panel]:
		if modal:
			modal.visible = false
	for c in nominate_list_vbox.get_children():
		c.queue_free()

	var local_p := get_tree().get_first_node_in_group("local_player") as PlayerController
	var my_id := str(local_p.name).to_int() if local_p else 1

	var idx := 0
	for pid in VeladorDirector.public_directory:
		var tid := int(pid)
		if tid == my_id or not VeladorDirector.is_player_alive(tid):
			continue
		var vname := VeladorDirector.get_villager_name(tid)
		var btn := SanLutoUITheme.make_linocut_button("%s (M%d)" % [vname, VeladorDirector.get_villager_house_num(tid)], false, Vector2(0, 42), 20, 5.2 + float(idx) * 0.3)
		btn.pressed.connect(func() -> void:
			nominate_panel.visible = false
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
			if trial_manager:
				trial_manager.request_nominate.rpc_id(1, tid)
				VoiceChatSystem.emit_speech(my_id, "Je désigne solennellement le cierge de %s sur La Ofrenda." % vname, false, {"tag": "nominate", "accuse_id": tid})
		)
		nominate_list_vbox.add_child(btn)
		idx += 1

	nominate_panel.move_to_front()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _process(delta: float) -> void:
	var local_player := get_tree().get_first_node_in_group("local_player") as PlayerController
	if local_player and not local_player.interaction_prompt_changed.is_connected(_on_prompt_changed):
		local_player.interaction_prompt_changed.connect(_on_prompt_changed)
		local_player.interactable_focus_changed.connect(_on_interactable_focus_changed)
		local_player.notebook_read_requested.connect(_on_notebook_read_requested)
		local_player.judas_pov_toggled.connect(_on_judas_pov_toggled)

	var lobby_open := is_lobby_visible()
	if lobby_panel:
		var title_submodal_open := (
			(create_salon_panel != null and create_salon_panel.visible)
			or (public_salons_panel != null and public_salons_panel.visible)
			or (private_join_panel != null and private_join_panel.visible)
			or (audio_mixer_panel != null and audio_mixer_panel.visible)
			or (credits_panel != null and credits_panel.visible)
			or (update_panel != null and update_panel.visible)
		)
		lobby_panel.modulate.a = 0.0 if title_submodal_open else 1.0
	if title_version_bar:
		title_version_bar.visible = (lobby_panel != null and lobby_panel.visible)
	if title_radial_vignette:
		title_radial_vignette.visible = (lobby_panel != null and lobby_panel.visible)

	if ingame_hud_layer:
		ingame_hud_layer.visible = not lobby_open

	if modal_dim_backdrop:
		modal_dim_backdrop.visible = (
			_is_local_notebook_open()
			or (create_salon_panel != null and create_salon_panel.visible)
			or (public_salons_panel != null and public_salons_panel.visible)
			or (private_join_panel != null and private_join_panel.visible)
			or (update_panel != null and update_panel.visible)
			or (reader_panel != null and reader_panel.visible)
			or (talk_panel != null and talk_panel.visible)
			or (nominate_panel != null and nominate_panel.visible)
			or (astrolabe_panel != null and astrolabe_panel.visible)
			or (audio_mixer_panel != null and audio_mixer_panel.visible)
			or (credits_panel != null and credits_panel.visible)
			or (role_reveal_panel != null and role_reveal_panel.visible)
			or (grimoire_panel != null and grimoire_panel.visible)
		)

	if state_machine and state_machine.match_active and timer_label:
		var remaining := maxi(0, int(ceil(state_machine.phase_timer)))
		timer_label.text = "%d:%02d" % [int(remaining / 60), remaining % 60]
		_refresh_live_guidance(local_player)
	elif novice_guide_card:
		novice_guide_card.visible = false
		if trial_status_card:
			trial_status_card.visible = false

	if controls_pill:
		controls_pill.visible = (lobby != null and lobby.is_in_church_lobby and not lobby_open)

	var judas_on := (judas_fisheye_rect != null and judas_fisheye_rect.visible)
	if crosshair:
		crosshair.visible = not is_any_modal_open() and not judas_on
		if _reticle_mat:
			_reticle_cur_hover = move_toward(_reticle_cur_hover, _reticle_target_hover, delta * 7.5)
			_reticle_mat.set_shader_parameter("hover_blend", _reticle_cur_hover)

func _refresh_contextual_controls_bar() -> void:
	if not controls_label:
		return
	if lobby and lobby.is_in_church_lobby:
		controls_label.text = "[E] AUTEL   ·   [C] PARLER   ·   [X] GIFLER   ·   [B] ÉMOTES   ·   [M] PARAMÈTRES   ·   [F6] LANCER"

func _on_emote_chosen(emote_id: int) -> void:
	var lp := get_tree().get_first_node_in_group("local_player") as PlayerController
	if lp:
		lp.request_play_emote_local(emote_id)

func _on_interactable_focus_changed(active: bool) -> void:
	_reticle_target_hover = 1.0 if active else 0.0

func _on_judas_pov_toggled(enabled: bool) -> void:
	if judas_fisheye_rect:
		judas_fisheye_rect.visible = enabled

func _refresh_live_guidance(local_player: PlayerController) -> void:
	if novice_guide_card and _has_role_assigned:
		novice_guide_card.visible = not is_lobby_visible()
		var alive := local_player.is_alive if local_player else true
		var tip := VeladorDirector.get_live_action_guide(_last_apparent_role, int(state_machine.current_phase), alive)
		novice_guide_rtf.text = "[color=#%s]%s[/color]" % [SanLutoUITheme.HEX_BONE, tip]

	if trial_status_card:
		var in_trial := (state_machine.current_phase == GameStateMachine.Phase.TRIAL)
		trial_status_card.visible = in_trial and not is_lobby_visible()
		if in_trial and trial_manager:
			var leader_line := ""
			if trial_manager.leading_accused_id != -1:
				leader_line = "\n[color=#%s]Plus menacé : %s (%d)[/color]" % [
					SanLutoUITheme.HEX_SAND,
					VeladorDirector.get_villager_name(trial_manager.leading_accused_id),
					trial_manager.leading_votes
				]
			if trial_manager.accused_peer_id == -1:
				trial_status_rtf.text = (
					"[center][color=#%s]LA OFRENDA — PROCÈS[/color]\n" % SanLutoUITheme.HEX_GOLD
					+ "[color=#%s]%d Cempasúchil requis  ·  Désignez un cierge [E] ou [R][/color]" % [SanLutoUITheme.HEX_BONE, trial_manager.votes_required]
					+ leader_line + "[/center]"
				)
			else:
				var aname := VeladorDirector.get_villager_name(trial_manager.accused_peer_id)
				var tleft := int(ceil(trial_manager.nomination_timer))
				var my_vote := trial_manager.has_local_player_voted()
				var my_status := "[color=#%s]VOTRE PÉTALE ACCUSE %s[/color]" % [SanLutoUITheme.HEX_RED, aname.to_upper()] if my_vote else "[color=#%s]Abstention  ·  [G] pour voter[/color]" % SanLutoUITheme.HEX_SAND
				trial_status_rtf.text = (
					"[center][color=#%s]CIERGE DE %s  ·  %d s[/color]\n" % [SanLutoUITheme.HEX_GOLD, aname.to_upper(), tleft]
					+ "[color=#%s]%d / %d Cempasúchil (Pétales de vote)  ·  %s[/color]\n" % [
						SanLutoUITheme.HEX_BONE,
						trial_manager.vote_count, trial_manager.votes_required,
						trial_manager.get_current_voters_names()
					]
					+ "%s%s[/center]" % [my_status, leader_line]
				)

func _on_fiesta_changed(val: float) -> void:
	if fiesta_bar:
		fiesta_bar.value = val
	var deliv := VeladorDirector.ofrenda_prep_delivered
	var req := VeladorDirector.ofrenda_prep_required
	if fiesta_rtf:
		if VeladorDirector.is_ofrenda_complete():
			fiesta_rtf.text = "[color=#%s]La Ofrenda (Autel du Kiosque) · Prête (%d / %d)[/color]" % [SanLutoUITheme.HEX_GOLD, deliv, req]
		else:
			fiesta_rtf.text = "[color=#%s]La Ofrenda (Autel du Kiosque) · %d / %d[/color]" % [SanLutoUITheme.HEX_SAND, deliv, req]
	if fiesta_label:
		fiesta_label.text = "La Ofrenda : %d/%d (%d%%)" % [deliv, req, int(round(val))]

func _on_ofrenda_prep_updated(_delivered: int, _required: int, progress: float) -> void:
	_on_fiesta_changed(progress)

func _on_dawn_report(victim_id: int, day_num: int) -> void:
	if victim_id == -1:
		push_system_toast("Aube du Jour %s : aucune âme n'a péri cette nuit." % _to_roman(day_num))
	else:
		var vname := VeladorDirector.get_villager_name(victim_id)
		var vhouse := VeladorDirector.get_villager_house_num(victim_id)
		push_system_toast("Aube du Jour %s : %s (Maison %d) s'est éteint cette nuit." % [
			_to_roman(day_num), vname, vhouse
		])

func _on_fade_requested(to_black: bool, duration: float) -> void:
	var tween := create_tween()
	tween.tween_property(fade_rect, "modulate:a", 1.0 if to_black else 0.0, duration)

func _on_phase_changed(new_phase: GameStateMachine.Phase) -> void:
	var d := state_machine.day_number if state_machine else 1
	var deadline := VeladorDirector.dia_de_muertos_day
	_refresh_contextual_controls_bar()
	match new_phase:
		GameStateMachine.Phase.DAY:
			if phase_icon_rect:
				phase_icon_rect.texture = SanLutoLinocutIcons.sun_settings_icon(40)
			if d >= deadline:
				phase_label.text = "DÍA DE LOS MUERTOS"
			else:
				phase_label.text = "JOUR %s" % _to_roman(d)
		GameStateMachine.Phase.TRANSITION_TRIAL:
			if phase_icon_rect:
				phase_icon_rect.texture = SanLutoLinocutIcons.bell_title_icon(40)
			phase_label.text = "LA CAMPANA SONNE"
		GameStateMachine.Phase.TRIAL:
			if phase_icon_rect:
				phase_icon_rect.texture = SanLutoLinocutIcons.bell_title_icon(40)
			phase_label.text = "CRÉPUSCULE · PROCÈS"
		GameStateMachine.Phase.TRANSITION_NIGHT:
			if phase_icon_rect:
				phase_icon_rect.texture = SanLutoLinocutIcons.moon_night_icon(40)
			phase_label.text = "LA BRUME DESCEND"
		GameStateMachine.Phase.NIGHT:
			if phase_icon_rect:
				phase_icon_rect.texture = SanLutoLinocutIcons.moon_night_icon(40)
			phase_label.text = "NUIT %s" % _to_roman(d)
	if new_phase != GameStateMachine.Phase.TRIAL:
		vote_label.text = ""
		if nominate_panel:
			nominate_panel.visible = false
	if new_phase != GameStateMachine.Phase.NIGHT and astrolabe_panel and astrolabe_panel.visible:
		astrolabe_panel.visible = false
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _on_prompt_changed(text: String) -> void:
	if prompt_label:
		prompt_label.text = text
	if prompt_pill:
		prompt_pill.visible = not text.strip_edges().is_empty() and not is_any_modal_open()

func _on_notebook_read_requested(content: String) -> void:
	reader_text.text = "[color=#%s]%s[/color]" % [SanLutoUITheme.HEX_BONE, content]
	reader_panel.visible = true
	reader_panel.move_to_front()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var local_player := get_tree().get_first_node_in_group("local_player") as PlayerController
	if local_player:
		local_player.set_camera_locked(true)

func _close_reader() -> void:
	reader_panel.visible = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	var local_player := get_tree().get_first_node_in_group("local_player") as PlayerController
	if local_player:
		local_player.set_camera_locked(false)

func _on_nomination_started(accuser_id: int, accused_id: int, required: int) -> void:
	vote_label.text = "%s désigne %s (%d pétales)" % [
		VeladorDirector.get_villager_name(accuser_id),
		VeladorDirector.get_villager_name(accused_id),
		required
	]

func _on_vote_updated(accused_id: int, count: int, required: int, leader_id: int, leader_votes: int) -> void:
	var leader_txt := ""
	if leader_id != -1:
		leader_txt = "  ·  Menacé : %s (%d)" % [VeladorDirector.get_villager_name(leader_id), leader_votes]
	if accused_id == -1:
		vote_label.text = "Procès sur La Ofrenda (%d requis)%s" % [required, leader_txt]
	else:
		vote_label.text = "Cierge de %s : %d / %d%s" % [
			VeladorDirector.get_villager_name(accused_id), count, required, leader_txt
		]

func _on_execution_resolved(_executed_id: int, reason: String) -> void:
	vote_label.text = reason
	push_system_toast(reason)

func show_grimoire_end_screen(winner_camp: String, reason: String, grimoire: Array) -> void:
	for modal in [talk_panel, nominate_panel, astrolabe_panel, reader_panel, role_reveal_panel, audio_mixer_panel, credits_panel]:
		if modal:
			modal.visible = false

	if winner_camp == "VECINOS":
		VeladorDirector.fiesta_progress = 100.0
		VeladorDirector.fiesta_progress_changed.emit(100.0)
		grimoire_title.text = "SAN LUTO S'ILLUMINE"
		grimoire_title.add_theme_color_override("font_color", SanLutoUITheme.MARIGOLD)
	else:
		grimoire_title.text = "LA NUIT D'EL NAHUAL"
		grimoire_title.add_theme_color_override("font_color", SanLutoUITheme.COCHINEAL_RED)

	grimoire_reason.text = reason

	for c in grimoire_rows_vbox.get_children():
		c.queue_free()

	for row in grimoire:
		if row is Dictionary:
			var r_lbl := RichTextLabel.new()
			r_lbl.bbcode_enabled = true
			r_lbl.fit_content = true
			r_lbl.scroll_active = false
			r_lbl.add_theme_font_size_override("normal_font_size", 17)
			var alive_badge := "[color=#%s]Vivant[/color]" % SanLutoUITheme.HEX_GOLD if bool(row.get("alive", false)) else "[color=#%s]Mictlán[/color]" % SanLutoUITheme.HEX_SAND
			var fs_badge := "  [color=#%s](Faux-semblant)[/color]" % SanLutoUITheme.HEX_SAND if bool(row.get("is_faux_semblant", false)) else ""
			var camp_str := str(row.get("camp", ""))
			var camp_col := SanLutoUITheme.HEX_RED if ("Nahual" in camp_str or "Profanos" in camp_str) else SanLutoUITheme.HEX_GOLD
			r_lbl.text = "[color=#%s]%s[/color]  —  [color=#%s]%s[/color]  [color=#%s]· %s[/color]%s" % [
				SanLutoUITheme.HEX_BONE,
				str(row.get("name", "")),
				camp_col,
				str(row.get("true_role", "")),
				SanLutoUITheme.HEX_SAND,
				alive_badge,
				fs_badge
			]
			grimoire_rows_vbox.add_child(r_lbl)

	grimoire_panel.visible = true
	grimoire_panel.move_to_front()
	_sync_host_button_edition_state()
	btn_join.disabled = false
	ip_input.editable = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
