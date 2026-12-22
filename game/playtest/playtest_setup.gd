class_name PlaytestSetup
extends Resource
## Условия одной пробной сцены: кто, с чем и против кого. Меняются в game/playtest/setups/*.tres.

enum Place {
	HOUSE,   ## перед домом, время стоит, враги и вещи только в этом доме
	CHURCH,  ## в церкви в сумерках, ночь начинает колокол или таймер
}
enum Foe { RANDOM, GHOST, GOLEM }

@export var title: String = ""
## Подсказка на экране в начале пробы.
@export_multiline var task: String = ""
@export var place: Place = Place.HOUSE
## От зерна зависят мебель, вещи и спящие. 0 — каждый запуск новое.
@export var run_seed: int = 0
@export_range(0, 3) var bots: int = 1

@export_group("Снаряжение")
## Какую долю всей добычи карты команда принесла с собой. Количества берутся из town_stats.tres.
@export_range(0.0, 1.0, 0.05) var loot_share: float = 0.0
## Точный список на всю команду: предмет и сколько. Если заполнен, loot_share не действует.
@export var exact_loot: Dictionary[StringName, int] = {}

@export_group("Ночь")
@export var strong_enemy: Foe = Foe.RANDOM
## Колокол сразу приводит сильного врага, обычных нет.
@export var only_strong_enemy: bool = false
## Какую долю дневных врагов убили. Остальные придут ночью вместе с лесными.
@export_range(0.0, 1.0, 0.05) var day_kills_share: float = 0.0


## Что несёт команда: предмет и сколько.
func get_loot(town: TownStats) -> Dictionary[StringName, int]:
	if not exact_loot.is_empty():
		return exact_loot.duplicate()
	var loot: Dictionary[StringName, int] = {}
	for entry: LootEntry in town.loot:
		var count: int = roundi(entry.total * loot_share)
		if count > 0:
			loot[entry.id] = count
	return loot
