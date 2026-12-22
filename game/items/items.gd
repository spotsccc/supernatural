class_name Items
## Все виды предметов по id.

const ALL: Dictionary[StringName, ItemData] = {
	&"axe": preload("res://game/items/data/axe.tres"),
	&"chainsaw": preload("res://game/items/data/chainsaw.tres"),
	&"revolver": preload("res://game/items/data/revolver.tres"),
	&"shotgun": preload("res://game/items/data/shotgun.tres"),
	&"rifle": preload("res://game/items/data/rifle.tres"),
	&"ammo_revolver": preload("res://game/items/data/ammo_revolver.tres"),
	&"ammo_shotgun": preload("res://game/items/data/ammo_shotgun.tres"),
	&"ammo_rifle": preload("res://game/items/data/ammo_rifle.tres"),
	&"bandage": preload("res://game/items/data/bandage.tres"),
	&"salt": preload("res://game/items/data/salt.tres"),
	&"canister": preload("res://game/items/data/canister.tres"),
}


static func get_data(id: StringName) -> ItemData:
	return ALL.get(id)
