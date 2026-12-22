class_name HolyWater
extends Interactable
## Флакон святой воды. Освящает патроны один раз: сначала к оружию в руках, иначе первые в карманах.

@export var stats: NightStats

@onready var _is_empty: HostValue = $IsEmpty
@onready var _water: Node3D = $Water


func _ready() -> void:
	hold_time = stats.bless_time
	_is_empty.changed.connect(func() -> void: _water.visible = _is_empty.value != true)


func _get_prompt(player: Node3D) -> String:
	var inventory: Inventory = player.get_node_or_null(^"Inventory") as Inventory
	if _is_empty.value == true or inventory == null:
		return ""
	var ammo: StringName = _pick_ammo(inventory)
	if ammo.is_empty():
		return ""
	var count: int = mini(_count_plain(inventory, ammo), stats.blessed_rounds[ammo])
	return "Освятить: %s ×%d" % [Items.get_data(ammo).title.to_lower(), count]


func _interact(player: Node3D) -> void:
	var inventory: Inventory = player.get_node(^"Inventory") as Inventory
	var ammo: StringName = _pick_ammo(inventory)
	var left: int = stats.blessed_rounds[ammo]
	for pocket: ItemStack in inventory.pockets:
		if pocket != null and pocket.id == ammo:
			var amount: int = mini(pocket.count - pocket.blessed, left)
			pocket.blessed += amount
			left -= amount
	if left > 0 and _get_gun_ammo(inventory) == ammo:
		var gun: ItemStack = inventory.gun
		gun.loaded_blessed += mini(gun.loaded - gun.loaded_blessed, left)
	inventory.sync()
	_is_empty.share(true)


func _pick_ammo(inventory: Inventory) -> StringName:
	var candidates: Array[StringName] = [_get_gun_ammo(inventory)]
	for pocket: ItemStack in inventory.pockets:
		if pocket != null:
			candidates.append(pocket.id)
	for ammo: StringName in candidates:
		if stats.blessed_rounds.has(ammo) and _count_plain(inventory, ammo) > 0:
			return ammo
	return &""


## Патроны к оружию называются по нему: rifle и ammo_rifle.
func _get_gun_ammo(inventory: Inventory) -> StringName:
	return &"" if inventory.gun == null else StringName("ammo_" + inventory.gun.id)


## Сколько неосвящённых патронов есть в карманах и в магазине.
func _count_plain(inventory: Inventory, ammo: StringName) -> int:
	var count: int = 0
	for pocket: ItemStack in inventory.pockets:
		if pocket != null and pocket.id == ammo:
			count += pocket.count - pocket.blessed
	if _get_gun_ammo(inventory) == ammo:
		count += inventory.gun.loaded - inventory.gun.loaded_blessed
	return count
