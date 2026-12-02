extends Node3D

const STEP_DISTANCE := 1.65
const MAX_TRACES_PER_NIGHT := 110

var _last_positions: Dictionary = {}
var _step_parity: Dictionary = {} # { peer_id: bool }
var _active_traces: Array[Node3D] = []
var trace_records: Array[Dictionary] = [] # { "pos": Vector3, "is_petals": bool }
var _footprint_shader: Shader

func _ready() -> void:
	_footprint_shader = load("res://shaders/night_footprint_decal.gdshader") as Shader
	GameStateMachine.phase_changed.connect(_on_phase_changed)

func _on_phase_changed(new_phase: GameStateMachine.Phase) -> void:
	if new_phase == GameStateMachine.Phase.NIGHT:
		_clear_all_traces()
		_last_positions.clear()
		_step_parity.clear()
		trace_records.clear()

func _physics_process(_delta: float) -> void:
	if not GameStateMachine.match_active:
		return
	if not multiplayer.is_server():
		return
	if GameStateMachine.current_phase != GameStateMachine.Phase.NIGHT:
		return
	if _active_traces.size() >= MAX_TRACES_PER_NIGHT:
		return
	for node in get_tree().get_nodes_in_group("players"):
		var player := node as PlayerController
		if not player or not player.is_alive:
			continue
		var pid := str(player.name).to_int()
		var pos := player.global_position
		# Ne laisser de traces qu'à l'extérieur (jamais sur le plancher intérieur ni le Kiosque, mais autorisé sur les reliefs !)
		if SanLutoTerrainRelief.is_indoor_or_elevated_deck(pos):
			_last_positions[pid] = pos
			continue
		if not _last_positions.has(pid):
			_last_positions[pid] = pos
			continue
		var prev_pos: Vector3 = _last_positions[pid]
		var delta_xz := Vector2(pos.x - prev_pos.x, pos.z - prev_pos.z)
		if delta_xz.length() >= STEP_DISTANCE:
			_last_positions[pid] = pos
			var is_right := not bool(_step_parity.get(pid, false))
			_step_parity[pid] = is_right
			var foot_side := 1.0 if is_right else -1.0
			var step_yaw := atan2(delta_xz.x, delta_xz.y) + PI
			var right_dir := Vector3(delta_xz.y, 0.0, -delta_xz.x).normalized()
			var foot_pos := pos + right_dir * (foot_side * 0.095)

			var is_curandero: bool = (
				VeladorDirector.libro_de_almas.has(pid)
				and VeladorDirector.libro_de_almas[pid]["vrai_role"] == VeladorDirector.Role.CURANDERO
			)
			trace_records.append({"pos": foot_pos, "is_petals": is_curandero})
			_rpc_spawn_trace.rpc(foot_pos, step_yaw, is_curandero, foot_side)

func count_traces_near(center: Vector3, radius: float, petals_only: bool = false) -> int:
	var c := 0
	for rec in trace_records:
		var p: Vector3 = rec["pos"]
		if Vector2(p.x, p.z).distance_to(Vector2(center.x, center.z)) <= radius:
			if not petals_only or bool(rec["is_petals"]):
				c += 1
	return c

@rpc("authority", "call_local", "reliable")
func _rpc_spawn_trace(pos: Vector3, yaw: float, is_petals: bool, foot_side: float = 1.0) -> void:
	var root := Node3D.new()
	root.name = "NightFootprintTrace"
	add_child(root)

	# Calage exact au ras du pavé / dalle / terre battue (les pavés 3D montent à y=0.053m sans collider propre !)
	var ground_y := 0.012
	var ground_nrm := Vector3.UP
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state if get_world_3d() else null
	if space:
		var q := PhysicsRayQueryParameters3D.create(
			Vector3(pos.x, pos.y + 0.85, pos.z),
			Vector3(pos.x, pos.y - 0.85, pos.z),
			1
		)
		var hit: Dictionary = space.intersect_ray(q)
		if not hit.is_empty():
			ground_y = (hit["position"] as Vector3).y + 0.010
			ground_nrm = (hit["normal"] as Vector3).normalized()

	# Sur les 4 rues pavées (|x|<=3.1 ou |z|<=3.1) et sur le Zócalo (|x|<=11, |z|<=11), la surface des dalles/pavés atteint +0.052m
	var on_paving_or_zocalo := (absf(pos.x) <= 3.15 or absf(pos.z) <= 3.15 or (absf(pos.x) <= 11.2 and absf(pos.z) <= 11.2))
	if on_paving_or_zocalo and ground_y < 0.054:
		ground_y = 0.054

	root.global_position = Vector3(pos.x, ground_y, pos.z)
	if ground_nrm.dot(Vector3.UP) < 0.999 and ground_nrm.length_squared() > 0.5:
		var fwd := Vector3(sin(yaw), 0.0, cos(yaw))
		var right := ground_nrm.cross(fwd).normalized()
		var aligned_fwd := right.cross(ground_nrm).normalized()
		root.global_basis = Basis(right, ground_nrm, aligned_fwd)
	else:
		root.rotation.y = yaw

	# 1. Empreinte de botte en relief doux (décalque SDF sur PlaneMesh)
	var trace := MeshInstance3D.new()
	trace.name = "BootImprintQuad"
	var quad := PlaneMesh.new()
	quad.size = Vector2(0.28, 0.42)
	quad.orientation = PlaneMesh.FACE_Y
	trace.mesh = quad
	trace.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if _footprint_shader:
		var smat := ShaderMaterial.new()
		smat.shader = _footprint_shader
		smat.set_shader_parameter("foot_side", foot_side)
		smat.set_shader_parameter("is_petal_walker", 1.0 if is_petals else 0.0)
		trace.material_override = smat
	root.add_child(trace)

	# 2. Si Curandero : fines pétales facettés de cempasúchil dispersés autour de la botte
	if is_petals:
		var seed_v := int(absf(pos.x * 131.0 + pos.z * 977.0)) + _active_traces.size() * 37
		var petals := SanLutoLowPolyCraft.build_scattered_marigold_petals(seed_v, 6, 0.19)
		root.add_child(petals)

	_active_traces.append(root)

func _clear_all_traces() -> void:
	for t in _active_traces:
		if is_instance_valid(t):
			t.queue_free()
	_active_traces.clear()
