extends RefCounted
class_name CaveMovementGraph


# finds every position where the player can stand
static func find_standing_positions(
	grid: Array,
	width: int,
	height: int,
	settings: Dictionary,
	border: int
) -> Array[Vector2i]:
	var positions: Array[Vector2i] = []
	var tile_size: int = int(settings["tile_size"])
	var half_height: float = float(settings["player_half_height"])
	var clearance: int = ceili((half_height * 2.0) / float(tile_size))

	for y in range(border + clearance, height - border - 1):
		for x in range(border, width - border):
			if grid[y][x] != 0 or grid[y + 1][x] != 1:
				continue

			var clear := true

			for offset in range(clearance):
				if grid[y - offset][x] == 1:
					clear = false
					break

			if clear:
				positions.append(Vector2i(x, y))

	return positions


# builds all valid movement connections from one position
static func get_neighbors(
	grid: Array,
	source: Vector2i,
	positions: Array[Vector2i],
	settings: Dictionary
) -> Array[Dictionary]:
	var neighbors: Array[Dictionary] = []

	for target in positions:
		if target == source:
			continue

		var dx: int = absi(target.x - source.x)
		var dy: int = target.y - source.y

		if dx > 8 or dy < -8 or dy > 10:
			continue

		if can_walk(source, target):
			neighbors.append({
				"position": target,
				"cost": float(dx)
			})
		elif can_move_between(grid, source, target, settings):
			neighbors.append({
				"position": target,
				"cost": Vector2(source).distance_to(Vector2(target)) + 1.0
			})

	return neighbors


# checks adjacent standing positions
static func can_walk(source: Vector2i, target: Vector2i) -> bool:
	return source.y == target.y and absi(source.x - target.x) == 1


# tests a jump or fall using the player's movement settings
static func can_move_between(
	grid: Array,
	source: Vector2i,
	target: Vector2i,
	settings: Dictionary
) -> bool:
	var tile_size: float = float(settings["tile_size"])
	var half_width: float = float(settings["player_half_width"])
	var half_height: float = float(settings["player_half_height"])
	var speed: float = float(settings["platformer_run_speed"])
	var gravity: float = float(settings["gravity"])
	var jump_velocity: float = float(settings["jump_velocity"])
	var step: float = float(settings["simulation_step"])

	var direction: float = sign(float(target.x - source.x))
	if direction == 0.0:
		return false

	var position := Vector2(
		(float(source.x) + 0.5) * tile_size,
		(float(source.y) + 1.0) * tile_size - half_height
	)

	var target_floor: float = float(target.y + 1) * tile_size
	var target_left: float = float(target.x) * tile_size
	var target_right: float = float(target.x + 1) * tile_size

	var vertical_speed: float = jump_velocity if target.y < source.y else 0.0

	# simulate the movement until landing or passing the target
	for frame in range(120):
		var previous_feet: float = position.y + half_height

		position.x += direction * speed * step
		position.y += vertical_speed * step
		vertical_speed += gravity * step

		var feet: float = position.y + half_height
		var player_left: float = position.x - half_width
		var player_right: float = position.x + half_width

		# detect a landing before checking collisions
		if (
			vertical_speed > 0.0
			and previous_feet <= target_floor
			and feet >= target_floor
			and player_right > target_left
			and player_left < target_right
		):
			return true

		if body_blocked(grid, position, half_width, half_height, tile_size):
			return false

		if direction > 0.0 and position.x > target_right + tile_size:
			return false

		if direction < 0.0 and position.x < target_left - tile_size:
			return false

	return false


# checks the player's rectangular collision bounds against the grid
static func body_blocked(
	grid: Array,
	position: Vector2,
	half_width: float,
	half_height: float,
	tile_size: float
) -> bool:
	var left: int = floori((position.x - half_width + 0.01) / tile_size)
	var right: int = floori((position.x + half_width - 0.01) / tile_size)
	var top: int = floori((position.y - half_height + 0.01) / tile_size)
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
