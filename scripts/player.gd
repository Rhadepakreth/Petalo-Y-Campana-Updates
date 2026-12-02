class_name Player
extends CharacterBody3D

@export var move_speed: float = 5.0
@export var rotate_speed: float = 4.0

@onready var collision_shape: CollisionShape3D = get_node_or_null("CollisionShape3D") as CollisionShape3D
@onready var head_light: OmniLight3D = get_node_or_null("HeadLight") as OmniLight3D

# Movement state
var is_moving: bool = false
var move_direction: Vector3 = Vector3.ZERO
var is_locked: bool = false

# Rotation state
var target_rotation_y: float = 0.0

# Multiplayer
var is_local_player: bool = false

func _ready() -> void:
	if is_in_group("local_player"):
		is_local_player = true

	# Initialize head light
	if head_light:
		head_light.light_energy = 0.5
		head_light.omni_range = 8.0

func _physics_process(delta: float) -> void:
	if is_locked:
		velocity = Vector3.ZERO
		return

	# Apply gravity
	velocity.y -= 9.8 * delta

	# Handle movement
	if is_moving:
		velocity.x = move_direction.x * move_speed
		velocity.z = move_direction.z * move_speed
	else:
		velocity.x = move_direction.x * 0.1
		velocity.z = move_direction.z * 0.1

	# Move and slide
	move_and_slide()

	# Update head light based on phase
	_update_head_light()

func _process(delta: float) -> void:
	if is_local_player:
		_handle_input(delta)

func _handle_input(delta: float) -> void:
	var input_dir := Vector2.ZERO

	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
		input_dir.y += 1
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
		input_dir.y -= 1
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
		input_dir.x -= 1
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		input_dir.x += 1

	# Normalize diagonal movement
	if input_dir.length() > 0:
		input_dir = input_dir.normalized()
		is_moving = true
	else:
		is_moving = false

	# Convert 2D input to 3D direction (relative to camera)
	var camera := get_viewport().get_camera_3d()
	if camera:
		var forward := -camera.transform.basis.z
		forward.y = 0
		forward = forward.normalized()
		var right := camera.transform.basis.x
		right.y = 0
		right = right.normalized()

		move_direction = (forward * input_dir.y + right * input_dir.x).normalized()

		# Rotate player to face movement direction
		if move_direction.length() > 0.1:
			var angle := atan2(move_direction.x, move_direction.z)
			target_rotation_y = angle
			rotation.y = lerp(rotation.y, target_rotation_y, rotate_speed * delta)

func _update_head_light() -> void:
	var state_machine := get_state_machine()
	if head_light and state_machine:
		var phase: GameStateMachine.Phase = state_machine.current_phase
		if phase == GameStateMachine.Phase.NIGHT:
			head_light.light_energy = 1.0
			head_light.omni_range = 12.0
		elif phase == GameStateMachine.Phase.TRANSITION_NIGHT:
			var progress: float = 1.0 - (state_machine.phase_timer / state_machine.DURATION_TRANSITION)
			head_light.light_energy = lerpf(0.5, 1.0, progress)
			head_light.omni_range = lerpf(8.0, 12.0, progress)
		else:
			head_light.light_energy = 0.5
			head_light.omni_range = 8.0

func lock_player() -> void:
	is_locked = true

func unlock_player() -> void:
	is_locked = false

func teleport_to(target_transform: Transform3D) -> void:
	global_transform = target_transform

func is_in_house() -> bool:
	return global_position.y > 0.5

# Get the current state machine (autoload or scene node)
func get_state_machine() -> GameStateMachine:
	return get_node_or_null("/root/GameStateMachine") as GameStateMachine
