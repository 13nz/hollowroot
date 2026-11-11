extends Area2D

@export_file("*.tscn") var dungeon_scene: String

var player_nearby: bool = false


func _ready() -> void:
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)

# triggers interaction icon & prompt
func _on_body_entered(body: Node2D) -> void:
	if body is CharacterBody2D:
		player_nearby = true
		print("press interact to enter dungeon")


func _on_body_exited(body: Node2D) -> void:
	if body is CharacterBody2D:
		player_nearby = false


func _unhandled_input(event: InputEvent) -> void:
	if player_nearby and event.is_action_pressed("interact"):
		enter_dungeon()

# handles scenen change to dungeon 
func enter_dungeon() -> void:
	if dungeon_scene.is_empty():
		print("no dungeon scene assigned")
		return

	get_tree().change_scene_to_file(dungeon_scene)
