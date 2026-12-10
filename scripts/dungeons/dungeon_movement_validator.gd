
extends RefCounted
class_name DungeonMovementValidator

# stores references to the generated grid and movement configuration
var dungeon_grid: Array[Array] = []
var settings: Dictionary = {}
var player: CharacterBody2D


func configure(
	grid: Array[Array],
	movement_settings: Dictionary,
	player_reference: CharacterBody2D
) -> void:
	dungeon_grid = grid
	settings = movement_settings
	player = player_reference


# requires a safe route between platforms in both directions
func can_traverse_between_platforms(
	source_platform: Dictionary,
	target_x: int,
	target_width: int,
	target_y: int
) -> bool:
	var target_platform: Dictionary = {
		"x": target_x,
		"y": target_y,
		"width": target_width
	}

	return (
		can_traverse_one_way(source_platform, target_platform)
		and can_traverse_one_way(target_platform, source_platform)
	)


# checks whether a platform can be reached by jumping or falling
func can_traverse_one_way(
	source_platform: Dictionary,
	target_platform: Dictionary
) -> bool:
	var target_x: int = int(target_platform["x"])
	var target_width: int = int(target_platform["width"])
	var target_y: int = int(target_platform["y"])

	if is_jump_clear(
		source_platform,
		target_x,
		target_width,
		target_y
	):
		return true

	return is_fall_clear(
		source_platform,
		target_x,
		target_width,
		target_y
	)



# simulates a jump using the player's actual movement values
func is_jump_clear(
	source_platform: Dictionary,
	target_x: int,
	target_width: int,
	target_y: int,
	require_target_floor: bool = true
) -> bool:
	var tile_size: int = int(settings["tile_size"])
	var half_width: float = float(settings["player_half_width"])
	var half_height: float = float(settings["player_half_height"])
	var safety_margin: float = float(settings["jump_safety_margin"])
	var simulation_step: float = float(settings["jump_simulation_step"])

	var source_x: int = int(source_platform["x"])
	var source_y: int = int(source_platform["y"])
	var source_width: int = int(source_platform["width"])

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
		start_x = (
			float(source_x + source_width) * tile_size
			- half_width - 1.0
		)
	else:
		start_x = (
			float(source_x) * tile_size
			+ half_width + 1.0
		)

	var simulated_position: Vector2 = Vector2(
		start_x,
		float(source_y * tile_size) - half_height
	)

	var target_surface_y: float = float(target_y * tile_size)
	
	var target_left: float = float(target_x * tile_size)
	var target_right: float = float(
		(target_x + target_width) * tile_size
	)

	var vertical_speed: float = float(player.get("jump_velocity"))
	var gravity_value: float = float(player.get("gravity"))
	# validate jumps using normal movement so the route does not require running
	var horizontal_speed: float = float(player.get("platformer_speed"))

	var elapsed_time: float = 0.0

	while elapsed_time < 2.0:
		var delta: float = simulation_step

		simulated_position.x += direction * horizontal_speed * delta
		simulated_position.y += vertical_speed * delta
		vertical_speed += gravity_value * delta
		elapsed_time += delta

		if not is_body_inside_playable_area(simulated_position):
			return false

		var feet_position: float = simulated_position.y + half_height

		# handle landing before the simulated body passes through the platform
		if vertical_speed > 0.0 and feet_position >= target_surface_y:
			target_left = float(target_x * tile_size)
			target_right = float(
				(target_x + target_width) * tile_size
			)

			var player_left: float = simulated_position.x - half_width
			var player_right: float = simulated_position.x + half_width

			# reject a landing when the player does not overlap the target
			if not (
				player_right > target_left
				and player_left < target_right
			):
				return false

			# align the body with the exact target surface before checking collision
			var landing_position: Vector2 = Vector2(
				simulated_position.x,
				target_surface_y - half_height
			)

			if not is_body_inside_playable_area(landing_position):
				return false

			# reject landings where solid rock blocks the player's body
			if is_body_blocked(landing_position):
				return false

			# verify the target floor when the platform has already been placed
			if require_target_floor:
				var landing_left: float = landing_position.x - half_width
				var landing_right: float = landing_position.x + half_width

				var first_landing_cell: int = floori(
					landing_left / tile_size
				)
				var last_landing_cell: int = floori(
					(landing_right - 0.01) / tile_size
				)

				for landing_cell in range(
					first_landing_cell,
					last_landing_cell + 1
				):
					if not is_inside_grid(landing_cell, target_y):
						return false

					if dungeon_grid[target_y][landing_cell] != 1:
						return false

			return true

		# reject jumps that collide with solid rock before landing
		if is_body_blocked(simulated_position):
			return false

		if (
			direction > 0.0
			and simulated_position.x >= target_right + tile_size
		):
			return false

		if (
			direction < 0.0
			and simulated_position.x <= target_left - tile_size
		):
			return false

	return false



# simulates walking off a higher platform and falling onto a lower one
func is_fall_clear(
	source_platform: Dictionary,
	target_x: int,
	target_width: int,
	target_y: int
) -> bool:
	var tile_size: int = int(settings["tile_size"])
	var half_width: float = float(settings["player_half_width"])
	var half_height: float = float(settings["player_half_height"])
	var simulation_step: float = float(settings["jump_simulation_step"])

	var source_x: int = int(source_platform["x"])
	var source_y: int = int(source_platform["y"])
	var source_width: int = int(source_platform["width"])

	var source_surface_y: float = float(source_y * tile_size)
	var target_surface_y: float = float(target_y * tile_size)
	
	

	# falling is only useful when the destination is lower
	if target_surface_y <= source_surface_y:
		return false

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
		start_x = (
			float(source_x + source_width) * tile_size
			- half_width - 1.0
		)
	else:
		start_x = (
			float(source_x) * tile_size
			+ half_width + 1.0
		)

	var simulated_position: Vector2 = Vector2(
		start_x,
		source_surface_y - half_height
	)

	var vertical_speed: float = 0.0
	var gravity_value: float = float(player.get("gravity"))
	# use normal movement speed for guaranteed traversal
	var horizontal_speed: float = float(player.get("platformer_speed"))

	var elapsed_time: float = 0.0

	while elapsed_time < 2.0:
		var delta: float = simulation_step

		simulated_position.x += direction * horizontal_speed * delta
		simulated_position.y += vertical_speed * delta
		vertical_speed += gravity_value * delta
		elapsed_time += delta

		if not is_body_inside_playable_area(simulated_position):
			return false

		var feet_position: float = simulated_position.y + half_height

		# accept a landing only if the player reaches the lower platform
		if vertical_speed > 0.0 and feet_position >= target_surface_y:
			var target_left: float = float(target_x * tile_size)
			var target_right: float = float(
				(target_x + target_width) * tile_size
			)

			var player_left: float = simulated_position.x - half_width
			var player_right: float = simulated_position.x + half_width

			return (
				player_right > target_left
				and player_left < target_right
			)

		if is_body_blocked(simulated_position):
			return false

	return false


# checks whether the player's collision bounds overlap solid grid cells
func is_body_blocked(body_position: Vector2) -> bool:
	var tile_size: int = int(settings["tile_size"])
	var half_width: float = float(settings["player_half_width"])
	var half_height: float = float(settings["player_half_height"])

	var left: float = body_position.x - half_width
	var right: float = body_position.x + half_width
	var top: float = body_position.y - half_height
	var bottom: float = body_position.y + half_height

	var start_x: int = floori(left / tile_size)
	var end_x: int = floori((right - 0.01) / tile_size)
	var start_y: int = floori(top / tile_size)
	var end_y: int = floori((bottom - 0.01) / tile_size)

	for y in range(start_y, end_y + 1):
		for x in range(start_x, end_x + 1):
			if not is_inside_grid(x, y):
				return true

			if dungeon_grid[y][x] == 1:
				return true

	return false


# prevents simulated movement from leaving the playable region
func is_body_inside_playable_area(body_position: Vector2) -> bool:
	var tile_size: int = int(settings["tile_size"])
	var half_width: float = float(settings["player_half_width"])
	var half_height: float = float(settings["player_half_height"])
	var horizontal_border: int = int(settings["horizontal_border"])
	var vertical_border: int = int(settings["vertical_border"])
	var playable_width: int = int(settings["playable_width"])
	var playable_height: int = int(settings["playable_height"])

	var left: float = body_position.x - half_width
	var right: float = body_position.x + half_width
	var top: float = body_position.y - half_height
	var bottom: float = body_position.y + half_height

	var minimum_x: float = horizontal_border * tile_size
	var maximum_x: float = (horizontal_border + playable_width) * tile_size
	var minimum_y: float = vertical_border * tile_size
	var maximum_y: float = (vertical_border + playable_height) * tile_size

	return (
		left >= minimum_x
		and right <= maximum_x
		and top >= minimum_y
		and bottom <= maximum_y
	)


# checks whether a grid coordinate exists
func is_inside_grid(x: int, y: int) -> bool:
	return (
		y >= 0
		and y < dungeon_grid.size()
		and x >= 0
		and x < dungeon_grid[y].size()
	)
