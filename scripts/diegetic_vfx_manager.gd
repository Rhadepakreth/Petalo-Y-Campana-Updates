extends Node

var _nightly_wards: Array[Node3D] = []

func _ready() -> void:
	RoleActionsManager.medaillon_feedback.connect(_on_medaillon_feedback)
	RoleActionsManager.astrolabe_feedback.connect(_on_astrolabe_feedback)
	RoleActionsManager.curandero_ward_placed.connect(_on_curandero_ward_placed)
	RoleActionsManager.nahual_repelled.connect(_on_nahual_repelled)
	RoleActionsManager.charro_fired.connect(_on_charro_fired)
	RoleActionsManager.traspaso_triggered.connect(_on_traspaso_triggered)
	GameStateMachine.phase_changed.connect(_on_phase_changed)

func _on_phase_changed(new_phase: GameStateMachine.Phase) -> void:
	if new_phase == GameStateMachine.Phase.NIGHT:
		for ward in _nightly_wards:
			if is_instance_valid(ward):
				ward.queue_free()
		_nightly_wards.clear()

func _on_medaillon_feedback(count: int) -> void:
	var local_player := get_tree().get_first_node_in_group("local_player") as PlayerController
	if not local_player or not local_player._current_tool_mesh:
		return
	var mat := local_player._current_tool_mesh.material_override as StandardMaterial3D
	var glow_color := Color(0.2, 0.6, 1.0) if count == 0 else (Color(1.0, 0.55, 0.0) if count == 1 else Color(1.0, 0.05, 0.05))
	mat.emission_enabled = true
	mat.emission = glow_color
	mat.emission_energy_multiplier = 2.5
	var tween := create_tween()
	tween.tween_interval(4.0)
	tween.tween_property(mat, "emission_energy_multiplier", 0.0, 1.0)

func _on_astrolabe_feedback(is_positive: bool, _target_a: int = -1, _target_b: int = -1) -> void:
	var local_player := get_tree().get_first_node_in_group("local_player") as PlayerController
	if not local_player or not local_player._current_tool_mesh:
		return
	var tool := local_player._current_tool_mesh
	var mat := tool.material_override as StandardMaterial3D
	mat.emission_enabled = true
	mat.emission = Color(0.85, 0.1, 0.9) if is_positive else Color(0.3, 0.8, 0.5)
	mat.emission_energy_multiplier = 3.0 if is_positive else 0.8
	var tween := create_tween()
	var spins := 6.0 if is_positive else 1.0
	tween.tween_property(tool, "rotation_degrees:y", tool.rotation_degrees.y + (360.0 * spins), 2.0)
	tween.parallel().tween_property(mat, "emission_energy_multiplier", 0.0, 2.5)

func _on_curandero_ward_placed(pos: Vector3) -> void:
	# Arc rituel fin en pétales de Cempasúchil facettés + 2 petites veladoras au ras du seuil (zéro rectangle orange plat !)
	var ward := Node3D.new()
	ward.name = "CuranderoPetalWard"
	get_tree().current_scene.add_child(ward)

	var ground_y := pos.y
	var cur_scene := get_tree().current_scene
	var space: PhysicsDirectSpaceState3D = cur_scene.get_world_3d().direct_space_state if (cur_scene and cur_scene.get_world_3d()) else null
	if space:
		var q := PhysicsRayQueryParameters3D.create(pos + Vector3(0, 0.6, 0), pos - Vector3(0, 0.6, 0), 1)
		var hit: Dictionary = space.intersect_ray(q)
		if not hit.is_empty():
			ground_y = (hit["position"] as Vector3).y

	ward.global_position = Vector3(pos.x, ground_y + 0.008, pos.z)
	for i in range(5):
		var offset_x := -0.46 + float(i) * 0.23
		var cluster := SanLutoLowPolyCraft.build_scattered_marigold_petals(4100 + i * 73, 4, 0.14)
		cluster.position = Vector3(offset_x, 0.0, sin(float(i) * 0.78) * 0.08)
		ward.add_child(cluster)

	var votive_ps := load("res://assets/kit-dia-de-muertos/veladora-votives.glb") as PackedScene
	if votive_ps:
		for sx in [-0.62, 0.62]:
			var v_inst := votive_ps.instantiate() as Node3D
			v_inst.scale = Vector3.ONE * 0.58
			v_inst.position = Vector3(sx, 0.0, 0.0)
			SanLutoMaterialLibrary.apply_kit_materials(v_inst, true)
			ward.add_child(v_inst)

	var glow := CandleLightFlicker.new()
	glow.position = Vector3(0.0, 0.24, 0.0)
	glow.light_color = Color(1.0, 0.62, 0.16)
	glow.base_energy = 0.75
	glow.flicker_amplitude = 0.12
	glow.omni_range = 3.0
	ward.add_child(glow)
	_nightly_wards.append(ward)

func _on_nahual_repelled(pos: Vector3) -> void:
	var flash := OmniLight3D.new()
	flash.light_color = Color(1.0, 0.85, 0.3)
	flash.light_energy = 6.0
	flash.omni_range = 8.0
	get_tree().current_scene.add_child(flash)
	flash.global_position = pos + Vector3(0, 1.2, 0)
	var tween := create_tween()
	tween.tween_property(flash, "light_energy", 0.0, 0.8)
	tween.tween_callback(flash.queue_free)

func _on_charro_fired(shooter_id: int, target_id: int, killed_nahual: bool) -> void:
	var shooter := _find_player(shooter_id)
	var target := _find_player(target_id)
	if not shooter or not target:
		return
	var start := shooter.global_position + Vector3(0, 1.4, 0)
	var end := target.global_position + Vector3(0, 1.2, 0)
	var bolt := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.02
	cyl.bottom_radius = 0.02
	cyl.height = start.distance_to(end)
	bolt.mesh = cyl
	var mat := StandardMaterial3D.new()
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.95, 0.7) if killed_nahual else Color(0.6, 0.6, 0.65)
	mat.emission_energy_multiplier = 4.0
	bolt.material_override = mat
	get_tree().current_scene.add_child(bolt)
	bolt.global_position = (start + end) * 0.5
	bolt.look_at(end, Vector3.UP)
	bolt.rotate_object_local(Vector3.RIGHT, PI / 2.0)
	var tween := create_tween()
	tween.tween_interval(0.35)
	tween.tween_callback(bolt.queue_free)

func _on_traspaso_triggered(_new_usurpateur_id: int) -> void:
	var local_player := get_tree().get_first_node_in_group("local_player") as PlayerController
	if local_player and local_player.has_method("set_assigned_role"):
		local_player.set_assigned_role(VeladorDirector.Role.NAHUAL, true)

func _find_player(peer_id: int) -> PlayerController:
	for node in get_tree().get_nodes_in_group("players"):
		if str(node.name).to_int() == peer_id:
			return node as PlayerController
	return null
