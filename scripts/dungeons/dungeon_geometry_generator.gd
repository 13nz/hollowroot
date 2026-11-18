extends RefCounted
class_name DungeonGeometryGenerator

# shares the dungeon grid and generation settings with the main generator
var grid: Array[Array] = []
var settings: Dictionary = {}
var rng: RandomNumberGenerator
var main_path: Array[Dictionary] = []
var route_validator: Callable


func configure(
	dungeon_grid: Array[Array],
	generation_settings: Dictionary,
	random_generator: RandomNumberGenerator,
	protected_main_path: Array[Dictionary],
	main_path_validator: Callable
) -> void:
	grid = dungeon_grid
	settings = generation_settings
	rng = random_generator
	main_path = protected_main_path
	route_validator = main_path_validator


func generate_formations() -> void:
	var generated_count: int = 0
	var attempts: int = 0
	var formation_count: int = int(settings["formation_count"])
	var maximum_attempts: int = formation_count * 15

	while generated_count < formation_count and attempts < maximum_attempts:
		attempts += 1

		var formation_type: int = rng.randi_range(0, 2)
		var cells: Array[Vector2i] = []
		var height: int = rng.randi_range(
			3,
			maxi(3, int(settings["formation_height"]))
		)
		var depth: int = rng.randi_range(
			3,
			maxi(3, int(settings["formation_depth"]))
		)

		var horizontal_border: int = int(settings["horizontal_border"])
		var vertical_border: int = int(settings["vertical_border"])
		var playable_width: int = int(settings["playable_width"])
		var playable_height: int = int(settings["playable_height"])

		if formation_type == 0:
			# grow an irregular formation inward from the left wall
			var start_y: int = rng.randi_range(
				vertical_border + 2,
				vertical_border + playable_height - height - 2
			)

			for row in range(height):
				var row_depth: int = rng.randi_range(maxi(1, depth - 2), depth)
				for column in range(row_depth):
					cells.append(Vector2i(
						horizontal_border + column,
						start_y + row
					))

		elif formation_type == 1:
			# grow an irregular formation inward from the right wall
			var start_y: int = rng.randi_range(
				vertical_border + 2,
				vertical_border + playable_height - height - 2
			)

			for row in range(height):
				var row_depth: int = rng.randi_range(maxi(1, depth - 2), depth)
				for column in range(row_depth):
					cells.append(Vector2i(
						horizontal_border + playable_width - 1 - column,
						start_y + row
					))

		else:
			# create uneven stalactites hanging from the ceiling
			var start_x: int = rng.randi_range(
				horizontal_border + 1,
				horizontal_border + playable_width - depth - 1
			)

			for column in range(depth):
				var column_height: int = rng.randi_range(1, height)
				for row in range(column_height):
					cells.append(Vector2i(
						start_x + column,
						vertical_border + row
					))

		if try_add_terrain_cells(cells):
			generated_count += 1

	print("rock formations generated: ", generated_count)


func generate_floating_platforms_pass() -> void:
	var generated_count: int = 0
	var attempts: int = 0
	var platform_count: int = int(settings["floating_platform_count"])
	var maximum_attempts: int = platform_count * 15

	while generated_count < platform_count and attempts < maximum_attempts:
		attempts += 1

		var platform_width: int = rng.randi_range(
			int(settings["floating_platform_min_width"]),
			int(settings["floating_platform_max_width"])
		)

		var horizontal_border: int = int(settings["horizontal_border"])
		var vertical_border: int = int(settings["vertical_border"])
		var playable_width: int = int(settings["playable_width"])
		var playable_height: int = int(settings["playable_height"])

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
			cells.append(Vector2i(start_x + x, start_y))

		if try_add_terrain_cells(cells):
			generated_count += 1

	print("floating platforms generated: ", generated_count)


# applies geometry only when the guaranteed route remains traversable
func try_add_terrain_cells(cells: Array[Vector2i]) -> bool:
	var added_cells: Array[Vector2i] = []
	var horizontal_border: int = int(settings["horizontal_border"])
	var vertical_border: int = int(settings["vertical_border"])
	var playable_width: int = int(settings["playable_width"])
	var playable_height: int = int(settings["playable_height"])

	for cell in cells:
		var inside_playable_area: bool = (
			cell.x >= horizontal_border
			and cell.x < horizontal_border + playable_width
			and cell.y >= vertical_border
			and cell.y < vertical_border + playable_height
		)

		if not inside_playable_area:
			continue
		if grid[cell.y][cell.x] == 1:
			continue

		grid[cell.y][cell.x] = 1
		added_cells.append(cell)

	if added_cells.is_empty():
		return false

	if route_validator.call():
		return true

	# roll back every cell added by this rejected formation
	for cell in added_cells:
		grid[cell.y][cell.x] = 0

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
