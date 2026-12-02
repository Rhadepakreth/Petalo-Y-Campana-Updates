class_name GameManager
extends Node

# Singleton-like access to the game state machine
var state_machine: GameStateMachine

# UI references
@onready var fade_overlay: ColorRect = $UI/FadeOverlay
@onready var phase_label: Label = $UI/PhaseLabel
@onready var timer_label: Label = $UI/TimerLabel

# Audio references
@onready var audio_player: AudioStreamPlayer = $AudioStreamPlayer

# Game configuration
const MINUTES_TO_SECONDS := 60

# Current game data
var current_round: int = 1
var trial_count: int = 0
var total_trials_completed: int = 0

func _ready() -> void:
	# Find the GameStateMachine (autoload or in-scene)
	state_machine = get_node_or_null("GameStateMachine")
	if not state_machine:
		state_machine = get_node_or_null("/root/GameStateMachine")
	
	if state_machine:
		# Connect signals
		state_machine.phase_changed.connect(_on_phase_changed)
		state_machine.fade_requested.connect(_on_fade_requested)
		
		# Initialize UI
		_update_ui()
		
		# Start the game loop
		_start_game()

func _start_game() -> void:
	if state_machine:
		state_machine.current_phase = GameStateMachine.Phase.DAY
		state_machine.phase_timer = state_machine.duration_day
		state_machine._rpc_on_day_started.rpc()
		_update_ui()

func _physics_process(delta: float) -> void:
	if state_machine:
		_update_timer_display()

func _update_ui() -> void:
	if state_machine:
		match state_machine.current_phase:
			GameStateMachine.Phase.DAY:
				phase_label.text = "Phase: DAY (Jour)"
			GameStateMachine.Phase.TRANSITION_TRIAL:
				phase_label.text = "Phase: TRANSITION_TRIAL"
			GameStateMachine.Phase.TRIAL:
				phase_label.text = "Phase: TRIAL (Procès)"
			GameStateMachine.Phase.TRANSITION_NIGHT:
				phase_label.text = "Phase: TRANSITION_NIGHT"
			GameStateMachine.Phase.NIGHT:
				phase_label.text = "Phase: NIGHT (Nuit)"

func _update_timer_display() -> void:
	if state_machine:
		var remaining := int(ceil(state_machine.phase_timer))
		var minutes := remaining / MINUTES_TO_SECONDS
		var seconds := remaining % MINUTES_TO_SECONDS
		timer_label.text = "Time: %d:%02d" % [minutes, seconds]

# --- Signal Handlers ---

func _on_phase_changed(new_phase: GameStateMachine.Phase) -> void:
	print("[GameManager] Phase changed to: %s" % new_phase)
	_update_ui()
	
	match new_phase:
		GameStateMachine.Phase.TRANSITION_TRIAL:
			trial_count += 1
			_play_audio("transition")
		GameStateMachine.Phase.TRIAL:
			_play_audio("trial_start")
		GameStateMachine.Phase.TRANSITION_NIGHT:
			_play_audio("night_transition")
		GameStateMachine.Phase.NIGHT:
			_play_audio("night_start")
		GameStateMachine.Phase.DAY:
			current_round += 1
			total_trials_completed += trial_count
			trial_count = 0
			_play_audio("day_start")
			_print_round_summary()

func _on_fade_requested(fade_in: bool, duration: float) -> void:
	var tween := create_tween()
	if fade_in:
		tween.tween_property(fade_overlay, "color:a", 0.0, duration)
	else:
		tween.tween_property(fade_overlay, "color:a", 1.0, duration)
	tween.tween_property(fade_overlay, "color:a", 0.0, duration).set_delay(duration)

func _play_audio(event: String) -> void:
	var stream: AudioStream
	match event:
		"transition":
			stream = load("res://res/audio/transition.wav")
		"trial_start":
			stream = load("res://res/audio/trial_start.wav")
		"night_transition":
			stream = load("res://res/audio/night_transition.wav")
		"night_start":
			stream = load("res://res/audio/night_start.wav")
		"day_start":
			stream = load("res://res/audio/day_start.wav")
	
	if stream and audio_player:
		audio_player.stream = stream
		audio_player.play()

func _print_round_summary() -> void:
	print("[GameManager] === Round %d Summary ===" % current_round)
	print("[GameManager] Trials completed this round: %d" % trial_count)
	print("[GameManager] Total trials completed: %d" % total_trials_completed)

# --- Public API ---

func get_current_phase() -> GameStateMachine.Phase:
	return state_machine.current_phase if state_machine else GameStateMachine.Phase.DAY

func get_phase_timer() -> float:
	return state_machine.phase_timer if state_machine else 0.0

func get_nocturnal_peers() -> Array[int]:
	if state_machine:
		return state_machine.nocturnal_peer_ids
	return []

func add_nocturnal_peer(peer_id: int) -> void:
	if state_machine and not peer_id in state_machine.nocturnal_peer_ids:
		state_machine.nocturnal_peer_ids.append(peer_id)

func remove_nocturnal_peer(peer_id: int) -> void:
	if state_machine and peer_id in state_machine.nocturnal_peer_ids:
		state_machine.nocturnal_peer_ids.erase(peer_id)
