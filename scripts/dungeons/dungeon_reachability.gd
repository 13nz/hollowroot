
extends RefCounted
class_name DungeonReachability


# identifies platform surfaces and reports which can be reached from the spawn
func analyze(
	grid: Array[Array],
	horizontal_start: int,
	horizontal_end: int,
	vertical_start: int,
	vertical_end: int,
	spawn_platform: Dictionary,
	traversal_test: Callable
) -> Dictionary:
	var platforms: Array[Dictionary] = find_platform_surfaces(
		grid,
		horizontal_start,
		horizontal_end,
		vertical_start,
		vertical_end
	)

	var reachable: Array[Dictionary] = []
	var unreachable: Array[Dictionary] = []

	if platforms.is_empty():
		return {
			"platforms": platforms,
			"reachable": reachable,
			"unreachable": unreachable
		}

	var start_index: int = find_spawn_platform(platforms, spawn_platform)
	
	print("spawn platform requested: ", spawn_platform)
	print("spawn platform match index: ", start_index)

	var spawn_x: int = int(spawn_platform["x"])
	var spawn_y: int = int(spawn_platform["y"])
	var spawn_width: int = int(spawn_platform["width"])
	var spawn_center: int = spawn_x + floori(float(spawn_width) / 2.0)

	print("spawn center grid cell: ", spawn_center, ", ", spawn_y)
	#print("spawn platform row: ", grid[spawn_y])
	#print("spawn row above: ", grid[spawn_y - 1])

	if start_index == -1:
		push_warning("could not identify the spawn platform")

		return {
			"platforms": platforms,
			"reachable": reachable,
			"unreachable": platforms
		}

	# breadth-first search follows only two-way traversable connections
	var visited: Array[bool] = []

	for index in range(platforms.size()):
		visited.append(false)

	var queue: Array[int] = [start_index]
	visited[start_index] = true
	var queue_index: int = 0

	while queue_index < queue.size():
		var current_index: int = queue[queue_index]
		var current_platform: Dictionary = platforms[current_index]
		queue_index += 1

		reachable.append(current_platform)

		for target_index in range(platforms.size()):
			if visited[target_index]:
				continue

			var target_platform: Dictionary = platforms[target_index]

			if traversal_test.call(
				current_platform,
				int(target_platform["x"]),
				int(target_platform["width"]),
				int(target_platform["y"])
			):
				visited[target_index] = true
				queue.append(target_index)

	for index in range(platforms.size()):
		if not visited[index]:
			unreachable.append(platforms[index])

	return {
		"platforms": platforms,
		"reachable": reachable,
		"unreachable": unreachable
	}


# combines adjacent solid cells with empty space above into platform surfaces
func find_platform_surfaces(
	grid: Array[Array],
	horizontal_start: int,
	horizontal_end: int,
	vertical_start: int,
	vertical_end: int
) -> Array[Dictionary]:
	var platforms: Array[Dictionary] = []

	for y in range(vertical_start + 1, vertical_end):
		var x: int = horizontal_start

		while x < horizontal_end:
			var is_surface: bool = (
				grid[y][x] == 1
				and grid[y - 1][x] == 0
			)

			if not is_surface:
				x += 1
				continue

			var start_x: int = x

			while x < horizontal_end:
				if grid[y][x] != 1 or grid[y - 1][x] != 0:
					break

				x += 1

			platforms.append({
				"x": start_x,
				"y": y,
				"width": x - start_x
			})

	return platforms

# locates the surface containing the spawn and limits it to the actual spawn platform
func find_spawn_platform(
	platforms: Array[Dictionary],
	spawn_platform: Dictionary
) -> int:
	var spawn_center: float = (
		float(spawn_platform["x"])
		+ float(spawn_platform["width"]) / 2.0
	)

	var spawn_y: int = int(spawn_platform["y"])

	for index in range(platforms.size()):
		var platform: Dictionary = platforms[index]
		var platform_x: int = int(platform["x"])
		var platform_end: int = platform_x + int(platform["width"])

		if (
			int(platform["y"]) == spawn_y
			and spawn_center >= platform_x
			and spawn_center < platform_end
		):
			platforms[index] = spawn_platform.duplicate()
			return index

	return -1
