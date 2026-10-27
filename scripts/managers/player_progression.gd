extends Node

signal weapon_acquired(weapon: WeaponData)
signal weapon_equipped(weapon: WeaponData)
signal skill_unlocked(skill: SkillData)
signal skill_equipped(skill: SkillData, slot: int)
signal currency_changed
signal inventory_changed

const MAX_EQUIPPED_SKILLS: int = 4

var owned_weapons: Array[WeaponData] = []
var unlocked_skills: Array[SkillData] = []
var purchased_upgrades: Array[UpgradeData] = []

var equipped_weapon: WeaponData
var equipped_skills: Array[SkillData] = []

var dewdrops: int = 0
var ancient_seeds: int = 0
var skill_points: int = 0
var nectar_count: int = 0
var max_nectar: int = 2


func _ready() -> void:
	equipped_skills.resize(MAX_EQUIPPED_SKILLS)


# check if weapon owned 
func owns_weapon(weapon_id: StringName) -> bool:
	for weapon in owned_weapons:
		if weapon.id == weapon_id:
			return true

	return false


# skill check 
func has_skill(skill_id: StringName) -> bool:
	for skill in unlocked_skills:
		if skill.id == skill_id:
			return true

	return false


# weapons buying
func acquire_weapon(weapon: WeaponData) -> bool:
	if weapon == null or owns_weapon(weapon.id):
		return false

	owned_weapons.append(weapon)
	weapon_acquired.emit(weapon)
	inventory_changed.emit()

	if equipped_weapon == null:
		equip_weapon(weapon.id)

	return true

# equips weapon
func equip_weapon(weapon_id: StringName) -> bool:
	for weapon in owned_weapons:
		if weapon.id == weapon_id:
			equipped_weapon = weapon
			weapon_equipped.emit(weapon)
			return true

	return false

# skill unlocking management
func unlock_skill(skill: SkillData) -> bool:
	if skill == null or has_skill(skill.id):
		return false

	if skill_points < skill.skill_point_cost:
		return false

	for prerequisite_id in skill.prerequisite_ids:
		if not has_skill(prerequisite_id):
			return false

	skill_points -= skill.skill_point_cost
	unlocked_skills.append(skill)

	skill_unlocked.emit(skill)
	currency_changed.emit()
	inventory_changed.emit()

	return true

# equip a skill
func equip_skill(skill_id: StringName, slot: int) -> bool:
	if slot < 0 or slot >= MAX_EQUIPPED_SKILLS:
		return false

	if not has_skill(skill_id):
		return false

	for skill in unlocked_skills:
		if skill.id == skill_id:
			equipped_skills[slot] = skill
			skill_equipped.emit(skill, slot)
			return true

	return false

# Currency managers
func add_dewdrops(amount: int) -> void:
	dewdrops = maxi(0, dewdrops + amount)
	currency_changed.emit()


func spend_dewdrops(amount: int) -> bool:
	if amount < 0 or dewdrops < amount:
		return false

	dewdrops -= amount
	currency_changed.emit()
	return true


func add_ancient_seeds(amount: int) -> void:
	ancient_seeds = maxi(0, ancient_seeds + amount)
	currency_changed.emit()


# add earned skill points
func add_skill_points(amount: int) -> void:
	skill_points = maxi(0, skill_points + amount)
	currency_changed.emit()


func add_nectar(amount: int) -> void:
	nectar_count = mini(max_nectar, nectar_count + maxi(0, amount))
	inventory_changed.emit()


func use_nectar() -> bool:
	if nectar_count <= 0:
		return false

	nectar_count -= 1
	inventory_changed.emit()
	return true
