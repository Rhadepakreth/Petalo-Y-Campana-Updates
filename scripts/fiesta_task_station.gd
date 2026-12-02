class_name FiestaTaskStation
extends Area3D

@export var task_id: String = "altar_ofrenda"
@export var task_title: String = "Garnir la Grande Ofrenda"
@export var prompt_text: String = "[E] Contribuer aux préparatifs de la Fiesta"
@export var speech_line: String = "Je prépare l'autel pour la grande veillée des morts."

var _cooldown_by_peer: Dictionary = {}

func _ready() -> void:
	add_to_group("fiesta_station")

func get_prompt() -> String:
	return prompt_text

@rpc("any_peer", "call_local", "reliable")
func request_perform(actor_id: int) -> void:
	if multiplayer.has_multiplayer_peer() and not multiplayer.is_server():
		return
	server_perform(actor_id)

func server_perform(actor_id: int) -> bool:
	var now := Time.get_ticks_msec() / 1000.0
	if now - float(_cooldown_by_peer.get(actor_id, -30.0)) < 20.0:
		return false
	_cooldown_by_peer[actor_id] = now
	VeladorDirector.add_fiesta_progress(5.0)
	_rpc_burst_light.rpc(global_position)
	return true

@rpc("authority", "call_local", "reliable")
func _rpc_burst_light(pos: Vector3) -> void:
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.72, 0.22)
	light.light_energy = 3.2
	light.omni_range = 5.0
	get_tree().current_scene.add_child(light)
	light.global_position = pos + Vector3(0, 1.1, 0)
	var tw := create_tween()
	tw.tween_property(light, "light_energy", 0.0, 1.1)
	tw.tween_callback(light.queue_free)
