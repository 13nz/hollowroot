extends Camera2D

@export_range(0.1, 1.0, 0.05) var overview_padding: float = 0.9

var overview_active: bool = false
var player_position: Vector2
var player_zoom: Vector2


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_P:
			toggle_overview()


func toggle_overview() -> void:
	overview_active = not overview_active

	if overview_active:
		player_position = global_position
		player_zoom = zoom

		#var generator = get_tree().current_scene.get_node("DungeonGenerator")
		var generator = get_tree().current_scene.get_node("CavePrototype")
		var dungeon_size: Vector2 = generator.get_dungeon_size()

		var viewport_size: Vector2 = get_viewport_rect().size

		var zoom_x: float = viewport_size.x / dungeon_size.x
		var zoom_y: float = viewport_size.y / dungeon_size.y
		var overview_zoom: float = minf(zoom_x, zoom_y) * overview_padding

		top_level = true
		global_position = generator.global_position + dungeon_size / 2.0
		zoom = Vector2.ONE * overview_zoom

	else:
		global_position = player_position
		zoom = player_zoom
		top_level = false
