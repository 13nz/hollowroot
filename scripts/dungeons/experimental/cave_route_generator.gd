
extends RefCounted
class_name CaveRouteGenerator


# carves a connected winding route and validates its walkable surfaces
static func generate(
	grid: Array,
	width: int,
	height: int,
	border_thickness: int,
	generation_seed: int,
	movement_settings: Dictionary
) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = generation_seed

	var border: int = clampi(border_thickness, 2, 8)

	var points: Array[Vector2] = [
		Vector2(border + 4, height - border - 5),
		Vector2(width - border - 5, height - border - 13),
		Vector2(border + 5, height - border - 21),
		Vector2(width - border - 5, border + 11),
		Vector2(width / 2.0, border + 3)
	]

	# carve the main route as one continuous passage
	for i in range(points.size() - 1):
		carve_path(
			grid, points[i], points[i + 1],
			border, width, height, rng
		)

	# widen selected sections into natural chambers
	for i in range(1, points.size() - 1):
		carve_chamber(
			grid,
			Vector2i(roundi(points[i].x), roundi(points[i].y)),
			rng.randi_range(3, 5),
			rng.randi_range(2, 4),
			border,
			width,
			height
		)

	# add optional side pockets
	for i in range(1, points.size() - 1, 2):
		var origin: Vector2 = points[i]
		var direction: float = -1.0 if i == 1 else 1.0

		var branch_end := Vector2(
			clampf(
				origin.x + direction * rng.randf_range(5.0, 8.0),
				float(border + 3),
				float(width - border - 4)
			),
			origin.y + rng.randf_range(1.0, 3.0)
		)

		carve_path(
			grid, origin, branch_end,
			border, width, height, rng
		)

		carve_chamber(
			grid,
			Vector2i(roundi(branch_end.x), roundi(branch_end.y)),
			3, 2, border, width, height
		)

	apply_border(grid, width, height, border)

	var spawn_cell := find_open_route_cell(
		grid, points[0], border, width, height
	)
	var exit_cell := find_open_route_cell(
		grid, points[points.size() - 1], border, width, height
	)

	var surfaces: Array[Dictionary] = find_surfaces(
		grid,
		width,
		height,
		int(movement_settings["player_half_height"]),
		int(movement_settings["tile_size"])
	)

	var spawn_surface: int = find_surface_for_cell(surfaces, spawn_cell)
	var exit_surface: int = find_surface_for_cell(surfaces, exit_cell)

	var reachable: Array[bool] = []
	for i in range(surfaces.size()):
		reachable.append(false)

	var queue: Array[int] = []
	var route_valid: bool = false

	if spawn_surface != -1 and exit_surface != -1:
		queue.append(spawn_surface)
		reachable[spawn_surface] = true

		var queue_index: int = 0

		# explore every surface reachable by walking, jumping or falling
		while queue_index < queue.size():
			var current_index: int = queue[queue_index]
			queue_index += 1

			if current_index == exit_surface:
				route_valid = true
				break

			for target_index in range(surfaces.size()):
				if reachable[target_index]:
					continue

				if can_traverse(
					grid,
					surfaces[current_index],
					surfaces[target_index],
					movement_settings
				):
					reachable[target_index] = true
					queue.append(target_index)

	return {
		"spawn_cell": spawn_cell,
		"exit_cell": exit_cell,
		"route_points": points,
		"surfaces": surfaces,
		"reachable_surfaces": queue,
		"route_valid": route_valid
	}


# identifies horizontal rock surfaces with enough clearance for the player
static func find_surfaces(
	grid: Array,
	width: int,
	height: int,
	player_half_height: int,
	tile_size: int
) -> Array[Dictionary]:
	var surfaces: Array[Dictionary] = []
	var clearance: int = ceili(
		float(player_half_height * 2) / float(tile_size)
	)

	for y in range(1, height - 1):
		var x: int = 1

		while x < width - 1:
			if grid[y][x] != 1 or grid[y - 1][x] != 0:
				x += 1
				continue

			var start_x: int = x

			while x < width - 1:
				if grid[y][x] != 1 or grid[y - 1][x] != 0:
					break

				var has_clearance: bool = true

				for offset_y in range(1, clearance + 1):
					if y - offset_y < 0 or grid[y - offset_y][x] == 1:
						has_clearance = false
						break

				if not has_clearance:
					break

				x += 1

			var surface_width: int = x - start_x

			if surface_width >= 2:
				surfaces.append({
					"x": start_x,
					"y": y,
					"width": surface_width
				})

			if x == start_x:
				x += 1

	return surfaces


# finds the surface directly below an open spawn or exit cell
static func find_surface_for_cell(
	surfaces: Array[Dictionary],
	cell: Vector2i
) -> int:
	for i in range(surfaces.size()):
		var surface: Dictionary = surfaces[i]
		var left: int = int(surface["x"])
		var right: int = left + int(surface["width"])

		if (
			int(surface["y"]) == cell.y + 1
			and cell.x >= left
			and cell.x < right
		):
			return i

	return -1


# checks whether two surfaces can be reached by walking, jumping or falling
static func can_traverse(
	grid: Array,
	source: Dictionary,
	target: Dictionary,
	settings: Dictionary
) -> bool:
	if can_walk_between(source, target, settings):
		return true

	return (
		simulate_movement(grid, source, target, settings, true)
		or simulate_movement(grid, source, target, settings, false)
	)


# checks whether two surface segments form a continuous walking path
static func can_walk_between(
	source: Dictionary,
	target: Dictionary,
	settings: Dictionary
) -> bool:
	if int(source["y"]) != int(target["y"]):
		return false

	var source_left: int = int(source["x"])
	var source_right: int = source_left + int(source["width"])
	var target_left: int = int(target["x"])
	var target_right: int = target_left + int(target["width"])

	var gap: int = maxi(
		maxi(source_left - target_right, target_left - source_right),
		0
	)

	var maximum_gap: float = (
		float(settings["player_half_width"]) * 2.0
	) / float(settings["tile_size"])

	return float(gap) <= maximum_gap


# simulates a jump or controlled fall using the player's movement values
static func simulate_movement(
	grid: Array,
	source: Dictionary,
	target: Dictionary,
	settings: Dictionary,
	jumping: bool
) -> bool:
	var tile_size: float = float(settings["tile_size"])
	var half_width: float = float(settings["player_half_width"])
	var half_height: float = float(settings["player_half_height"])
	var speed: float = float(settings["platformer_run_speed"])
	var gravity: float = float(settings["gravity"])
	var jump_velocity: float = float(settings["jump_velocity"])
	var step: float = float(settings["simulation_step"])

	var source_x: int = int(source["x"])
	var source_y: int = int(source["y"])
	var source_width: int = int(source["width"])

	var target_x: int = int(target["x"])
	var target_y: int = int(target["y"])
	var target_width: int = int(target["width"])

	var source_center: float = (
		float(source_x) + float(source_width) / 2.0
	) * tile_size

	var target_center: float = (
		float(target_x) + float(target_width) / 2.0
	) * tile_size

	var direction: float = sign(target_center - source_center)

	if direction == 0.0:
		return false

	var start_x: float

	if direction > 0.0:
		start_x = float(source_x + source_width) * tile_size - half_width - 1.0
	else:
		start_x = float(source_x) * tile_size + half_width + 1.0

	var position := Vector2(
		start_x,
		float(source_y) * tile_size - half_height
	)

	var vertical_speed: float = jump_velocity if jumping else 0.0
	var target_surface_y: float = float(target_y) * tile_size

	# a fall can only reach a lower surface
	if not jumping and target_surface_y <= float(source_y) * tile_size:
		return false

	for i in range(120):
		position.x += direction * speed * step
		position.y += vertical_speed * step
		vertical_speed += gravity * step

		if body_blocked(grid, position, half_width, half_height, tile_size):
			return false

		var feet: float = position.y + half_height

		if vertical_speed > 0.0 and feet >= target_surface_y:
			var player_left: float = position.x - half_width
			var player_right: float = position.x + half_width
			var target_left: float = float(target_x) * tile_size
			var target_right: float = float(target_x + target_width) * tile_size

			return (
				player_right > target_left
				and player_left < target_right
			)

		if (
			direction > 0.0
			and position.x > float(target_x + target_width + 2) * tile_size
		):
			return false

		if (
			direction < 0.0
			and position.x < float(target_x - 2) * tile_size
		):
			return false

	return false


# checks whether the player's collision bounds overlap solid grid cells
static func body_blocked(
	grid: Array,
	position: Vector2,
	half_width: float,
	half_height: float,
	tile_size: float
) -> bool:
	var left: int = floori((position.x - half_width) / tile_size)
	var right: int = floori((position.x + half_width - 0.01) / tile_size)
	var top: int = floori((position.y - half_height) / tile_size)
	var bottom: int = floori((position.y + half_height - 0.01) / tile_size)

	for y in range(top, bottom + 1):
		for x in range(left, right + 1):
			if (
				y < 0 or y >= grid.size()
				or x < 0 or x >= grid[y].size()
				or grid[y][x] == 1
			):
				return true

	return false


# carves a winding passage with a continuous natural floor
static func carve_path(
	grid: Array,
	start: Vector2,
	finish: Vector2,
	border: int,
	width: int,
	height: int,
	rng: RandomNumberGenerator
) -> void:
	var distance: float = start.distance_to(finish)
	var steps: int = maxi(1, ceili(distance * 3.0))
	var bend: float = rng.randf_range(-2.0, 2.0)
	var floor_variation: int = 0

	for i in range(steps + 1):
		var t: float = float(i) / float(steps)
		var point: Vector2 = start.lerp(finish, t)
		point.x += sin(t * PI) * bend
		point.y += sin(t * PI * 2.0) * 0.6

		var center_x: int = roundi(point.x)
		var center_y: int = roundi(point.y)

		for offset_y in range(-2, 1):
			for offset_x in range(-3, 4):
				var x: int = center_x + offset_x
				var y: int = center_y + offset_y

				if (
					x >= border and x < width - border
					and y >= border and y < height - border
				):
					var distance_from_center: float = (
						float(offset_x * offset_x) / 12.0
						+ float(offset_y * offset_y) / 5.0
					)

					if distance_from_center <= 1.5:
						grid[y][x] = 0

		if i % 3 == 0:
			floor_variation = rng.randi_range(0, 1)

		var floor_y: int = center_y + 1 + floor_variation

		for offset_x in range(-3, 4):
			var x: int = center_x + offset_x

			if (
				x >= border and x < width - border
				and floor_y >= border and floor_y < height - border
			):
				grid[floor_y][x] = 1


# carves an irregular chamber
static func carve_chamber(
	grid: Array,
	center: Vector2i,
	radius_x: int,
	radius_y: int,
	border: int,
	width: int,
	height: int
) -> void:
	for y in range(center.y - radius_y, center.y + radius_y + 1):
		for x in range(center.x - radius_x, center.x + radius_x + 1):
			if (
				x < border or x >= width - border
				or y < border or y >= height - border
			):
				continue

			var dx: float = float(x - center.x) / float(radius_x)
			var dy: float = float(y - center.y) / float(radius_y)
			var variation: float = 0.12 * sin(float(x * 3 + y * 5))

			if dx * dx + dy * dy <= 1.0 + variation:
				grid[y][x] = 0


# finds an open cell with solid ground immediately below it
static func find_open_route_cell(
	grid: Array,
	point: Vector2,
	border: int,
	width: int,
	height: int
) -> Vector2i:
	var center_x: int = roundi(point.x)
	var center_y: int = roundi(point.y)

	for y_offset in range(-2, 3):
		var y: int = center_y + y_offset

		for x_offset in range(-3, 4):
			var x: int = center_x + x_offset

			if (
				x < border or x >= width - border
				or y < border or y >= height - border - 1
			):
				continue

			if (
				grid[y][x] == 0
				and grid[y + 1][x] == 1
				and grid[y - 1][x] == 0
			):
				return Vector2i(x, y)

	return Vector2i(
		clampi(center_x, border, width - border - 1),
		clampi(center_y, border, height - border - 2)
	)


# keeps all four outer edges solid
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
