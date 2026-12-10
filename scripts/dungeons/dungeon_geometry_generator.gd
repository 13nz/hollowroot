
extends RefCounted
class_name DungeonGeometryGenerator

# shares the dungeon grid and generation settings with the main generator
var grid: Array[Array] = []
var settings: Dictionary = {}
var rng: RandomNumberGenerator
var main_path: Array[Dictionary] = []
var route_validator: Callable

var formation_cells: Array[Vector2i] = []
var last_added_cells: Array[Vector2i] = []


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
	formation_cells.clear()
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
			# grow a thicker formation inward from the left wall
			var start_y: int = rng.randi_range(
				vertical_border + 2,
				vertical_border + playable_height - height - 2
			)

			var profile: Array[int] = generate_body_profile(
				height,
				3,
				depth
			)

			for row in range(height):
				for column in range(profile[row]):
					cells.append(Vector2i(
						horizontal_border + column,
						start_y + row
					))

		elif formation_type == 1:
			# grow a thicker formation inward from the right wall
			var start_y: int = rng.randi_range(
				vertical_border + 2,
				vertical_border + playable_height - height - 2
			)

			var profile: Array[int] = generate_body_profile(
				height,
				3,
				depth
			)

			for row in range(height):
				for column in range(profile[row]):
					cells.append(Vector2i(
						horizontal_border + playable_width - 1 - column,
						start_y + row
					))

		else:
			# create thicker stalactites with gradual height changes
			var start_x: int = rng.randi_range(
				horizontal_border + 1,
				horizontal_border + playable_width - depth - 1
			)

			var profile: Array[int] = generate_body_profile(
				depth,
				3,
				height
			)

			for column in range(depth):
				for row in range(profile[column]):
					cells.append(Vector2i(
						start_x + column,
						vertical_border + row
					))

		if try_add_terrain_cells(cells):
			generated_count += 1
			formation_cells.append_array(last_added_cells)

	print("rock formations generated: ", generated_count)


# creates a thicker formation with gradual stepped transitions at both ends
func generate_body_profile(
	profile_length: int,
	minimum_size: int,
	maximum_size: int
) -> Array[int]:
	var profile: Array[int] = []

	if profile_length <= 0:
		return profile

	var current_size: int = minimum_size
	var effective_maximum: int = maxi(minimum_size, maximum_size)

	for index in range(profile_length):
		var distance_from_edge: int = mini(
			index,
			profile_length - 1 - index
		)

		var allowed_size: int = mini(
			effective_maximum,
			minimum_size + distance_from_edge
		)

		if index == 0 or index == profile_length - 1:
			current_size = minimum_size
		else:
			var roll: float = rng.randf()
			var change: int = 0

			if roll < 0.55:
				change = 1
			elif roll < 0.75:
				change = -1

			current_size = clampi(
				current_size + change,
				minimum_size,
				allowed_size
			)

		profile.append(current_size)

	return profile


# connects diagonal formation cells to avoid narrow corner connections
func cleanup_formation_corners() -> void:
	var added_count: int = 0
	var horizontal_border: int = int(settings["horizontal_border"])
	var vertical_border: int = int(settings["vertical_border"])
	var playable_width: int = int(settings["playable_width"])
	var playable_height: int = int(settings["playable_height"])

	var diagonal_directions: Array[Vector2i] = [
		Vector2i(1, 1),
		Vector2i(-1, 1),
		Vector2i(1, -1),
		Vector2i(-1, -1)
	]

	for cell in formation_cells:
		for direction in diagonal_directions:
			var diagonal_cell: Vector2i = cell + direction

			if not formation_cells.has(diagonal_cell):
				continue

			var horizontal_candidate: Vector2i = Vector2i(
				diagonal_cell.x,
				cell.y
			)
			var vertical_candidate: Vector2i = Vector2i(
				cell.x,
				diagonal_cell.y
			)

			var candidates: Array[Vector2i] = [
				horizontal_candidate,
				vertical_candidate
			]

			var best_candidate: Vector2i = Vector2i(-1, -1)
			var best_score: int = -1

			for candidate in candidates:
				var inside_playable_area: bool = (
					candidate.x >= horizontal_border
					and candidate.x < horizontal_border + playable_width
					and candidate.y >= vertical_border
					and candidate.y < vertical_border + playable_height
				)

				if not inside_playable_area:
					continue

				if grid[candidate.y][candidate.x] == 1:
					continue

				# keep corner cleanup away from the guaranteed route
				if is_near_main_platform(candidate.x, candidate.y):
					continue

				var score: int = count_adjacent_formation_cells(candidate)

				if score > best_score:
					best_score = score
					best_candidate = candidate

			if best_score < 0:
				continue

			if try_add_terrain_cells([best_candidate]):
				formation_cells.append(best_candidate)
				added_count += 1

	print("formation corner tiles added: ", added_count)


# counts how many neighboring cells belong to rock formations
func count_adjacent_formation_cells(cell: Vector2i) -> int:
	var directions: Array[Vector2i] = [
		Vector2i.LEFT,
		Vector2i.RIGHT,
		Vector2i.UP,
		Vector2i.DOWN
	]

	var count: int = 0

	for direction in directions:
		var neighbor: Vector2i = cell + direction

		if formation_cells.has(neighbor):
			count += 1

	return count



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
			vertical_border + playable_height - 3
		)

		var cells: Array[Vector2i] = []

		# keep the top row continuous so the platform has a reliable landing surface
		for x in range(platform_width):
			cells.append(Vector2i(start_x + x, start_y))

		# create an irregular second row underneath the landing surface
		var left_inset: int = rng.randi_range(0, 1)
		var right_inset: int = rng.randi_range(0, 1)

		if left_inset + right_inset >= platform_width:
			right_inset = 0

		for x in range(left_inset, platform_width - right_inset):
			cells.append(Vector2i(start_x + x, start_y + 1))

		# occasionally add a small lower protrusion to break up the silhouette
		if platform_width >= 4 and rng.randf() < 0.25:
			var protrusion_x: int = rng.randi_range(
				start_x + 1,
				start_x + platform_width - 2
			)
			cells.append(Vector2i(protrusion_x, start_y + 2))

		if can_place_floating_platform(cells):
			if try_add_terrain_cells(cells):
				generated_count += 1

	print("floating platforms generated: ", generated_count)


# prevents floating platforms from overlapping existing terrain or boundaries
func can_place_floating_platform(cells: Array[Vector2i]) -> bool:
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
			return false

		if grid[cell.y][cell.x] == 1:
			return false

	return true


# applies geometry only when the guaranteed route remains traversable

# applies geometry only when the guaranteed route remains traversable
func try_add_terrain_cells(cells: Array[Vector2i]) -> bool:
	var added_cells: Array[Vector2i] = []
	last_added_cells.clear()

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
		last_added_cells = added_cells.duplicate()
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


# generates horizontal exploration passages connected to the main route
func generate_exploration_passages() -> void:
	if main_path.size() < 4:
		return

	var source_indices: Array[int] = []

	# avoid the entrance and exit platforms when selecting branch locations
	for index in range(1, main_path.size() - 1):
		source_indices.append(index)

	source_indices.shuffle()

	var requested_count: int = mini(
		int(settings["exploration_passage_count"]),
		source_indices.size()
	)

	var generated_count: int = 0
	var used_rows: Array[int] = []

	for index in source_indices:
		if generated_count >= requested_count:
			break

		var source_platform: Dictionary = main_path[index]
		var source_x: int = int(source_platform["x"])
		var source_y: int = int(source_platform["y"])
		var source_width: int = int(source_platform["width"])

		# keep passages separated vertically
		var row_is_too_close: bool = false

		for previous_y in used_rows:
			if abs(source_y - previous_y) < 4:
				row_is_too_close = true
				break

		if row_is_too_close:
			continue

		var horizontal_border: int = int(settings["horizontal_border"])
		var playable_width: int = int(settings["playable_width"])

		var left_limit: int = horizontal_border + 2
		var right_limit: int = horizontal_border + playable_width - 3

		var left_room: int = source_x - left_limit
		var right_room: int = right_limit - (source_x + source_width)

		# grow the passage toward the side with more available space
		var direction: int = -1 if left_room >= right_room else 1
		var available_room: int = left_room if direction < 0 else right_room

		var minimum_length: int = int(
			settings["exploration_passage_min_length"]
		)
		var maximum_length: int = mini(
			int(settings["exploration_passage_max_length"]),
			available_room
		)

		if maximum_length < minimum_length:
			continue

		var passage_length: int = rng.randi_range(
			minimum_length,
			maximum_length
		)

		if carve_exploration_passage(
			source_platform,
			direction,
			passage_length
		):
			generated_count += 1
			used_rows.append(source_y)

	print("exploration passages generated: ", generated_count)


# carves a walkable horizontal tunnel and chamber from a route platform
func carve_exploration_passage(
	source_platform: Dictionary,
	direction: int,
	passage_length: int
) -> bool:
	var horizontal_border: int = int(settings["horizontal_border"])
	var vertical_border: int = int(settings["vertical_border"])
	var playable_width: int = int(settings["playable_width"])
	var playable_height: int = int(settings["playable_height"])

	var source_x: int = int(source_platform["x"])
	var source_y: int = int(source_platform["y"])
	var source_width: int = int(source_platform["width"])

	var floor_y: int = source_y
	var start_x: int
	var end_x: int

	if direction < 0:
		# extend left from the source platform
		start_x = source_x - 1
		end_x = source_x - passage_length
	else:
		# extend right from the source platform
		start_x = source_x + source_width
		end_x = source_x + source_width + passage_length - 1

	# keep the tunnel and chamber inside the playable region
	if (
		end_x - 2 < horizontal_border
		or end_x + 2 >= horizontal_border + playable_width
		or floor_y - 5 < vertical_border
		or floor_y >= vertical_border + playable_height
	):
		return false

	var original_cells: Dictionary = {}

	# carve the horizontal tunnel while preserving its floor
	var current_x: int = start_x

	while true:
		for y in range(floor_y - 5, floor_y):
			var cell := Vector2i(current_x, y)

			if not original_cells.has(cell):
				original_cells[cell] = grid[y][current_x]

			grid[y][current_x] = 0

		# create a continuous walkable floor
		var floor_cell := Vector2i(current_x, floor_y)

		if not original_cells.has(floor_cell):
			original_cells[floor_cell] = grid[floor_y][current_x]

		grid[floor_y][current_x] = 1

		if current_x == end_x:
			break

		current_x += direction

	# widen the endpoint into a small exploration chamber
	for x in range(end_x - 2, end_x + 3):
		for y in range(floor_y - 5, floor_y):
			var cell := Vector2i(x, y)

			if not original_cells.has(cell):
				original_cells[cell] = grid[y][x]

			grid[y][x] = 0

		# extend the chamber floor to create a wider landing area
		var floor_cell := Vector2i(x, floor_y)

		if not original_cells.has(floor_cell):
			original_cells[floor_cell] = grid[floor_y][x]

		grid[floor_y][x] = 1

	# make sure the new passage has not blocked the guaranteed main route
	if route_validator.call():
		return true

	# restore the original terrain if the passage blocks the main route
	for cell in original_cells:
		grid[cell.y][cell.x] = int(original_cells[cell])

	return false


# adds irregular support beneath long cellular automata surfaces
func add_surface_variations() -> void:
	var horizontal_border: int = int(settings["horizontal_border"])
	var vertical_border: int = int(settings["vertical_border"])
	var playable_width: int = int(settings["playable_width"])
	var playable_height: int = int(settings["playable_height"])

	var minimum_surface_width: int = 9
	var generated_count: int = 0

	for y in range(vertical_border + 2, vertical_border + playable_height - 4):
		var x: int = horizontal_border

		while x < horizontal_border + playable_width:
			# find the beginning of an exposed horizontal surface
			if grid[y][x] == 1 and grid[y - 1][x] == 0:
				var start_x: int = x

				while (
					x < horizontal_border + playable_width
					and grid[y][x] == 1
					and grid[y - 1][x] == 0
				):
					x += 1

				var surface_width: int = x - start_x

				if surface_width < minimum_surface_width:
					continue

				var surface: Dictionary = {
					"x": start_x,
					"y": y,
					"width": surface_width
				}

				# leave the guaranteed route untouched
				if is_near_main_platform(start_x, y):
					continue

				if rng.randf() > 0.65:
					continue

				var cells: Array[Vector2i] = []

				# divide the underside into sections of different depths
				var section_x: int = start_x
				var section_index: int = 0

				while section_x < start_x + surface_width:
					var section_width: int = mini(
						rng.randi_range(5, 7),
						start_x + surface_width - section_x
					)

					var section_depth: int = rng.randi_range(2, 3)

					if section_width >= 5:
						for offset_x in range(section_width):
							var depth: int = section_depth

							# create gradual steps at section edges
							if offset_x == 0 or offset_x == section_width - 1:
								depth = maxi(1, section_depth - 1)

							for offset_y in range(depth):
								var cell := Vector2i(
									section_x + offset_x,
									y + 1 + offset_y
								)

								if (
									cell.y < vertical_border + playable_height
									and grid[cell.y][cell.x] == 0
									and not is_near_main_platform(
										cell.x,
										cell.y
									)
								):
									cells.append(cell)

					section_x += section_width
					section_index += 1

				if not cells.is_empty():
					if try_add_terrain_cells(cells):
						generated_count += 1

			else:
				x += 1

	print("irregular CA surfaces generated: ", generated_count)
