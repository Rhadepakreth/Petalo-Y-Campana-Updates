class_name FadeController
extends ColorRect

# Fade states
enum FadeState {
	IDLE,
	FADING_IN,
	FADING_OUT
}

var current_state: FadeState = FadeState.IDLE
var current_duration: float = 1.5
var current_tween: Tween = null

# References
@onready var fade_overlay: ColorRect = self

func _ready() -> void:
	# Connect to GameStateMachine
	var state_machine = get_node_or_null("/root/GameStateMachine") as GameStateMachine
	if state_machine:
		state_machine.fade_requested.connect(_on_fade_requested)

func _on_fade_requested(fade_in: bool, duration: float) -> void:
	if current_state == FadeState.IDLE:
		current_duration = duration
		if fade_in:
			_start_fade_in()
		else:
			_start_fade_out()

func _start_fade_in() -> void:
	current_state = FadeState.FADING_IN
	
	# First fade to black
	current_tween = create_tween()
	current_tween.tween_property(fade_overlay, "color:a", 1.0, current_duration)
	current_tween.tween_callback(_on_fade_to_black_complete)

func _start_fade_out() -> void:
	current_state = FadeState.FADING_OUT
	
	# Start from black, fade out
	fade_overlay.color.a = 1.0
	current_tween = create_tween()
	current_tween.tween_property(fade_overlay, "color:a", 0.0, current_duration)
	current_tween.tween_callback(_on_fade_to_white_complete)

func _on_fade_to_black_complete() -> void:
	# Brief pause at black, then fade out
	await get_tree().create_timer(0.1).timeout
	if current_state == FadeState.FADING_IN:
		current_state = FadeState.FADING_OUT
		current_tween = create_tween()
		current_tween.tween_property(fade_overlay, "color:a", 0.0, current_duration)
		current_tween.tween_callback(_on_fade_to_white_complete)

func _on_fade_to_white_complete() -> void:
	current_state = FadeState.IDLE
	fade_overlay.color.a = 0.0

func force_fade_to_black(duration: float = 1.5) -> void:
	current_state = FadeState.FADING_IN
	current_duration = duration
	current_tween = create_tween()
	current_tween.tween_property(fade_overlay, "color:a", 1.0, duration)

func force_fade_to_white(duration: float = 1.5) -> void:
	current_state = FadeState.FADING_OUT
	fade_overlay.color.a = 1.0
	current_duration = duration
	current_tween = create_tween()
	current_tween.tween_property(fade_overlay, "color:a", 0.0, duration)

func is_fading() -> bool:
	return current_state != FadeState.IDLE

func get_fade_state() -> FadeState:
	return current_state
