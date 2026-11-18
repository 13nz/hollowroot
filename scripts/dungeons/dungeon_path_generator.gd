extends RefCounted
class_name DungeonPathGenerator

# shared generation data is supplied by the main generator
var grid: Array[Array] = []
var settings: Dictionary = {}
var rng: RandomNumberGenerator
var jump_test: Callable


func configure(
	dungeon_grid: Array[Array],
	generation_settings: Dictionary,
	random_generator: RandomNumberGenerator,
	jump_validator: Callable
) -> void:
	grid = dungeon_grid
	settings = generation_settings
	rng = random_generator
	jump_test = jump_validator


func generate_main_path() -> Array[Dictionary]:
	var main_path: Array[Dictionary] = []
	var protected_rows: Array[int] = []

	var horizontal_border: int = int(settings["horizontal_border"])
	var vertical_border: int = int(settings["vertical_border"])
	var playable_width: int = int(settings["playable_width"])
	var playable_height: int = int(settings["playable_height"])
	var max_vertical_gap: int = int(settings["max_vertical_gap_tiles"])
	var min_width: int = int(settings["min_platform_width"])
	var max_width: int = int(settings["max_platform_width"])

	var spawn_y: int = vertical_border + playable_height - 2
	var exit_y: int = vertical_border + 4

	var current_platform: Dictionary = {
		"x": horizontal_border + 1,
		"y": spawn_y,
		"width": get_random_platform_width()
	}

	main_path.append(current_platform)
	place_platform(int(current_platform["x"]), spawn_y, int(current_platform["width"]))

	# controls the preferred horizontal direction of the main route
	var preferred_horizontal_direction: int = (
		1 if rng.randf() < 0.5 else -1
	)
	var platforms_in_direction: int = 0
	var direction_change_interval: int = rng.randi_range(2, 3)
	
	while int(current_platform["y"]) > exit_y:
		var current_y: int = int(current_platform["y"])
		var next_y: int = maxi(exit_y, current_y - max_vertical_gap)
		var next_width: int = get_random_platform_width()

		if next_y == exit_y:
			next_width = clampi(5, min_width, mini(max_width, playable_width))

		var next_x: int = find_reachable_platform_x(
			current_platform,
			next_width,
			next_y,
			preferred_horizontal_direction
		)

		if next_x == -1:
			clear_platforms(main_path)
			return []
			

		var next_platform: Dictionary = {
			"x": next_x,
			"y": next_y,
			"width": next_width
		}

		place_platform(next_x, next_y, next_width)

		# reject geometry that obstructs the previous jump in the route
		if main_path.size() >= 2:
			var previous_source: Dictionary = main_path[main_path.size() - 2]
			var previous_target: Dictionary = current_platform

			if not jump_test.call(
				previous_source,
				int(previous_target["x"]),
				int(previous_target["width"]),
				int(previous_target["y"])
			):
				remove_platform(next_x, next_y, next_width)
				clear_platforms(main_path)
				return []

		main_path.append(next_platform)
		current_platform = next_platform
		
		# periodically encourage the route to change horizontal direction
		platforms_in_direction += 1

		if platforms_in_direction >= direction_change_interval:
			preferred_horizontal_direction *= -1
			platforms_in_direction = 0
			direction_change_interval = rng.randi_range(2, 3)

	for platform in main_path:
		var route_y: int = int(platform["y"])
		if not protected_rows.has(route_y):
			protected_rows.append(route_y)

	return main_path




func find_reachable_platform_x(
	previous_platform: Dictionary,
	next_width: int,
	next_y: int,
	previous_direction: int = 0
) -> int:
	var previous_x: int = int(previous_platform["x"])
	var previous_width: int = int(previous_platform["width"])
	var candidates: Array[int] = []

	var minimum_x: int = int(settings["horizontal_border"])
	var maximum_x: int = (
		minimum_x + int(settings["playable_width"]) - next_width
	)

	var maximum_gap: float = (
		float(int(settings["max_horizontal_gap_tiles"]))
		* float(settings["tile_size"])
	)

	# collect every candidate that passes the existing movement checks
	for candidate_x in range(minimum_x, maximum_x + 1):
		var gap: float = get_platform_gap(
			previous_x,
			previous_width,
			candidate_x,
			next_width
		)

		if gap > maximum_gap:
			continue

		if not has_valid_platform_alignment(
			previous_platform,
			candidate_x,
			next_width
		):
			continue

		if not jump_test.call(
			previous_platform,
			candidate_x,
			next_width,
			next_y
		):
			continue

		candidates.append(candidate_x)

	if candidates.is_empty():
		return -1

	# score valid candidates without rejecting them based on direction
	var best_candidates: Array[int] = []
	var best_score: float = -INF

	var previous_center: float = (
		float(previous_x) + float(previous_width) / 2.0
	)

	for candidate_x in candidates:
		var next_center: float = (
			float(candidate_x) + float(next_width) / 2.0
		)

		var horizontal_delta: float = next_center - previous_center
		var movement_distance: float = absf(horizontal_delta)

		var candidate_direction: int = 0

		if horizontal_delta > 0.0:
			candidate_direction = 1
		elif horizontal_delta < 0.0:
			candidate_direction = -1

		var score: float = 0.0

		# prefer movement in the current desired direction
		if candidate_direction == previous_direction:
			score += 8.0
		elif candidate_direction == -previous_direction:
			score -= 3.0

		# favor noticeable but not extreme horizontal movement
		score += mini(movement_distance, 5.0) * 1.2

		# slightly discourage jumps that barely change horizontal position
		if movement_distance < 2.0:
			score -= 2.0

		# introduce variation between candidates with similar scores
		score += rng.randf_range(0.0, 2.0)

		if score > best_score:
			best_score = score
			best_candidates.clear()
			best_candidates.append(candidate_x)
		elif score >= best_score - 1.0:
			best_candidates.append(candidate_x)

	best_candidates.shuffle()
	return best_candidates[0]


func generate_branches(
	main_path: Array[Dictionary]
) -> Dictionary:
	var branches: Array[Array] = []
	var loot_positions: Array[Vector2i] = []

	if main_path.size() < 3:
		return {"branches": branches, "loot_positions": loot_positions}

	var possible_sources: Array[int] = []
	for index in range(1, main_path.size() - 1):
		possible_sources.append(index)

	possible_sources.shuffle()

	var branch_count: int = mini(
		int(settings["max_branches"]),
		possible_sources.size()
	)

	for branch_index in range(branch_count):
		var source_platform: Dictionary = main_path[possible_sources[branch_index]]
		var branch: Array[Dictionary] = generate_branch_from(source_platform)

		if branch.is_empty():
			continue

		branches.append(branch)

		var endpoint: Dictionary = branch.back()
		var loot_x: int = floori(
			float(endpoint["x"]) + float(endpoint["width"]) / 2.0
		)
		var loot_y: int = int(endpoint["y"]) - 1
		loot_positions.append(Vector2i(loot_x, loot_y))

	return {"branches": branches, "loot_positions": loot_positions}


func generate_branch_from(source_platform: Dictionary) -> Array[Dictionary]:
	var branch: Array[Dictionary] = []
	var current_platform: Dictionary = source_platform

	var source_center: float = (
		float(source_platform["x"])
		+ float(source_platform["width"]) / 2.0
	)

	var center_x: float = (
		float(settings["horizontal_border"])
		+ float(settings["playable_width"]) / 2.0
	)
	var grow_right: bool = source_center < center_x

	for platform_index in range(int(settings["branch_platform_count"])):
		var next_y: int = int(current_platform["y"]) - 1
		if next_y <= int(settings["vertical_border"]):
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

		if not jump_test.call(current_platform, next_x, next_width, next_y):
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

	var minimum_x: int = int(settings["horizontal_border"])
	var maximum_x: int = (
		minimum_x + int(settings["playable_width"]) - next_width
	)
	var minimum_gap: float = (
		float(int(settings["branch_minimum_gap"]))
		* float(settings["tile_size"])
	)
	var maximum_gap: float = (
		float(int(settings["max_horizontal_gap_tiles"]))
		* float(settings["tile_size"])
	)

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

		if gap < minimum_gap or gap > maximum_gap:
			continue

		if not has_valid_platform_alignment(
			previous_platform,
			candidate_x,
			next_width
		):
			continue

		if not jump_test.call(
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


func get_random_platform_width() -> int:
	return rng.randi_range(
		int(settings["min_platform_width"]),
		mini(
			int(settings["max_platform_width"]),
			int(settings["playable_width"])
		)
	)


func get_platform_gap(
	first_x: int,
	first_width: int,
	second_x: int,
	second_width: int
) -> float:
	var tile_size: int = int(settings["tile_size"])

	if second_x >= first_x + first_width:
		return float(second_x - (first_x + first_width)) * tile_size

	if first_x >= second_x + second_width:
		return float(first_x - (second_x + second_width)) * tile_size

	return 0.0



# prevents consecutive platforms from forming repetitive vertical columns
func has_valid_platform_alignment(
	previous_platform: Dictionary,
	next_x: int,
	next_width: int
) -> bool:
	var previous_x: int = int(previous_platform["x"])
	var previous_end: int = previous_x + int(previous_platform["width"])
	var next_end: int = next_x + next_width

	var minimum_edge_difference: int = 3

	var left_edge_difference: int = absi(next_x - previous_x)
	var right_edge_difference: int = absi(next_end - previous_end)

	return (
		left_edge_difference >= minimum_edge_difference
		and right_edge_difference >= minimum_edge_difference
	)



func place_platform(start_x: int, y: int, platform_width: int) -> void:
	var horizontal_border: int = int(settings["horizontal_border"])
	var vertical_border: int = int(settings["vertical_border"])
	var playable_width: int = int(settings["playable_width"])
	var playable_height: int = int(settings["playable_height"])
	var platform_depth: int = int(settings.get("main_platform_depth", 2))

	for depth in range(platform_depth):
		#var inset: int = mini(depth * 2, maxi(0, (platform_width - 3) / 2))
		var max_inset: int = maxi(0, floori(float(platform_width - 3) / 2.0))
		var inset: int = mini(depth * 2, max_inset)
		var row_start: int = start_x + inset
		var row_width: int = platform_width - inset * 2
		var platform_y: int = y + depth

		for x in range(row_start, row_start + row_width):
			if (
				x >= horizontal_border
				and x < horizontal_border + playable_width
				and platform_y >= vertical_border
				and platform_y < vertical_border + playable_height
			):
				grid[platform_y][x] = 1


func remove_platform(start_x: int, y: int, platform_width: int) -> void:
	var platform_depth: int = int(settings.get("main_platform_depth", 2))

	for depth in range(platform_depth):
		#var inset: int = mini(depth * 2, maxi(0, (platform_width - 3) / 2))
		var max_inset: int = maxi(0, floori(float(platform_width - 3) / 2.0))
		var inset: int = mini(depth * 2, max_inset)
		var row_start: int = start_x + inset
		var row_width: int = platform_width - inset * 2
		var platform_y: int = y + depth

		for x in range(row_start, row_start + row_width):
			if (
				platform_y >= 0
				and platform_y < grid.size()
				and x >= 0
				and x < grid[platform_y].size()
			):
				grid[platform_y][x] = 0


func clear_platforms(platforms: Array[Dictionary]) -> void:
	for platform in platforms:
		remove_platform(
			int(platform["x"]),
			int(platform["y"]),
			int(platform["width"])
		)
