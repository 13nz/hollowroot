extends Node
class_name PlayerStats

signal health_changed(current_health: float, maximum_health: float)
signal stats_changed

@export_group("base stats")
@export var base_max_health: float = 100.0
@export var base_damage: float = 10.0
@export var base_defence: float = 0.0
@export var base_move_speed: float = 100.0
@export var base_critical_chance: float = 0.05

var max_health: float = 100.0
var damage: float = 10.0
var defence: float = 0.0
var move_speed: float = 100.0
var critical_chance: float = 0.05

var current_health: float = 100.0


func _ready() -> void:
	current_health = base_max_health
	recalculate_stats()

# apply stat modifications
func recalculate_stats() -> void:
	var old_max_health: float = max_health
	var old_health_ratio: float = 1.0

	if old_max_health > 0.0:
		old_health_ratio = current_health / old_max_health

	max_health = base_max_health
	damage = base_damage
	defence = base_defence
	move_speed = base_move_speed
	critical_chance = base_critical_chance

	var damage_bonus_percent: float = 0.0
	var speed_bonus_percent: float = 0.0

	# handles player unlocked skills & upgrades
	for skill in PlayerProgression.unlocked_skills:
		if skill.skill_type != SkillData.SkillType.PASSIVE:
			continue

		max_health += skill.bonus_max_health
		defence += skill.bonus_defence
		damage_bonus_percent += skill.bonus_damage_percent
		speed_bonus_percent += skill.bonus_move_speed_percent
		critical_chance += skill.bonus_critical_chance

	for upgrade in PlayerProgression.purchased_upgrades:
		max_health += upgrade.bonus_max_health
		defence += upgrade.bonus_defence
		damage += upgrade.bonus_damage

	damage *= 1.0 + damage_bonus_percent
	move_speed *= 1.0 + speed_bonus_percent
	critical_chance = clampf(critical_chance, 0.0, 1.0)

	current_health = clampf(
		old_health_ratio * max_health,
		0.0,
		max_health
	)

	health_changed.emit(current_health, max_health)
	stats_changed.emit()

# handles stat changes from damage taking
func take_damage(amount: float) -> void:
	var actual_damage: float = maxf(0.0, amount - defence)

	current_health = maxf(0.0, current_health - actual_damage)
	health_changed.emit(current_health, max_health)

	if current_health <= 0.0:
		die()

# handles healing
func heal(amount: float) -> void:
	if amount <= 0.0:
		return

	current_health = minf(max_health, current_health + amount)
	health_changed.emit(current_health, max_health)


# player death
func die() -> void:
	# notify the game flow when the player is defeated
	print("player defeated")
