class_name TrialArea
extends Area3D

@export var trial_spawn_point: Marker3D

# Signals
signal player_entered_trial(player: CharacterBody3D)
signal player_left_trial(player: CharacterBody3D)
signal trial_complete()

# State
var players_in_trial: Array[CharacterBody3D] = []
var is_trial_active: bool = false

func _ready() -> void:
	# Connect body entered/left signals
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)

func _on_body_entered(body: Node) -> void:
	if body is CharacterBody3D:
		players_in_trial.append(body as CharacterBody3D)
		player_entered_trial.emit(body as CharacterBody3D)
		
		if players_in_trial.size() >= 2:
			activate_trial()

func _on_body_exited(body: Node) -> void:
	if body is CharacterBody3D:
		players_in_trial.erase(body as CharacterBody3D)
		player_left_trial.emit(body as CharacterBody3D)

func activate_trial() -> void:
	is_trial_active = true
	trial_complete.emit()
	print("[TrialArea] Trial activated with %d players" % players_in_trial.size())

func deactivate_trial() -> void:
	is_trial_active = false
	print("[TrialArea] Trial deactivated")

func get_spawn_transform() -> Transform3D:
	if trial_spawn_point:
		return trial_spawn_point.global_transform
	return global_transform

func get_random_spawn_offset() -> Vector3:
	var offset := Vector3(
		randf_range(-2.0, 2.0),
		0.0,
		randf_range(-2.0, 2.0)
	)
	return offset

func is_player_in_trial(player: CharacterBody3D) -> bool:
	return player in players_in_trial

func get_trial_players() -> Array[CharacterBody3D]:
	return players_in_trial.duplicate()
