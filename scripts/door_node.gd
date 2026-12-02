class_name DoorNode
extends StaticBody3D

@export var is_locked: bool = false
@export var is_open: bool = false
@export var audio_lock: AudioStreamPlayer3D
@export var owner_peer_id: int = -1
@export var house_index: int = 0

@export var door_left_pivot: Node3D
@export var door_right_pivot: Node3D
@export var blocker_shape: CollisionShape3D

signal state_changed(open_state: bool, locked_state: bool)

func _ready() -> void:
	if not blocker_shape:
		blocker_shape = get_node_or_null("CollisionShape3D") as CollisionShape3D
	_ensure_fallback_interact_area()
	_apply_visual_state(false)

func _ensure_fallback_interact_area() -> void:
	if get_node_or_null("DoorFrameInteractArea"):
		return
	var area := Area3D.new()
	area.name = "DoorFrameInteractArea"
	area.add_to_group("door_interact_area")
	area.set_meta("door_node", self)
	area.collision_layer = 4
	area.collision_mask = 0
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.50, 2.15, 0.22)
	cs.shape = box
	area.add_child(cs)
	add_child(area)

func attach_leaf_interact_areas() -> void:
	# Attache les zones d'interaction [E] directement sur les battants gauche et droit :
	# quand la porte s'ouvre, le passage central est 100 % libre (zéro collision physique ET zéro raycast bloqué),
	# tout en permettant de refermer la porte en visant l'un des battants ouverts !
	var fallback := get_node_or_null("DoorFrameInteractArea") as Area3D
	if fallback and (door_left_pivot or door_right_pivot):
		var fcs := fallback.get_node_or_null("CollisionShape3D") as CollisionShape3D
		if fcs:
			fcs.disabled = true

	if door_left_pivot and not door_left_pivot.get_node_or_null("LeafInteractL"):
		var al := Area3D.new()
		al.name = "LeafInteractL"
		al.add_to_group("door_interact_area")
		al.set_meta("door_node", self)
		al.collision_layer = 4
		al.collision_mask = 0
		var csl := CollisionShape3D.new()
		var bl := BoxShape3D.new()
		bl.size = Vector3(0.74, 2.08, 0.14)
		csl.shape = bl
		csl.position = Vector3(0.37, 1.04, 0.01)
		al.add_child(csl)
		door_left_pivot.add_child(al)

	if door_right_pivot and not door_right_pivot.get_node_or_null("LeafInteractR"):
		var ar := Area3D.new()
		ar.name = "LeafInteractR"
		ar.add_to_group("door_interact_area")
		ar.set_meta("door_node", self)
		ar.collision_layer = 4
		ar.collision_mask = 0
		var csr := CollisionShape3D.new()
		var br := BoxShape3D.new()
		br.size = Vector3(0.76, 2.08, 0.14)
		csr.shape = br
		csr.position = Vector3(-0.38, 1.04, 0.01)
		ar.add_child(csr)
		door_right_pivot.add_child(ar)

func set_locked_server(locked: bool) -> void:
	var was_locked := is_locked
	is_locked = locked
	if locked and is_open:
		is_open = false
	_rpc_sync_door.rpc(is_locked, is_open)
	if not was_locked and locked and is_inside_tree() and GameStateMachine.match_active:
		_rpc_play_door_sound.rpc("lock")

func server_set_open(open_state: bool) -> void:
	if is_locked and open_state:
		return
	if is_open == open_state:
		return
	is_open = open_state
	_rpc_sync_door.rpc(is_locked, is_open)
	if is_inside_tree() and GameStateMachine.match_active:
		_rpc_play_door_sound.rpc("open" if is_open else "close")

@rpc("any_peer", "call_local", "reliable")
func request_toggle() -> void:
	if multiplayer.has_multiplayer_peer() and not multiplayer.is_server():
		return
	if is_locked:
		_rpc_play_door_sound.rpc("locked_rattle")
		return
	is_open = not is_open
	_rpc_sync_door.rpc(is_locked, is_open)
	_rpc_play_door_sound.rpc("open" if is_open else "close")

@rpc("authority", "call_local", "reliable")
func _rpc_play_door_sound(action: String) -> void:
	SanLutoAudio.play_door_event_3d(global_position, action)

@rpc("authority", "call_local", "reliable")
func _rpc_sync_door(locked: bool, open: bool) -> void:
	var changed := (is_locked != locked) or (is_open != open)
	is_locked = locked
	is_open = open
	_apply_visual_state(changed)
	if changed and audio_lock:
		audio_lock.play()

func _apply_visual_state(animate: bool) -> void:
	# Désactive intégralement l'obstacle physique quand la porte est ouverte : zéro mur invisible dans l'embrasure !
	if blocker_shape:
		blocker_shape.position = Vector3.ZERO
		blocker_shape.rotation = Vector3.ZERO
		blocker_shape.disabled = is_open

	if door_left_pivot or door_right_pivot:
		var target_l := -88.0 if is_open else 0.0
		var target_r := 88.0 if is_open else 0.0
		if animate and is_inside_tree():
			var tw := create_tween()
			if door_left_pivot:
				tw.parallel().tween_property(door_left_pivot, "rotation_degrees:y", target_l, 0.28)
			if door_right_pivot:
				tw.parallel().tween_property(door_right_pivot, "rotation_degrees:y", target_r, 0.28)
		else:
			if door_left_pivot:
				door_left_pivot.rotation_degrees.y = target_l
			if door_right_pivot:
				door_right_pivot.rotation_degrees.y = target_r
	else:
		rotation_degrees.y = 90.0 if is_open else 0.0
	state_changed.emit(is_open, is_locked)
