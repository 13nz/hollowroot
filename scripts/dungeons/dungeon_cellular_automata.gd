
extends RefCounted
class_name DungeonCellularAutomata

# cellular automata implementation for rock formations
# random initialization gives each cell a chance to become rock
# smoothing uses the eight neighboring cells to create larger formations
# cleanup removes narrow features that create noisy silhouettes

# birth/survival rule:
# empty cell with at least 5 solid neighbors becomes solid
# solid cell with at least 4 solid neighbors stays solid
# otherwise empty


# generates a cave-like rock layout without modifying the dungeon grid
func generate_rock_cells(
	playable_width: int,
	playable_height: int,
	horizontal_border: int,
	vertical_border: int,
	protected_route: Array[Dictionary],
	random_generator: RandomNumberGenerator,
	fill_probability: float,
	smoothing_iterations: int,
	birth_limit: int,
	survival_limit: int,
	route_clearance: int,
	boundary_rock: bool
) -> Array[Vector2i]:
	var cave_grid: Array[Array] = []

	# initialize the cave with random rock and solid outer boundaries
	for y in range(playable_height):
		var row: Array[int] = []

		for x in range(playable_width):
			var absolute_x: int = x + horizontal_border
			var absolute_y: int = y + vertical_border

			if is_route_protected(
				absolute_x,
				absolute_y,
				protected_route,
				route_clearance
			):
				row.append(0)
				continue

			var is_boundary: bool = (
				x == 0
				or x == playable_width - 1
				or y == 0
				or y == playable_height - 1
			)

			if is_boundary and boundary_rock:
				row.append(1)
			elif random_generator.randf() < fill_probability:
				row.append(1)
			else:
				row.append(0)

		cave_grid.append(row)

	# smooth the random distribution into larger connected formations
	for iteration in range(smoothing_iterations):
		var next_grid: Array[Array] = []

		for y in range(playable_height):
			var next_row: Array[int] = []

			for x in range(playable_width):
				var absolute_x: int = x + horizontal_border
				var absolute_y: int = y + vertical_border

				# keep the guaranteed route and its clearance open
				if is_route_protected(
					absolute_x,
					absolute_y,
					protected_route,
					route_clearance
				):
					next_row.append(0)
					continue

				# preserve solid outer boundaries
				var is_boundary: bool = (
					x == 0
					or x == playable_width - 1
					or y == 0
					or y == playable_height - 1
				)

				if is_boundary and boundary_rock:
					next_row.append(1)
					continue

				var neighbor_count: int = count_solid_neighbors(
					cave_grid,
					x,
					y,
					playable_width,
					playable_height
				)

				var currently_solid: bool = cave_grid[y][x] == 1
				var should_be_solid: bool = false

				if currently_solid:
					should_be_solid = neighbor_count >= survival_limit
				else:
					should_be_solid = neighbor_count >= birth_limit

				next_row.append(1 if should_be_solid else 0)

			next_grid.append(next_row)

		cave_grid = next_grid

	# remove thin protrusions and fill small enclosed gaps
	cave_grid = clean_rock_features(
		cave_grid,
		playable_width,
		playable_height,
		protected_route,
		horizontal_border,
		vertical_border,
		route_clearance,
		boundary_rock
	)

	# convert the local cave grid into dungeon grid coordinates
	var rock_cells: Array[Vector2i] = []

	for y in range(playable_height):
		for x in range(playable_width):
			if cave_grid[y][x] == 1:
				rock_cells.append(Vector2i(
					x + horizontal_border,
					y + vertical_border
				))

	print("cellular automata proposed rock cells: ", rock_cells.size())

	return rock_cells


# removes isolated cells while preserving cells that belong to thick formations
func clean_rock_features(
	cave_grid: Array[Array],
	grid_width: int,
	grid_height: int,
	protected_route: Array[Dictionary],
	horizontal_border: int,
	vertical_border: int,
	route_clearance: int,
	boundary_rock: bool
) -> Array[Array]:
	var cleaned_grid: Array[Array] = []

	for y in range(grid_height):
		var row: Array[int] = []

		for x in range(grid_width):
			var absolute_x: int = x + horizontal_border
			var absolute_y: int = y + vertical_border

			# keep the guaranteed route and its clearance free of rock
			if is_route_protected(
				absolute_x,
				absolute_y,
				protected_route,
				route_clearance
			):
				row.append(0)
				continue

			var is_boundary: bool = (
				x == 0
				or x == grid_width - 1
				or y == 0
				or y == grid_height - 1
			)

			# preserve solid outer boundaries
			if is_boundary and boundary_rock:
				row.append(1)
				continue

			var cardinal_count: int = count_cardinal_neighbors(
				cave_grid,
				x,
				y,
				grid_width,
				grid_height
			)

			var neighbor_count: int = count_solid_neighbors(
				cave_grid,
				x,
				y,
				grid_width,
				grid_height
			)

			if cave_grid[y][x] == 1:
				# preserve cells that belong to a substantial rock formation
				var belongs_to_thick_formation: bool = (
					belongs_to_solid_2x2_block(
						cave_grid,
						x,
						y,
						grid_width,
						grid_height
					)
				)

				# retain strong connections even when they do not form a 2x2 block
				var has_strong_connections: bool = (
					cardinal_count >= 2 and neighbor_count >= 4
				)

				row.append(
					1 if (
						belongs_to_thick_formation
						or has_strong_connections
					) else 0
				)
			else:
				# fill completely enclosed one-cell gaps
				row.append(1 if cardinal_count == 4 else 0)

		cleaned_grid.append(row)

	return cleaned_grid



# checks whether a rock cell belongs to at least one completely solid 2x2 block
func belongs_to_solid_2x2_block(
	cave_grid: Array[Array],
	cell_x: int,
	cell_y: int,
	grid_width: int,
	grid_height: int
) -> bool:
	for offset_y in range(-1, 1):
		for offset_x in range(-1, 1):
			var block_is_solid: bool = true

			for block_y in range(2):
				for block_x in range(2):
					var check_x: int = cell_x + offset_x + block_x
					var check_y: int = cell_y + offset_y + block_y

					if (
						check_x < 0
						or check_x >= grid_width
						or check_y < 0
						or check_y >= grid_height
					):
						block_is_solid = false
						continue

					if cave_grid[check_y][check_x] == 0:
						block_is_solid = false

			if block_is_solid:
				return true

	return false



# checks whether a cell is solid and treats outside cells as solid
func is_solid_cell(
	cave_grid: Array[Array],
	cell_x: int,
	cell_y: int,
	grid_width: int,
	grid_height: int
) -> bool:
	if (
		cell_x < 0
		or cell_x >= grid_width
		or cell_y < 0
		or cell_y >= grid_height
	):
		return true

	return cave_grid[cell_y][cell_x] == 1


# counts solid neighbors around a cell using the eight surrounding positions
func count_solid_neighbors(
	cave_grid: Array[Array],
	cell_x: int,
	cell_y: int,
	grid_width: int,
	grid_height: int
) -> int:
	var neighbor_count: int = 0

	for offset_y in range(-1, 2):
		for offset_x in range(-1, 2):
			if offset_x == 0 and offset_y == 0:
				continue

			if is_solid_cell(
				cave_grid,
				cell_x + offset_x,
				cell_y + offset_y,
				grid_width,
				grid_height
			):
				neighbor_count += 1

	return neighbor_count


# counts solid cells directly above, below, left, and right
func count_cardinal_neighbors(
	cave_grid: Array[Array],
	cell_x: int,
	cell_y: int,
	grid_width: int,
	grid_height: int
) -> int:
	var directions: Array[Vector2i] = [
		Vector2i.LEFT,
		Vector2i.RIGHT,
		Vector2i.UP,
		Vector2i.DOWN
	]

	var count: int = 0

	for direction in directions:
		if is_solid_cell(
			cave_grid,
			cell_x + direction.x,
			cell_y + direction.y,
			grid_width,
			grid_height
		):
			count += 1

	return count


# keeps a clear area around every platform in the guaranteed route
func is_route_protected(
	x: int,
	y: int,
	protected_route: Array[Dictionary],
	clearance: int
) -> bool:
	for platform in protected_route:
		var platform_x: int = int(platform["x"])
		var platform_y: int = int(platform["y"])
		var platform_width: int = int(platform["width"])

		var inside_protected_area: bool = (
			x >= platform_x - clearance
			and x < platform_x + platform_width + clearance
			and y >= platform_y - clearance
			and y <= platform_y + clearance
		)

		if inside_protected_area:
			return true

	return false
