class_name TownStats
extends Resource
## Числа города из спецификации: лут, спящие, большой дом. Меняются в town_stats.tres.

@export_group("Лут")
@export var loot: Array[LootEntry] = []
## Полный бак найденной бензопилы, секунды.
@export var chainsaw_fuel: float = 6.0
@export_group("Спящие")
@export var zombies: int = 20
@export var ghouls: int = 12
@export var min_in_house: int = 3
@export var max_in_house: int = 5
@export_group("Большой дом")
@export var big_house_chance: float = 0.35
@export var big_house_ammo_share: float = 0.3334
@export var big_house_zombies: int = 6
@export var big_house_ghouls: int = 4
@export_group("Улики")
@export var clue_houses: int = 2
