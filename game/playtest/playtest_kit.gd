class_name PlaytestKit
## Раздаёт добычу команде так, как это сделали бы люди: оружие по одному, патроны тем, у кого
## к ним есть оружие, бинты и соль по кругу. Первым в списке идёт человек, ему достаётся лучшее.

const GUNS: Array[StringName] = [&"rifle", &"shotgun", &"revolver"]
const MELEE: Array[StringName] = [&"axe", &"chainsaw"]
const SHARED: Array[StringName] = [&"salt", &"bandage"]


## Хост. Возвращает то, что никому не понадобилось или не поместилось.
static func hand_out(loot: Dictionary[StringName, int], team: Array[Player]) -> Array[ItemStack]:
	var left: Dictionary[StringName, int] = loot.duplicate()
	_give_weapons(_alternate(GUNS, left), team, left)
	_give_weapons(_in_a_row(MELEE, left), team, left)
	for id: StringName in Arsenal.BY_ITEM:
		_give_ammo(Arsenal.BY_ITEM[id], id, team, left)
	for id: StringName in SHARED:
		_give_around(id, team, left)
	var rest: Array[ItemStack] = []
	for id: StringName in left:
		while left[id] > 0:
			var count: int = mini(left[id], Items.get_data(id).stack_size)
			rest.append(_create(id, count))
			left[id] -= count
	return rest


## Винтовка, дробовик, револьвер, снова винтовка: у команды будет разное оружие.
static func _alternate(ids: Array[StringName], loot: Dictionary[StringName, int]) -> Array[StringName]:
	var result: Array[StringName] = []
	var most: int = 0
	for id: StringName in ids:
		most = maxi(most, loot.get(id, 0))
	for i in most:
		for id: StringName in ids:
			if loot.get(id, 0) > i:
				result.append(id)
	return result


static func _in_a_row(ids: Array[StringName], loot: Dictionary[StringName, int]) -> Array[StringName]:
	var result: Array[StringName] = []
	for id: StringName in ids:
		for i: int in loot.get(id, 0):
			result.append(id)
	return result


static func _give_weapons(ids: Array[StringName], team: Array[Player], left: Dictionary[StringName, int]) -> void:
	for i in mini(ids.size(), team.size()):
		team[i].inventory.add(_create(ids[i], 1))
		left[ids[i]] -= 1


## Сначала полные магазины, потом карманы поровну.
static func _give_ammo(weapon: WeaponStats, id: StringName, team: Array[Player], left: Dictionary[StringName, int]) -> void:
	var ammo: StringName = weapon.ammo_id
	var owners: Array[Player] = team.filter(func(player: Player) -> bool:
		return [player.inventory.gun, player.inventory.melee].any(func(stack: ItemStack) -> bool:
			return stack != null and stack.id == id))
	if weapon.magazine_size > 0:
		for player: Player in owners:
			var loaded: int = mini(weapon.magazine_size, left.get(ammo, 0))
			player.inventory.gun.loaded = loaded
			left[ammo] = left.get(ammo, 0) - loaded
			player.inventory.sync()
	for i in owners.size():
		_give(ammo, ceili(float(left.get(ammo, 0)) / (owners.size() - i)), owners[i], left)


## По одной вещи каждому по очереди, пока есть вещи и карманы.
static func _give_around(id: StringName, team: Array[Player], left: Dictionary[StringName, int]) -> void:
	var was: int = -1
	while left.get(id, 0) != was:
		was = left.get(id, 0)
		for player: Player in team:
			_give(id, mini(1, left.get(id, 0)), player, left)


static func _give(id: StringName, count: int, player: Player, left: Dictionary[StringName, int]) -> void:
	if count <= 0:
		return
	var extra: ItemStack = player.inventory.add(_create(id, count))
	left[id] -= count - (extra.count if extra != null else 0)


static func _create(id: StringName, count: int) -> ItemStack:
	var stack := ItemStack.create(id, count)
	if Arsenal.BY_ITEM.has(id):
		stack.fuel = Arsenal.BY_ITEM[id].fuel_capacity
	return stack
