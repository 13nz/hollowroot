extends Resource
class_name UpgradeData

@export var id: StringName
@export var display_name: String = "unnamed upgrade"
@export_multiline var description: String
@export var icon: Texture2D

@export_group("requirements")
@export var dewdrop_cost: int = 0
@export var ancient_seed_cost: int = 0
@export var prerequisite_ids: Array[StringName] = []

@export_group("stat bonuses")
@export var bonus_damage: float = 0.0
@export var bonus_attack_speed_percent: float = 0.0
@export var bonus_max_health: float = 0.0
@export var bonus_defence: float = 0.0
