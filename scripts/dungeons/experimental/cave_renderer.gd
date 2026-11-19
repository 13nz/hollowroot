
extends RefCounted
class_name CaveRenderer


# replaces the previously generated rock cells
static func render(
	terrain_layer: TileMapLayer,
	grid: Array,
	origin: Vector2i,
	terrain_set_id: int,
	terrain_id: int,
	previous_cells: Array[Vector2i]
) -> Array[Vector2i]:
	for cell in previous_cells:
		terrain_layer.erase_cell(cell)

	var new_cells: Array[Vector2i] = []

	for y in range(grid.size()):
		for x in range(grid[y].size()):
			if grid[y][x] == 1:
				new_cells.append(origin + Vector2i(x, y))

	if not new_cells.is_empty():
		terrain_layer.set_cells_terrain_connect(
			new_cells,
			terrain_set_id,
			terrain_id,
			true
		)

	return new_cells
