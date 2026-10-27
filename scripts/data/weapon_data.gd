extends Resource
class_name WeaponData

enum WeaponType {
	MELEE,
	PROJECTILE,
	MAGIC
}

@export var id: StringName
@export var display_name: String = "unnamed weapon"
@export_multiline var description: String
@export var icon: Texture2D
@export var weapon_type: WeaponType = WeaponType.MELEE

@export_group("combat stats")
@export var base_damage: float = 10.0
@export var attack_cooldown: float = 0.5
@export var attack_range: float = 24.0
@export var knockback: float = 0.0
@export var critical_chance: float = 0.0
@export var critical_multiplier: float = 1.5

@export_group("economy")
@export var dewdrop_cost: int = 0
@export var ancient_seed_cost: int = 0
@export var unlocked_by_default: bool = false
