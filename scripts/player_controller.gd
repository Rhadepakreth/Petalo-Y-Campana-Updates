class_name PlayerController
extends CharacterBody3D

const SPEED_WALK := 3.9
const SPEED_SPRINT := 6.3
const SPEED_GHOST := 5.5
const MOUSE_SENSITIVITY := 0.0024
const ROLE_PROP_DRAW_DURATION := 2.6
const SLAP_COOLDOWN := 8.0
const SLAP_VICTIM_IMMUNITY := 5.5
const SLAP_RANGE := 2.45
const RAGDOLL_GROUND_PAUSE := 0.42
const RAGDOLL_STANDUP_DURATION := 1.05
const HEAD_TRACK_MAX_YAW := deg_to_rad(70.0)   # 140° cône horizontal (70° gauche / 70° droite)
const HEAD_TRACK_MAX_PITCH := deg_to_rad(70.0) # 140° cône vertical (70° haut / 70° bas)

enum RagdollPhase {
	NONE = 0,
	AIRBORNE_TUMBLE = 1,
	GROUNDED_DAZED = 2,
	STANDING_UP = 3
}

const MICTLAN_SHADER_CODE := """
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, unshaded;

uniform float spirit_blend : hint_range(0.0, 1.0) = 0.0;
uniform vec4 spirit_core : source_color = vec4(0.22, 0.72, 0.92, 0.42);
uniform vec4 spirit_rim : source_color = vec4(1.0, 0.76, 0.28, 0.92);

void vertex() {
	float wave = sin(TIME * 2.6 + VERTEX.y * 4.5) * 0.022 * spirit_blend;
	VERTEX.x += wave;
	VERTEX.y += sin(TIME * 1.8) * 0.045 * spirit_blend;
}

void fragment() {
	float fresnel = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 2.4);
	float shimmer = 0.85 + 0.15 * sin(TIME * 4.0 + VERTEX.y * 8.0);
	vec3 col = mix(spirit_core.rgb, spirit_rim.rgb, fresnel * 0.85) * shimmer;
	ALBEDO = col;
	ALPHA = mix(1.0, clamp(spirit_core.a + fresnel * 0.45, 0.18, 0.86), spirit_blend);
}
"""

@export var camera: Camera3D
@export var interaction_raycast: RayCast3D
@export var wall_check_raycast: RayCast3D
@export var voice_node: VoiceOcclusion
@export var notebook: NotebookController
@export var tool_socket: Node3D
@export var held_item_socket: Node3D

var is_bot: bool = false
var is_alive: bool = true
var is_camera_locked: bool = false
var is_peeking: bool = false
var _saved_cam_transform: Transform3D
var _peep_base_global_transform: Transform3D
var _peep_yaw_offset: float = 0.0
var _peep_pitch_offset: float = 0.0

var apparent_role: int = -1
var _is_profano: bool = false
var _adivina_first_target: int = -1
var _current_tool_mesh: MeshInstance3D

# État synchronisé du HeldItemSocket (Priorité 1: Action/Bluff de rôle, Priorité 2: Offrande, Priorité 3: Vide)
var carried_prep_kind: int = -1
var _active_role_prop_id: int = -1
var _role_prop_timer: float = 0.0
var _role_prop_held: bool = false
var stolen_alibi_roles: Array[int] = []
var selected_alibi_role: int = -1

var _avatar_root: Node3D
var _avatar_skel: Skeleton3D
var _avatar_hand_socket: Node3D
var _avatar_two_hand_socket: Node3D
var _anim_player: AnimationPlayer
var _current_anim: String = ""
var _name_label: Label3D
var _mictlan_shader_mat: ShaderMaterial
var _current_model_path: String = "res://assets/kit-dia-de-muertos/el-catrin.glb"

var _canadian_head: CanadianTalkingHead
var _fps_arms_rig: CharacterArmsRig
var _remote_notebook_open: bool = false
var _arm_hold_blend: float = 0.0
var _hips_stand_pos: Vector3 = Vector3(0.0, 0.95, 0.0)
var _avatar_scale_mult: float = 1.0

# État Gifle & Ragdoll avec relèvement naturel sur place
var _slap_cooldown_timer: float = 0.0
var _last_server_slap_sec: float = -100.0
var _last_slap_cooldown_toast_sec: float = -100.0
var _slap_give_timer: float = -1.0
var _slap_impact_sfx_pending: bool = false
var _slap_give_hit_target: bool = false
var _ragdoll_phase: RagdollPhase = RagdollPhase.NONE
var _ragdoll_timer: float = 0.0
var _ragdoll_immunity_until: float = 0.0
var _ragdoll_fall_back: bool = true
var _ragdoll_side_sign: float = 1.0
var _ragdoll_thud_played: bool = false
var _ragdoll_push_dir: Vector3 = Vector3.ZERO
var _cam_slap_punch_rot: Vector3 = Vector3.ZERO
var _cam_base_local_y: float = 1.60
var _standing_col_shape: CollisionShape3D
var _ragdoll_col_shape: CollisionShape3D

# État Émotes Subversives & Ridicules (1P/3P synchronisées LAN)
var _active_emote_id: int = -1
var _active_emote_timer: float = 0.0
var _active_emote_dur: float = 0.0
var _emote_sfx_fired: bool = false
var _emote_spit_fired: bool = false
var _emote_3p_finger_l: MeshInstance3D
var _emote_3p_finger_r: MeshInstance3D
var _cam_emote_applied_rot: Vector2 = Vector2.ZERO # x=pitch, y=yaw applied relative to look angle

var _bot_desired_velocity: Vector3 = Vector3.ZERO
var _bot_has_look_target: bool = false
var _bot_look_target: Vector3 = Vector3.ZERO
var _step_distance_accum: float = 0.0
var footstep_morphology: String = "medium_boot"
var _aiming_interactable: bool = false
var _highlighted_peephole_house: SanLutoHouse = null

# Propriétés synchronisées via MultiplayerSynchronizer pour interpolation fluide sur les clients
var sync_net_pos: Vector3 = Vector3.ZERO
var sync_net_yaw: float = 0.0
var sync_net_pitch: float = 0.0
var sync_net_body_yaw: float = 0.0
var sync_net_horiz_speed: float = 0.0
var sync_is_whispering: bool = false
var sync_notebook_open: bool = false
var _net_interp_initialized: bool = false

# Suivi tête 3P (cône 140° = ±70° H/V) & pivot du corps au-delà du seuil horizontal
var _body_yaw: float = 0.0
var _head_look_yaw_offset: float = 0.0
var _head_look_pitch: float = 0.0
var _body_turn_rate: float = 0.0
var _last_pos_for_teleport: Vector3 = Vector3.ZERO

signal interaction_prompt_changed(text: String)
signal interactable_focus_changed(active: bool)
signal notebook_read_requested(content: String)
signal judas_pov_toggled(enabled: bool)

func _enter_tree() -> void:
	var peer_id := str(name).to_int()
	if peer_id > 0 and not (peer_id >= 101 and peer_id <= 199):
		set_multiplayer_authority(peer_id)
	else:
		set_multiplayer_authority(1)

func _ready() -> void:
	floor_snap_length = 0.38
	floor_max_angle = deg_to_rad(48.0)
	if not camera:
		camera = find_child("Camera3D", true, false) as Camera3D
	if not interaction_raycast:
		interaction_raycast = find_child("InteractionRaycast", true, false) as RayCast3D
	if not wall_check_raycast:
		wall_check_raycast = find_child("WallCheckRaycast", true, false) as RayCast3D
	if not voice_node:
		voice_node = find_child("VoiceOcclusion", true, false) as VoiceOcclusion
	if not notebook:
		notebook = find_child("NotebookController", true, false) as NotebookController
	if not tool_socket:
		tool_socket = find_child("ToolSocket", true, false) as Node3D
	_standing_col_shape = get_node_or_null("CollisionShape3D") as CollisionShape3D
	_ensure_ragdoll_body_collider()
	if not held_item_socket:
		held_item_socket = find_child("HeldItemSocket", true, false) as Node3D
	if not held_item_socket:
		held_item_socket = Node3D.new()
		held_item_socket.name = "HeldItemSocket"
		held_item_socket.position = Vector3(0.32, 1.06, -0.44)
		add_child(held_item_socket)

	VoiceChatSystem.speaker_bubble_triggered.connect(_on_speaker_bubble_triggered)
	VeladorDirector.directory_updated.connect(_refresh_identity_from_directory)
	GameStateMachine.phase_changed.connect(func(_p: int) -> void:
		_adivina_first_target = -1
		if _role_prop_held:
			_role_prop_held = false
		if is_peeking:
			_exit_peephole()
		cancel_emote()
	)

	var my_id := str(name).to_int()
	var local_uid := multiplayer.get_unique_id() if multiplayer.has_multiplayer_peer() else 1
	if my_id == local_uid:
		is_bot = false
	elif my_id >= 101 and my_id <= 199:
		is_bot = true
	sync_net_pos = global_position
	sync_net_yaw = rotation.y
	sync_net_body_yaw = rotation.y
	sync_net_pitch = 0.0
	_body_yaw = rotation.y
	_last_pos_for_teleport = global_position

	var placeholder_mesh := get_node_or_null("PlayerMesh") as Node3D
	if placeholder_mesh:
		placeholder_mesh.visible = false

	_build_overhead_labels()
	_refresh_identity_from_directory()

	if not is_bot and is_multiplayer_authority():
		add_to_group("local_player")
		if camera:
			camera.current = true
			_cam_base_local_y = camera.position.y
			_ensure_fps_arms_rig()
		if _avatar_root:
			_avatar_root.visible = false
		if _name_label:
			_name_label.visible = false
		if not GreyboxHUD.is_lobby_visible():
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	else:
		if camera:
			camera.current = false
		if voice_node:
			voice_node.add_to_group("remote_voices")

	_refresh_held_socket_visual()

static var _overhead_name_font: Font = null

static func _get_overhead_name_font() -> Font:
	if _overhead_name_font != null:
		return _overhead_name_font
	var sf := SystemFont.new()
	sf.font_names = PackedStringArray(["Seravek", "Avenir", "Avenir Next", "Helvetica Neue", "Arial"])
	sf.font_weight = 450
	sf.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
	sf.multichannel_signed_distance_field = false
	_overhead_name_font = sf
	return _overhead_name_font

func _build_overhead_labels() -> void:
	# Seule exception autorisée à la règle diégétique : nom blanc pur moderne sans bordure ni ombre
	_name_label = Label3D.new()
	_name_label.position = Vector3(0, 2.16, 0)
	_name_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_name_label.font = _get_overhead_name_font()
	_name_label.font_size = 52
	_name_label.pixel_size = 0.0021
	_name_label.outline_size = 0
	_name_label.outline_modulate = Color(1.0, 1.0, 1.0, 0.0)
	_name_label.modulate = Color(1.0, 1.0, 1.0, 0.96)
	_name_label.shaded = false
	_name_label.render_priority = 4
	_name_label.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_name_label.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	add_child(_name_label)

func _refresh_identity_from_directory() -> void:
	var pid := str(name).to_int()
	if not VeladorDirector.public_directory.has(pid):
		return
	var info: Dictionary = VeladorDirector.public_directory[pid]
	var vname := str(info.get("name", "Habitant"))
	var model_path := str(info.get("model", "res://assets/kit-dia-de-muertos/el-catrin.glb"))
	is_bot = bool(info.get("is_bot", pid >= 100))

	if _name_label:
		_name_label.text = vname
		_name_label.outline_size = 0
		_name_label.modulate = Color(1.0, 1.0, 1.0, 0.96) if is_alive else Color(1.0, 1.0, 1.0, 0.60)
		_name_label.visible = is_bot or not is_multiplayer_authority()

	_setup_visual_avatar(model_path)

func _setup_visual_avatar(model_path: String) -> void:
	_current_model_path = model_path
	footstep_morphology = SanLutoData.get_morphology_for_model(model_path)
	_avatar_hand_socket = null
	_avatar_two_hand_socket = null
	_avatar_skel = null
	_canadian_head = null
	if _avatar_root:
		_avatar_root.queue_free()
		_avatar_root = null
		_anim_player = null

	if _fps_arms_rig and is_instance_valid(_fps_arms_rig):
		_fps_arms_rig.build_for_model(model_path)

	var ps := load(model_path) as PackedScene
	if not ps:
		return
	_avatar_root = Node3D.new()
	_avatar_root.name = "AvatarRoot"
	_avatar_root.rotation_degrees.y = 180.0
	add_child(_avatar_root)

	var inst := ps.instantiate() as Node3D
	_avatar_root.add_child(inst)
	SanLutoMaterialLibrary.apply_kit_materials(inst, true)

	# 1. Vider impérativement tous les accessoires de main cuits dans le kit (attach-lefthand-mesh / attach-righthand-mesh)
	#    afin de respecter la règle absolue des mains nues au repos !
	for att_mesh_name in ["attach-lefthand-mesh", "attach-righthand-mesh"]:
		var att_mesh := inst.find_child(att_mesh_name, true, false)
		if att_mesh:
			att_mesh.visible = false
			if att_mesh.get_parent():
				att_mesh.get_parent().remove_child(att_mesh)
				att_mesh.free()

	# 2. Tête coupée horizontalement ("Canadiens de South Park") synchronisée sur le chat vocal
	var my_pid := str(name).to_int()
	var is_local_actor := is_in_group("local_player")
	_canadian_head = CanadianTalkingHead.new()
	_canadian_head.name = "CanadianTalkingHead"
	inst.add_child(_canadian_head)
	_canadian_head.setup(inst, model_path, my_pid, voice_node, is_local_actor)

	_avatar_skel = inst.find_child("Skeleton3D", true, false) as Skeleton3D
	_emote_3p_finger_l = null
	_emote_3p_finger_r = null
	if _avatar_skel:
		var hips_idx := _avatar_skel.find_bone("Hips")
		if hips_idx != -1:
			_hips_stand_pos = _avatar_skel.get_bone_rest(hips_idx).origin
		_avatar_scale_mult = clampf(_hips_stand_pos.y / 0.95, 0.52, 1.15)
		_update_ragdoll_collider_dimensions()
		_build_3p_emote_fingers(model_path)

		# Point d'ancrage deux mains (centré entre les deux paumes pour les offrandes, carnet, astrolabe, pelle)
		_avatar_two_hand_socket = Node3D.new()
		_avatar_two_hand_socket.name = "TwoHandCarrySocket"
		_avatar_two_hand_socket.position = Vector3(0.0, 1.05 * _avatar_scale_mult, 0.34 * _avatar_scale_mult)
		_avatar_skel.add_child(_avatar_two_hand_socket)

		if _avatar_skel.find_bone("RightHand") != -1:
			var bone_att := BoneAttachment3D.new()
			bone_att.name = "RightHandBoneSocket"
			bone_att.bone_name = "RightHand"
			_avatar_skel.add_child(bone_att)
			var palm := Node3D.new()
			palm.name = "PalmCarrySocket"
			palm.position = Vector3(-0.02, -0.02, 0.04)
			palm.rotation_degrees = Vector3(0.0, 0.0, 90.0)
			bone_att.add_child(palm)
			_avatar_hand_socket = palm

	if not _avatar_hand_socket:
		var attach_r := inst.find_child("attach-righthand", true, false) as Node3D
		if attach_r:
			var palm2 := Node3D.new()
			palm2.name = "PalmCarrySocket"
			palm2.position = Vector3(0.0, 0.0, 0.04)
			palm2.rotation_degrees = Vector3(0.0, 0.0, 90.0)
			attach_r.add_child(palm2)
			_avatar_hand_socket = palm2

	_anim_player = inst.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if _anim_player:
		_current_anim = ""
		for anim_name in ["Idle", "Walk", "Run"]:
			if _anim_player.has_animation(anim_name):
				var anim := _anim_player.get_animation(anim_name)
				if anim:
					anim.loop_mode = Animation.LOOP_LINEAR
		_anim_player.mixer_applied.connect(_on_avatar_mixer_applied)
		_play_locomotion_anim("Idle")
		_anim_player.advance(0.05)

	if is_local_actor:
		_avatar_root.visible = false

	_refresh_held_socket_visual()

func _ensure_fps_arms_rig() -> void:
	if not camera:
		return
	if _fps_arms_rig and is_instance_valid(_fps_arms_rig):
		return
	_fps_arms_rig = CharacterArmsRig.new()
	_fps_arms_rig.name = "FirstPersonArmsRig"
	camera.add_child(_fps_arms_rig)
	_fps_arms_rig.build_for_model(_current_model_path)

func _on_speaker_bubble_triggered(_speaker_id: int, _is_whisper: bool, _duration: float) -> void:
	# Aucun texte 3D d'état ("[Parle]" / "[Murmure...]") au-dessus des têtes : tout passe par le HUD !
	pass

func set_bot_movement(vel_xz: Vector3, look_at_point: Variant = null) -> void:
	_bot_desired_velocity = vel_xz
	if look_at_point is Vector3:
		_bot_has_look_target = true
		_bot_look_target = look_at_point
	else:
		_bot_has_look_target = false

func is_currently_eavesdropping() -> bool:
	if is_bot or not wall_check_raycast:
		return false
	return Input.is_action_pressed("eavesdrop") and wall_check_raycast.is_colliding()

func _unhandled_input(event: InputEvent) -> void:
	if is_bot or not is_multiplayer_authority():
		return

	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and not is_camera_locked and not GreyboxHUD.is_any_modal_open():
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
			return

	if event.is_action_pressed("ui_cancel") and not is_camera_locked and not GreyboxHUD.is_lobby_visible():
		if GreyboxHUD.close_top_modal():
			return
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		else:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		return

	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and not is_camera_locked:
		if is_ragdolled():
			return
		if _fps_arms_rig and is_instance_valid(_fps_arms_rig):
			_fps_arms_rig.add_look_sway(event.relative)
		if is_peeking:
			# Inclinaison subtile de l'œil dans le judas optique (+/- 26° horiz, +/- 18° vert)
			_peep_yaw_offset = clampf(_peep_yaw_offset - event.relative.x * MOUSE_SENSITIVITY * 0.85, deg_to_rad(-26.0), deg_to_rad(26.0))
			_peep_pitch_offset = clampf(_peep_pitch_offset - event.relative.y * MOUSE_SENSITIVITY * 0.85, deg_to_rad(-18.0), deg_to_rad(18.0))
			if camera:
				var xf := _peep_base_global_transform
				xf.basis = xf.basis.rotated(Vector3.UP, _peep_yaw_offset)
				xf.basis = xf.basis.rotated(xf.basis.x.normalized(), _peep_pitch_offset)
				camera.global_transform = xf
		else:
			rotate_y(-event.relative.x * MOUSE_SENSITIVITY)
			if camera:
				camera.rotate_x(-event.relative.y * MOUSE_SENSITIVITY)
				camera.rotation.x = clampf(camera.rotation.x, -HEAD_TRACK_MAX_PITCH, HEAD_TRACK_MAX_PITCH)

	if voice_node:
		if event.is_action_pressed("whisper"):
			voice_node.is_whispering = true
		elif event.is_action_released("whisper"):
			voice_node.is_whispering = false

	if is_ragdolled():
		return

	if event.is_action_pressed("interact") and not is_camera_locked and not GreyboxHUD.is_any_modal_open():
		_handle_interaction()

	if event.is_action_pressed("sabotage") and not is_camera_locked and is_alive and not GreyboxHUD.is_any_modal_open():
		_handle_sabotage()

	if event.is_action_pressed("slap") and not is_camera_locked and is_alive and not is_peeking and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and not GreyboxHUD.is_any_modal_open():
		_handle_slap_input()

	if event.is_action_pressed("use_tool") and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and not GreyboxHUD.is_any_modal_open():
		_handle_use_tool()
	elif event.is_action_released("use_tool") and _role_prop_held:
		request_release_role_prop.rpc_id(1)

func _process(delta: float) -> void:
	if _slap_cooldown_timer > 0.0:
		_slap_cooldown_timer = maxf(0.0, _slap_cooldown_timer - delta)

	var has_local_vel := (not is_bot and is_multiplayer_authority()) or (is_bot and multiplayer.is_server())
	if not has_local_vel:
		_apply_remote_interpolation(delta)

	var horiz_speed := Vector2(velocity.x, velocity.z).length() if has_local_vel else sync_net_horiz_speed
	_update_body_and_head_tracking(delta, has_local_vel, horiz_speed)
	if _active_emote_id != -1:
		if not is_alive or is_ragdolled() or is_peeking or horiz_speed > 0.65:
			cancel_emote()
		else:
			_active_emote_timer += delta
			if not _emote_sfx_fired and _active_emote_timer >= 0.20:
				_emote_sfx_fired = true
				var einfo := SanLutoEmoteSystem.get_emote_info(_active_emote_id)
				var sfx_k := str(einfo.get("sfx", ""))
				if not sfx_k.is_empty():
					SanLutoAudio.play_emote_sfx_3d(global_position + Vector3(0.0, 1.35 * _avatar_scale_mult, 0.0), sfx_k)
				var speech_l := str(einfo.get("speech", ""))
				if not speech_l.is_empty() and is_multiplayer_authority():
					VoiceChatSystem.emit_speech(str(name).to_int(), speech_l, false, {"tag": "emote"})
			if _active_emote_id == SanLutoEmoteSystem.EmoteId.CRACHAT_MEPRIS and not _emote_spit_fired and _active_emote_timer >= 0.30:
				_emote_spit_fired = true
				_spawn_spit_droplet_vfx()
			if _active_emote_timer >= _active_emote_dur:
				_finish_emote_local()

	var show_3p_bird := (_active_emote_id == SanLutoEmoteSystem.EmoteId.DOIGT_D_HONNEUR and is_alive and not is_ragdolled())
	if _emote_3p_finger_l and is_instance_valid(_emote_3p_finger_l):
		_emote_3p_finger_l.visible = show_3p_bird
	if _emote_3p_finger_r and is_instance_valid(_emote_3p_finger_r):
		_emote_3p_finger_r.visible = show_3p_bird

	if _slap_give_timer >= 0.0:
		_slap_give_timer += delta
		if _slap_impact_sfx_pending and _slap_give_timer >= 0.13:
			_slap_impact_sfx_pending = false
			var hit_pos := global_position + (-global_transform.basis.z * 0.95) + Vector3(0.0, 1.42, 0.0)
			if _slap_give_hit_target:
				SanLutoAudio.play_slap_impact_3d(hit_pos)
			else:
				SanLutoAudio.play_slap_swing_3d(hit_pos)
		if _slap_give_timer >= CharacterArmsRig.SLAP_GIVE_DURATION:
			_slap_give_timer = -1.0

	# Avancement temporel local de la chute ragdoll & relèvement naturel sur tous les pairs
	if _ragdoll_phase != RagdollPhase.NONE:
		_ragdoll_timer += delta
		match _ragdoll_phase:
			RagdollPhase.AIRBORNE_TUMBLE:
				var hspeed_rag := Vector2(velocity.x, velocity.z).length()
				if (_ragdoll_timer >= 0.28 and is_on_floor() and hspeed_rag < 0.85) or _ragdoll_timer >= 0.85:
					_ragdoll_phase = RagdollPhase.GROUNDED_DAZED
					_ragdoll_timer = 0.0
					_sync_ragdoll_colliders()
			RagdollPhase.GROUNDED_DAZED:
				if _ragdoll_timer >= RAGDOLL_GROUND_PAUSE:
					_ragdoll_phase = RagdollPhase.STANDING_UP
					_ragdoll_timer = 0.0
					_sync_ragdoll_colliders()
			RagdollPhase.STANDING_UP:
				if _ragdoll_timer >= RAGDOLL_STANDUP_DURATION:
					_finish_ragdoll_standup()

	# Masquage automatique de l'accessoire de rôle une fois la durée d'exécution écoulée (et bouton relâché)
	if _active_role_prop_id != -1 and not _role_prop_held:
		_role_prop_timer -= delta
		if _role_prop_timer <= 0.0:
			_active_role_prop_id = -1
			_refresh_held_socket_visual()

	# Fondu d'armement des bras 3P (port à 1 ou 2 mains)
	var current_hold := CharacterArmsRig.resolve_hold_style(_active_role_prop_id, carried_prep_kind, _remote_notebook_open)
	var target_arm_blend := 1.0 if (is_alive and not is_ragdolled() and current_hold != CharacterArmsRig.HoldStyle.NONE) else 0.0
	_arm_hold_blend = lerpf(_arm_hold_blend, target_arm_blend, minf(1.0, delta * 12.0))

	# Hauteur dynamique du pseudo au-dessus de la tête (suit le ragdoll & l'émote Fausse Agonie)
	if _name_label:
		var lbl_y := 2.16
		if _ragdoll_phase == RagdollPhase.AIRBORNE_TUMBLE:
			var fall_u := clampf(_ragdoll_timer / 0.48, 0.0, 1.0)
			lbl_y = lerpf(2.16, 0.92, fall_u)
		elif _ragdoll_phase == RagdollPhase.GROUNDED_DAZED:
			lbl_y = 0.92
		elif _ragdoll_phase == RagdollPhase.STANDING_UP:
			var stand_u := clampf(_ragdoll_timer / RAGDOLL_STANDUP_DURATION, 0.0, 1.0)
			lbl_y = lerpf(0.92, 2.16, smoothstep(0.0, 1.0, stand_u))
		elif _active_emote_id == SanLutoEmoteSystem.EmoteId.FAUSSE_AGONIE:
			lbl_y = 1.02 if (_active_emote_timer > 0.55 and _active_emote_timer < 2.55) else 2.16
		_name_label.position.y = lbl_y

	# Caméra 1ère personne (chute & relèvement sur place + coup de gifle donné + émote active)
	if not is_bot and is_multiplayer_authority() and camera and not is_peeking:
		_update_first_person_camera_ragdoll(delta)

	if _fps_arms_rig and is_instance_valid(_fps_arms_rig):
		var stand_push := clampf(_ragdoll_timer / RAGDOLL_STANDUP_DURATION, 0.0, 1.0) if _ragdoll_phase == RagdollPhase.STANDING_UP else 0.0
		_fps_arms_rig.set_ragdoll_standup_push(stand_push)
		_fps_arms_rig.set_active_emote(_active_emote_id if (_ragdoll_phase == RagdollPhase.NONE and is_alive) else -1, _active_emote_timer, _active_emote_dur)
		_fps_arms_rig.update_fps(delta, horiz_speed, is_alive and (_ragdoll_phase == RagdollPhase.NONE or _ragdoll_phase == RagdollPhase.STANDING_UP), is_peeking)

	if _anim_player:
		_anim_player.speed_scale = 1.0
	if is_ragdolled() or _active_emote_id != -1:
		_play_locomotion_anim("Idle")
	elif horiz_speed > 4.6:
		_play_locomotion_anim("Run")
	elif horiz_speed > 0.25:
		_play_locomotion_anim("Walk")
	elif _body_turn_rate > 0.45 and is_alive:
		if _anim_player:
			_anim_player.speed_scale = 0.85
		_play_locomotion_anim("Walk")
	else:
		_play_locomotion_anim("Idle")

func _play_locomotion_anim(anim_name: String) -> void:
	if not _anim_player or _current_anim == anim_name:
		return
	if _anim_player.has_animation(anim_name):
		var blend_s := 0.0 if _current_anim.is_empty() else 0.2
		_current_anim = anim_name
		_anim_player.play(anim_name, blend_s)

func _physics_process(delta: float) -> void:
	if is_bot:
		if not multiplayer.is_server():
			return
		_physics_process_bot(delta)
		_push_network_sync_state()
		return

	if not is_multiplayer_authority():
		return

	_update_eavesdrop_state()
	_update_interaction_prompt()

	if is_ragdolled():
		_step_ragdoll_body_physics(delta)
		_push_network_sync_state()
		return

	if is_camera_locked or is_peeking or GreyboxHUD.is_any_modal_open():
		velocity.x = 0.0
		velocity.z = 0.0
		if is_alive and not is_on_floor():
			velocity.y -= 9.8 * delta
		move_and_slide()
		_push_network_sync_state()
		return

	if is_alive and not is_on_floor():
		velocity.y -= 9.8 * delta
	elif not is_alive:
		velocity.y = 0.0

	var input_dir := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var direction := (transform.basis * Vector3(input_dir.x, 0, input_dir.y)).normalized()

	var current_speed := SPEED_GHOST if not is_alive else (SPEED_SPRINT if Input.is_action_pressed("sprint") else SPEED_WALK)

	if direction:
		velocity.x = direction.x * current_speed
		velocity.z = direction.z * current_speed
	else:
		velocity.x = move_toward(velocity.x, 0.0, current_speed)
		velocity.z = move_toward(velocity.z, 0.0, current_speed)

	move_and_slide()
	_update_spatial_footsteps(delta)
	_push_network_sync_state()

func _push_network_sync_state() -> void:
	sync_net_pos = global_position
	sync_net_yaw = rotation.y
	if not is_bot:
		sync_net_pitch = clampf(camera.rotation.x, -HEAD_TRACK_MAX_PITCH, HEAD_TRACK_MAX_PITCH) if camera else 0.0
	sync_net_body_yaw = _body_yaw
	sync_net_horiz_speed = Vector2(velocity.x, velocity.z).length()
	sync_is_whispering = voice_node.is_whispering if voice_node else false
	sync_notebook_open = (notebook != null and notebook.is_open)

func _apply_remote_interpolation(delta: float) -> void:
	if not _net_interp_initialized:
		if sync_net_pos.length_squared() > 0.001:
			global_position = sync_net_pos
			rotation.y = sync_net_yaw
			_body_yaw = sync_net_body_yaw
			_head_look_pitch = clampf(sync_net_pitch, -HEAD_TRACK_MAX_PITCH, HEAD_TRACK_MAX_PITCH)
			_last_pos_for_teleport = global_position
			_net_interp_initialized = true
	else:
		if global_position.distance_to(sync_net_pos) > 4.5:
			global_position = sync_net_pos
			rotation.y = sync_net_yaw
			_body_yaw = sync_net_body_yaw
			_head_look_pitch = clampf(sync_net_pitch, -HEAD_TRACK_MAX_PITCH, HEAD_TRACK_MAX_PITCH)
			_last_pos_for_teleport = global_position
		elif _ragdoll_phase == RagdollPhase.NONE:
			var t := minf(1.0, delta * 16.0)
			global_position = global_position.lerp(sync_net_pos, t)
			rotation.y = lerp_angle(rotation.y, sync_net_yaw, t)
	if voice_node:
		voice_node.is_whispering = sync_is_whispering
	_remote_notebook_open = sync_notebook_open
	_update_remote_spatial_footsteps(delta, sync_net_horiz_speed)

func _update_remote_spatial_footsteps(delta: float, hspeed: float) -> void:
	if not is_alive or _ragdoll_phase != RagdollPhase.NONE or _active_emote_id != -1:
		return
	if hspeed < 0.85:
		_step_distance_accum = 0.0
		return
	_step_distance_accum += hspeed * delta
	var sprinting := hspeed > 4.6
	var stride := _get_stride_for_morphology(sprinting)
	if _step_distance_accum >= stride:
		_step_distance_accum = fmod(_step_distance_accum, stride)
		var surface := SanLutoTerrainRelief.classify_ground_surface(global_position)
		SanLutoAudio.play_footstep_3d(
			global_position + Vector3(0.0, 0.06, 0.0),
			surface,
			sprinting,
			false,
			footstep_morphology,
			str(name).to_int()
		)

func _get_stride_for_morphology(sprinting: bool) -> float:
	match footstep_morphology:
		"heavy":
			return 2.58 if sprinting else 2.18
		"medium_soft":
			return 2.24 if sprinting else 1.86
		"child_light":
			return 1.92 if sprinting else 1.56
	return 2.38 if sprinting else 1.96

func _physics_process_bot(delta: float) -> void:
	if is_ragdolled():
		_step_ragdoll_body_physics(delta)
		return

	if is_alive and not is_on_floor():
		velocity.y -= 9.8 * delta
	elif not is_alive:
		velocity.y = 0.0

	velocity.x = _bot_desired_velocity.x
	velocity.z = _bot_desired_velocity.z

	var look_dir := Vector3.ZERO
	var desired_pitch := 0.0
	if _bot_has_look_target:
		var delta_vec := _bot_look_target - (global_position + Vector3(0.0, 1.55 * _avatar_scale_mult, 0.0))
		look_dir = Vector3(delta_vec.x, 0.0, delta_vec.z)
		var horiz_d := Vector2(delta_vec.x, delta_vec.z).length()
		if horiz_d > 0.05:
			desired_pitch = clampf(atan2(delta_vec.y, horiz_d), -HEAD_TRACK_MAX_PITCH, HEAD_TRACK_MAX_PITCH)
	elif Vector2(velocity.x, velocity.z).length() > 0.2:
		look_dir = Vector3(velocity.x, 0.0, velocity.z)

	sync_net_pitch = lerpf(sync_net_pitch, desired_pitch, minf(1.0, delta * 6.0))
	if look_dir.length_squared() > 0.01:
		var target_yaw := atan2(-look_dir.x, -look_dir.z)
		rotation.y = lerp_angle(rotation.y, target_yaw, delta * 7.0)

	move_and_slide()
	_update_spatial_footsteps(delta)

func _update_spatial_footsteps(delta: float) -> void:
	if not is_alive or not is_on_floor():
		return
	var hspeed := Vector2(velocity.x, velocity.z).length()
	if hspeed < 0.85:
		_step_distance_accum = 0.0
		return
	_step_distance_accum += hspeed * delta
	var sprinting := hspeed > 4.6
	var stride := _get_stride_for_morphology(sprinting)
	if _step_distance_accum >= stride:
		_step_distance_accum = fmod(_step_distance_accum, stride)
		var surface := SanLutoTerrainRelief.classify_ground_surface(global_position)
		SanLutoAudio.play_footstep_3d(
			global_position + Vector3(0.0, 0.06, 0.0),
			surface,
			sprinting,
			is_in_group("local_player"),
			footstep_morphology,
			str(name).to_int()
		)

# === SYSTÈME HELDITEMSOCKET À PRIORITÉ CONTEXTUELLE & SYNCHRO LAN ===
# Priorité 1 : Action de rôle en cours (vrai pouvoir ou bluff d'alibi volé) -> 2.6 s ou maintien [Clic Gauche]
# Priorité 2 : Objet de préparatif de La Ofrenda porté jusqu'au dépôt
# Priorité 3 : Mains vides par défaut (aucun accessoire de rôle visible au repos !)

func set_assigned_role(role_id: int, profano_flag: bool = false) -> void:
	apparent_role = role_id
	_is_profano = profano_flag
	reset_held_items_state()

func equip_role_tool(role_id: int) -> void:
	# Conservé par compatibilité : n'affiche PLUS d'outil permanent, définit seulement le rôle !
	apparent_role = role_id
	_refresh_held_socket_visual()

func reset_held_items_state() -> void:
	carried_prep_kind = -1
	_active_role_prop_id = -1
	_role_prop_timer = 0.0
	_role_prop_held = false
	stolen_alibi_roles.clear()
	selected_alibi_role = -1
	_refresh_held_socket_visual()

func server_grant_stolen_alibi(role_id: int) -> void:
	if role_id not in stolen_alibi_roles:
		stolen_alibi_roles.append(role_id)
	selected_alibi_role = role_id
	var pid := str(name).to_int()
	if pid == 1 or not VeladorDirector._is_bot_peer(pid):
		_rpc_sync_stolen_alibi_private.rpc_id(pid, stolen_alibi_roles, selected_alibi_role)

@rpc("authority", "call_local", "reliable")
func _rpc_sync_stolen_alibi_private(alibis: Array, selected_id: int) -> void:
	stolen_alibi_roles.clear()
	for r in alibis:
		stolen_alibi_roles.append(int(r))
	selected_alibi_role = selected_id

@rpc("authority", "call_local", "reliable")
func sync_carried_prep(prep_kind: int) -> void:
	carried_prep_kind = prep_kind
	_refresh_held_socket_visual()

@rpc("any_peer", "call_local", "reliable")
func request_draw_role_prop(role_prop_id: int, hold_active: bool = false) -> void:
	if multiplayer.has_multiplayer_peer() and not multiplayer.is_server():
		return
	var sender := multiplayer.get_remote_sender_id()
	if sender == 0:
		sender = 1
	var owner_pid := str(name).to_int()
	if sender != 1 and sender != owner_pid:
		return
	if not is_alive:
		return
	# Validation serveur : autorise le rôle apparent du joueur OU un accessoire d'alibi volé par un Profano !
	var allowed := false
	if VeladorDirector.libro_de_almas.has(owner_pid):
		var app_r := int(VeladorDirector.libro_de_almas[owner_pid]["role_apparent"])
		if role_prop_id == app_r:
			allowed = true
		elif VeladorDirector.is_profano(owner_pid) and role_prop_id in stolen_alibi_roles:
			allowed = true
	if allowed:
		_rpc_broadcast_role_prop.rpc(role_prop_id, hold_active, ROLE_PROP_DRAW_DURATION)

@rpc("any_peer", "call_local", "reliable")
func request_release_role_prop() -> void:
	if multiplayer.has_multiplayer_peer() and not multiplayer.is_server():
		return
	var sender := multiplayer.get_remote_sender_id()
	if sender == 0:
		sender = 1
	var owner_pid := str(name).to_int()
	if sender != 1 and sender != owner_pid:
		return
	_rpc_broadcast_release_role_prop.rpc()

func server_trigger_role_prop_draw(role_prop_id: int, duration: float = ROLE_PROP_DRAW_DURATION) -> void:
	if not multiplayer.is_server() or not is_alive:
		return
	_rpc_broadcast_role_prop.rpc(role_prop_id, false, duration)

@rpc("authority", "call_local", "reliable")
func _rpc_broadcast_role_prop(role_prop_id: int, hold_active: bool, duration: float) -> void:
	_active_role_prop_id = role_prop_id
	_role_prop_held = hold_active
	_role_prop_timer = maxf(0.5, duration)
	_refresh_held_socket_visual()

@rpc("authority", "call_local", "reliable")
func _rpc_broadcast_release_role_prop() -> void:
	_role_prop_held = false
	_role_prop_timer = minf(_role_prop_timer, 1.2)

func _refresh_held_socket_visual() -> void:
	_current_tool_mesh = null
	if tool_socket:
		for c in tool_socket.get_children():
			tool_socket.remove_child(c)
			c.queue_free()
	if held_item_socket:
		for c2 in held_item_socket.get_children():
			held_item_socket.remove_child(c2)
			c2.queue_free()
	if _avatar_hand_socket and is_instance_valid(_avatar_hand_socket):
		for c3 in _avatar_hand_socket.get_children():
			_avatar_hand_socket.remove_child(c3)
			c3.queue_free()

	if not is_alive:
		return

	var is_local_fps := is_in_group("local_player")
	if _avatar_two_hand_socket and is_instance_valid(_avatar_two_hand_socket):
		for c4 in _avatar_two_hand_socket.get_children():
			_avatar_two_hand_socket.remove_child(c4)
			c4.queue_free()
	if _fps_arms_rig and is_instance_valid(_fps_arms_rig) and _fps_arms_rig.fps_item_mount:
		for c5 in _fps_arms_rig.fps_item_mount.get_children():
			_fps_arms_rig.fps_item_mount.remove_child(c5)
			c5.queue_free()

	var hold_style := CharacterArmsRig.resolve_hold_style(_active_role_prop_id, carried_prep_kind, _remote_notebook_open)
	if _fps_arms_rig and is_instance_valid(_fps_arms_rig):
		_fps_arms_rig.set_hold_style(hold_style)

	if not is_alive:
		return

	var use_two_hands := hold_style in [
		CharacterArmsRig.HoldStyle.TWO_HAND_OFFERING,
		CharacterArmsRig.HoldStyle.TWO_HAND_PROP,
		CharacterArmsRig.HoldStyle.NOTEBOOK
	]
	var third_person_socket: Node3D = null
	if use_two_hands and _avatar_two_hand_socket and is_instance_valid(_avatar_two_hand_socket):
		third_person_socket = _avatar_two_hand_socket
	elif _avatar_hand_socket and is_instance_valid(_avatar_hand_socket):
		third_person_socket = _avatar_hand_socket
	else:
		third_person_socket = held_item_socket

	var active_socket: Node3D = null
	if is_local_fps and _fps_arms_rig and is_instance_valid(_fps_arms_rig) and _fps_arms_rig.fps_item_mount:
		active_socket = _fps_arms_rig.fps_item_mount
	elif is_local_fps and tool_socket != null:
		active_socket = tool_socket
	else:
		active_socket = third_person_socket
	if not active_socket:
		return

	# Réinitialiser orientation du socket main droite 3P selon l'objet (revolver dirigé devant vs objet droit)
	if _avatar_hand_socket and is_instance_valid(_avatar_hand_socket) and active_socket == _avatar_hand_socket:
		if _active_role_prop_id == VeladorDirector.Role.CHARRO:
			_avatar_hand_socket.rotation_degrees = Vector3(0.0, 180.0, 90.0)
			_avatar_hand_socket.position = Vector3(-0.02, -0.02, 0.05)
		else:
			_avatar_hand_socket.rotation_degrees = Vector3(0.0, 0.0, 90.0)
			_avatar_hand_socket.position = Vector3(-0.02, -0.02, 0.04)

	# Priorité 1 : Accessoire de rôle en cours d'exécution (vrai pouvoir ou bluff d'alibi)
	if _active_role_prop_id != -1:
		var prop_mesh := OfrendaPrepManager.build_role_prop_visual(_active_role_prop_id, true)
		active_socket.add_child(prop_mesh)
		_current_tool_mesh = prop_mesh
		return

	# Priorité 2 : Objet de préparatif de La Ofrenda porté en main jusqu'au dépôt
	if carried_prep_kind != -1:
		var prep_node := OfrendaPrepManager.build_prep_visual(carried_prep_kind, true)
		active_socket.add_child(prep_node)
		return

	# Priorité 3 : Carnet de Veille ouvert [Tab] tenu à deux mains
	if _remote_notebook_open:
		var nb_vis := CharacterArmsRig.build_notebook_3d_visual()
		active_socket.add_child(nb_vis)
		return

	# Priorité 4 : Par défaut, mains nues (aucun enfant dans le socket)

func _try_use_stolen_alibi_bluff() -> bool:
	if not (_is_profano or VeladorDirector.local_is_profano):
		return false
	if selected_alibi_role == -1 or stolen_alibi_roles.is_empty():
		return false
	request_draw_role_prop.rpc_id(1, selected_alibi_role, true)
	var prop_title := VeladorDirector.role_prop_title(selected_alibi_role as VeladorDirector.Role)
	GreyboxHUD.push_system_toast("Bluff d'alibi : vous dégainez %s devant les témoins (effet cosmétique) !" % prop_title)
	return true

func _extract_door_node(collider: Object) -> DoorNode:
	if collider is DoorNode:
		return collider as DoorNode
	if collider is Node and (collider as Node).is_in_group("door_interact_area"):
		var dn: Variant = (collider as Node).get_meta("door_node", null)
		if dn is DoorNode and is_instance_valid(dn):
			return dn as DoorNode
	return null

func _find_house_ancestor(node: Object) -> SanLutoHouse:
	if not (node is Node):
		return null
	var cur := node as Node
	while cur:
		if cur is SanLutoHouse:
			return cur as SanLutoHouse
		cur = cur.get_parent()
	return null

func _resolve_aimed_peephole(target: Object, hit_point: Vector3) -> Dictionary:
	if not target or not (target is Node):
		return {}
	if (target as Node).is_in_group("peephole"):
		var ph_house := _find_house_ancestor(target)
		if ph_house and not ph_house.is_uninhabited_open:
			var local_player_z := ph_house.to_local(global_position).z
			if local_player_z < 3.36:
				return {"area": target as Area3D, "house": ph_house}
		return {}
	# Fallback intelligent : si le rayon touche la porte fermée tout près du Judas depuis l'intérieur, prioriser le Judas !
	var hit_door := _extract_door_node(target)
	if hit_door and not hit_door.is_open:
		var d_house := _find_house_ancestor(hit_door)
		if d_house and not d_house.is_uninhabited_open:
			var local_player_z := d_house.to_local(global_position).z
			var peep := d_house.find_child("Peephole", true, false) as Area3D
			if peep and peep.monitoring and local_player_z < 3.34:
				var hit_local := d_house.to_local(hit_point)
				var peep_local := d_house.to_local(peep.global_position)
				if Vector2(hit_local.x - peep_local.x, hit_local.y - peep_local.y).length() <= 0.24:
					return {"area": peep, "house": d_house}
	return {}

func _set_highlighted_peephole(house: SanLutoHouse) -> void:
	if _highlighted_peephole_house == house:
		return
	if _highlighted_peephole_house and is_instance_valid(_highlighted_peephole_house):
		_highlighted_peephole_house.set_judas_highlighted(false)
	_highlighted_peephole_house = house
	if _highlighted_peephole_house and is_instance_valid(_highlighted_peephole_house):
		_highlighted_peephole_house.set_judas_highlighted(true)

func _resolve_house_or_player_target(collider: Object) -> Dictionary:
	# Permet de cibler un habitant directement OU n'importe quelle paroi/porte de sa maison !
	if not collider or not (collider is Node):
		return {"peer_id": -1, "door_pos": Vector3.ZERO}
	if collider is PlayerController and collider != self:
		return {"peer_id": str(collider.name).to_int(), "door_pos": (collider as Node3D).global_position}
	var hit_door := _extract_door_node(collider)
	if hit_door and hit_door.owner_peer_id != -1:
		return {"peer_id": hit_door.owner_peer_id, "door_pos": hit_door.global_position}
	var cur := collider as Node
	while cur:
		if cur is SanLutoHouse:
			var d := cur.get_node_or_null("Door") as DoorNode
			if d and d.owner_peer_id != -1:
				return {"peer_id": d.owner_peer_id, "door_pos": d.global_position}
			break
		cur = cur.get_parent()
	return {"peer_id": -1, "door_pos": Vector3.ZERO}

func _handle_use_tool() -> void:
	if not is_alive:
		GreyboxHUD.push_system_toast("Les esprits ne peuvent plus utiliser d'outil.")
		return
	if is_camera_locked or is_peeking or not interaction_raycast:
		return
	if not GameStateMachine.match_active:
		return

	var my_id := str(name).to_int()
	var phase := GameStateMachine.current_phase
	var target := interaction_raycast.get_collider() if interaction_raycast.is_colliding() else null
	var resolved := _resolve_house_or_player_target(target)
	var target_pid: int = resolved["peer_id"]
	var target_door_pos: Vector3 = resolved["door_pos"]

	match apparent_role:
		VeladorDirector.Role.PADRE:
			if phase != GameStateMachine.Phase.DAY:
				GreyboxHUD.push_system_toast("Le Médaillon du Prêtre s'utilise uniquement pendant la phase de JOUR.")
				return
			if RoleActionsManager.local_day_padre_used:
				# Permet quand même de dégainer brièvement le médaillon si maintenu
				request_draw_role_prop.rpc_id(1, apparent_role, true)
				GreyboxHUD.push_system_toast("Vous montrez votre Médaillon (déjà consulté aujourd'hui — voir Carnet [Tab]).")
				return
			request_draw_role_prop.rpc_id(1, apparent_role, true)
			RoleActionsManager.request_padre_check.rpc_id(1)

		VeladorDirector.Role.CHARRO:
			if phase not in [GameStateMachine.Phase.DAY, GameStateMachine.Phase.TRIAL]:
				GreyboxHUD.push_system_toast("Le Tireur ne peut faire feu que de JOUR ou pendant le PROCÈS.")
				return
			if target is PlayerController and target != self:
				request_draw_role_prop.rpc_id(1, apparent_role, false)
				RoleActionsManager.request_charro_shot.rpc_id(1, str(target.name).to_int())
			else:
				GreyboxHUD.push_system_toast("Votre revolver reste caché : visez directement l'habitant suspect (à moins de 4,5 m) avant de dégainer et tirer !")

		VeladorDirector.Role.YERBERA:
			if phase != GameStateMachine.Phase.NIGHT:
				if _try_use_stolen_alibi_bluff():
					return
				GreyboxHUD.push_system_toast("Mains nues : fouillez le village [E] pour dérober un accessoire de rôle absent et bluffer le Jour ! (Votre poison s'utilise la NUIT).")
				return
			if RoleActionsManager.local_night_action_used:
				GreyboxHUD.push_system_toast("Vous avez déjà utilisé votre poison cette nuit ! Rentrez dormir avant l'aube.")
				return
			if target_pid != -1 and target_pid != my_id:
				request_draw_role_prop.rpc_id(1, apparent_role, true)
				RoleActionsManager.request_yerbera_poison.rpc_id(1, target_pid)
				GreyboxHUD.push_system_toast("Poison glissé chez %s : ses pouvoirs seront faussés demain !" % VeladorDirector.get_villager_name(target_pid))
			else:
				GreyboxHUD.push_system_toast("Approchez-vous d'un voisin ou de sa maison (à moins de 4,5 m) et cliquez !")

		VeladorDirector.Role.CURANDERO:
			if phase != GameStateMachine.Phase.NIGHT:
				GreyboxHUD.push_system_toast("Votre encensoir reste caché le jour : il ne s'utilise que pendant la NUIT.")
				return
			if RoleActionsManager.local_night_action_used:
				GreyboxHUD.push_system_toast("Vous avez déjà posé votre barrière protectrice cette nuit ! Rentrez avant l'aube.")
				return
			if target_pid != -1:
				if target_pid == my_id:
					GreyboxHUD.push_system_toast("Vous ne pouvez pas protéger votre propre maison : choisissez celle d'un autre habitant !")
					return
				request_draw_role_prop.rpc_id(1, apparent_role, true)
				RoleActionsManager.request_curandero_protect.rpc_id(1, target_pid, target_door_pos)
				GreyboxHUD.push_system_toast("Barrière protectrice posée devant chez %s !" % VeladorDirector.get_villager_name(target_pid))
			else:
				GreyboxHUD.push_system_toast("Approchez-vous de la maison ou porte d'un voisin (à moins de 4,5 m) et cliquez !")

		VeladorDirector.Role.ADIVINA:
			if phase != GameStateMachine.Phase.NIGHT:
				GreyboxHUD.push_system_toast("Votre astrolabe reste caché le jour : il ne s'utilise que pendant la NUIT.")
				return
			if RoleActionsManager.local_night_action_used:
				GreyboxHUD.push_system_toast("Vous avez déjà lu les étoiles cette nuit (résultat inscrit dans votre Carnet [Tab]).")
				return
			# Ciblage 3D direct si on vise 2 personnes/maisons distinctes, SINON ouverture de la Carte Stellaire interactive !
			if target_pid != -1 and target_pid != my_id:
				if _adivina_first_target == -1:
					_adivina_first_target = target_pid
					GreyboxHUD.open_astrolabe_selector(_adivina_first_target)
				elif target_pid != _adivina_first_target:
					var first := _adivina_first_target
					_adivina_first_target = -1
					request_draw_role_prop.rpc_id(1, apparent_role, false)
					RoleActionsManager.request_adivina_check.rpc_id(1, first, target_pid)
				else:
					GreyboxHUD.open_astrolabe_selector(_adivina_first_target)
			else:
				GreyboxHUD.open_astrolabe_selector(_adivina_first_target)

		VeladorDirector.Role.NAHUAL:
			if phase != GameStateMachine.Phase.NIGHT:
				if _try_use_stolen_alibi_bluff():
					return
				GreyboxHUD.push_system_toast("Mains nues : fouillez les maisons ouvertes [E] pour dérober un accessoire en réserve et bluffer le Jour ! (Vous attaquez la NUIT).")
				return
			if RoleActionsManager.local_night_action_used:
				GreyboxHUD.push_system_toast("Vous avez déjà frappé cette nuit ! Rentrez vite chez vous avant l'aube !")
				return
			if Input.is_action_pressed("sprint") and target_pid == -1:
				request_draw_role_prop.rpc_id(1, apparent_role, false)
				RoleActionsManager.request_nahual_attack.rpc_id(1, my_id, global_position)
			elif target_pid != -1 and target_pid != my_id:
				request_draw_role_prop.rpc_id(1, apparent_role, false)
				RoleActionsManager.request_nahual_attack.rpc_id(1, target_pid, target_door_pos)
				GreyboxHUD.push_system_toast("Attaque lancée contre %s ! Regagnez vite votre maison avant l'aube !" % VeladorDirector.get_villager_name(target_pid))
			else:
				GreyboxHUD.push_system_toast("Approchez-vous d'un habitant ou de sa maison (à moins de 4,5 m) et cliquez pour attaquer !")

		_:
			if _try_use_stolen_alibi_bluff():
				return
			request_draw_role_prop.rpc_id(1, apparent_role, true)
			GreyboxHUD.push_system_toast("Vous présentez brièvement votre %s (rôle passif — [H] pour vos objectifs)." % VeladorDirector.role_prop_title(apparent_role as VeladorDirector.Role))

func _handle_interaction() -> void:
	if is_peeking:
		_exit_peephole()
		return

	if not interaction_raycast or not interaction_raycast.is_colliding():
		return

	var target := interaction_raycast.get_collider()
	if not target:
		return

	var prep_mgr := get_tree().get_first_node_in_group("ofrenda_prep_manager") as OfrendaPrepManager
	var peep_hit := _resolve_aimed_peephole(target, interaction_raycast.get_collision_point())
	var hit_door := _extract_door_node(target)

	if not peep_hit.is_empty() and is_alive:
		var ph_house := peep_hit["house"] as SanLutoHouse
		var lens_xf: Transform3D = ph_house.get_peephole_lens_transform()
		_set_highlighted_peephole(null)
		_enter_peephole(lens_xf)
	elif hit_door and is_alive:
		hit_door.request_toggle.rpc_id(1)
	elif target is DroppedNotebook:
		notebook_read_requested.emit(target.get_readable_text())
	elif target.is_in_group("ofrenda_world_item") and is_alive:
		if prep_mgr:
			var sid := int(target.get_meta("spawn_id", -1))
			if sid != -1:
				prep_mgr.request_interact_world_item.rpc_id(1, sid)
	elif target is FiestaTaskStation and is_alive:
		target.request_perform.rpc_id(1, str(name).to_int())
		VoiceChatSystem.emit_speech(str(name).to_int(), target.speech_line, false, {"tag": "fiesta_prep"})
	elif target.is_in_group("church_start_bell"):
		if multiplayer.is_server():
			LanLobby.launch_from_lobby()
	elif target.is_in_group("church_voice_tester"):
		LanLobby.trigger_church_voice_test(target.global_position)
	elif target.is_in_group("church_closed_door"):
		SanLutoAudio.play_door_event_3d((target as Node3D).global_position, "locked_rattle")
		GreyboxHUD.push_system_toast("Les portes de la Parroquia restent closes pendant le rassemblement — Approchez de l'Autel [E] ou [M] pour lancer.")
	elif target.is_in_group("ofrenda_candle"):
		if GameStateMachine.current_phase == GameStateMachine.Phase.DAY and carried_prep_kind != -1 and prep_mgr and is_alive:
			prep_mgr.request_deposit_on_ofrenda.rpc_id(1)
		else:
			_interact_with_ofrenda_candle(int(target.get_meta("candle_owner_id", -1)))
	elif target.is_in_group("ofrenda_altar") or target.is_in_group("billot"):
		if GameStateMachine.current_phase == GameStateMachine.Phase.DAY:
			if carried_prep_kind != -1 and prep_mgr and is_alive:
				prep_mgr.request_deposit_on_ofrenda.rpc_id(1)
			else:
				GreyboxHUD.push_system_toast("Fouillez le village et les maisons ouvertes pour ramasser une offrande [E] et la déposer ici (%d/%d avant le Jour %d) !" % [
					VeladorDirector.ofrenda_prep_delivered, VeladorDirector.ofrenda_prep_required, VeladorDirector.dia_de_muertos_day
				])
		else:
			var tm_chk := get_tree().get_first_node_in_group("trial_manager") as TrialManager
			if carried_prep_kind != -1 and prep_mgr and is_alive and (tm_chk == null or tm_chk.accused_peer_id == -1):
				prep_mgr.request_deposit_on_ofrenda.rpc_id(1)
			else:
				_rpc_request_vote_toggle.rpc_id(1)

func _interact_with_ofrenda_candle(candle_owner_id: int) -> void:
	if GameStateMachine.current_phase != GameStateMachine.Phase.TRIAL:
		return
	var tm := get_tree().get_first_node_in_group("trial_manager") as TrialManager
	if not tm:
		return
	var my_id := str(name).to_int()
	# Si personne n'est encore accusé, viser directement le cierge d'un habitant vivant permet de l'accuser !
	if tm.accused_peer_id == -1 and is_alive and candle_owner_id != -1 and candle_owner_id != my_id and VeladorDirector.is_player_alive(candle_owner_id):
		tm.request_nominate.rpc_id(1, candle_owner_id)
		VoiceChatSystem.emit_speech(
			my_id,
			"Je désigne le cierge de %s sur La Ofrenda !" % VeladorDirector.get_villager_name(candle_owner_id),
			false,
			{"tag": "nominate", "accuse_id": candle_owner_id}
		)
	else:
		_rpc_request_vote_toggle.rpc_id(1)

func _handle_sabotage() -> void:
	if interaction_raycast and interaction_raycast.is_colliding():
		var target := interaction_raycast.get_collider()
		if target is DroppedNotebook:
			target.request_destroy.rpc_id(1)
			GreyboxHUD.push_system_toast("Pages du carnet arrachées !")
			return
	# Si Profano ayant dérobé plusieurs accessoires d'alibi, [F] permet de changer d'alibi actif !
	if stolen_alibi_roles.size() > 1:
		var idx := stolen_alibi_roles.find(selected_alibi_role)
		selected_alibi_role = stolen_alibi_roles[(idx + 1) % stolen_alibi_roles.size()]
		GreyboxHUD.push_system_toast("Alibi sélectionné pour [Clic Gauche] : %s" % VeladorDirector.role_prop_title(selected_alibi_role as VeladorDirector.Role))

func get_aimed_villager_id() -> int:
	if interaction_raycast and interaction_raycast.is_colliding():
		var target := interaction_raycast.get_collider()
		if target is PlayerController and target != self:
			return str(target.name).to_int()
	return -1

func _set_reticle_focus(active: bool) -> void:
	if _aiming_interactable != active:
		_aiming_interactable = active
		interactable_focus_changed.emit(active)

func _update_interaction_prompt() -> void:
	if is_peeking:
		_set_highlighted_peephole(null)
		_set_reticle_focus(false)
		interaction_prompt_changed.emit("[E] Quitter le Judas")
		return
	if is_currently_eavesdropping():
		_set_highlighted_peephole(null)
		_set_reticle_focus(false)
		interaction_prompt_changed.emit("Écoute aux parois active...")
		return
	if not interaction_raycast or not interaction_raycast.is_colliding():
		_set_highlighted_peephole(null)
		_set_reticle_focus(false)
		interaction_prompt_changed.emit("")
		return

	var target := interaction_raycast.get_collider()
	if not target:
		_set_highlighted_peephole(null)
		_set_reticle_focus(false)
		interaction_prompt_changed.emit("")
		return

	var peep_hit := _resolve_aimed_peephole(target, interaction_raycast.get_collision_point())
	if not peep_hit.is_empty() and is_alive:
		_set_highlighted_peephole(peep_hit["house"] as SanLutoHouse)
		_set_reticle_focus(true)
		interaction_prompt_changed.emit("[E] Guetter par le Judas")
		return
	_set_highlighted_peephole(null)

	var hit_door := _extract_door_node(target)
	if hit_door:
		_set_reticle_focus(true)
		var owner_txt := ""
		if hit_door.owner_peer_id != -1:
			owner_txt = " (%s)" % VeladorDirector.get_villager_name(hit_door.owner_peer_id)
		if hit_door.is_locked:
			interaction_prompt_changed.emit("Porte verrouillée pour la nuit%s" % owner_txt)
		else:
			interaction_prompt_changed.emit("[E] %s la porte%s" % ["Fermer" if hit_door.is_open else "Ouvrir", owner_txt])
	elif target is DroppedNotebook:
		_set_reticle_focus(true)
		interaction_prompt_changed.emit("[E] Lire le carnet au sol  ·  [F] Arracher les pages")
	elif target.is_in_group("ofrenda_world_item"):
		_set_reticle_focus(true)
		var itype := int(target.get_meta("item_type", 0))
		var sub_id := int(target.get_meta("sub_id", 0))
		if itype == OfrendaPrepManager.ItemType.OFRENDA_PREP:
			var pname := OfrendaPrepManager.get_prep_item_name(sub_id)
			if carried_prep_kind == -1:
				interaction_prompt_changed.emit("[E] Ramasser : %s" % pname)
			else:
				interaction_prompt_changed.emit("%s — Déposez d'abord votre offrande sur La Ofrenda (Autel central Kiosque)" % pname)
		else:
			var r_enum := sub_id as VeladorDirector.Role
			var prop_lbl := VeladorDirector.role_prop_title(r_enum)
			if _is_profano or VeladorDirector.local_is_profano:
				interaction_prompt_changed.emit("[E] Dérober %s — Rôle absent (Alibi d'imposteur)" % prop_lbl)
			else:
				interaction_prompt_changed.emit("[E] Examiner %s — Rôle absent de la partie" % prop_lbl)
	elif target is FiestaTaskStation and is_alive:
		_set_reticle_focus(true)
		interaction_prompt_changed.emit(target.get_prompt())
	elif target is PlayerController and target != self:
		_set_reticle_focus(true)
		var tid := str(target.name).to_int()
		var tname := VeladorDirector.get_villager_name(tid)
		var state_tag := "" if target.is_alive else " — Mictlán (Monde des esprits)"
		var slap_hint := ""
		if is_alive and target.is_alive and not target.is_ragdolled() and GameStateMachine.current_phase != GameStateMachine.Phase.NIGHT:
			var now_s := Time.get_ticks_msec() / 1000.0
			if _slap_cooldown_timer > 0.0:
				slap_hint = "  ·  [X] Gifle (%ds)" % ceili(_slap_cooldown_timer)
			elif now_s < target._ragdoll_immunity_until:
				slap_hint = "  ·  [X] Protégé"
			else:
				slap_hint = "  ·  [X] Gifler"
		interaction_prompt_changed.emit("%s%s  ·  [C] Parler%s  ·  [Clic G] Action" % [tname, state_tag, slap_hint])
	elif target.is_in_group("peephole"):
		_set_reticle_focus(true)
		interaction_prompt_changed.emit("[E] Regarder par le Judas")
	elif target.is_in_group("church_start_bell"):
		_set_reticle_focus(true)
		if multiplayer.is_server():
			interaction_prompt_changed.emit("[E] Sonner la Campana (Cloche rituelle) & Lancer (%d habitants)" % LanLobby.configured_player_count)
		else:
			interaction_prompt_changed.emit("Autel de la Veillée — En attente de l'hôte")
	elif target.is_in_group("church_voice_tester"):
		_set_reticle_focus(true)
		interaction_prompt_changed.emit("[E] Écouter le Chantre (Test voix & murs)")
	elif target.is_in_group("church_closed_door"):
		_set_reticle_focus(true)
		interaction_prompt_changed.emit("Portes de la Parroquia closes — Autel de l'hôte au fond de la nef")
	elif target.is_in_group("ofrenda_candle"):
		_set_reticle_focus(true)
		var cid := int(target.get_meta("candle_owner_id", -1))
		var cname := VeladorDirector.get_villager_name(cid)
		var alive_c := VeladorDirector.is_player_alive(cid)
		if GameStateMachine.current_phase == GameStateMachine.Phase.DAY and carried_prep_kind != -1:
			interaction_prompt_changed.emit("[E] Déposer %s sur La Ofrenda (Autel central Kiosque) (%d/%d)" % [
				OfrendaPrepManager.get_prep_item_name(carried_prep_kind),
				VeladorDirector.ofrenda_prep_delivered,
				VeladorDirector.ofrenda_prep_required
			])
		elif GameStateMachine.current_phase == GameStateMachine.Phase.TRIAL:
			var tm := get_tree().get_first_node_in_group("trial_manager") as TrialManager
			if tm and tm.accused_peer_id == -1 and alive_c and cid != str(name).to_int():
				interaction_prompt_changed.emit("Cierge de %s  ·  [E] Accuser cet habitant" % cname)
			elif tm and tm.accused_peer_id != -1:
				interaction_prompt_changed.emit("[E] Poser / Retirer un Cempasúchil (Pétale de vote) devant %s" % VeladorDirector.get_villager_name(tm.accused_peer_id))
			else:
				interaction_prompt_changed.emit("Cierge de %s (%s)" % [cname, "Flamme vive" if alive_c else "Éteint · Mictlán (Monde des esprits)"])
		else:
			interaction_prompt_changed.emit("Cierge de %s (%s)" % [cname, "Flamme vive" if alive_c else "Éteint · Mictlán (Monde des esprits)"])
	elif target.is_in_group("ofrenda_altar") or target.is_in_group("billot"):
		_set_reticle_focus(true)
		if GameStateMachine.current_phase == GameStateMachine.Phase.DAY:
			if carried_prep_kind != -1:
				interaction_prompt_changed.emit("[E] Déposer %s sur La Ofrenda (Autel central Kiosque) (%d/%d)" % [
					OfrendaPrepManager.get_prep_item_name(carried_prep_kind),
					VeladorDirector.ofrenda_prep_delivered,
					VeladorDirector.ofrenda_prep_required
				])
			else:
				interaction_prompt_changed.emit("La Ofrenda (Autel central Kiosque) : %d/%d offrandes — Fouillez le village [E]" % [
					VeladorDirector.ofrenda_prep_delivered,
					VeladorDirector.ofrenda_prep_required
				])
		elif GameStateMachine.current_phase == GameStateMachine.Phase.TRIAL:
			var tm2 := get_tree().get_first_node_in_group("trial_manager") as TrialManager
			if tm2 and tm2.accused_peer_id != -1:
				interaction_prompt_changed.emit("[E] Poser / Retirer un Cempasúchil (Pétale de vote)  ·  [R] Autre accusation")
			elif carried_prep_kind != -1:
				interaction_prompt_changed.emit("[E] Déposer %s  ·  Visez un cierge [E] ou [R] pour accuser" % OfrendaPrepManager.get_prep_item_name(carried_prep_kind))
			else:
				interaction_prompt_changed.emit("La Ofrenda (Autel central Kiosque)  ·  Visez un cierge [E] ou [R] pour accuser")
		else:
			interaction_prompt_changed.emit("La Ofrenda (Autel central Kiosque)")
	else:
		_set_reticle_focus(false)
		interaction_prompt_changed.emit("")

func _enter_peephole(marker_transform: Transform3D) -> void:
	if not camera:
		return
	is_peeking = true
	SanLutoAudio.play_judas_shutter_2d(true)
	_saved_cam_transform = camera.transform
	_peep_base_global_transform = marker_transform
	_peep_yaw_offset = 0.0
	_peep_pitch_offset = 0.0
	camera.global_transform = marker_transform
	camera.fov = 108.0
	if tool_socket:
		tool_socket.visible = false
	judas_pov_toggled.emit(true)

func _exit_peephole() -> void:
	if not camera:
		return
	is_peeking = false
	SanLutoAudio.play_judas_shutter_2d(false)
	camera.transform = _saved_cam_transform
	camera.fov = 75.0
	if tool_socket:
		tool_socket.visible = true
	judas_pov_toggled.emit(false)

func _update_eavesdrop_state() -> void:
	var listening := is_currently_eavesdropping()
	for remote_voice in get_tree().get_nodes_in_group("remote_voices"):
		remote_voice.listener_is_eavesdropping = listening

func set_camera_locked(locked: bool) -> void:
	is_camera_locked = locked

@rpc("authority", "call_local", "reliable")
func set_ghost_state(dead: bool) -> void:
	var was_alive := is_alive
	is_alive = not dead
	cancel_emote()
	_refresh_held_socket_visual()
	if dead:
		set_collision_mask_value(1, false)
		_apply_mictlan_spectral_transition(true, was_alive)
		if is_in_group("local_player"):
			GreyboxHUD.push_system_toast("Votre cierge s'est éteint : votre âme rejoint le Mictlán. Il vous reste La Última Vela (1 ultime pétale de vote).")
	else:
		set_collision_mask_value(1, true)
		_apply_mictlan_spectral_transition(false, false)

func _apply_mictlan_spectral_transition(ghost: bool, animate_transition: bool) -> void:
	if _name_label:
		_name_label.outline_size = 0
		_name_label.modulate = Color(1.0, 1.0, 1.0, 0.60) if ghost else Color(1.0, 1.0, 1.0, 0.96)

	if ghost and animate_transition and is_inside_tree():
		_spawn_mictlan_soul_wisps()

	if not _avatar_root:
		return

	if not ghost:
		SanLutoMaterialLibrary.apply_kit_materials(_avatar_root, true)
		return

	if not _mictlan_shader_mat:
		var shader := Shader.new()
		shader.code = MICTLAN_SHADER_CODE
		_mictlan_shader_mat = ShaderMaterial.new()
		_mictlan_shader_mat.shader = shader

	_mictlan_shader_mat.set_shader_parameter("spirit_blend", 0.0 if animate_transition else 1.0)
	for m in _collect_meshes(_avatar_root):
		m.material_override = _mictlan_shader_mat
	if _fps_arms_rig and is_instance_valid(_fps_arms_rig):
		_fps_arms_rig.apply_mictlan_material(_mictlan_shader_mat)

	if animate_transition and is_inside_tree():
		var tw := create_tween().set_ease(Tween.EASE_IN_OUT).set_trans(Tween.TRANS_SINE)
		tw.tween_method(
			func(v: float) -> void:
				if _mictlan_shader_mat:
					_mictlan_shader_mat.set_shader_parameter("spirit_blend", v),
			0.0,
			1.0,
			1.35
		)

func _spawn_mictlan_soul_wisps() -> void:
	# Halo lumineux éphémère + flammèches turquoise/or accompagnant le passage vers le Mictlán
	var aura := OmniLight3D.new()
	aura.light_color = Color(0.38, 0.85, 1.0)
	aura.light_energy = 4.2
	aura.omni_range = 6.0
	get_tree().current_scene.add_child(aura)
	aura.global_position = global_position + Vector3(0, 1.1, 0)
	var tw_l := create_tween()
	tw_l.tween_property(aura, "light_energy", 0.0, 1.5)
	tw_l.tween_callback(aura.queue_free)

	for i in range(8):
		var mote := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.055
		sm.height = 0.11
		mote.mesh = sm
		var mmat := StandardMaterial3D.new()
		mmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mmat.albedo_color = Color(1.0, 0.68, 0.18, 0.85) if i % 2 == 0 else Color(0.42, 0.88, 1.0, 0.85)
		mote.material_override = mmat
		get_tree().current_scene.add_child(mote)
		var ang := TAU * float(i) / 8.0
		var start_p := global_position + Vector3(cos(ang) * 0.45, 0.4 + float(i) * 0.12, sin(ang) * 0.45)
		mote.global_position = start_p
		var end_p := start_p + Vector3(cos(ang + 1.2) * 0.35, 1.9, sin(ang + 1.2) * 0.35)
		var tw := create_tween().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_SINE)
		tw.tween_property(mote, "global_position", end_p, 1.35)
		tw.parallel().tween_property(mote, "scale", Vector3.ONE * 0.1, 1.35)
		tw.parallel().tween_property(mmat, "albedo_color:a", 0.0, 1.35)
		tw.tween_callback(mote.queue_free)

func _collect_meshes(n: Node) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	if n is MeshInstance3D:
		out.append(n as MeshInstance3D)
	for c in n.get_children():
		out.append_array(_collect_meshes(c))
	return out

func get_apparent_role() -> int:
	return apparent_role

@rpc("any_peer", "call_local", "reliable")
func _rpc_request_pickup_tool(pickup_path: NodePath) -> void:
	if multiplayer.has_multiplayer_peer() and not multiplayer.is_server():
		return
	var pickup := get_node_or_null(pickup_path)
	if pickup:
		pickup.queue_free()

@rpc("any_peer", "call_local", "reliable")
func _rpc_request_vote_toggle() -> void:
	if multiplayer.has_multiplayer_peer() and not multiplayer.is_server():
		return
	var trial_mgr := get_tree().get_first_node_in_group("trial_manager") as TrialManager
	if trial_mgr:
		var sender_id := multiplayer.get_remote_sender_id()
		if sender_id == 0:
			sender_id = 1
		trial_mgr.toggle_vote(sender_id)

# === CARNET 3P & SYSTÈME DE GIFLE + PROJECTION RAGDOLL + RELÈVEMENT NATUREL ===

func is_ragdolled() -> bool:
	return _ragdoll_phase != RagdollPhase.NONE

func set_notebook_open_visual(open: bool) -> void:
	if _remote_notebook_open == open:
		return
	_remote_notebook_open = open
	_refresh_held_socket_visual()
	if is_multiplayer_authority():
		_rpc_sync_notebook_open.rpc(open)

@rpc("any_peer", "call_remote", "reliable")
func _rpc_sync_notebook_open(open: bool) -> void:
	var sender := multiplayer.get_remote_sender_id()
	var owner_pid := str(name).to_int()
	if sender != 0 and sender != owner_pid and sender != 1:
		return
	_remote_notebook_open = open
	_refresh_held_socket_visual()

func _handle_slap_input() -> void:
	if not is_alive or is_ragdolled():
		return
	if GameStateMachine.match_active and GameStateMachine.current_phase == GameStateMachine.Phase.NIGHT:
		return
	if _slap_cooldown_timer > 0.0:
		var now_toast := Time.get_ticks_msec() / 1000.0
		if now_toast - _last_slap_cooldown_toast_sec >= 1.2:
			_last_slap_cooldown_toast_sec = now_toast
			GreyboxHUD.push_system_toast("Calmez votre main ! Prochaine gifle possible dans %d s." % ceili(_slap_cooldown_timer))
		return

	_slap_cooldown_timer = SLAP_COOLDOWN
	var target_pid := -1
	if interaction_raycast and interaction_raycast.is_colliding():
		var col := interaction_raycast.get_collider()
		if col is PlayerController and col != self:
			var pc := col as PlayerController
			if pc.is_alive and not pc.is_ragdolled() and global_position.distance_to(pc.global_position) <= SLAP_RANGE:
				target_pid = str(pc.name).to_int()

	if target_pid == -1:
		var best_dist := SLAP_RANGE
		var fwd := -global_transform.basis.z
		fwd.y = 0.0
		if fwd.length_squared() > 0.001:
			fwd = fwd.normalized()
		var space := get_world_3d().direct_space_state if get_world_3d() else null
		for pnode in get_tree().get_nodes_in_group("players"):
			var pc := pnode as PlayerController
			if not pc or pc == self or not pc.is_alive or pc.is_ragdolled():
				continue
			var delta_v := pc.global_position - global_position
			var d_horiz := Vector2(delta_v.x, delta_v.z).length()
			if d_horiz > best_dist or absf(delta_v.y) > 1.4:
				continue
			var dir_xz := Vector3(delta_v.x, 0.0, delta_v.z).normalized()
			if fwd.dot(dir_xz) < 0.40:
				continue
			if space:
				var q := PhysicsRayQueryParameters3D.create(global_position + Vector3(0, 1.3, 0), pc.global_position + Vector3(0, 1.3, 0), 1)
				q.collide_with_areas = false
				if not space.intersect_ray(q).is_empty():
					continue
			best_dist = d_horiz
			target_pid = str(pc.name).to_int()

	request_slap.rpc_id(1, target_pid)

@rpc("any_peer", "call_local", "reliable")
func request_slap(target_peer_id: int) -> void:
	if multiplayer.has_multiplayer_peer() and not multiplayer.is_server():
		return
	var sender := multiplayer.get_remote_sender_id()
	if sender == 0:
		sender = 1
	var owner_pid := str(name).to_int()
	if sender != 1 and sender != owner_pid:
		return
	if not is_alive or is_ragdolled():
		return
	if GameStateMachine.match_active and GameStateMachine.current_phase == GameStateMachine.Phase.NIGHT:
		return
	var now_srv_s := Time.get_ticks_msec() / 1000.0
	if (now_srv_s - _last_server_slap_sec) < (SLAP_COOLDOWN - 0.25):
		return
	_last_server_slap_sec = now_srv_s
	var tm := get_tree().get_first_node_in_group("trial_manager") as TrialManager
	if tm and tm.get("is_executing"):
		return

	var valid_target: PlayerController = null
	if target_peer_id != -1 and target_peer_id != owner_pid:
		for pnode in get_tree().get_nodes_in_group("players"):
			var cand := pnode as PlayerController
			if cand and str(cand.name).to_int() == target_peer_id:
				var now_s := Time.get_ticks_msec() / 1000.0
				if cand.is_alive and not cand.is_ragdolled() and now_s >= cand._ragdoll_immunity_until:
					if global_position.distance_to(cand.global_position) <= SLAP_RANGE + 0.45:
						var space := get_world_3d().direct_space_state if get_world_3d() else null
						var blocked := false
						if space:
							var q := PhysicsRayQueryParameters3D.create(global_position + Vector3(0, 1.3, 0), cand.global_position + Vector3(0, 1.3, 0), 1)
							q.collide_with_areas = false
							blocked = not space.intersect_ray(q).is_empty()
						if not blocked:
							valid_target = cand
				break

	_rpc_play_slap_give.rpc(valid_target != null)
	if valid_target:
		var push_xz := valid_target.global_position - global_position
		push_xz.y = 0.0
		if push_xz.length_squared() < 0.001:
			push_xz = -global_transform.basis.z
			push_xz.y = 0.0
		push_xz = push_xz.normalized()
		valid_target._rpc_receive_slap_ragdoll.rpc(owner_pid, push_xz)

@rpc("authority", "call_local", "reliable")
func _rpc_play_slap_give(hit_target: bool) -> void:
	_slap_give_timer = 0.0
	_slap_give_hit_target = hit_target
	_slap_impact_sfx_pending = true
	if _fps_arms_rig and is_instance_valid(_fps_arms_rig):
		_fps_arms_rig.trigger_slap(hit_target)
	if not is_bot and is_multiplayer_authority():
		_cam_slap_punch_rot = Vector3(deg_to_rad(1.6), deg_to_rad(2.4), deg_to_rad(-3.2))

@rpc("authority", "call_local", "reliable")
func _rpc_receive_slap_ragdoll(attacker_id: int, push_dir_xz: Vector3) -> void:
	if not is_alive:
		return
	cancel_emote()
	if is_peeking:
		_exit_peephole()
	if _role_prop_held:
		_role_prop_held = false

	_ragdoll_push_dir = Vector3(push_dir_xz.x, 0.0, push_dir_xz.z).normalized()
	if _ragdoll_push_dir.length_squared() < 0.001:
		_ragdoll_push_dir = Vector3.BACK

	var victim_fwd := -global_transform.basis.z
	victim_fwd.y = 0.0
	victim_fwd = victim_fwd.normalized() if victim_fwd.length_squared() > 0.001 else Vector3.FORWARD
	_ragdoll_fall_back = victim_fwd.dot(_ragdoll_push_dir) <= 0.15
	_ragdoll_side_sign = -1.0 if (str(name).to_int() + attacker_id) % 2 == 0 else 1.0
	_ragdoll_thud_played = false
	_ragdoll_phase = RagdollPhase.AIRBORNE_TUMBLE
	_ragdoll_timer = 0.0
	_ragdoll_immunity_until = (Time.get_ticks_msec() / 1000.0) + SLAP_VICTIM_IMMUNITY
	_sync_ragdoll_colliders()

	# Aligner légèrement la victime selon l'axe du choc sans la téléporter
	if _ragdoll_fall_back:
		rotation.y = atan2(_ragdoll_push_dir.x, _ragdoll_push_dir.z)
	else:
		rotation.y = atan2(-_ragdoll_push_dir.x, -_ragdoll_push_dir.z)

	velocity = _ragdoll_push_dir * 7.2 + Vector3(0.0, 3.35, 0.0)
	_cam_slap_punch_rot = Vector3(deg_to_rad(-12.0), deg_to_rad(14.0 * _ragdoll_side_sign), deg_to_rad(22.0 * _ragdoll_side_sign))

	if is_in_group("local_player"):
		var attacker_name := VeladorDirector.get_villager_name(attacker_id)
		GreyboxHUD.push_system_toast("%s vous a administré une gifle retentissante !" % attacker_name)
	elif is_bot and multiplayer.is_server():
		set_meta("last_slapped_by", attacker_id)

func _step_ragdoll_body_physics(delta: float) -> void:
	if _ragdoll_phase == RagdollPhase.AIRBORNE_TUMBLE:
		velocity.y -= 13.5 * delta
		var was_on_floor := is_on_floor()
		move_and_slide()
		if is_on_wall() and get_slide_collision_count() > 0:
			var wn := get_wall_normal()
			wn.y = 0.0
			if wn.length_squared() > 0.001:
				wn = wn.normalized()
				var horiz := Vector3(velocity.x, 0.0, velocity.z).bounce(wn) * 0.36
				velocity.x = horiz.x
				velocity.z = horiz.z
		if is_on_floor():
			if not was_on_floor and not _ragdoll_thud_played and _ragdoll_timer > 0.10:
				_ragdoll_thud_played = true
				SanLutoAudio.play_ragdoll_thud_3d(global_position + Vector3(0.0, 0.25, 0.0))
			velocity.x = move_toward(velocity.x, 0.0, 11.8 * delta)
			velocity.z = move_toward(velocity.z, 0.0, 11.8 * delta)
	else:
		# GROUNDED_DAZED ou STANDING_UP : reste exactement à l'endroit où le personnage est tombé
		velocity.x = 0.0
		velocity.z = 0.0
		if is_alive and not is_on_floor():
			velocity.y -= 12.0 * delta
		else:
			velocity.y = 0.0
		move_and_slide()

func _finish_ragdoll_standup() -> void:
	_ragdoll_phase = RagdollPhase.NONE
	_ragdoll_timer = 0.0
	_ragdoll_immunity_until = Time.get_ticks_msec() / 1000.0 + 1.5
	_sync_ragdoll_colliders()
	velocity = Vector3.ZERO
	if _avatar_skel and is_instance_valid(_avatar_skel):
		var hips_idx := _avatar_skel.find_bone("Hips")
		if hips_idx != -1:
			_avatar_skel.set_bone_pose_position(hips_idx, _hips_stand_pos)
	if camera and not is_bot and is_multiplayer_authority():
		camera.position.y = _cam_base_local_y
		camera.rotation.z = 0.0

func _ensure_ragdoll_body_collider() -> void:
	if _ragdoll_col_shape and is_instance_valid(_ragdoll_col_shape):
		return
	_ragdoll_col_shape = CollisionShape3D.new()
	_ragdoll_col_shape.name = "RagdollBodyCollider"
	var cap := CapsuleShape3D.new()
	cap.radius = 0.22
	cap.height = 1.44
	_ragdoll_col_shape.shape = cap
	_ragdoll_col_shape.rotation_degrees.x = 90.0
	_ragdoll_col_shape.position = Vector3(0.0, 0.24, 0.0)
	_ragdoll_col_shape.disabled = true
	add_child(_ragdoll_col_shape)

func _update_ragdoll_collider_dimensions() -> void:
	if not _ragdoll_col_shape or not is_instance_valid(_ragdoll_col_shape):
		return
	var cap := _ragdoll_col_shape.shape as CapsuleShape3D
	if cap:
		cap.radius = 0.22 * _avatar_scale_mult
		cap.height = 1.44 * _avatar_scale_mult
	_ragdoll_col_shape.position = Vector3(0.0, 0.24 * _avatar_scale_mult, 0.0)

func _sync_ragdoll_colliders() -> void:
	if _ragdoll_col_shape and is_instance_valid(_ragdoll_col_shape):
		_ragdoll_col_shape.disabled = not (_ragdoll_phase in [RagdollPhase.AIRBORNE_TUMBLE, RagdollPhase.GROUNDED_DAZED])

func _update_first_person_camera_ragdoll(delta: float) -> void:
	if not camera:
		return
	_cam_slap_punch_rot = _cam_slap_punch_rot.lerp(Vector3.ZERO, minf(1.0, delta * 9.5))

	if _ragdoll_phase == RagdollPhase.NONE:
		var target_y := _cam_base_local_y
		var target_roll := _cam_slap_punch_rot.z
		var target_e_pitch := 0.0
		var target_e_yaw := 0.0
		if _active_emote_id != -1 and is_alive:
			var e_cam := SanLutoEmoteSystem.get_first_person_camera_offset(_active_emote_id, _active_emote_timer, _active_emote_dur)
			target_y += float(e_cam["dy"])
			var erot: Vector3 = e_cam["rot"]
			target_e_pitch = erot.x
			target_e_yaw = erot.y
			target_roll += erot.z

		var next_pitch := lerpf(_cam_emote_applied_rot.x, target_e_pitch, minf(1.0, delta * 14.0))
		var next_yaw := lerpf(_cam_emote_applied_rot.y, target_e_yaw, minf(1.0, delta * 14.0))
		camera.rotation.x = clampf(camera.rotation.x + (next_pitch - _cam_emote_applied_rot.x), -HEAD_TRACK_MAX_PITCH, HEAD_TRACK_MAX_PITCH)
		rotate_y(next_yaw - _cam_emote_applied_rot.y)
		_cam_emote_applied_rot = Vector2(next_pitch, next_yaw)

		camera.position.y = lerpf(camera.position.y, target_y, minf(1.0, delta * 14.0))
		camera.rotation.z = lerpf(camera.rotation.z, target_roll, minf(1.0, delta * 16.0))
		return

	if _cam_emote_applied_rot.length_squared() > 0.00001:
		camera.rotation.x -= _cam_emote_applied_rot.x
		rotate_y(-_cam_emote_applied_rot.y)
		_cam_emote_applied_rot = Vector2.ZERO

	var target_y := _cam_base_local_y
	var target_pitch := 0.0
	var target_roll := 0.0
	match _ragdoll_phase:
		RagdollPhase.AIRBORNE_TUMBLE:
			var u := smoothstep(0.0, 1.0, clampf(_ragdoll_timer / 0.50, 0.0, 1.0))
			target_y = lerpf(_cam_base_local_y, 0.28, u)
			target_pitch = deg_to_rad(36.0 if _ragdoll_fall_back else -28.0) * u
			target_roll = deg_to_rad(18.0 * _ragdoll_side_sign) * u
		RagdollPhase.GROUNDED_DAZED:
			target_y = 0.28
			target_pitch = deg_to_rad(36.0 if _ragdoll_fall_back else -28.0)
			target_roll = deg_to_rad(16.0 * _ragdoll_side_sign)
		RagdollPhase.STANDING_UP:
			var s := clampf(_ragdoll_timer / RAGDOLL_STANDUP_DURATION, 0.0, 1.0)
			if s < 0.45:
				var k := smoothstep(0.0, 1.0, s / 0.45)
				target_y = lerpf(0.28, 0.72, k)
				target_pitch = lerpf(deg_to_rad(36.0 if _ragdoll_fall_back else -28.0), deg_to_rad(-20.0), k)
				target_roll = lerpf(deg_to_rad(16.0 * _ragdoll_side_sign), deg_to_rad(-6.0 * _ragdoll_side_sign), k)
			else:
				var k := smoothstep(0.0, 1.0, (s - 0.45) / 0.55)
				target_y = lerpf(0.72, _cam_base_local_y, k)
				target_pitch = lerpf(deg_to_rad(-20.0), 0.0, k)
				target_roll = lerpf(deg_to_rad(-6.0 * _ragdoll_side_sign), 0.0, k)

	camera.position.y = lerpf(camera.position.y, target_y, minf(1.0, delta * 14.0))
	camera.rotation.x = lerpf(camera.rotation.x, target_pitch + _cam_slap_punch_rot.x, minf(1.0, delta * 10.0))
	camera.rotation.z = lerpf(camera.rotation.z, target_roll + _cam_slap_punch_rot.z, minf(1.0, delta * 12.0))

func _on_avatar_mixer_applied() -> void:
	if not _avatar_skel or not is_instance_valid(_avatar_skel):
		return

	if _ragdoll_phase != RagdollPhase.NONE:
		_apply_ragdoll_skeleton_pose()
		return

	if _active_emote_id != -1 and is_alive:
		SanLutoEmoteSystem.apply_third_person_emote_pose(_avatar_skel, _active_emote_id, _active_emote_timer, _active_emote_dur, _hips_stand_pos, _avatar_scale_mult)
		_enforce_skeleton_ground_clearance()
		return

	var hold_style := CharacterArmsRig.resolve_hold_style(_active_role_prop_id, carried_prep_kind, _remote_notebook_open)
	if _arm_hold_blend > 0.01 or _slap_give_timer >= 0.0:
		CharacterArmsRig.apply_third_person_arm_poses(_avatar_skel, hold_style, _slap_give_timer, _arm_hold_blend, _avatar_two_hand_socket)
		_avatar_skel.force_update_all_bone_transforms()
		var r_h := _avatar_skel.find_bone("RightHand")
		var l_h := _avatar_skel.find_bone("LeftHand")
		if hold_style in [CharacterArmsRig.HoldStyle.TWO_HAND_OFFERING, CharacterArmsRig.HoldStyle.TWO_HAND_PROP, CharacterArmsRig.HoldStyle.NOTEBOOK]:
			if r_h != -1 and l_h != -1 and _avatar_two_hand_socket and is_instance_valid(_avatar_two_hand_socket):
				var p_r := _avatar_skel.get_bone_global_pose(r_h).origin
				var p_l := _avatar_skel.get_bone_global_pose(l_h).origin
				_avatar_two_hand_socket.position = (p_r + p_l) * 0.5 + Vector3(0.0, 0.055 * _avatar_scale_mult, 0.115 * _avatar_scale_mult)
		elif r_h != -1 and _avatar_hand_socket and is_instance_valid(_avatar_hand_socket):
			var skel_basis := _avatar_skel.global_transform.basis
			var palm_world := _avatar_skel.to_global(_avatar_skel.get_bone_global_pose(r_h).origin + Vector3(0.0, 0.03 * _avatar_scale_mult, 0.06 * _avatar_scale_mult))
			_avatar_hand_socket.global_transform = Transform3D(skel_basis.rotated(Vector3.UP, PI), palm_world)

	_apply_third_person_head_tracking()

func _update_body_and_head_tracking(delta: float, is_authoritative_actor: bool, horiz_speed: float) -> void:
	if _last_pos_for_teleport.distance_squared_to(global_position) > 6.25:
		_body_yaw = rotation.y
		_body_turn_rate = 0.0
	_last_pos_for_teleport = global_position

	var prev_body_yaw := _body_yaw
	var look_yaw := rotation.y
	var raw_pitch := 0.0
	if is_authoritative_actor:
		if not is_bot and camera:
			raw_pitch = clampf(camera.rotation.x, -HEAD_TRACK_MAX_PITCH, HEAD_TRACK_MAX_PITCH)
		else:
			raw_pitch = clampf(sync_net_pitch, -HEAD_TRACK_MAX_PITCH, HEAD_TRACK_MAX_PITCH)
	else:
		raw_pitch = clampf(sync_net_pitch, -HEAD_TRACK_MAX_PITCH, HEAD_TRACK_MAX_PITCH)

	if is_ragdolled() or _active_emote_id != -1 or not is_alive:
		_body_yaw = look_yaw
		_head_look_yaw_offset = 0.0
		_head_look_pitch = 0.0
		_body_turn_rate = 0.0
	elif is_authoritative_actor:
		var yaw_diff := wrapf(look_yaw - _body_yaw, -PI, PI)
		if horiz_speed > 0.25:
			_body_yaw = lerp_angle(_body_yaw, look_yaw, minf(1.0, delta * 10.0))
			yaw_diff = wrapf(look_yaw - _body_yaw, -PI, PI)
		if yaw_diff > HEAD_TRACK_MAX_YAW:
			_body_yaw = wrapf(look_yaw - HEAD_TRACK_MAX_YAW, -PI, PI)
			yaw_diff = HEAD_TRACK_MAX_YAW
		elif yaw_diff < -HEAD_TRACK_MAX_YAW:
			_body_yaw = wrapf(look_yaw + HEAD_TRACK_MAX_YAW, -PI, PI)
			yaw_diff = -HEAD_TRACK_MAX_YAW
		_head_look_yaw_offset = clampf(yaw_diff, -HEAD_TRACK_MAX_YAW, HEAD_TRACK_MAX_YAW)
		_head_look_pitch = raw_pitch
		var step_yaw := absf(wrapf(_body_yaw - prev_body_yaw, -PI, PI))
		var inst_rate := step_yaw / maxf(delta, 0.001)
		_body_turn_rate = lerpf(_body_turn_rate, inst_rate, minf(1.0, delta * 14.0))
	else:
		_body_yaw = lerp_angle(_body_yaw, sync_net_body_yaw, minf(1.0, delta * 16.0))
		var remote_diff := clampf(wrapf(look_yaw - _body_yaw, -PI, PI), -HEAD_TRACK_MAX_YAW, HEAD_TRACK_MAX_YAW)
		_head_look_yaw_offset = lerpf(_head_look_yaw_offset, remote_diff, minf(1.0, delta * 16.0))
		_head_look_pitch = lerpf(_head_look_pitch, raw_pitch, minf(1.0, delta * 16.0))
		var step_yaw_r := absf(wrapf(_body_yaw - prev_body_yaw, -PI, PI))
		_body_turn_rate = lerpf(_body_turn_rate, step_yaw_r / maxf(delta, 0.001), minf(1.0, delta * 14.0))

	if _avatar_root and is_instance_valid(_avatar_root):
		_avatar_root.rotation.y = PI + wrapf(_body_yaw - rotation.y, -PI, PI)

func _apply_third_person_head_tracking() -> void:
	if not _avatar_skel or not is_instance_valid(_avatar_skel) or not is_alive:
		return
	if absf(_head_look_yaw_offset) < 0.001 and absf(_head_look_pitch) < 0.001:
		return
	var neck_idx := _avatar_skel.find_bone("Neck")
	var head_idx := _avatar_skel.find_bone("Head")
	if neck_idx != -1:
		_rotate_bone_in_model_space(neck_idx, _head_look_yaw_offset * 0.30, _head_look_pitch * 0.30)
		if head_idx != -1:
			_rotate_bone_in_model_space(head_idx, _head_look_yaw_offset * 0.70, _head_look_pitch * 0.70)
	elif head_idx != -1:
		_rotate_bone_in_model_space(head_idx, _head_look_yaw_offset, _head_look_pitch)
	_avatar_skel.force_update_all_bone_transforms()

func _rotate_bone_in_model_space(bone_idx: int, yaw_rad: float, pitch_rad: float) -> void:
	var g_rest := _avatar_skel.get_bone_global_rest(bone_idx).basis.orthonormalized()
	var model_rot := Basis(Vector3.UP, yaw_rad) * Basis(Vector3.RIGHT, -pitch_rad)
	var delta_local := g_rest.inverse() * model_rot * g_rest
	var cur_q := _avatar_skel.get_bone_pose_rotation(bone_idx)
	_avatar_skel.set_bone_pose_rotation(bone_idx, cur_q * delta_local.get_rotation_quaternion())

func _apply_ragdoll_skeleton_pose() -> void:
	var hips_idx := _avatar_skel.find_bone("Hips")
	if hips_idx == -1:
		return

	var s_sign := _ragdoll_side_sign
	var floor_hips_y := 0.155 * _avatar_scale_mult
	var hips_pitch := deg_to_rad(-80.0 if _ragdoll_fall_back else 80.0)

	var hips_y := floor_hips_y
	var hips_rot := Vector3.ZERO
	var spine_rot := Vector3.ZERO
	var head_rot := Vector3.ZERO
	var l_arm_rot := Vector3.ZERO
	var r_arm_rot := Vector3.ZERO
	var l_fore_rot := Vector3.ZERO
	var r_fore_rot := Vector3.ZERO
	var l_uleg_rot := Vector3.ZERO
	var r_uleg_rot := Vector3.ZERO
	var l_leg_rot := Vector3.ZERO
	var r_leg_rot := Vector3.ZERO

	match _ragdoll_phase:
		RagdollPhase.AIRBORNE_TUMBLE:
			var t := clampf(_ragdoll_timer / 0.52, 0.0, 1.0)
			var u := smoothstep(0.0, 1.0, t)
			var flail := sin(_ragdoll_timer * 15.0) * (1.0 - u * 0.75)
			hips_y = lerpf(_hips_stand_pos.y, floor_hips_y, u * u)
			hips_rot = Vector3(hips_pitch * u, deg_to_rad(12.0 * s_sign * u), deg_to_rad(10.0 * s_sign * u))
			spine_rot = Vector3(deg_to_rad(-14.0 if _ragdoll_fall_back else 16.0) * u, deg_to_rad(10.0 * s_sign * flail), 0.0)
			head_rot = Vector3(deg_to_rad(22.0 * (1.0 - u)), deg_to_rad(-30.0 * s_sign * (1.0 - u * 0.6)), deg_to_rad(18.0 * s_sign))
			l_arm_rot = Vector3(deg_to_rad(-28.0 + 34.0 * flail), deg_to_rad(-22.0), deg_to_rad(-24.0 * u - 18.0))
			r_arm_rot = Vector3(deg_to_rad(-22.0 - 34.0 * flail), deg_to_rad(24.0), deg_to_rad(26.0 * u + 16.0))
			l_fore_rot = Vector3(0.0, deg_to_rad(-36.0), deg_to_rad(-10.0))
			r_fore_rot = Vector3(0.0, deg_to_rad(42.0), deg_to_rad(10.0))
			if _ragdoll_fall_back:
				l_uleg_rot = Vector3(deg_to_rad(-26.0 * u + 14.0 * flail), 0.0, deg_to_rad(12.0 * u))
				r_uleg_rot = Vector3(deg_to_rad(-20.0 * u - 12.0 * flail), 0.0, deg_to_rad(-14.0 * u))
				l_leg_rot = Vector3(deg_to_rad(16.0 * u), 0.0, 0.0)
				r_leg_rot = Vector3(deg_to_rad(12.0 * u), 0.0, 0.0)
			else:
				l_uleg_rot = Vector3(deg_to_rad(6.0 * u), 0.0, deg_to_rad(12.0 * u))
				r_uleg_rot = Vector3(deg_to_rad(4.0 * u), 0.0, deg_to_rad(-12.0 * u))
				l_leg_rot = Vector3(deg_to_rad(22.0 * u), 0.0, 0.0)
				r_leg_rot = Vector3(deg_to_rad(14.0 * u), 0.0, 0.0)

		RagdollPhase.GROUNDED_DAZED:
			var twitch := sin(_ragdoll_timer * 7.5) * 0.04
			hips_y = floor_hips_y
			hips_rot = Vector3(hips_pitch, deg_to_rad(12.0 * s_sign), deg_to_rad(10.0 * s_sign))
			spine_rot = Vector3(deg_to_rad(-10.0 if _ragdoll_fall_back else 12.0), 0.0, 0.0)
			head_rot = Vector3(deg_to_rad(8.0), deg_to_rad(-16.0 * s_sign), deg_to_rad(12.0 * s_sign))
			l_arm_rot = Vector3(deg_to_rad(-24.0), deg_to_rad(-18.0), deg_to_rad(-24.0 + twitch * 40.0))
			r_arm_rot = Vector3(deg_to_rad(-18.0), deg_to_rad(22.0), deg_to_rad(28.0))
			l_fore_rot = Vector3(0.0, deg_to_rad(-34.0), 0.0)
			r_fore_rot = Vector3(0.0, deg_to_rad(40.0), 0.0)
			if _ragdoll_fall_back:
				l_uleg_rot = Vector3(deg_to_rad(-26.0), 0.0, deg_to_rad(12.0))
				r_uleg_rot = Vector3(deg_to_rad(-20.0), 0.0, deg_to_rad(-14.0))
				l_leg_rot = Vector3(deg_to_rad(16.0), 0.0, 0.0)
				r_leg_rot = Vector3(deg_to_rad(12.0), 0.0, 0.0)
			else:
				l_uleg_rot = Vector3(deg_to_rad(6.0), 0.0, deg_to_rad(12.0))
				r_uleg_rot = Vector3(deg_to_rad(4.0), 0.0, deg_to_rad(-12.0))
				l_leg_rot = Vector3(deg_to_rad(22.0), 0.0, 0.0)
				r_leg_rot = Vector3(deg_to_rad(14.0), 0.0, 0.0)

		RagdollPhase.STANDING_UP:
			var s := clampf(_ragdoll_timer / RAGDOLL_STANDUP_DURATION, 0.0, 1.0)
			if s < 0.36:
				# Étape 1 : Redressement assis jambes allongées devant sur le sol (pieds au-dessus du sol !)
				var u := smoothstep(0.0, 1.0, s / 0.36)
				hips_y = lerpf(floor_hips_y, 0.22 * _avatar_scale_mult, u)
				hips_rot = Vector3(lerpf(hips_pitch, deg_to_rad(-12.0), u), lerpf(deg_to_rad(12.0 * s_sign), deg_to_rad(14.0 * s_sign), u), lerpf(deg_to_rad(10.0 * s_sign), 0.0, u))
				spine_rot = Vector3(deg_to_rad(lerpf(-10.0, 22.0, u)), 0.0, 0.0)
				head_rot = Vector3(deg_to_rad(lerpf(8.0, -14.0, u)), deg_to_rad(lerpf(-16.0 * s_sign, 0.0, u)), 0.0)
				l_arm_rot = Vector3(deg_to_rad(-20.0), deg_to_rad(lerpf(-18.0, -46.0, u)), deg_to_rad(lerpf(-24.0, -32.0, u)))
				r_arm_rot = Vector3(deg_to_rad(-20.0), deg_to_rad(lerpf(22.0, 46.0, u)), deg_to_rad(lerpf(28.0, 32.0, u)))
				l_fore_rot = Vector3(0.0, deg_to_rad(lerpf(-34.0, -44.0, u)), 0.0)
				r_fore_rot = Vector3(0.0, deg_to_rad(lerpf(40.0, 44.0, u)), 0.0)
				l_uleg_rot = Vector3(deg_to_rad(lerpf(-26.0, -78.0, u)), 0.0, deg_to_rad(lerpf(12.0, 6.0, u)))
				r_uleg_rot = Vector3(deg_to_rad(lerpf(-20.0, -74.0, u)), 0.0, deg_to_rad(lerpf(-14.0, -6.0, u)))
				l_leg_rot = Vector3(deg_to_rad(lerpf(16.0, 14.0, u)), 0.0, 0.0)
				r_leg_rot = Vector3(deg_to_rad(lerpf(12.0, 18.0, u)), 0.0, 0.0)
			elif s < 0.74:
				# Étape 2 : Appui pieds ramenés & poussée du bassin vers la position debout
				var u := smoothstep(0.0, 1.0, (s - 0.36) / 0.38)
				hips_y = lerpf(0.22 * _avatar_scale_mult, 0.70 * _avatar_scale_mult, u)
				hips_rot = Vector3(lerpf(deg_to_rad(-12.0), deg_to_rad(18.0), u), lerpf(deg_to_rad(14.0 * s_sign), 0.0, u), 0.0)
				spine_rot = Vector3(deg_to_rad(lerpf(22.0, 12.0, u)), 0.0, 0.0)
				head_rot = Vector3(deg_to_rad(lerpf(-14.0, -4.0, u)), 0.0, 0.0)
				l_arm_rot = Vector3(0.0, deg_to_rad(lerpf(-46.0, -14.0, u)), deg_to_rad(lerpf(-32.0, -60.0, u)))
				r_arm_rot = Vector3(0.0, deg_to_rad(lerpf(46.0, 14.0, u)), deg_to_rad(lerpf(32.0, 60.0, u)))
				l_fore_rot = Vector3(0.0, deg_to_rad(lerpf(-44.0, -28.0, u)), 0.0)
				r_fore_rot = Vector3(0.0, deg_to_rad(lerpf(44.0, 32.0, u)), 0.0)
				l_uleg_rot = Vector3(deg_to_rad(lerpf(-78.0, -38.0, u)), 0.0, 0.0)
				r_uleg_rot = Vector3(deg_to_rad(lerpf(-74.0, -32.0, u)), 0.0, 0.0)
				l_leg_rot = Vector3(deg_to_rad(lerpf(14.0, 52.0, u)), 0.0, 0.0)
				r_leg_rot = Vector3(deg_to_rad(lerpf(18.0, 44.0, u)), 0.0, 0.0)
			else:
				# Étape 3 : Extension finale vers Idle + garde au sol stricte
				var u := smoothstep(0.0, 1.0, (s - 0.74) / 0.26)
				var shake := sin(u * PI * 3.0) * (1.0 - u)
				hips_y = lerpf(0.70 * _avatar_scale_mult, _hips_stand_pos.y, u)
				hips_rot = Vector3(lerpf(deg_to_rad(18.0), 0.0, u), 0.0, 0.0)
				spine_rot = Vector3(lerpf(deg_to_rad(12.0), 0.0, u), 0.0, 0.0)
				head_rot = Vector3(0.0, deg_to_rad(18.0 * shake), 0.0)
				var blend_idle := 1.0 - u
				_avatar_skel.set_bone_pose_position(hips_idx, Vector3(_hips_stand_pos.x, hips_y, _hips_stand_pos.z))
				_slerp_ragdoll_bone(hips_idx, Quaternion.from_euler(hips_rot), blend_idle)
				_slerp_ragdoll_bone(_avatar_skel.find_bone("Spine"), Quaternion.from_euler(spine_rot), blend_idle)
				_slerp_ragdoll_bone(_avatar_skel.find_bone("Head"), Quaternion.from_euler(head_rot), 0.9)
				_slerp_ragdoll_bone(_avatar_skel.find_bone("LeftUpLeg"), Quaternion.from_euler(Vector3(deg_to_rad(-38.0), 0.0, 0.0)), blend_idle)
				_slerp_ragdoll_bone(_avatar_skel.find_bone("RightUpLeg"), Quaternion.from_euler(Vector3(deg_to_rad(-32.0), 0.0, 0.0)), blend_idle)
				_slerp_ragdoll_bone(_avatar_skel.find_bone("LeftLeg"), Quaternion.from_euler(Vector3(deg_to_rad(52.0), 0.0, 0.0)), blend_idle)
				_slerp_ragdoll_bone(_avatar_skel.find_bone("RightLeg"), Quaternion.from_euler(Vector3(deg_to_rad(44.0), 0.0, 0.0)), blend_idle)
				_enforce_skeleton_ground_clearance()
				return

	_avatar_skel.set_bone_pose_position(hips_idx, Vector3(_hips_stand_pos.x, hips_y, _hips_stand_pos.z))
	_avatar_skel.set_bone_pose_rotation(hips_idx, Quaternion.from_euler(hips_rot))
	_set_bone_euler("Spine", spine_rot)
	_set_bone_euler("Head", head_rot)
	_set_bone_euler("LeftArm", l_arm_rot)
	_set_bone_euler("RightArm", r_arm_rot)
	_set_bone_euler("LeftForeArm", l_fore_rot)
	_set_bone_euler("RightForeArm", r_fore_rot)
	_set_bone_euler("LeftUpLeg", l_uleg_rot)
	_set_bone_euler("RightUpLeg", r_uleg_rot)
	_set_bone_euler("LeftLeg", l_leg_rot)
	_set_bone_euler("RightLeg", r_leg_rot)
	_enforce_skeleton_ground_clearance()

func _enforce_skeleton_ground_clearance() -> void:
	if not _avatar_skel or not is_instance_valid(_avatar_skel) or not is_inside_tree():
		return
	var hips_idx := _avatar_skel.find_bone("Hips")
	if hips_idx == -1:
		return

	_avatar_skel.force_update_all_bone_transforms()
	var space := get_world_3d().direct_space_state if get_world_3d() else null
	var checks := [
		["LeftFoot", 0.092], ["LeftToeBase", 0.076],
		["RightFoot", 0.092], ["RightToeBase", 0.076],
		["LeftLeg", 0.068], ["RightLeg", 0.068],
		["Hips", 0.125], ["Spine2", 0.115], ["Head", 0.125],
		["LeftHand", 0.045], ["RightHand", 0.045]
	]
	var max_pen := 0.0
	for chk in checks:
		var bi := _avatar_skel.find_bone(str(chk[0]))
		if bi == -1:
			continue
		var bw := _avatar_skel.to_global(_avatar_skel.get_bone_global_pose(bi).origin)
		var ground_y := maxf(global_position.y, SanLutoTerrainRelief.sample_height(bw.x, bw.z))
		if space:
			var q := PhysicsRayQueryParameters3D.create(Vector3(bw.x, global_position.y + 1.1, bw.z), Vector3(bw.x, global_position.y - 0.8, bw.z), 1)
			q.collide_with_areas = false
			q.exclude = [get_rid()]
			var hit := space.intersect_ray(q)
			if not hit.is_empty():
				ground_y = (hit["position"] as Vector3).y
		var margin := float(chk[1]) * _avatar_scale_mult
		var pen := (ground_y + margin) - bw.y
		if pen > max_pen:
			max_pen = pen

	if max_pen > 0.0005:
		var cur_hips := _avatar_skel.get_bone_pose_position(hips_idx)
		var local_lift := _avatar_skel.global_transform.basis.inverse() * Vector3(0.0, max_pen, 0.0)
		_avatar_skel.set_bone_pose_position(hips_idx, cur_hips + local_lift)
		_avatar_skel.force_update_all_bone_transforms()

func _set_bone_euler(bname: String, euler: Vector3) -> void:
	var bi := _avatar_skel.find_bone(bname)
	if bi != -1:
		_avatar_skel.set_bone_pose_rotation(bi, Quaternion.from_euler(euler))

func _slerp_ragdoll_bone(bi: int, target_q: Quaternion, w: float) -> void:
	if bi != -1:
		var cur_q := _avatar_skel.get_bone_pose_rotation(bi)
		_avatar_skel.set_bone_pose_rotation(bi, cur_q.slerp(target_q, clampf(w, 0.0, 1.0)))

# === ÉMOTES SUBVERSIVES & RIDICULES (1P/3P SYNCHRONISÉES LAN) ===

func request_play_emote_local(emote_id: int) -> void:
	if not is_alive or is_ragdolled() or is_peeking or is_camera_locked:
		return
	if GameStateMachine.match_active and GameStateMachine.current_phase == GameStateMachine.Phase.NIGHT:
		GreyboxHUD.push_system_toast("Chut ! Les émotes bruyantes sont réservées au Salon, au Jour et au Procès.")
		return
	request_play_emote.rpc_id(1, emote_id)

@rpc("any_peer", "call_local", "reliable")
func request_play_emote(emote_id: int) -> void:
	if multiplayer.has_multiplayer_peer() and not multiplayer.is_server():
		return
	var sender := multiplayer.get_remote_sender_id()
	if sender == 0:
		sender = 1
	var owner_pid := str(name).to_int()
	if sender != 1 and sender != owner_pid:
		return
	if not is_alive or is_ragdolled():
		return
	if GameStateMachine.match_active and GameStateMachine.current_phase == GameStateMachine.Phase.NIGHT:
		return
	_rpc_broadcast_emote.rpc(emote_id)

@rpc("authority", "call_local", "reliable")
func _rpc_broadcast_emote(emote_id: int) -> void:
	if emote_id < 0 or emote_id >= SanLutoEmoteSystem.EMOTES.size():
		return
	_active_emote_id = emote_id
	_active_emote_timer = 0.0
	_active_emote_dur = SanLutoEmoteSystem.get_emote_duration(emote_id)
	_emote_sfx_fired = false
	_emote_spit_fired = false

func cancel_emote() -> void:
	if _active_emote_id == -1:
		return
	_finish_emote_local()
	if not is_bot and is_multiplayer_authority():
		_rpc_cancel_emote.rpc()

@rpc("any_peer", "call_remote", "reliable")
func _rpc_cancel_emote() -> void:
	var sender := multiplayer.get_remote_sender_id()
	var owner_pid := str(name).to_int()
	if sender != 0 and sender != owner_pid and sender != 1:
		return
	_finish_emote_local()

func _finish_emote_local() -> void:
	_active_emote_id = -1
	_active_emote_timer = 0.0
	_active_emote_dur = 0.0
	_emote_sfx_fired = false
	_emote_spit_fired = false
	if _emote_3p_finger_l and is_instance_valid(_emote_3p_finger_l):
		_emote_3p_finger_l.visible = false
	if _emote_3p_finger_r and is_instance_valid(_emote_3p_finger_r):
		_emote_3p_finger_r.visible = false
	if _avatar_skel and is_instance_valid(_avatar_skel):
		var hips_idx := _avatar_skel.find_bone("Hips")
		if hips_idx != -1:
			_avatar_skel.set_bone_pose_position(hips_idx, _hips_stand_pos)

func _build_3p_emote_fingers(model_path: String) -> void:
	if not _avatar_skel:
		return
	var style := CharacterArmsRig.get_style_for_model(model_path)
	var fmat := StandardMaterial3D.new()
	fmat.albedo_color = style["hand"] as Color
	fmat.roughness = 0.72

	for side_cfg in [["LeftHand", true], ["RightHand", false]]:
		var bname := str(side_cfg[0])
		if _avatar_skel.find_bone(bname) == -1:
			continue
		var batt := BoneAttachment3D.new()
		batt.name = bname + "_EmoteFingerAttach"
		batt.bone_name = bname
		_avatar_skel.add_child(batt)
		var mi := MeshInstance3D.new()
		var bx := BoxMesh.new()
		bx.size = Vector3(0.024, 0.105, 0.024) * _avatar_scale_mult
		mi.mesh = bx
		mi.position = Vector3(-0.025 if not bool(side_cfg[1]) else 0.025, 0.055, 0.02) * _avatar_scale_mult
		mi.material_override = fmat
		mi.visible = false
		batt.add_child(mi)
		if bool(side_cfg[1]):
			_emote_3p_finger_l = mi
		else:
			_emote_3p_finger_r = mi

func _spawn_spit_droplet_vfx() -> void:
	if not is_inside_tree() or not get_tree().current_scene:
		return
	var drop := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.032
	sm.height = 0.064
	drop.mesh = sm
	var dmat := StandardMaterial3D.new()
	dmat.albedo_color = Color(0.88, 0.96, 0.98)
	dmat.roughness = 0.2
	drop.material_override = dmat
	get_tree().current_scene.add_child(drop)
	var fwd_dir := (-global_transform.basis.z + global_transform.basis.x * 0.32).normalized()
	var start_p := global_position + Vector3(0.0, 1.48 * _avatar_scale_mult, 0.0) + fwd_dir * 0.25
	var end_p := global_position + Vector3(fwd_dir.x * 1.45, 0.04, fwd_dir.z * 1.45)
	drop.global_position = start_p
	var tw := create_tween().set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tw.tween_property(drop, "global_position", end_p, 0.34)
	tw.parallel().tween_property(drop, "scale", Vector3.ONE * 0.25, 0.34)
	tw.tween_callback(drop.queue_free)
