extends RefCounted
class_name CavePathfinder


# finds the cheapest route between two standing positions
static func find_path(
	grid: Array,
	positions: Array[Vector2i],
	start: Vector2i,
	goal: Vector2i,
	settings: Dictionary
) -> Array[Vector2i]:
	var open: Array[Vector2i] = [start]
	var closed: Dictionary = {}
	var came_from: Dictionary = {}
	var g_score: Dictionary = {start: 0.0}
	var f_score: Dictionary = {start: heuristic(start, goal)}

	while not open.is_empty():
		var current: Vector2i = get_lowest_score(open, f_score)

		if current == goal:
			return reconstruct_path(came_from, current)

		open.erase(current)
		closed[current] = true

		var neighbors: Array[Dictionary] = CaveMovementGraph.get_neighbors(
			grid,
			current,
			positions,
			settings
		)

		for neighbor in neighbors:
			var next: Vector2i = neighbor["position"]

			if closed.has(next):
				continue

			var tentative_g: float = (
				float(g_score[current]) + float(neighbor["cost"])
			)

			if not g_score.has(next) or tentative_g < float(g_score[next]):
				came_from[next] = current
				g_score[next] = tentative_g
				f_score[next] = tentative_g + heuristic(next, goal)

				if not open.has(next):
					open.append(next)

	return []


# estimates remaining movement cost
static func heuristic(a: Vector2i, b: Vector2i) -> float:
	return Vector2(a).distance_to(Vector2(b))


# selects the open position with the lowest estimated total cost
static func get_lowest_score(
	open: Array[Vector2i],
	scores: Dictionary
) -> Vector2i:
	var best: Vector2i = open[0]
	var best_score: float = float(scores.get(best, INF))

	for position in open:
		var score: float = float(scores.get(position, INF))

		if score < best_score:
			best = position
			best_score = score

	return best


# reconstructs the path from the goal to the start
static func reconstruct_path(
	came_from: Dictionary,
	current: Vector2i
) -> Array[Vector2i]:
	var path: Array[Vector2i] = [current]

	while came_from.has(current):
		current = came_from[current]
		path.push_front(current)

	return path
