class_name DoorManager
extends Node

# Manages all doors in the house
@export var door_prefab: PackedScene

# Door states
enum DoorState {
	UNLOCKED_OPEN,
	UNLOCKED_CLOSED,
	LOCKED_OPEN,
	LOCKED_CLOSED
}

# Signals
signal door_state_changed(door_id: int, new_state: DoorState)
signal all_doors_unlocked()
signal all_doors_locked()

# Door data
var doors: Dictionary = {}  # { door_id: {node: DoorNode, state: DoorState, peer_id: int} }
var house_node: Node3D

func _ready() -> void:
	# Find the house node
	house_node = get_node_or_null("House") as Node3D
	if not house_node:
		house_node = get_node_or_null("/root/House") as Node3D
	
	# Initialize doors from scene or create them
	_initialize_doors()
	
	# Connect to GameStateMachine
	var state_machine = get_node_or_null("/root/GameStateMachine") as GameStateMachine
	if state_machine:
		state_machine.phase_changed.connect(_on_phase_changed)

func _initialize_doors() -> void:
	if house_node:
		# Find all DoorNode children
		for child in house_node.get_children():
			if child is DoorNode:
				var door_id := child.get_index()
				var peer_id := door_id + 1  # Assign peer IDs starting from 1
				doors[door_id] = {
					"node": child as DoorNode,
					"state": DoorState.UNLOCKED_CLOSED,
					"peer_id": peer_id
				}
	
	# If no doors found in scene, create default ones
	if doors.is_empty() and house_node:
		for i in range(3):
			var door_id := i
			var peer_id := door_id + 1
			var door_node := DoorNode.new()
			door_node.name = "Door_%d" % door_id
			door_node.position = Vector3(i * 5, 1, 0)
			house_node.add_child(door_node)
			doors[door_id] = {
				"node": door_node,
				"state": DoorState.UNLOCKED_CLOSED,
				"peer_id": peer_id
			}

func _on_phase_changed(new_phase: GameStateMachine.Phase) -> void:
	match new_phase:
		GameStateMachine.Phase.DAY:
			_unlock_all_doors()
		GameStateMachine.Phase.NIGHT:
			_lock_doors_for_night()

func _unlock_all_doors() -> void:
	for door_id in doors:
		var door_data: Dictionary = doors[door_id]
		var door := door_data["node"] as DoorNode
		door.set_locked_server(false)
		door_data["state"] = DoorState.UNLOCKED_CLOSED if not door.is_open else DoorState.UNLOCKED_OPEN
		door_state_changed.emit(door_id, door_data["state"])
	
	all_doors_unlocked.emit()
	print("[DoorManager] All doors unlocked")

func _lock_doors_for_night() -> void:
	var state_machine = get_node_or_null("/root/GameStateMachine") as GameStateMachine
	if not state_machine:
		return
	
	for door_id in doors:
		var door_data: Dictionary = doors[door_id]
		var door := door_data["node"] as DoorNode
		var peer_id: int = door_data["peer_id"]
		var can_open: bool = peer_id in state_machine.nocturnal_peer_ids
		
		door.set_locked_server(not can_open)
		door_data["state"] = DoorState.LOCKED_CLOSED if not door.is_open else DoorState.LOCKED_OPEN
		door_state_changed.emit(door_id, door_data["state"])
	
	all_doors_locked.emit()
	print("[DoorManager] Doors locked for night")

func get_door_state(door_id: int) -> DoorState:
	if door_id in doors:
		return doors[door_id]["state"]
	return DoorState.UNLOCKED_CLOSED

func get_door_node(door_id: int) -> DoorNode:
	if door_id in doors:
		return doors[door_id]["node"]
	return null

func get_door_peer_id(door_id: int) -> int:
	if door_id in doors:
		return doors[door_id]["peer_id"]
	return -1

func get_all_door_ids() -> Array[int]:
	return doors.keys()

func is_door_locked(door_id: int) -> bool:
	if door_id in doors:
		var door := doors[door_id]["node"] as DoorNode
		return door.is_locked
	return true

func is_door_open(door_id: int) -> bool:
	if door_id in doors:
		var door := doors[door_id]["node"] as DoorNode
		return door.is_open
	return false

func toggle_door(door_id: int) -> void:
	if door_id in doors:
		var door := doors[door_id]["node"] as DoorNode
		door.request_toggle()

func get_locked_doors() -> Array[int]:
	var locked := []
	for door_id in doors:
		if is_door_locked(door_id):
			locked.append(door_id)
	return locked

func get_open_doors() -> Array[int]:
	var open := []
	for door_id in doors:
		if is_door_open(door_id):
			open.append(door_id)
	return open
