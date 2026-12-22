class_name Whetstone
extends Interactable
## Точило: каждый игрок может один раз за забег наточить топор.

@export var stats: NightStats

## Имена игроков, которые уже точили.
@onready var _used_by: HostValue = $UsedBy


func _ready() -> void:
	hold_time = stats.sharpen_time


func _get_prompt(player: Node3D) -> String:
	var inventory: Inventory = player.get_node_or_null(^"Inventory") as Inventory
	if inventory == null or inventory.melee == null or inventory.melee.id != &"axe":
		return ""
	return "" if String(player.name) in _get_used() else "Наточить топор"


func _interact(player: Node3D) -> void:
	var inventory: Inventory = player.get_node(^"Inventory") as Inventory
	inventory.melee.sharp_hits = stats.sharp_hits
	inventory.sync()
	_used_by.share(_get_used() + [String(player.name)])


func _get_used() -> Array:
	return _used_by.value if _used_by.value != null else []
