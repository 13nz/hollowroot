extends CharacterBody2D

enum MovementMode {
	TOP_DOWN,
	PLATFORMER
}

@export_category("movement")
@export var movement_mode: MovementMode = MovementMode.TOP_DOWN

@export_category("top down movement")
@export var top_down_speed: float = 100.0
@export var top_down_run_speed: float = 160.0

@export_category("platformer movement")
@export var platformer_speed: float = 100.0
@export var platformer_run_speed: float = 160.0
@export var jump_velocity: float = -380.0
@export var gravity: float = 900.0

@export_category("platformer dash")
@export var dash_speed: float = 300.0
@export var dash_duration: float = 0.15

@export_category("animation")
@export var walk_animation_speed: float = 1.0
@export var run_animation_speed: float = 1.5

@onready var animated_sprite: AnimatedSprite2D = $AnimatedSprite2D

@export_category("camera")
@export var camera_follow_player: bool = true

@onready var camera: Camera2D = $Camera2D

# stores the direction the player is facing
var facing_direction: Vector2 = Vector2.DOWN

# tracks whether the player is currently dashing
var is_dashing: bool = false

# tracks how long the current dash lasts
var dash_timer: float = 0.0

# prevents multiple dashes during one jump
var has_air_dashed: bool = false

func _ready() -> void:
	# enable the player camera only when following is desired
	camera.enabled = camera_follow_player

func _physics_process(delta: float) -> void:
	# selects movement type depending on area
	match movement_mode:
		MovementMode.TOP_DOWN:
			handle_top_down_movement()
		MovementMode.PLATFORMER:
			handle_platformer_movement(delta)


# top-down movement manager
func handle_top_down_movement() -> void:
	var direction: Vector2 = Input.get_vector(
		"move_left",
		"move_right",
		"move_up",
        "move_down"
	)

	if direction.length() > 0.0:
		direction = direction.normalized()
		facing_direction = direction

	var current_speed: float = top_down_speed

	# shift increases movement speed while held
	if Input.is_action_pressed("run"):
		current_speed = top_down_run_speed

	velocity = direction * current_speed
	move_and_slide()

	update_top_down_animation(direction)


# platformer movement manager
func handle_platformer_movement(delta: float) -> void:
	# apply gravity while the player is airborne
	if not is_on_floor():
		velocity.y += gravity * delta

	# reset the air dash after landing
	if is_on_floor():
		has_air_dashed = false

		if is_dashing:
			is_dashing = false
			dash_timer = 0.0
			velocity.x = 0.0

	var direction: float = Input.get_axis(
		"move_left",
        "move_right"
	)

	# normal movement is disabled while the dash is active
	if not is_dashing:
		var current_speed: float = platformer_speed

		# shift increases movement speed while held
		if Input.is_action_pressed("run"):
			current_speed = platformer_run_speed

		velocity.x = direction * current_speed

	# remember the horizontal facing direction
	if direction != 0.0:
		facing_direction = Vector2(direction, 0.0)

	# allow jumping from the ground
	if Input.is_action_just_pressed("jump") and is_on_floor():
		velocity.y = jump_velocity

	# allow one air dash during each jump
	if (
		Input.is_action_just_pressed("run")
		and not is_on_floor()
		and not has_air_dashed
	):
		start_air_dash()

	if is_dashing:
		handle_air_dash(delta)

	move_and_slide()

	# stop the dash immediately if the player landed
	if is_dashing and is_on_floor():
		is_dashing = false
		dash_timer = 0.0
		velocity.x = 0.0

	update_platformer_animation(direction)


# air dash handlers
func start_air_dash() -> void:
	is_dashing = true
	has_air_dashed = true
	dash_timer = dash_duration

	# dash in the direction the player is facing
	var dash_direction: float = sign(facing_direction.x)

	# default to the right when no direction is set
	if dash_direction == 0.0:
		dash_direction = 1.0

	velocity.x = dash_direction * dash_speed

	# cancel vertical movement during the dash
	velocity.y = 0.0


func handle_air_dash(delta: float) -> void:
	dash_timer -= delta

	if dash_timer <= 0.0:
		is_dashing = false
		velocity.x = 0.0


# top-down animation handlers
func update_top_down_animation(direction: Vector2) -> void:
	if direction == Vector2.ZERO:
		update_top_down_idle_animation()
		return

	animated_sprite.speed_scale = 1.0
	animated_sprite.play()

	if abs(direction.x) > abs(direction.y):
		animated_sprite.animation = "walk_side"
		animated_sprite.flip_h = direction.x < 0.0
	elif direction.y < 0.0:
		animated_sprite.animation = "walk_back"
		animated_sprite.flip_h = false
	else:
		animated_sprite.animation = "walk_front"
		animated_sprite.flip_h = false


func update_top_down_idle_animation() -> void:
	# choose the idle animation based on the direction the player faces
	if abs(facing_direction.x) > abs(facing_direction.y):
		animated_sprite.animation = "idle_side"
		animated_sprite.flip_h = facing_direction.x < 0.0
	elif facing_direction.y < 0.0:
		animated_sprite.animation = "idle_back"
		animated_sprite.flip_h = false
	else:
		animated_sprite.animation = "idle_front"
		animated_sprite.flip_h = false

	animated_sprite.play()


# platformer animation handlers
func update_platformer_animation(direction: float) -> void:
	# show the dash sprite for the entire dash duration
	if is_dashing:
		animated_sprite.animation = "dash"
		animated_sprite.frame = 0
		animated_sprite.flip_h = facing_direction.x < 0.0
		return

	# show the jump sprite while airborne
	if not is_on_floor():
		animated_sprite.animation = "jump"
		animated_sprite.frame = 0
		animated_sprite.flip_h = facing_direction.x < 0.0
		return

	# show the idle animation when standing still
	if direction == 0.0:
		animated_sprite.animation = "idle_side"
		animated_sprite.flip_h = facing_direction.x < 0.0
		animated_sprite.speed_scale = 1.0
		animated_sprite.play()
		return

	# increase animation speed while running
	if Input.is_action_pressed("run"):
		animated_sprite.speed_scale = run_animation_speed
	else:
		animated_sprite.speed_scale = walk_animation_speed

	animated_sprite.animation = "walk_side"
	animated_sprite.flip_h = direction < 0.0
	animated_sprite.play()
