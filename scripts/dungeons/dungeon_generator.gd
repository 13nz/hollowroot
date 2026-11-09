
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

@export_group("jump validation")
@export var player_half_width: float = 8.0
@export var player_half_height: float = 12.0
@export var jump_simulation_step: float = 1.0 / 60.0
@export var jump_safety_margin: float = 4.0

@export_group("scene references")
@export var terrain_layer: TileMapLayer
@export var player: CharacterBody2D
@export var player_spawn: Marker2D
@export var dungeon_exit: Area2D

var rng: RandomNumberGenerator = RandomNumberGenerator.new()

# stores the logical dungeon grid
var dungeon_grid: Array[Array] = []

# stores the platforms that form the guaranteed main route
var main_path: Array[Dictionary] = []

var total_width: int:
	get:
		return playable_width + horizontal_border * 2

var total_height: int:
	get:
		return playable_height + vertical_border * 2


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

	# reset previous generation data
	main_path.clear()

	# create the logical grid and its enclosing boundary
	initialize_grid()

	# generate the guaranteed route between spawn and exit
	generate_main_path()

	# convert the logical grid into actual terrain tiles
	render_dungeon()

	# position the spawn and exit using the generated platforms
	update_spawn_and_exit()

	print("dungeon generated")
	print("dimensions: ", total_width, " x ", total_height)
	print("main path platforms: ", main_path.size())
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

	if playable_width < 10 or playable_height < 10:
		push_error("playable dimensions are too small")
		return false

	# check that the player has the required movement properties
	if player.get("jump_velocity") == null:
		push_error("player jump velocity could not be found")
		return false

	if player.get("gravity") == null:
		push_error("player gravity could not be found")
		return false

	if player.get("platformer_run_speed") == null:
		push_error("player platformer run speed could not be found")
		return false

	if float(player.get("jump_velocity")) >= 0.0:
		push_error("player jump velocity must be negative")
		return false

	if float(player.get("gravity")) <= 0.0:
		push_error("player gravity must be positive")
		return false

	if max_vertical_gap_tiles < 1:
		push_error("vertical gap must be at least one tile")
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


func generate_main_path() -> void:
	# calculate the starting and ending platform positions
	var spawn_y: int = vertical_border + playable_height - 2
	var exit_y: int = vertical_border + 1

	# create the initial platform near the bottom left
	var current_platform: Dictionary = {
		"x": horizontal_border + 1,
		"y": spawn_y,
		"width": get_random_platform_width()
	}

	# add the starting platform to the route
	main_path.append(current_platform)
	place_platform(
		int(current_platform["x"]),
		int(current_platform["y"]),
		int(current_platform["width"])
	)

	# keep generating platforms until the exit height is reached
	while int(current_platform["y"]) > exit_y:
		var current_y: int = int(current_platform["y"])
		var next_y: int = maxi(
			exit_y,
			current_y - max_vertical_gap_tiles
		)

		# calculate the vertical distance of the next jump
		var vertical_rise: float = float(
			current_y - next_y
		) * TILE_SIZE

		# calculate the maximum horizontal distance for this jump
		var horizontal_reach: float = get_horizontal_jump_reach(
			vertical_rise
		)

		# limit the jump distance to the configured maximum gap
		var allowed_gap: float = minf(
			horizontal_reach,
			float(max_horizontal_gap_tiles * TILE_SIZE)
		)

		# use a fixed width for the exit platform
		var next_width: int = get_random_platform_width()

		# keep the exit platform wide enough to land on
		if next_y == exit_y:
			next_width = clampi(
				5,
				min_platform_width,
				mini(max_platform_width, playable_width)
			)

		# find a reachable position for the next platform
		var next_x: int = find_reachable_platform_x(
			current_platform,
			next_width,
			allowed_gap
		)

		# stop generation if no valid platform position exists
		if next_x == -1:
			push_error("could not generate a reachable main path platform")
			return

		# create the next platform in the route
		var next_platform: Dictionary = {
			"x": next_x,
			"y": next_y,
			"width": next_width
		}

		main_path.append(next_platform)

		# add the platform to the logical dungeon grid
		place_platform(next_x, next_y, next_width)

		current_platform = next_platform


func get_horizontal_jump_reach(vertical_rise: float) -> float:
	# read the movement physics directly from the player
	var jump_speed: float = absf(float(player.get("jump_velocity")))
	var gravity_value: float = float(player.get("gravity"))
	var run_speed: float = float(player.get("platformer_run_speed"))

	# calculate the theoretical maximum jump height
	var maximum_jump_height: float = (
		jump_speed * jump_speed
	) / (2.0 * gravity_value)

	# reject jumps that exceed the player's vertical reach
	if vertical_rise >= maximum_jump_height:
		return 0.0

	# calculate the time until the player reaches the target height
	var discriminant: float = (
		jump_speed * jump_speed
		- 2.0 * gravity_value * vertical_rise
	)

	var flight_time: float = (
		jump_speed + sqrt(discriminant)
	) / gravity_value

	# calculate horizontal distance using running speed
	var horizontal_distance: float = run_speed * flight_time

	# include the additional distance provided by an air dash
	var dash_speed: float = float(player.get("dash_speed"))
	var dash_duration: float = float(player.get("dash_duration"))

	var dash_bonus: float = maxf(
		0.0,
		dash_speed - run_speed
	) * dash_duration

	# leave a safety margin for collision and movement precision
	return maxf(
		0.0,
		horizontal_distance + dash_bonus - 16.0
	)


func find_reachable_platform_x(
	previous_platform: Dictionary,
	next_width: int,
	allowed_gap: float
) -> int:
	# retrieve the previous platform dimensions
	var previous_x: int = int(previous_platform["x"])
	var previous_width: int = int(previous_platform["width"])

	# define the valid horizontal range
	var minimum_x: int = horizontal_border
	var maximum_x: int = (
		horizontal_border + playable_width - next_width
	)

	var candidates: Array[int] = []

	# calculate the previous platform center
	var previous_center: float = (
		previous_x + previous_width / 2.0
	)

	# test every possible horizontal position
	for candidate_x in range(minimum_x, maximum_x + 1):
		# calculate the candidate platform center
		var candidate_center: float = (
			candidate_x + next_width / 2.0
		)

		# calculate horizontal movement between platform centers
		var horizontal_shift: float = absf(
			candidate_center - previous_center
		)

		# reject positions that barely change the horizontal position
		if horizontal_shift < 3.0:
			continue

		# calculate the distance between platform edges
		var horizontal_gap: float = get_platform_gap(
			previous_x,
			previous_width,
			candidate_x,
			next_width
		)

		# reject platforms that are too close or too far away
		if horizontal_gap < TILE_SIZE:
			continue

		if horizontal_gap > allowed_gap:
			continue

		# reject positions that cannot be reached without obstruction
		if not is_jump_clear(
			previous_platform,
			candidate_x,
			next_width,
			int(previous_platform["y"]) - max_vertical_gap_tiles
		):
			continue

		candidates.append(candidate_x)

	# return failure when no valid position exists
	if candidates.is_empty():
		return -1

	# select a random valid position
	return candidates[rng.randi_range(0, candidates.size() - 1)]

func get_platform_gap(
	first_x: int,
	first_width: int,
	second_x: int,
	second_width: int
) -> float:
	# calculate the distance between the two platform edges
	if second_x >= first_x + first_width:
		return float(
			second_x - (first_x + first_width)
		) * TILE_SIZE

	if first_x >= second_x + second_width:
		return float(
			first_x - (second_x + second_width)
		) * TILE_SIZE

	# overlapping platforms have no horizontal gap
	return 0.0


func get_random_platform_width() -> int:
	# select a random width within the configured limits
	return rng.randi_range(
		min_platform_width,
		mini(max_platform_width, playable_width)
	)


func place_platform(start_x: int, y: int, platform_width: int) -> void:
	# place solid cells across the requested platform width
	for x in range(start_x, start_x + platform_width):
		if is_inside_playable_area(x, y):
			dungeon_grid[y][x] = 1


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
	# retrieve the first and last platforms in the main route
	var spawn_platform: Dictionary = main_path.front()
	var exit_platform: Dictionary = main_path.back()

	# calculate the center of the spawn platform
	var spawn_position: Vector2 = Vector2(
		(
			float(spawn_platform["x"])
			+ float(spawn_platform["width"]) / 2.0
		) * TILE_SIZE,
		float(spawn_platform["y"]) * TILE_SIZE - 12.0
	)

	# calculate the center of the exit platform
	var exit_position: Vector2 = Vector2(
		(
			float(exit_platform["x"])
			+ float(exit_platform["width"]) / 2.0
		) * TILE_SIZE,
		float(exit_platform["y"]) * TILE_SIZE - 16.0
	)

	# convert local tile positions into world positions
	player_spawn.global_position = terrain_layer.to_global(
		spawn_position
	)

	dungeon_exit.global_position = terrain_layer.to_global(
		exit_position
	)

	# move the player onto the generated starting platform
	player.global_position = player_spawn.global_position
	player.velocity = Vector2.ZERO

func is_jump_clear(
	source_platform: Dictionary,
	target_x: int,
	target_width: int,
	target_y: int
) -> bool:
	# retrieve the source platform dimensions
	var source_x: int = int(source_platform["x"])
	var source_y: int = int(source_platform["y"])
	var source_width: int = int(source_platform["width"])

	# determine the direction of the jump
	var source_center: float = (
		source_x + source_width / 2.0
	) * TILE_SIZE

	var target_center: float = (
		target_x + target_width / 2.0
	) * TILE_SIZE

	var direction: float = sign(target_center - source_center)

	if direction == 0.0:
		return false

	# start near the edge of the source platform
	var start_x: float

	if direction > 0.0:
		start_x = (
			source_x + source_width
		) * TILE_SIZE - player_half_width - 1.0
	else:
		start_x = (
			source_x * TILE_SIZE
		) + player_half_width + 1.0

	# calculate the target landing position
	var target_landing_x: float

	if direction > 0.0:
		target_landing_x = (
			target_x * TILE_SIZE
			+ player_half_width
			+ jump_safety_margin
		)
	else:
		target_landing_x = (
			(target_x + target_width) * TILE_SIZE
			- player_half_width
			- jump_safety_margin
		)

	# calculate the target platform height
	var target_surface_y: float = target_y * TILE_SIZE

	# initialize the jump simulation
	var position: Vector2 = Vector2(
		start_x,
		source_y * TILE_SIZE - player_half_height
	)

	var vertical_speed: float = float(player.get("jump_velocity"))
	var gravity_value: float = float(player.get("gravity"))
	var horizontal_speed: float = float(
		player.get("platformer_run_speed")
	)

	var elapsed_time: float = 0.0
	var maximum_time: float = 2.0

	# simulate the jump until landing or failure
	while elapsed_time < maximum_time:
		var delta: float = jump_simulation_step

		# move horizontally toward the target landing position
		position.x = move_toward(
			position.x,
			target_landing_x,
			horizontal_speed * delta
		)

		# apply vertical movement and gravity
		position.y += vertical_speed * delta
		vertical_speed += gravity_value * delta

		elapsed_time += delta

		# reject jumps that leave the playable area
		if not is_body_inside_playable_area(position):
			return false

		# reject jumps that collide with existing terrain
		if is_body_blocked(position):
			return false

		# check whether the player has reached the target surface
		var feet_position: float = (
			position.y + player_half_height
		)

		if (
			vertical_speed > 0.0
			and feet_position >= target_surface_y
		):
			# check horizontal overlap with the target platform
			var target_left: float = target_x * TILE_SIZE
			var target_right: float = (
				(target_x + target_width) * TILE_SIZE
			)

			var player_left: float = (
				position.x - player_half_width
			)

			var player_right: float = (
				position.x + player_half_width
			)

			return (
				player_right > target_left
				and player_left < target_right
			)

	return false


func is_body_blocked(position: Vector2) -> bool:
	# calculate the player's bounding rectangle
	var left: float = position.x - player_half_width
	var right: float = position.x + player_half_width
	var top: float = position.y - player_half_height
	var bottom: float = position.y + player_half_height

	# identify all grid cells occupied by the player
	var start_x: int = floori(left / TILE_SIZE)
	var end_x: int = floori((right - 0.01) / TILE_SIZE)
	var start_y: int = floori(top / TILE_SIZE)
	var end_y: int = floori((bottom - 0.01) / TILE_SIZE)

	# check each occupied cell for solid terrain
	for y in range(start_y, end_y + 1):
		for x in range(start_x, end_x + 1):
			if not is_inside_grid(x, y):
				return true

			if dungeon_grid[y][x] == 1:
				return true

	return false


func is_body_inside_playable_area(position: Vector2) -> bool:
	# calculate the player's bounding rectangle
	var left: float = position.x - player_half_width
	var right: float = position.x + player_half_width
	var top: float = position.y - player_half_height
	var bottom: float = position.y + player_half_height

	# calculate the playable world boundaries
	var minimum_x: float = horizontal_border * TILE_SIZE
	var maximum_x: float = (
		horizontal_border + playable_width
	) * TILE_SIZE

	var minimum_y: float = vertical_border * TILE_SIZE
	var maximum_y: float = (
		vertical_border + playable_height
	) * TILE_SIZE

	return (
		left >= minimum_x
		and right <= maximum_x
		and top >= minimum_y
		and bottom <= maximum_y
	)

func is_inside_grid(x: int, y: int) -> bool:
	# check whether a coordinate exists within the complete grid
	return (
		x >= 0
		and x < total_width
		and y >= 0
		and y < total_height
	)
