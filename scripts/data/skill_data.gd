extends Resource
class_name SkillData

enum SkillType {
	ACTIVE,
	PASSIVE,
	MOVEMENT,
	DEFENSIVE,
	SUMMON
}

@export var id: StringName
@export var display_name: String = "unnamed skill"
@export_multiline var description: String
@export var icon: Texture2D
@export var skill_type: SkillType = SkillType.ACTIVE

@export_group("requirements")
@export var skill_point_cost: int = 1
@export var required_level: int = 1
@export var prerequisite_ids: Array[StringName] = []

@export_group("ability stats")
@export var damage: float = 0.0
@export var cooldown: float = 5.0
@export var range: float = 0.0
@export var duration: float = 0.0
@export var pixie_dust_cost: float = 0.0

@export_group("passive bonuses")
@export var bonus_max_health: float = 0.0
@export var bonus_damage_percent: float = 0.0
@export var bonus_defence: float = 0.0
@export var bonus_move_speed_percent: float = 0.0
@export var bonus_critical_chance: float = 0.0
