extends Node2D

const TILE_SIZE: int = 32
const TERRAIN_SET_ID: int = 0
const TERRAIN_ID: int = 0

@export_group("scene references")
@export var terrain_layer: TileMapLayer
@export var player: CharacterBody2D
@export var player_spawn: Marker2D
@export var dungeon_exit: Area2D

@export_group("cave dimensions")
@export_range(20, 60, 1) var cave_width: int = 34
@export_range(30, 70, 1) var cave_height: int = 44
@export var map_origin_cell: Vector2i = Vector2i.ZERO
@export_range(1, 8, 1) var border_thickness: int = 3

@export_group("generation")
@export var generation_seed: int = 12345
@export var randomize_seed: bool = false
@export var generate_on_ready: bool = true
@export var print_generation_info: bool = true

@export_group("cellular automata")
@export_range(0.3, 0.65, 0.01) var fill_probability: float = 0.48
@export_range(1, 10, 1) var smoothing_iterations: int = 5
@export_range(1, 8, 1) var birth_limit: int = 5
@export_range(1, 8, 1) var survival_limit: int = 4

@export_group("movement validation")
@export var player_half_width: float = 8.0
@export var player_half_height: float = 12.0
@export var platformer_run_speed: float = 160.0
@export var jump_velocity: float = -380.0
@export var gravity: float = 900.0
@export var simulation_step: float = 1.0 / 60.0

var cave_grid: Array = []
var rendered_cells: Array[Vector2i] = []
var spawn_cell: Vector2i
var exit_cell: Vector2i


func _ready() -> void:
	if terrain_layer == null:
		push_error("cave prototype is missing its terrain layer")
		return

	if generate_on_ready:
		generate_cave()


func _unhandled_input(event: InputEvent) -> void:
	if (
		event is InputEventKey
		and event.pressed
		and not event.echo
		and event.keycode == KEY_R
	):
		generate_cave()


# generates the cave, traversable route and final tilemap
func generate_cave() -> void:
	if terrain_layer == null:
		return

	if randomize_seed:
		generation_seed = randi()

	cave_grid = CaveCellularAutomata.generate(
		cave_width,
		cave_height,
		generation_seed,
		fill_probability,
		smoothing_iterations,
		birth_limit,
		survival_limit,
		border_thickness
	)

	# validation
	var movement_settings: Dictionary = {
		"tile_size": TILE_SIZE,
		"player_half_width": player_half_width,
		"player_half_height": player_half_height,
		"platformer_run_speed": platformer_run_speed,
		"jump_velocity": jump_velocity,
		"gravity": gravity,
		"simulation_step": simulation_step
	}

	var route_result: Dictionary = CaveRouteGenerator.generate(
		cave_grid,
		cave_width,
		cave_height,
		border_thickness,
		generation_seed,
		movement_settings
	)

	spawn_cell = route_result["spawn_cell"]
	exit_cell = route_result["exit_cell"]

	apply_solid_border()

	rendered_cells = CaveRenderer.render(
		terrain_layer,
		cave_grid,
		map_origin_cell,
		TERRAIN_SET_ID,
		TERRAIN_ID,
		rendered_cells
	)

	update_spawn_and_exit()

	if print_generation_info:
		print("generated cave with seed: ", generation_seed)
		print("main route points: ", route_result["route_points"].size())
		print("walkable surfaces: ", route_result["surfaces"].size())
		print("reachable surfaces: ", route_result["reachable_surfaces"].size())
		print("exit reachable: ", route_result["route_valid"])
		print("spawn cell: ", spawn_cell)
		print("exit cell: ", exit_cell)


# keeps the complete outer boundary solid
func apply_solid_border() -> void:
	var thickness: int = clampi(
		border_thickness,
		1,
		mini(cave_width, cave_height) / 2
	)

	for y in range(cave_height):
		for x in range(cave_width):
			if (
				x < thickness
				or x >= cave_width - thickness
				or y < thickness
				or y >= cave_height - thickness
			):
				cave_grid[y][x] = 1


# places the player and exit in their generated open cells
func update_spawn_and_exit() -> void:
	var spawn_tile: Vector2i = map_origin_cell + spawn_cell
	var exit_tile: Vector2i = map_origin_cell + exit_cell

	var spawn_position: Vector2 = terrain_layer.to_global(
		terrain_layer.map_to_local(spawn_tile)
	)

	var exit_position: Vector2 = terrain_layer.to_global(
		terrain_layer.map_to_local(exit_tile)
	)

	if player_spawn != null:
		player_spawn.global_position = spawn_position

	if player != null:
		player.global_position = spawn_position
		player.velocity = Vector2.ZERO
		player.reset_physics_interpolation()

	if dungeon_exit != null:
		dungeon_exit.global_position = exit_position


# returns the cave dimensions in pixels
func get_dungeon_size() -> Vector2:
	return Vector2(cave_width, cave_height) * TILE_SIZE
