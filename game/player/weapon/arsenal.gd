class_name Arsenal
## Всё оружие игры: какие параметры у какого предмета.

const FISTS: WeaponStats = preload("res://game/player/weapon/stats/fists.tres")
const BY_ITEM: Dictionary[StringName, WeaponStats] = {
	&"axe": preload("res://game/player/weapon/stats/axe.tres"),
	&"chainsaw": preload("res://game/player/weapon/stats/chainsaw.tres"),
	&"revolver": preload("res://game/player/weapon/stats/revolver.tres"),
	&"shotgun": preload("res://game/player/weapon/stats/shotgun.tres"),
	&"rifle": preload("res://game/player/weapon/stats/rifle.tres"),
}


## Параметры того, что лежит в слоте. Пустой слот ближнего боя — кулаки, пустая пила — дубинка.
## null, если предмет не оружие.
static func get_stats(stack: ItemStack) -> WeaponStats:
	if stack == null:
		return FISTS
	var stats: WeaponStats = BY_ITEM.get(stack.id)
	if stats != null and stats.kind == WeaponStats.Kind.SAW and stack.fuel <= 0.0:
		return stats.empty_stats
	return stats


## Сколько ещё можно зарядить: патронов в магазин или канистр в бак.
static func get_reload_room(stack: ItemStack) -> int:
	if stack == null or not BY_ITEM.has(stack.id):
		return 0
	var stats: WeaponStats = BY_ITEM[stack.id]
	if stats.kind == WeaponStats.Kind.SAW:
		# Канистр на карте две, поэтому почти полный бак не доливаем.
		return 1 if stack.fuel <= stats.fuel_capacity * 0.5 else 0
	return maxi(stats.magazine_size - stack.loaded, 0)
