
extends RefCounted
class_name CaveRouteGenerator


# generates a natural cave with a connected main tunnel and side passages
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

	var border: int = clampi(border_thickness, 3, 8)

	# main route anchors alternate sides of the cave
	var anchors: Array[Vector2] = [
		Vector2(border + 5, height - border - 6),
		Vector2(width - border - 6, height - border - 13),
		Vector2(border + 6, height - border - 21),
		Vector2(width - border - 6, border + 13),
		Vector2(width / 2.0, border + 5)
	]

	# build a smooth, four-connected main route
	var main_route: Array[Vector2i] = build_curved_route(anchors)

	# track all main route cells
	var main_cells: Dictionary = {}

	for cell in main_route:
		main_cells[cell] = true

	# carve the main tunnel
	for cell in main_route:
		carve_tunnel(
			grid,
			cell,
			2.5,
			3.0,
			border,
			width,
			height
		)

	# widen selected sections into larger caverns
	for i in range(20, main_route.size() - 1, 35):
		carve_chamber(
			grid,
			main_route[i],
			rng.randi_range(4, 5),
			rng.randi_range(3, 4),
			border,
			width,
			height
		)

	# add smaller connected exploration passages
	for i in range(12, main_route.size() - 1, 25):
		var origin: Vector2i = main_route[i]

		var direction: int = -1 if rng.randf() < 0.5 else 1
		var branch_length: int = rng.randi_range(7, 12)

		var branch_end := Vector2i(
			clampi(
				origin.x + direction * branch_length,
				border + 5,
				width - border - 6
			),
			clampi(
				origin.y + rng.randi_range(-5, 5),
				border + 5,
				height - border - 6
			)
		)

		var branch_route: Array[Vector2i] = build_grid_route(
			origin,
			branch_end
		)

		# carve the side passage
		for cell in branch_route:
			carve_tunnel(
				grid,
				cell,
				2.0,
				2.5,
				border,
				width,
				height
			)

		# widen the end of the passage
		carve_chamber(
			grid,
			branch_end,
			4,
			3,
			border,
			width,
			height
		)

	# restore the solid outer boundary
	apply_border(grid, width, height, border)

	var spawn_cell: Vector2i = main_route[0]
	var exit_cell: Vector2i = main_route[-1]

	# verify that the main tunnel is connected
	var route_valid: bool = is_grid_connected(
		grid,
		spawn_cell,
		exit_cell
	)

	return {
		"spawn_cell": spawn_cell,
		"exit_cell": exit_cell,
		"route_points": main_route,
		"route_valid": route_valid
	}


# creates a smooth route using catmull-rom interpolation
static func build_curved_route(
	anchors: Array[Vector2]
) -> Array[Vector2i]:
	var points: Array[Vector2i] = []

	if anchors.size() < 2:
		return points

	var samples_per_segment: int = 24

	for i in range(anchors.size() - 1):
		var p0: Vector2 = anchors[maxi(i - 1, 0)]
		var p1: Vector2 = anchors[i]
		var p2: Vector2 = anchors[i + 1]
		var p3: Vector2 = anchors[mini(i + 2, anchors.size() - 1)]

		for sample in range(samples_per_segment + 1):
			if i > 0 and sample == 0:
				continue

			var t: float = float(sample) / float(samples_per_segment)
			var t2: float = t * t
			var t3: float = t2 * t

			var position: Vector2 = 0.5 * (
				(2.0 * p1)
				+ (-p0 + p2) * t
				+ (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2
				+ (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3
			)

			var target := Vector2i(
				roundi(position.x),
				roundi(position.y)
			)

			if points.is_empty():
				points.append(target)
			else:
				append_cardinal_line(points, target)

	return points


# creates a four-connected path between two grid positions
static func build_grid_route(
	start: Vector2i,
	finish: Vector2i
) -> Array[Vector2i]:
	var points: Array[Vector2i] = [start]
	append_cardinal_line(points, finish)
	return points


# adds cardinal steps between the last point and a target
static func append_cardinal_line(
	points: Array[Vector2i],
	target: Vector2i
) -> void:
	var current: Vector2i = points[-1]

	while current != target:
		var remaining_x: int = absi(target.x - current.x)
		var remaining_y: int = absi(target.y - current.y)

		if remaining_x > 0 and remaining_y > 0:
			# alternate axes to avoid long staircase patterns
			if remaining_x >= remaining_y:
				current.x += 1 if target.x > current.x else -1
			else:
				current.y += 1 if target.y > current.y else -1

		elif remaining_x > 0:
			current.x += 1 if target.x > current.x else -1

		elif remaining_y > 0:
			current.y += 1 if target.y > current.y else -1

		if points[-1] != current:
			points.append(current)


# carves a narrow passage while preserving its rocky floor
static func carve_tunnel(
	grid: Array,
	center: Vector2i,
	radius_x: float,
	radius_y: float,
	border: int,
	width: int,
	height: int
) -> void:
	for offset_y in range(-ceili(radius_y), 1):
		for offset_x in range(-ceili(radius_x), ceili(radius_x) + 1):
			var x: int = center.x + offset_x
			var y: int = center.y + offset_y

			if (
				x < border or x >= width - border
				or y < border or y >= height - border
			):
				continue

			var dx: float = float(offset_x) / radius_x
			var dy: float = float(offset_y) / radius_y

			if dx * dx + dy * dy <= 1.0:
				grid[y][x] = 0

	# preserve a continuous rocky floor
	for offset_x in range(-2, 3):
		var x: int = center.x + offset_x
		var floor_y: int = center.y + 1

		if (
			x >= border and x < width - border
			and floor_y >= border and floor_y < height - border
		):
			grid[floor_y][x] = 1


# carves a larger irregular chamber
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

			var variation: float = (
				0.12 * sin(float(x * 3 + y * 5))
				+ 0.06 * cos(float(x * 7 - y * 2))
			)

			if dx * dx + dy * dy <= 1.0 + variation:
				grid[y][x] = 0


# carves an irregular ellipse into the cave grid
static func carve_ellipse(
	grid: Array,
	center: Vector2i,
	radius_x: float,
	radius_y: float,
	border: int,
	width: int,
	height: int
) -> void:
	var extent_x: int = ceili(radius_x)
	var extent_y: int = ceili(radius_y)

	for offset_y in range(-extent_y, extent_y + 1):
		for offset_x in range(-extent_x, extent_x + 1):
			var x: int = center.x + offset_x
			var y: int = center.y + offset_y

			if (
				x < border or x >= width - border
				or y < border or y >= height - border
			):
				continue

			var dx: float = float(offset_x) / radius_x
			var dy: float = float(offset_y) / radius_y

			var variation: float = (
				0.08 * sin(float(x * 4 + y * 3))
				+ 0.05 * cos(float(x * 2 - y * 5))
			)

			if dx * dx + dy * dy <= 1.0 + variation:
				grid[y][x] = 0


# checks whether the entrance and exit connect through empty cells
static func is_grid_connected(
	grid: Array,
	start: Vector2i,
	finish: Vector2i
) -> bool:
	var height: int = grid.size()
	var width: int = grid[0].size()

	if (
		start.x < 0 or start.x >= width
		or start.y < 0 or start.y >= height
		or finish.x < 0 or finish.x >= width
		or finish.y < 0 or finish.y >= height
	):
		return false

	if (
		grid[start.y][start.x] != 0
		or grid[finish.y][finish.x] != 0
	):
		return false

	var directions: Array[Vector2i] = [
		Vector2i.UP,
		Vector2i.DOWN,
		Vector2i.LEFT,
		Vector2i.RIGHT
	]

	var visited: Dictionary = {start: true}
	var queue: Array[Vector2i] = [start]
	var queue_index: int = 0

	while queue_index < queue.size():
		var current: Vector2i = queue[queue_index]
		queue_index += 1

		if current == finish:
			return true

		for direction in directions:
			var next: Vector2i = current + direction

			if (
				next.x < 0 or next.x >= width
				or next.y < 0 or next.y >= height
				or grid[next.y][next.x] != 0
				or visited.has(next)
			):
				continue

			visited[next] = true
			queue.append(next)

	return false


# restores the solid boundary around the cave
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
