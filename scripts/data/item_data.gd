extends Resource
class_name ItemData

enum ItemType {
	CONSUMABLE,
	CURRENCY,
	QUEST_ITEM,
	TEMPORARY_BUFF
}

@export var id: StringName
@export var display_name: String = "unnamed item"
@export_multiline var description: String
@export var icon: Texture2D
@export var item_type: ItemType = ItemType.CONSUMABLE

@export_group("item effects")
@export var health_restored: float = 0.0
@export var pixie_dust_restored: float = 0.0
@export var effect_duration: float = 0.0

@export_group("inventory")
@export var max_stack: int = 1
@export var dewdrop_cost: int = 0
@export var ancient_seed_cost: int = 0
