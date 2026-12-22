class_name LootEntry
extends Resource
## Одна строка таблицы лута: сколько предмета на карте и где он может лежать.

enum Place {
	ANY,             ## любые дома
	ONE_NEAR_START,  ## минимум один в двух ближайших к старту домах
	NOT_NEAR_START,  ## кроме двух ближайших к старту
	FAR_APART,       ## разные дома, дальше от старта
}

@export var id: StringName
@export var total: int = 1
## На сколько кучек делится количество: от и до штук в кучке.
@export var pile_min: int = 1
@export var pile_max: int = 1
@export var place: Place = Place.ANY
## Сколько из total всегда лежит во дворах у старта.
@export var in_yards: int = 0
## Патроны: большой дом добавляет к ним свою долю сверх total.
@export var is_ammo: bool = false
