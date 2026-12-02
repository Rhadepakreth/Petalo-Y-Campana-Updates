class_name XoloVillageDog
extends Node3D

# Chien Xoloitzcuintli vivant du village de San Luto :
# - Patrouille paisiblement sur le Zócalo, Los Portales, les avenues et les abords du Mercado.
# - Alterne marche (Walk), petit trot joyeux (Run), reniflage curieux du sol (Idle + tête baissée)
#   et accueil amical des joueurs proches (queue qui bat, oreilles dressées, tête penchée).

enum DogState { WALK, TROT, SNIFF, GREET }

const DAY_WAYPOINTS := [
	Vector3(-6.4, 0.0, -6.2),
	Vector3(-8.4, 0.0,  2.2),
	Vector3(-5.8, 0.0,  7.4),
	Vector3( 5.8, 0.0,  7.4),
	Vector3( 7.6, 0.0, -2.5),
	Vector3( 1.2, 0.0, -14.5),
	Vector3(-14.8, 0.0, -4.5),
	Vector3(-15.5, 0.0,  4.8),
	Vector3( 14.5, 0.0,  0.8),
	Vector3(-1.4, 0.0,  15.5)
]

const NIGHT_WAYPOINTS := [
	Vector3(-6.4, 0.0, -6.2),
	Vector3(-12.2, 0.0, -2.0),
	Vector3(-7.6, 0.0,  6.2),
	Vector3( 6.8, 0.0,  6.2),
	Vector3( 6.8, 0.0, -5.8)
]

var _visual_pivot: Node3D
var _anim_player: AnimationPlayer
var _skeleton: Skeleton3D
var _current_anim: String = ""

var _state: DogState = DogState.WALK
var _state_timer: float = 0.0
var _target_point: Vector3 = Vector3(-6.4, 0.0, -6.2)
var _rng := RandomNumberGenerator.new()
var _time_acc: float = 0.0
var _greet_cooldown: float = 0.0

var _idx_neck: int = -1
var _idx_head: int = -1
var _idx_tail: int = -1
var _idx_tail_tip: int = -1
var _idx_ear_l: int = -1
var _idx_ear_r: int = -1

var _tail_wag_speed: float = 5.5
var _tail_wag_amp: float = 0.28
var _head_pitch_target: float = 0.0
var _head_roll_target: float = 0.0
var _ear_perk_target: float = 0.0
var _head_pitch: float = 0.0
var _head_roll: float = 0.0
var _ear_perk: float = 0.0

func _ready() -> void:
	name = "VillageXoloDog"
	add_to_group("village_dog")
	_rng.seed = 18840915

	var ps := load("res://assets/kit-dia-de-muertos/xoloitzcuintli.glb") as PackedScene
	if not ps:
		return

	_visual_pivot = Node3D.new()
	# Dans xoloitzcuintli.glb, Head est à +Z et Tail à -Z : rotation 180° aligne le museau sur -Z (avant Godot)
	_visual_pivot.rotation_degrees.y = 180.0
	add_child(_visual_pivot)

	var inst := ps.instantiate() as Node3D
	_visual_pivot.add_child(inst)
	SanLutoMaterialLibrary.apply_kit_materials(inst, true)

	_skeleton = inst.find_child("Skeleton3D", true, false) as Skeleton3D
	if _skeleton:
		_idx_neck = _skeleton.find_bone("Neck")
		_idx_head = _skeleton.find_bone("Head")
		_idx_tail = _skeleton.find_bone("Tail")
		_idx_tail_tip = _skeleton.find_bone("TailTip")
		_idx_ear_l = _skeleton.find_bone("LeftEar")
		_idx_ear_r = _skeleton.find_bone("RightEar")

	_anim_player = inst.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if _anim_player:
		for aname in ["Idle", "Walk", "Run"]:
			if _anim_player.has_animation(aname):
				var anim := _anim_player.get_animation(aname)
				if anim:
					anim.loop_mode = Animation.LOOP_LINEAR
		_anim_player.mixer_applied.connect(_apply_procedural_bones)

	_pick_next_waypoint()
	_enter_state(DogState.WALK)

func _physics_process(delta: float) -> void:
	_time_acc += delta
	_state_timer -= delta
	_greet_cooldown = maxf(0.0, _greet_cooldown - delta)

	_head_pitch = lerpf(_head_pitch, _head_pitch_target, clampf(delta * 5.5, 0.0, 1.0))
	_head_roll = lerpf(_head_roll, _head_roll_target, clampf(delta * 4.5, 0.0, 1.0))
	_ear_perk = lerpf(_ear_perk, _ear_perk_target, clampf(delta * 6.0, 0.0, 1.0))

	var nearby_player := _find_nearby_player(3.1)
	if nearby_player and _state != DogState.GREET and _greet_cooldown <= 0.0:
		_enter_state(DogState.GREET)

	match _state:
		DogState.WALK, DogState.TROT:
			var speed := 2.45 if _state == DogState.TROT else 1.28
			var to_target := _target_point - global_position
			to_target.y = 0.0
			var dist := to_target.length()
			if dist < 0.45 or _state_timer <= 0.0:
				_enter_state(DogState.SNIFF)
				return

			var move_dir := to_target / dist
			# Évitement fluide du Kiosco central (rayon 6.0m) et de la fontaine (8.5, -8.0)
			var xz := Vector2(global_position.x, global_position.z)
			if xz.length() < 6.2 and xz.length() > 0.01:
				var out_k := Vector2(move_dir.x, move_dir.z) + xz.normalized() * 1.4
				move_dir = Vector3(out_k.x, 0.0, out_k.y).normalized()
			var f_off := xz - Vector2(8.5, -8.0)
			if f_off.length() < 2.2 and f_off.length() > 0.01:
				var out_f := Vector2(move_dir.x, move_dir.z) + f_off.normalized() * 1.4
				move_dir = Vector3(out_f.x, 0.0, out_f.y).normalized()

			var target_yaw := atan2(-move_dir.x, -move_dir.z)
			rotation.y = lerp_angle(rotation.y, target_yaw, clampf(delta * 6.5, 0.0, 1.0))
			global_position += move_dir * speed * delta
			global_position.y = _sample_ground_y(global_position.x, global_position.z)

		DogState.SNIFF:
			global_position.y = _sample_ground_y(global_position.x, global_position.z)
			if _state_timer <= 0.0:
				_pick_next_waypoint()
				_enter_state(DogState.TROT if _rng.randf() < 0.28 else DogState.WALK)

		DogState.GREET:
			global_position.y = _sample_ground_y(global_position.x, global_position.z)
			if nearby_player:
				var look_v := nearby_player.global_position - global_position
				look_v.y = 0.0
				if look_v.length_squared() > 0.05:
					var face_yaw := atan2(-look_v.x, -look_v.z)
					rotation.y = lerp_angle(rotation.y, face_yaw, clampf(delta * 5.2, 0.0, 1.0))
			if _state_timer <= 0.0:
				_greet_cooldown = 7.5
				_pick_next_waypoint()
				_enter_state(DogState.WALK)

func _enter_state(new_state: DogState) -> void:
	_state = new_state
	match _state:
		DogState.WALK:
			_state_timer = _rng.randf_range(5.5, 11.0)
			_play_anim("Walk", 1.0)
			_tail_wag_speed = 6.2
			_tail_wag_amp = 0.22
			_head_pitch_target = 0.04 * sin(_time_acc)
			_head_roll_target = 0.0
			_ear_perk_target = 0.08
		DogState.TROT:
			_state_timer = _rng.randf_range(2.6, 4.8)
			_play_anim("Run", 1.05)
			_tail_wag_speed = 9.0
			_tail_wag_amp = 0.30
			_head_pitch_target = -0.05
			_head_roll_target = 0.0
			_ear_perk_target = 0.16
		DogState.SNIFF:
			_state_timer = _rng.randf_range(2.4, 4.4)
			_play_anim("Idle", 0.95)
			_tail_wag_speed = 4.2
			_tail_wag_amp = 0.16
			_head_pitch_target = 0.42
			_head_roll_target = _rng.randf_range(-0.14, 0.14)
			_ear_perk_target = -0.06
		DogState.GREET:
			_state_timer = _rng.randf_range(2.6, 3.8)
			_play_anim("Idle", 1.15)
			_tail_wag_speed = 11.5
			_tail_wag_amp = 0.46
			_head_pitch_target = -0.22
			_head_roll_target = 0.24 if _rng.randf() > 0.5 else -0.24
			_ear_perk_target = 0.24

func _play_anim(anim_name: String, speed_sc: float = 1.0) -> void:
	if not _anim_player or not _anim_player.has_animation(anim_name):
		return
	_anim_player.speed_scale = speed_sc
	if _current_anim == anim_name:
		return
	var blend_t := 0.0 if _current_anim.is_empty() else 0.22
	_current_anim = anim_name
	_anim_player.play(anim_name, blend_t)

func _apply_procedural_bones() -> void:
	if not _skeleton:
		return
	if _idx_tail != -1:
		var wag := sin(_time_acc * _tail_wag_speed) * _tail_wag_amp
		var cur_t := _skeleton.get_bone_pose_rotation(_idx_tail)
		_skeleton.set_bone_pose_rotation(_idx_tail, cur_t * Quaternion.from_euler(Vector3(0.08, wag, 0.0)))
	if _idx_tail_tip != -1:
		var wag2 := sin(_time_acc * _tail_wag_speed - 0.65) * (_tail_wag_amp * 0.85)
		var cur_tt := _skeleton.get_bone_pose_rotation(_idx_tail_tip)
		_skeleton.set_bone_pose_rotation(_idx_tail_tip, cur_tt * Quaternion.from_euler(Vector3(0.0, wag2, 0.0)))
	if _idx_neck != -1:
		var cur_n := _skeleton.get_bone_pose_rotation(_idx_neck)
		var sniff_bob := sin(_time_acc * 6.0) * 0.05 if _state == DogState.SNIFF else 0.0
		_skeleton.set_bone_pose_rotation(_idx_neck, cur_n * Quaternion.from_euler(Vector3(_head_pitch * 0.45 + sniff_bob, 0.0, 0.0)))
	if _idx_head != -1:
		var cur_h := _skeleton.get_bone_pose_rotation(_idx_head)
		_skeleton.set_bone_pose_rotation(_idx_head, cur_h * Quaternion.from_euler(Vector3(_head_pitch * 0.55, 0.0, _head_roll)))
	if _idx_ear_l != -1:
		var cur_el := _skeleton.get_bone_pose_rotation(_idx_ear_l)
		_skeleton.set_bone_pose_rotation(_idx_ear_l, cur_el * Quaternion.from_euler(Vector3(_ear_perk, 0.0, 0.0)))
	if _idx_ear_r != -1:
		var cur_er := _skeleton.get_bone_pose_rotation(_idx_ear_r)
		_skeleton.set_bone_pose_rotation(_idx_ear_r, cur_er * Quaternion.from_euler(Vector3(_ear_perk, 0.0, 0.0)))

func _pick_next_waypoint() -> void:
	var is_night := GameStateMachine and GameStateMachine.match_active and GameStateMachine.current_phase == GameStateMachine.Phase.NIGHT
	var pool: Array = NIGHT_WAYPOINTS if is_night else DAY_WAYPOINTS
	var candidate: Vector3 = pool[_rng.randi_range(0, pool.size() - 1)]
	for _retry in range(4):
		if candidate.distance_to(global_position) > 2.8:
			break
		candidate = pool[_rng.randi_range(0, pool.size() - 1)]
	_target_point = candidate

func _find_nearby_player(radius: float) -> Node3D:
	for node in get_tree().get_nodes_in_group("players"):
		var n3d := node as Node3D
		if not n3d or not is_instance_valid(n3d):
			continue
		if n3d.global_position.distance_to(global_position) <= radius:
			return n3d
	return null

func _sample_ground_y(wx: float, wz: float) -> float:
	var on_paving := (
		(absf(wx) <= 11.2 and absf(wz) <= 11.2)
		or (absf(wx) <= 3.15 and wz >= -42.0 and wz <= 42.0)
		or (absf(wz) <= 3.15 and wx >= -34.0 and wx <= 39.0)
	)
	if on_paving:
		return 0.056
	return SanLutoTerrainRelief.sample_height(wx, wz)
