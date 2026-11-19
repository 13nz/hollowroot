extends RefCounted
class_name CaveRouteGenerator


# carves a connected winding route through the cellular automata cave
static func generate(
	grid: Array,
	width: int,
	height: int,
	border_thickness: int,
	generation_seed: int
) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = generation_seed

	var border: int = clampi(border_thickness, 2, 8)

	# alternate between opposite sides while climbing toward the exit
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
			grid,
			points[i],
			points[i + 1],
			border,
			width,
			height,
			rng
		)

	# widen selected sections into natural chambers
	for i in range(1, points.size() - 1):
		var radius_x: int = rng.randi_range(3, 5)
		var radius_y: int = rng.randi_range(2, 4)

		carve_chamber(
			grid,
			Vector2i(roundi(points[i].x), roundi(points[i].y)),
			radius_x,
			radius_y,
			border,
			width,
			height
		)

	# add optional branches leading into side pockets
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
			grid,
			origin,
			branch_end,
			border,
			width,
			height,
			rng
		)

		carve_chamber(
			grid,
			Vector2i(roundi(branch_end.x), roundi(branch_end.y)),
			3,
			2,
			border,
			width,
			height
		)

	apply_border(grid, width, height, border)

	var spawn_cell := find_open_route_cell(
		grid, points[0], border, width, height
	)

	var exit_cell := find_open_route_cell(
		grid, points[points.size() - 1], border, width, height
	)

	return {
		"platforms": [],
		"spawn_cell": spawn_cell,
		"exit_cell": exit_cell,
		"route_points": points
	}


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

		# bend the passage without breaking its connection
		point.x += sin(t * PI) * bend
		point.y += sin(t * PI * 2.0) * 0.6

		var center_x: int = roundi(point.x)
		var center_y: int = roundi(point.y)

		# carve the open passage above its floor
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

		# vary the floor slightly to create natural rock steps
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


# carves an irregular chamber while preserving the outer border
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
