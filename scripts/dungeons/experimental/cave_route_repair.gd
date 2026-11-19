
extends RefCounted
class_name CaveRouteRepair


# adds the first platform that can actually be reached from the source
static func add_reachable_ledge(
	grid: Array,
	source: Vector2i,
	goal: Vector2i,
	settings: Dictionary,
	border: int
) -> Vector2i:
	var width: int = grid[0].size()
	var height: int = grid.size()
	var direction: int = sign(goal.x - source.x)

	if direction == 0:
		direction = 1

	# try several positions, preferring progress toward the exit
	var horizontal_offsets: Array[int] = [3, 2, 4, 1, 5]
	var vertical_offsets: Array[int] = [1, 0, 2, -1]

	for vertical_offset in vertical_offsets:
		for horizontal_offset in horizontal_offsets:
			var x: int = source.x + direction * horizontal_offset
			var y: int = source.y - vertical_offset

			if (
				x < border + 1
				or x + 3 >= width - border
				or y < border + 2
				or y >= height - border - 2
			):
				continue

			var candidate := Vector2i(x, y)

			# save the original cells so unsuccessful candidates can be undone
			var previous_cells: Dictionary = {}

			for clear_y in range(y - 1, y + 1):
				for clear_x in range(x, x + 4):
					previous_cells[Vector2i(clear_x, clear_y)] = grid[clear_y][clear_x]

			for solid_y in range(y + 1, y + 3):
				for solid_x in range(x, x + 4):
					previous_cells[Vector2i(solid_x, solid_y)] = grid[solid_y][solid_x]

			# clear player space and create the landing surface
			for clear_y in range(y - 1, y + 1):
				for clear_x in range(x, x + 4):
					grid[clear_y][clear_x] = 0

			for solid_x in range(x, x + 4):
				grid[y + 1][solid_x] = 1
				grid[y + 2][solid_x] = 1

			# verify that the new ledge is reachable from the source
			if CaveMovementGraph.can_move_between(
				grid,
				source,
				candidate + Vector2i(1, 0),
				settings
			):
				return candidate + Vector2i(1, 0)

			# undo the candidate if the jump is not possible
			for cell in previous_cells:
				grid[cell.y][cell.x] = previous_cells[cell]

	return Vector2i(-1, -1)
