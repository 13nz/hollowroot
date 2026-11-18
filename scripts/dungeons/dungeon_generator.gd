extends Node2D
class_name DungeonGenerator

const PathGeneratorScript = preload("res://scripts/dungeons/dungeon_path_generator.gd")
const GeometryGeneratorScript = preload("res://scripts/dungeons/dungeon_geometry_generator.gd")
const MovementValidatorScript = preload("res://scripts/dungeons/dungeon_movement_validator.gd")
const ReachabilityAnalyzerScript = preload("res://scripts/dungeons/dungeon_reachability.gd")
const CellularAutomataScript = preload("res://scripts/dungeons/dungeon_cellular_automata.gd")

enum DungeonType {
	VERTICAL,
	HORIZONTAL,
	MIXED
}

const TILE_SIZE: int = 32
const TERRAIN_SET_ID: int = 0
const TERRAIN_ID: int = 0

@export_group("dungeon configuration")
@export var dungeon_type: DungeonType = DungeonType.VERTICAL
@export_range(1, 10, 1) var difficulty: int = 1
@export var generate_on_ready: bool = true

@export_group("dungeon dimensions")
@export_range(10, 100, 1) var playable_width: int = 24
@export_range(10, 100, 1) var playable_height: int = 36

@export_group("boundary")
@export_range(1, 20, 1) var horizontal_border: int = 5
@export_range(1, 20, 1) var vertical_border: int = 4

@export_group("generation")
@export var random_seed: int = -1
@export_range(0.0, 1.0, 0.05) var platform_density: float = 0.45
@export_range(0, 10, 1) var max_branches: int = 2

@export_group("platform dimensions")
@export_range(2, 10, 1) var min_platform_width: int = 3
@export_range(2, 15, 1) var max_platform_width: int = 6
@export_range(1, 4, 1) var main_platform_depth: int = 2

@export_group("movement constraints")
@export_range(1, 10, 1) var max_horizontal_gap_tiles: int = 2
@export_range(1, 10, 1) var max_vertical_gap_tiles: int = 2

@export_group("jump validation")
@export var player_half_width: float = 8.0
@export var player_half_height: float = 12.0
@export var jump_simulation_step: float = 1.0 / 60.0
@export var jump_safety_margin: float = 4.0

@export_group("rock formations")
@export var generate_rock_formations: bool = true
@export_range(0, 20, 1) var formation_count: int = 12
@export_range(1, 8, 1) var formation_depth: int = 6
@export_range(1, 10, 1) var formation_height: int = 7
@export_range(1, 8, 1) var formation_route_clearance: int = 4

@export_group("cellular automata")
@export var use_cellular_automata: bool = true
@export_range(0.1, 0.8, 0.05) var cellular_fill_probability: float = 0.48
@export_range(1, 10, 1) var cellular_smoothing_iterations: int = 5
@export_range(1, 8, 1) var cellular_birth_limit: int = 5
@export_range(1, 8, 1) var cellular_survival_limit: int = 4
@export_range(1, 8, 1) var cellular_route_clearance: int = 3
@export var cellular_boundary_rock: bool = true


@export_group("floating platforms")
@export var generate_floating_platforms: bool = true
@export_range(0, 40, 1) var floating_platform_count: int = 18
@export_range(2, 6, 1) var floating_platform_min_width: int = 2
@export_range(2, 8, 1) var floating_platform_max_width: int = 5

@export_group("optional branches")
@export var generate_optional_branches: bool = true
@export_range(1, 3, 1) var branch_platform_count: int = 2
@export_range(1, 10, 1) var branch_minimum_gap: int = 1

@export_group("scene references")
@export var terrain_layer: TileMapLayer
@export var player: CharacterBody2D
@export var player_spawn: Marker2D
@export var dungeon_exit: Area2D

var rng: RandomNumberGenerator = RandomNumberGenerator.new()
var dungeon_grid: Array[Array] = []
var main_path: Array[Dictionary] = []
var optional_branches: Array[Array] = []
var loot_positions: Array[Vector2i] = []
var protected_route_rows: Array[int] = []

var path_generator: DungeonPathGenerator
var geometry_generator: DungeonGeometryGenerator
var movement_validator: DungeonMovementValidator
var reachability_analyzer: DungeonReachability

var total_width: int:
	get:
		return playable_width + horizontal_border * 2

var total_height: int:
	get:
		return playable_height + vertical_border * 2


func _ready() -> void:
	if random_seed < 0:
		rng.randomize()
	else:
		rng.seed = random_seed

	if generate_on_ready:
		generate_dungeon()


# creates helper modules once and refreshes their shared references for each attempt
func configure_generators() -> void:
	if movement_validator == null:
		movement_validator = MovementValidatorScript.new()
	if path_generator == null:
		path_generator = PathGeneratorScript.new()
	if geometry_generator == null:
		geometry_generator = GeometryGeneratorScript.new()
	if reachability_analyzer == null:
		reachability_analyzer = ReachabilityAnalyzerScript.new()

	var settings: Dictionary = get_generation_settings()

	movement_validator.configure(dungeon_grid, settings, player)
	path_generator.configure(
		dungeon_grid,
		settings,
		rng,
		Callable(movement_validator, "is_jump_clear")
	)
	geometry_generator.configure(
		dungeon_grid,
		settings,
		rng,
		main_path,
		Callable(self, "validate_main_path")
	)


func get_generation_settings() -> Dictionary:
	return {
		"tile_size": TILE_SIZE,
		"horizontal_border": horizontal_border,
		"vertical_border": vertical_border,
		"playable_width": playable_width,
		"playable_height": playable_height,
		"max_horizontal_gap_tiles": max_horizontal_gap_tiles,
		"max_vertical_gap_tiles": max_vertical_gap_tiles,
		"min_platform_width": min_platform_width,
		"max_platform_width": max_platform_width,
		"player_half_width": player_half_width,
		"player_half_height": player_half_height,
		"jump_simulation_step": jump_simulation_step,
		"jump_safety_margin": jump_safety_margin,
		"max_branches": max_branches,
		"branch_platform_count": branch_platform_count,
		"branch_minimum_gap": branch_minimum_gap,
		"formation_count": formation_count,
		"formation_depth": formation_depth,
		"formation_height": formation_height,
		"floating_platform_count": floating_platform_count,
		"floating_platform_min_width": floating_platform_min_width,
		"floating_platform_max_width": floating_platform_max_width,
		"main_platform_depth": main_platform_depth,
	}


func generate_dungeon() -> void:
	if not validate_configuration():
		return

	var generation_succeeded: bool = false

	for attempt in range(40):
		main_path.clear()
		optional_branches.clear()
		loot_positions.clear()
		protected_route_rows.clear()

		initialize_grid()
		configure_generators()

		main_path = path_generator.generate_main_path()
		if main_path.is_empty():
			print("attempt ", attempt + 1, ": main route generation failed")
			continue

		# reconfigure geometry after the main route has been created
		geometry_generator.configure(
			dungeon_grid,
			get_generation_settings(),
			rng,
			main_path,
			Callable(self, "validate_main_path")
		)

		if generate_rock_formations:
			if use_cellular_automata:
				var cellular_generator: DungeonCellularAutomata = CellularAutomataScript.new()

				var generated_cells: Array[Vector2i] = (
					cellular_generator.generate_rock_cells(
						playable_width,
						playable_height,
						horizontal_border,
						vertical_border,
						main_path,
						rng,
						cellular_fill_probability,
						cellular_smoothing_iterations,
						cellular_birth_limit,
						cellular_survival_limit,
						cellular_route_clearance,
						cellular_boundary_rock
					)
				)

				var accepted_cells: int = 0
				var added_cells: Array[Vector2i] = []

				# add the complete cave layout before validating the main route
				for cell in generated_cells:
					if dungeon_grid[cell.y][cell.x] == 1:
						continue

					dungeon_grid[cell.y][cell.x] = 1
					added_cells.append(cell)

				if validate_main_path():
					accepted_cells = added_cells.size()
				else:
					# restore the original grid if the cave blocks the guaranteed route
					for cell in added_cells:
						dungeon_grid[cell.y][cell.x] = 0

					print("cellular automata layout rejected: main route blocked")

				print("cellular automata rock cells added: ", accepted_cells)
			else:
				geometry_generator.generate_formations()

		if generate_floating_platforms:
			geometry_generator.generate_floating_platforms_pass()

		if generate_optional_branches:
			var branch_report: Dictionary = path_generator.generate_branches(main_path)
			optional_branches.assign(branch_report["branches"])
			loot_positions.assign(branch_report["loot_positions"])

		# store route rows for later systems that need to protect the main path
		for platform in main_path:
			var route_y: int = int(platform["y"])
			if not protected_route_rows.has(route_y):
				protected_route_rows.append(route_y)

		if not validate_main_path():
			print("attempt ", attempt + 1, ": main route validation failed")
			continue

		# analyze platform accessibility after all geometry has been generated
		var reachability_report: Dictionary = reachability_analyzer.analyze(
			dungeon_grid,
			horizontal_border,
			horizontal_border + playable_width,
			vertical_border,
			vertical_border + playable_height,
			main_path.front(),
			Callable(movement_validator, "is_jump_clear")
		)

		
		print("detected platforms: ", reachability_report["platforms"].size())
		print("reachable platforms: ", reachability_report["reachable"].size())
		print("unreachable platforms: ", reachability_report["unreachable"].size())

		# reject the layout if the exit cannot be reached from the spawn
		if not is_platform_reachable(
			main_path.back(),
			reachability_report["reachable"]
		):
			print("attempt ", attempt + 1, ": exit platform is unreachable")
			continue

		generation_succeeded = true

		print("accepted dungeon layout on attempt ", attempt + 1)
		break

	if not generation_succeeded:
		push_error("dungeon generation failed after all attempts")
		return

	render_dungeon()
	update_spawn_and_exit()

	print("dungeon generated")
	print("dimensions: ", total_width, " x ", total_height)
	print("main path platforms: ", main_path.size())
	print("optional branches: ", optional_branches.size())
	print("loot locations: ", loot_positions.size())
	print("generation seed: ", rng.seed)


# validates exported references and values before generation starts
func validate_configuration() -> bool:
	if terrain_layer == null or player == null:
		push_error("terrain layer or player reference is missing")
		return false

	if player_spawn == null or dungeon_exit == null:
		push_error("spawn or exit reference is missing")
		return false

	if min_platform_width > max_platform_width:
		push_error("minimum platform width cannot exceed maximum")
		return false

	if min_platform_width > playable_width:
		push_error("minimum platform width exceeds playable width")
		return false

	if player.get("jump_velocity") == null:
		push_error("player jump velocity could not be found")
		return false

	if player.get("gravity") == null:
		push_error("player gravity could not be found")
		return false

	if player.get("platformer_run_speed") == null:
		push_error("player platformer run speed could not be found")
		return false

	if float(player.get("jump_velocity")) >= 0.0:
		push_error("player jump velocity must be negative")
		return false

	if float(player.get("gravity")) <= 0.0:
		push_error("player gravity must be positive")
		return false

	return true


# creates an empty logical grid and then fills its outer boundary
func initialize_grid() -> void:
	dungeon_grid.clear()

	for y in range(total_height):
		var row: Array[int] = []
		for x in range(total_width):
			row.append(0)
		dungeon_grid.append(row)

	generate_boundaries()


func generate_boundaries() -> void:
	for y in range(total_height):
		for x in range(total_width):
			if not is_inside_playable_area(x, y):
				dungeon_grid[y][x] = 1


# validates every consecutive jump in the guaranteed route
func validate_main_path() -> bool:
	if main_path.size() < 2:
		return false

	for index in range(main_path.size() - 1):
		var source_platform: Dictionary = main_path[index]
		var target_platform: Dictionary = main_path[index + 1]

		if not movement_validator.is_jump_clear(
			source_platform,
			int(target_platform["x"]),
			int(target_platform["width"]),
			int(target_platform["y"])
		):
			print(
				"route validation failed between platforms ",
				index,
				" and ",
				index + 1
			)
			print("source: ", source_platform, " target: ", target_platform)
			return false

	return true


# checks whether a coordinate is inside the playable rectangle
func is_inside_playable_area(x: int, y: int) -> bool:
	return (
		x >= horizontal_border
		and x < horizontal_border + playable_width
		and y >= vertical_border
		and y < vertical_border + playable_height
	)


# checks whether a coordinate exists in the complete grid
func is_inside_grid(x: int, y: int) -> bool:
	return (
		x >= 0
		and x < total_width
		and y >= 0
		and y < total_height
	)


# converts the logical grid into terrain tiles
func render_dungeon() -> void:
	terrain_layer.clear()
	var terrain_cells: Array[Vector2i] = []

	for y in range(total_height):
		for x in range(total_width):
			if dungeon_grid[y][x] == 1:
				terrain_cells.append(Vector2i(x, y))

	terrain_layer.set_cells_terrain_connect(
		terrain_cells,
		TERRAIN_SET_ID,
		TERRAIN_ID,
		true
	)


# positions the player spawn and exit using the first and last route platforms
func update_spawn_and_exit() -> void:
	if main_path.is_empty():
		return

	var spawn_platform: Dictionary = main_path.front()
	var exit_platform: Dictionary = main_path.back()

	var spawn_local_position: Vector2 = Vector2(
		(
			float(spawn_platform["x"])
			+ float(spawn_platform["width"]) / 2.0
		) * TILE_SIZE,
		float(spawn_platform["y"]) * TILE_SIZE - 12.0
	)

	var exit_local_position: Vector2 = Vector2(
		(
			float(exit_platform["x"])
			+ float(exit_platform["width"]) / 2.0
		) * TILE_SIZE,
		float(exit_platform["y"]) * TILE_SIZE - 16.0
	)

	player_spawn.global_position = terrain_layer.to_global(spawn_local_position)
	dungeon_exit.global_position = terrain_layer.to_global(exit_local_position)

	player.global_position = player_spawn.global_position
	player.velocity = Vector2.ZERO


# checks whether a route platform exists in the reachable platform set
func is_platform_reachable(
	target_platform: Dictionary,
	reachable_platforms: Array[Dictionary]
) -> bool:
	var target_x: int = int(target_platform["x"])
	var target_y: int = int(target_platform["y"])
	var target_width: int = int(target_platform["width"])

	var target_center: float = (
		float(target_x) + float(target_width) / 2.0
	)

	for platform in reachable_platforms:
		var platform_x: int = int(platform["x"])
		var platform_y: int = int(platform["y"])
		var platform_width: int = int(platform["width"])

		if platform_y != target_y:
			continue

		if (
			target_center >= platform_x
			and target_center < platform_x + platform_width
		):
			return true

	return false
	
# helper for camera script to get full dungeon view
func get_dungeon_size() -> Vector2:
	return Vector2(total_width, total_height) * TILE_SIZE
