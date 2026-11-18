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
@export_range(1, 10, 1) var max_horizontal_gap_tiles: int = 2
@export_range(1, 10, 1) var max_vertical_gap_tiles: int = 2

@export_group("jump validation")
@export var player_half_width: float = 8.0
@export var player_half_height: float = 12.0
@export var jump_simulation_step: float = 1.0 / 60.0
@export var jump_safety_margin: float = 4.0

@export_group("rock formations")
@export var generate_rock_formations: bool = true
@export_range(0, 20, 1) var formation_count: int = 12
@export_range(1, 8, 1) var formation_depth: int = 6
@export_range(1, 10, 1) var formation_height: int = 7
@export_range(1, 8, 1) var formation_route_clearance: int = 4

@export_group("floating platforms")
@export var generate_floating_platforms: bool = true
@export_range(0, 40, 1) var floating_platform_count: int = 18
@export_range(2, 6, 1) var floating_platform_min_width: int = 2
@export_range(2, 8, 1) var floating_platform_max_width: int = 5

@export_group("optional branches")
@export var generate_optional_branches: bool = true
@export_range(1, 3, 1) var branch_platform_count: int = 2
@export_range(1, 10, 1) var branch_minimum_gap: int = 1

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

# stores optional platform paths
var optional_branches: Array[Array] = []

# stores positions where loot can be placed
var loot_positions: Array[Vector2i] = []

# stores the rows occupied by the main route
var protected_route_rows: Array[int] = []

var total_width: int:
	get:
		return playable_width + horizontal_border * 2

var total_height: int:
	get:
		return playable_height + vertical_border * 2


func _ready() -> void:
	if random_seed < 0:
		rng.randomize()
	else:
		rng.seed = random_seed

	if generate_on_ready:
		generate_dungeon()


func generate_dungeon() -> void:
	# abort if not validated
	if not validate_configuration():
		return

	var generation_succeeded: bool = false

	# clear any existing tiles/paths
	for attempt in range(40):
		main_path.clear()
		optional_branches.clear()
		loot_positions.clear()
		protected_route_rows.clear()

		initialize_grid()

		if not generate_main_path():
			print("attempt ", attempt + 1, ": main route generation failed")
			continue

		if generate_rock_formations:
			generate_formations()

		if generate_floating_platforms:
			generate_floating_platforms_pass()

		if generate_optional_branches:
			generate_branches()

		if not validate_main_path():
			print("attempt ", attempt + 1, ": main route validation failed")
			continue

		generation_succeeded = true
		print("accepted dungeon layout on attempt ", attempt + 1)
		break

	if not generation_succeeded:
		push_error("dungeon generation failed after all attempts")
		return

	render_dungeon()
	update_spawn_and_exit()

	print("dungeon generated")
	print("dimensions: ", total_width, " x ", total_height)
	print("main path platforms: ", main_path.size())
	print("optional branches: ", optional_branches.size())
	print("loot locations: ", loot_positions.size())
	print("generation seed: ", rng.seed)

# validation & error handling
func validate_configuration() -> bool:
	if terrain_layer == null or player == null:
		push_error("terrain layer or player reference is missing")
		return false

	if player_spawn == null or dungeon_exit == null:
		push_error("spawn or exit reference is missing")
		return false

	if min_platform_width > max_platform_width:
		push_error("minimum platform width cannot exceed maximum")
		return false

	if min_platform_width > playable_width:
		push_error("minimum platform width exceeds playable width")
		return false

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

	return true


# grid initialization
func initialize_grid() -> void:
	dungeon_grid.clear()

	for y in range(total_height):
		var row: Array[int] = []

		for x in range(total_width):
			row.append(0)

		dungeon_grid.append(row)

	generate_boundaries()


func generate_boundaries() -> void:
	for y in range(total_height):
		for x in range(total_width):
			if not is_inside_playable_area(x, y):
				dungeon_grid[y][x] = 1


# main accessible route generation
func generate_main_path() -> bool:
	var spawn_y: int = vertical_border + playable_height - 2
	var exit_y: int = vertical_border + 4

	var current_platform: Dictionary = {
		"x": horizontal_border + 1,
		"y": spawn_y,
		"width": get_random_platform_width()
	}

	main_path.append(current_platform)
	
	place_platform(
		int(current_platform["x"]),
		int(current_platform["y"]),
		int(current_platform["width"])
	)

	while int(current_platform["y"]) > exit_y:
		var current_y: int = int(current_platform["y"])
		var next_y: int = maxi(
			exit_y,
			current_y - max_vertical_gap_tiles
		)	

		var next_width: int = get_random_platform_width()

		if next_y == exit_y:
			next_width = clampi(
				5,
				min_platform_width,
				mini(max_platform_width, playable_width)
			)

		var next_x: int = find_reachable_platform_x(
			current_platform,
			next_width,
			next_y
		)

		if next_x == -1:
			main_path.clear()
			return false

		var next_platform: Dictionary = {
			"x": next_x,
			"y": next_y,
			"width": next_width
		}

		place_platform(next_x, next_y, next_width)

		# reject a platform if it blocks the jump
		# ensures player can access higher platform
		if main_path.size() >= 2:
			var previous_source: Dictionary = main_path[
				main_path.size() - 2
			]
			var previous_target: Dictionary = current_platform

			# if jump not clear remove patform
			if not is_jump_clear(
				previous_source,
				int(previous_target["x"]),
				int(previous_target["width"]),
				int(previous_target["y"])
			):
				remove_platform(next_x, next_y, next_width)
				main_path.clear()
				return false

		main_path.append(next_platform)
		current_platform = next_platform

	for platform in main_path:
		var route_y: int = int(platform["y"])

		if not protected_route_rows.has(route_y):
			protected_route_rows.append(route_y)

	return validate_main_path()

# looks thru candidates and accepts/rejects specific platforms
func find_reachable_platform_x(
	previous_platform: Dictionary,
	next_width: int,
	next_y: int
) -> int:
	var previous_x: int = int(previous_platform["x"])
	var previous_width: int = int(previous_platform["width"])

	var candidates: Array[int] = []

	var minimum_x: int = horizontal_border
	var maximum_x: int = horizontal_border + playable_width - next_width

	for candidate_x in range(minimum_x, maximum_x + 1):
		var gap: float = get_platform_gap(
			previous_x,
			previous_width,
			candidate_x,
			next_width
		)

		if gap > float(max_horizontal_gap_tiles * TILE_SIZE):
			continue
			
		# check platform star & end x
		if not has_valid_platform_alignment(
			previous_platform,
			candidate_x,
			next_width
		):
			continue

		var candidate: Dictionary = {
			"x": candidate_x,
			"y": next_y,
			"width": next_width
		}

		if not is_jump_clear(
			previous_platform,
			candidate_x,
			next_width,
			next_y
		):
			continue

		candidates.append(candidate_x)

	if candidates.is_empty():
		return -1

	candidates.shuffle()

	return candidates[0]


func get_horizontal_jump_reach(vertical_rise: float) -> float:
	var jump_speed: float = absf(float(player.get("jump_velocity")))
	var gravity_value: float = float(player.get("gravity"))
	var run_speed: float = float(player.get("platformer_run_speed"))

	var maximum_jump_height: float = (
		jump_speed * jump_speed
	) / (2.0 * gravity_value)

	if vertical_rise >= maximum_jump_height:
		return 0.0

	var discriminant: float = (
		jump_speed * jump_speed
		- 2.0 * gravity_value * vertical_rise
	)

	# calculate the time available while jumpin above the target
	var ascending_time: float = (
		jump_speed - sqrt(discriminant)
	) / gravity_value

	return run_speed * ascending_time

# calculates gap between platforms
func get_platform_gap(
	first_x: int,
	first_width: int,
	second_x: int,
	second_width: int
) -> float:
	if second_x >= first_x + first_width:
		return float(second_x - (first_x + first_width)) * TILE_SIZE

	if first_x >= second_x + second_width:
		return float(first_x - (second_x + second_width)) * TILE_SIZE

	return 0.0
	

# checks if two platforms one above the other dont start and end at the same x
# so that the player is able to jump up
func has_valid_platform_alignment(
	previous_platform: Dictionary,
	next_x: int,
	next_width: int
) -> bool:
	var previous_x: int = int(previous_platform["x"])
	var previous_width: int = int(previous_platform["width"])

	var previous_end: int = previous_x + previous_width
	var next_end: int = next_x + next_width

	if next_x == previous_x:
		return false

	if next_end == previous_end:
		return false

	return true



func get_random_platform_width() -> int:
	return rng.randi_range(
		min_platform_width,
		mini(max_platform_width, playable_width)
	)


func place_platform(start_x: int, y: int, platform_width: int) -> void:
	for x in range(start_x, start_x + platform_width):
		if is_inside_playable_area(x, y):
			dungeon_grid[y][x] = 1


func remove_platform(start_x: int, y: int, platform_width: int) -> void:
	for x in range(start_x, start_x + platform_width):
		if is_inside_playable_area(x, y):
			dungeon_grid[y][x] = 0


# main route validation
func validate_main_path() -> bool:
	if main_path.size() < 2:
		return false

	for index in range(main_path.size() - 1):
		var source_platform: Dictionary = main_path[index]
		var target_platform: Dictionary = main_path[index + 1]

		# checks if jump can be performed
		if not is_jump_clear(
			source_platform,
			int(target_platform["x"]),
			int(target_platform["width"]),
			int(target_platform["y"])
		):
			print("route validation failed between platforms ", index, " and ", index + 1)
			print("source: ", source_platform, " target: ", target_platform)
			return false

	return true


# rock formations
func generate_formations() -> void:
	var generated_count: int = 0
	var attempts: int = 0
	var maximum_attempts: int = formation_count * 15

	while generated_count < formation_count and attempts < maximum_attempts:
		attempts += 1

		var formation_type: int = rng.randi_range(0, 2)
		var cells: Array[Vector2i] = []

		var height: int = rng.randi_range(
			3,
			maxi(3, formation_height)
		)

		var depth: int = rng.randi_range(
			3,
			maxi(3, formation_depth)
		)

		if formation_type == 0:
			# grow from the left wall
			var start_y: int = rng.randi_range(
				vertical_border + 2,
				vertical_border + playable_height - height - 2
			)

			for row in range(height):
				var row_depth: int = rng.randi_range(
					maxi(1, depth - 2),
					depth
				)

				for column in range(row_depth):
					cells.append(Vector2i(
						horizontal_border + column,
						start_y + row
					))

		elif formation_type == 1:
			# grow from the right wall
			var start_y: int = rng.randi_range(
				vertical_border + 2,
				vertical_border + playable_height - height - 2
			)

			for row in range(height):
				var row_depth: int = rng.randi_range(
					maxi(1, depth - 2),
					depth
				)

				for column in range(row_depth):
					cells.append(Vector2i(
						horizontal_border + playable_width - 1 - column,
						start_y + row
					))

		else:
			# hang from the ceiling
			var start_x: int = rng.randi_range(
				horizontal_border + 1,
				horizontal_border + playable_width - depth - 1
			)

			for column in range(depth):
				var column_height: int = rng.randi_range(
					1,
					height
				)

				for row in range(column_height):
					cells.append(Vector2i(
						start_x + column,
						vertical_border + row
					))

		if try_add_terrain_cells(cells):
			generated_count += 1

	print("rock formations generated: ", generated_count)


# generate platform formations
func generate_floating_platforms_pass() -> void:
	var generated_count: int = 0
	var attempts: int = 0
	var maximum_attempts: int = floating_platform_count * 15

	while generated_count < floating_platform_count and attempts < maximum_attempts:
		attempts += 1

		var platform_width: int = rng.randi_range(
			floating_platform_min_width,
			floating_platform_max_width
		)

		var start_x: int = rng.randi_range(
			horizontal_border + 1,
			horizontal_border + playable_width - platform_width - 1
		)

		var start_y: int = rng.randi_range(
			vertical_border + 2,
			vertical_border + playable_height - 2
		)

		var cells: Array[Vector2i] = []

		for x in range(platform_width):
			cells.append(Vector2i(
				start_x + x,
				start_y
			))

		if try_add_terrain_cells(cells):
			generated_count += 1

	print("floating platforms generated: ", generated_count)


func try_add_terrain_cells(cells: Array[Vector2i]) -> bool:
	var added_cells: Array[Vector2i] = []

	for cell in cells:
		if not is_inside_playable_area(cell.x, cell.y):
			continue

		if dungeon_grid[cell.y][cell.x] == 1:
			continue

		dungeon_grid[cell.y][cell.x] = 1
		added_cells.append(cell)

	if added_cells.is_empty():
		return false

	# keep the formation only if the main route remains accessible
	if validate_main_path():
		return true

	# undo the formation if it blocks the main route
	for cell in added_cells:
		dungeon_grid[cell.y][cell.x] = 0

	return false



func is_near_main_platform(x: int, y: int) -> bool:
	for platform in main_path:
		var platform_x: int = int(platform["x"])
		var platform_y: int = int(platform["y"])
		var platform_width: int = int(platform["width"])

		var horizontal_distance: int = 0

		if x < platform_x:
			horizontal_distance = platform_x - x
		elif x >= platform_x + platform_width:
			horizontal_distance = x - (platform_x + platform_width - 1)

		if horizontal_distance <= 2 and abs(y - platform_y) <= 2:
			return true

	return false


# extra branches outside of main route
func generate_branches() -> void:
	if main_path.size() < 3:
		return

	var possible_sources: Array[int] = []

	for index in range(1, main_path.size() - 1):
		possible_sources.append(index)

	possible_sources.shuffle()

	var branches_to_create: int = mini(
		max_branches,
		possible_sources.size()
	)

	for branch_index in range(branches_to_create):
		var source_platform: Dictionary = main_path[
			possible_sources[branch_index]
		]

		var branch: Array[Dictionary] = generate_branch_from(source_platform)

		if branch.is_empty():
			continue

		optional_branches.append(branch)

		var endpoint: Dictionary = branch.back()
		var loot_x: int = (
			int(endpoint["x"]) + int(endpoint["width"]) / 2
		)
		var loot_y: int = int(endpoint["y"]) - 1

		loot_positions.append(Vector2i(loot_x, loot_y))


func generate_branch_from(source_platform: Dictionary) -> Array[Dictionary]:
	var branch: Array[Dictionary] = []
	var current_platform: Dictionary = source_platform

	var source_center: float = (
		float(source_platform["x"])
		+ float(source_platform["width"]) / 2.0
	)

	var grow_right: bool = (
		source_center < horizontal_border + playable_width / 2.0
	)

	for platform_index in range(branch_platform_count):
		var next_y: int = int(current_platform["y"]) - 1

		if next_y <= vertical_border:
			break

		var next_width: int = get_random_platform_width()
		var next_x: int = find_branch_platform_x(
			current_platform,
			next_width,
			next_y,
			grow_right
		)

		if next_x == -1:
			break

		var next_platform: Dictionary = {
			"x": next_x,
			"y": next_y,
			"width": next_width
		}

		place_platform(next_x, next_y, next_width)

		if not is_jump_clear(
			current_platform,
			next_x,
			next_width,
			next_y
		):
			remove_platform(next_x, next_y, next_width)
			break

		branch.append(next_platform)
		current_platform = next_platform

	return branch


func find_branch_platform_x(
	previous_platform: Dictionary,
	next_width: int,
	next_y: int,
	grow_right: bool
) -> int:
	var previous_x: int = int(previous_platform["x"])
	var previous_width: int = int(previous_platform["width"])

	var candidates: Array[int] = []

	var minimum_x: int = horizontal_border
	var maximum_x: int = horizontal_border + playable_width - next_width

	for candidate_x in range(minimum_x, maximum_x + 1):
		if grow_right and candidate_x <= previous_x:
			continue

		if not grow_right and candidate_x >= previous_x:
			continue

		var gap: float = get_platform_gap(
			previous_x,
			previous_width,
			candidate_x,
			next_width
		)

		if gap < float(branch_minimum_gap * TILE_SIZE):
			continue

		if gap > float(max_horizontal_gap_tiles * TILE_SIZE):
			continue
		
		# check x start & end of platforms
		if not has_valid_platform_alignment(
			previous_platform,
			candidate_x,
			next_width
		):
			continue

		if not is_jump_clear(
			previous_platform,
			candidate_x,
			next_width,
			next_y
		):
			continue

		candidates.append(candidate_x)

	if candidates.is_empty():
		return -1

	candidates.shuffle()
	return candidates[0]


# jump simulation
# allows calculation of viable platfrom heights
# avoids player getting stuck when generated levels are not accessible
func is_jump_clear(
	source_platform: Dictionary,
	target_x: int,
	target_width: int,
	target_y: int
) -> bool:
	var source_x: int = int(source_platform["x"])
	var source_y: int = int(source_platform["y"])
	var source_width: int = int(source_platform["width"])

	var source_center: float = (
		float(source_x) + float(source_width) / 2.0
	) * TILE_SIZE

	var target_center: float = (
		float(target_x) + float(target_width) / 2.0
	) * TILE_SIZE

	var direction: float = sign(target_center - source_center)

	if direction == 0.0:
		return false

	var start_x: float

	if direction > 0.0:
		start_x = (
			float(source_x + source_width) * TILE_SIZE
			- player_half_width - 1.0
		)
	else:
		start_x = (
			float(source_x) * TILE_SIZE
			+ player_half_width + 1.0
		)

	var target_landing_x: float

	if direction > 0.0:
		target_landing_x = (
			float(target_x) * TILE_SIZE
			+ player_half_width
			+ jump_safety_margin
		)
	else:
		target_landing_x = (
			float(target_x + target_width) * TILE_SIZE
			- player_half_width
			- jump_safety_margin
		)

	var target_surface_y: float = float(target_y * TILE_SIZE)

	var position: Vector2 = Vector2(
		start_x,
		float(source_y * TILE_SIZE) - player_half_height
	)

	var vertical_speed: float = float(player.get("jump_velocity"))
	var gravity_value: float = float(player.get("gravity"))
	var horizontal_speed: float = float(
		player.get("platformer_run_speed")
	)

	var elapsed_time: float = 0.0

	while elapsed_time < 2.0:
		var delta: float = jump_simulation_step

		# simulate the same horizontal and vertical movement as the player
		position.x += direction * horizontal_speed * delta
		position.y += vertical_speed * delta
		vertical_speed += gravity_value * delta

		elapsed_time += delta

		if not is_body_inside_playable_area(position):
			return false

		var feet_position: float = position.y + player_half_height

		# check whether the player lands on the target from above
		if vertical_speed > 0.0 and feet_position >= target_surface_y:
			var target_left: float = float(target_x * TILE_SIZE)
			var target_right: float = float(
				(target_x + target_width) * TILE_SIZE
			)

			var player_left: float = position.x - player_half_width
			var player_right: float = position.x + player_half_width

			return (
				player_right > target_left
				and player_left < target_right
			)

		if is_body_blocked(position):
			return false

		if (
			direction > 0.0
			and position.x >= target_landing_x + TILE_SIZE
		):
			return false

		if (
			direction < 0.0
			and position.x <= target_landing_x - TILE_SIZE
		):
			return false

	return false

# checks if player is being blocked
func is_body_blocked(position: Vector2) -> bool:
	var left: float = position.x - player_half_width
	var right: float = position.x + player_half_width
	var top: float = position.y - player_half_height
	var bottom: float = position.y + player_half_height

	var start_x: int = floori(left / TILE_SIZE)
	var end_x: int = floori((right - 0.01) / TILE_SIZE)
	var start_y: int = floori(top / TILE_SIZE)
	var end_y: int = floori((bottom - 0.01) / TILE_SIZE)

	for y in range(start_y, end_y + 1):
		for x in range(start_x, end_x + 1):
			if not is_inside_grid(x, y):
				return true

			if dungeon_grid[y][x] == 1:
				return true

	return false


func is_body_inside_playable_area(position: Vector2) -> bool:
	var left: float = position.x - player_half_width
	var right: float = position.x + player_half_width
	var top: float = position.y - player_half_height
	var bottom: float = position.y + player_half_height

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


# rendering and scene placement
func is_inside_playable_area(x: int, y: int) -> bool:
	return (
		x >= horizontal_border
		and x < horizontal_border + playable_width
		and y >= vertical_border
		and y < vertical_border + playable_height
	)


func is_inside_grid(x: int, y: int) -> bool:
	return (
		x >= 0
		and x < total_width
		and y >= 0
		and y < total_height
	)

# main rendering function
func render_dungeon() -> void:
	# clear any existing terrrain
	terrain_layer.clear()

	var terrain_cells: Array[Vector2i] = []

	for y in range(total_height):
		for x in range(total_width):
			if dungeon_grid[y][x] == 1:
				terrain_cells.append(Vector2i(x, y))

	terrain_layer.set_cells_terrain_connect(
		terrain_cells,
		TERRAIN_SET_ID,
		TERRAIN_ID,
		true
	)

# ensures spawn & exit areas are accessible
func update_spawn_and_exit() -> void:
	if main_path.is_empty():
		return

	var spawn_platform: Dictionary = main_path.front()
	var exit_platform: Dictionary = main_path.back()

	var spawn_position: Vector2 = Vector2(
		(
			float(spawn_platform["x"])
			+ float(spawn_platform["width"]) / 2.0
		) * TILE_SIZE,
		float(spawn_platform["y"]) * TILE_SIZE - 12.0
	)

	var exit_position: Vector2 = Vector2(
		(
			float(exit_platform["x"])
			+ float(exit_platform["width"]) / 2.0
		) * TILE_SIZE,
		float(exit_platform["y"]) * TILE_SIZE - 16.0
	)

	player_spawn.global_position = terrain_layer.to_global(
		spawn_position
	)

	dungeon_exit.global_position = terrain_layer.to_global(
		exit_position
	)

	player.global_position = player_spawn.global_position
	player.velocity = Vector2.ZERO
