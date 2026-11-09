
extends Node2D
class_name DungeonGenerator

enum DungeonType {
	VERTICAL,
	HORIZONTAL,
	MIXED
}

const TILE_SIZE: int = 32
const TERRAIN_SET_ID: int = 0
const TERRAIN_ID: int = 0

@export_group("dungeon configuration")
@export var dungeon_type: DungeonType = DungeonType.VERTICAL
@export_range(1, 10, 1) var difficulty: int = 1
@export var generate_on_ready: bool = true

@export_group("dungeon dimensions")
@export_range(10, 100, 1) var playable_width: int = 24
@export_range(10, 100, 1) var playable_height: int = 36

@export_group("boundary")
@export_range(1, 20, 1) var horizontal_border: int = 5
@export_range(1, 20, 1) var vertical_border: int = 4

@export_group("generation")
@export var random_seed: int = -1
@export_range(0.0, 1.0, 0.05) var platform_density: float = 0.45
@export_range(0, 10, 1) var max_branches: int = 2

@export_group("platform dimensions")
@export_range(2, 10, 1) var min_platform_width: int = 3
@export_range(2, 15, 1) var max_platform_width: int = 6

@export_group("movement constraints")
@export_range(1, 10, 1) var max_horizontal_gap_tiles: int = 1
@export_range(1, 10, 1) var max_vertical_gap_tiles: int = 1

@export_group("scene references")
@export var terrain_layer: TileMapLayer
@export var player: CharacterBody2D
@export var player_spawn: Marker2D
@export var dungeon_exit: Area2D

var rng: RandomNumberGenerator = RandomNumberGenerator.new()
var dungeon_grid: Array[Array] = []

# calculate the complete dimensions including the outer boundary
var total_width: int:
	get:
		return playable_width + horizontal_border * 2

var total_height: int:
	get:
		return playable_height + vertical_border * 2

# calculate the top left corner of the playable area
var playable_start: Vector2i:
	get:
		return Vector2i(horizontal_border, vertical_border)


func _ready() -> void:
	# initialize the random number generator
	if random_seed < 0:
		rng.randomize()
	else:
		rng.seed = random_seed

	# generate the dungeon when the scene starts
	if generate_on_ready:
		generate_dungeon()


func generate_dungeon() -> void:
	# verify that all required settings and references are valid
	if not validate_configuration():
		return

	# create the logical grid and its enclosing boundary
	initialize_grid()

	# create the guaranteed starting and ending platforms
	generate_reserved_platforms()

	# convert the logical grid into actual terrain tiles
	render_dungeon()

	# position the spawn and exit using the generated platforms
	update_spawn_and_exit()

	print("dungeon generated")
	print("dimensions: ", total_width, " x ", total_height)
	print("playable area: ", playable_width, " x ", playable_height)
	print("generation seed: ", rng.seed)


func validate_configuration() -> bool:
	# check that the required scene references exist
	if terrain_layer == null:
		push_error("terrain layer has not been assigned")
		return false
		
	if player == null:
		push_error("player reference has not been assigned")
		return false

	if player_spawn == null:
		push_error("player spawn has not been assigned")
		return false

	if dungeon_exit == null:
		push_error("dungeon exit has not been assigned")
		return false

	# check that the platform dimensions are valid
	if min_platform_width > max_platform_width:
		push_error("minimum platform width cannot exceed maximum")
		return false

	if min_platform_width > playable_width:
		push_error("minimum platform width exceeds playable width")
		return false

	# ensure the playable area is large enough for the reserved platforms
	if playable_width < 10 or playable_height < 10:
		push_error("playable dimensions are too small")
		return false

	return true


func initialize_grid() -> void:
	# create an empty grid using the complete dungeon dimensions
	dungeon_grid.clear()

	for y in range(total_height):
		var row: Array[int] = []

		for x in range(total_width):
			row.append(0)

		dungeon_grid.append(row)

	# fill the area outside the playable region with solid terrain
	generate_boundaries()


func generate_boundaries() -> void:
	# mark every cell outside the playable rectangle as solid
	for y in range(total_height):
		for x in range(total_width):
			var outside_playable_area: bool = (
				x < horizontal_border
				or x >= horizontal_border + playable_width
				or y < vertical_border
				or y >= vertical_border + playable_height
			)

			if outside_playable_area:
				dungeon_grid[y][x] = 1


func generate_reserved_platforms() -> void:
	# use a consistent platform width for the initial dungeon
	var platform_width: int = clampi(
		5,
		min_platform_width,
		mini(max_platform_width, playable_width)
	)

	# calculate the spawn platform near the bottom left
	var spawn_x: int = horizontal_border + 1
	var spawn_y: int = vertical_border + playable_height - 2

	# calculate the exit platform near the top right
	var exit_x: int = horizontal_border + playable_width - platform_width - 1
	var exit_y: int = vertical_border + 1

	# create the guaranteed spawn platform
	place_platform(spawn_x, spawn_y, platform_width)

	# create the guaranteed exit platform
	place_platform(exit_x, exit_y, platform_width)


func place_platform(start_x: int, y: int, platform_width: int) -> void:
	# place solid cells across the requested platform width
	for x in range(start_x, start_x + platform_width):
		if is_inside_playable_area(x, y):
			dungeon_grid[y][x] = 1


func is_inside_grid(x: int, y: int) -> bool:
	# check whether a coordinate exists within the complete grid
	return (
		x >= 0
		and x < total_width
		and y >= 0
		and y < total_height
	)


func is_inside_playable_area(x: int, y: int) -> bool:
	# prevent generated platforms from overwriting the boundary
	return (
		x >= horizontal_border
		and x < horizontal_border + playable_width
		and y >= vertical_border
		and y < vertical_border + playable_height
	)


func render_dungeon() -> void:
	# remove terrain left over from a previous generation
	terrain_layer.clear()

	var terrain_cells: Array[Vector2i] = []

	# collect every solid grid cell for terrain rendering
	for y in range(total_height):
		for x in range(total_width):
			if dungeon_grid[y][x] == 1:
				terrain_cells.append(Vector2i(x, y))

	# let the tileset choose the appropriate connected terrain tiles
	terrain_layer.set_cells_terrain_connect(
		terrain_cells,
		TERRAIN_SET_ID,
		TERRAIN_ID,
		true
	)


func update_spawn_and_exit() -> void:
	# calculate the center of the spawn platform
	var platform_width: int = clampi(
		5,
		min_platform_width,
		mini(max_platform_width, playable_width)
	)

	var spawn_x: int = horizontal_border + 1
	var spawn_y: int = vertical_border + playable_height - 2

	var exit_x: int = horizontal_border + playable_width - platform_width - 1
	var exit_y: int = vertical_border + 1

	# position the player just above the spawn platform
	var spawn_position: Vector2 = Vector2(
		(spawn_x + platform_width / 2.0) * TILE_SIZE,
		spawn_y * TILE_SIZE - 12.0
	)

	# position the exit above its platform
	var exit_position: Vector2 = Vector2(
		(exit_x + platform_width / 2.0) * TILE_SIZE,
		exit_y * TILE_SIZE - 16.0
	)

	# calculate the world position of the spawn and exit
	player_spawn.global_position = terrain_layer.to_global(spawn_position)
	dungeon_exit.global_position = terrain_layer.to_global(exit_position)

	# move the player onto the generated starting platform
	player.global_position = player_spawn.global_position
	player.velocity = Vector2.ZERO
