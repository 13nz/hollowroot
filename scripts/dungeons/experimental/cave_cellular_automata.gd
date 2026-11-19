
extends RefCounted
class_name CaveCellularAutomata


# generates organic rock formations using cellular automata
static func generate(
	width: int,
	height: int,
	generation_seed: int,
	fill_probability: float,
	smoothing_iterations: int,
	birth_limit: int,
	survival_limit: int,
	border_thickness: int
) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = generation_seed

	var grid: Array = []
	var border: int = clampi(
		border_thickness,
		1,
		mini(width, height) / 2
	)

	# create the initial random rock distribution
	for y in range(height):
		var row: Array[int] = []

		for x in range(width):
			if (
				x < border or x >= width - border
				or y < border or y >= height - border
			):
				row.append(1)
			else:
				row.append(1 if rng.randf() < fill_probability else 0)

		grid.append(row)

	# smooth the random distribution into natural rock formations
	for i in range(smoothing_iterations):
		grid = smooth_grid(
			grid,
			width,
			height,
			birth_limit,
			survival_limit
		)

	# restore the complete solid boundary
	apply_border(grid, width, height, border)

	return grid


# applies one cellular automata smoothing pass
static func smooth_grid(
	grid: Array,
	width: int,
	height: int,
	birth_limit: int,
	survival_limit: int
) -> Array:
	var result: Array = []

	for y in range(height):
		var row: Array[int] = []

		for x in range(width):
			var neighbors: int = count_rock_neighbors(
				grid,
				x,
				y,
				width,
				height
			)

			var threshold: int = (
				survival_limit if grid[y][x] == 1 else birth_limit
			)

			row.append(1 if neighbors >= threshold else 0)

		result.append(row)

	return result


# counts the eight surrounding rock cells
static func count_rock_neighbors(
	grid: Array,
	x: int,
	y: int,
	width: int,
	height: int
) -> int:
	var count: int = 0

	for offset_y in range(-1, 2):
		for offset_x in range(-1, 2):
			if offset_x == 0 and offset_y == 0:
				continue

			var nx: int = x + offset_x
			var ny: int = y + offset_y

			if (
				nx < 0 or nx >= width
				or ny < 0 or ny >= height
				or grid[ny][nx] == 1
			):
				count += 1

	return count


# restores a solid border on all four sides
static func apply_border(
	grid: Array,
	width: int,
	height: int,
	border: int
) -> void:
	for y in range(height):
		for x in range(width):
			if (
				x < border or x >= width - border
				or y < border or y >= height - border
			):
				grid[y][x] = 1
