class_name TownPlan
extends RefCounted
## Что где лежит и спит в этом забеге. Считается из зерна без сцены, у всех игроков одинаково.
## Дома здесь — номера по расстоянию от старта, большой дом — последний номер.

const HOUSES: int = 8
const BIG: int = 8
const NEAR: int = 2
## С этого номера дом считается далёким от старта.
const FAR_FROM: int = 4

var has_big_house: bool = false
## По номеру дома — кучки вещей в нём.
var loot: Array[Array] = []
var yard_loot: Array[ItemStack] = []
## По номеру дома: x — зомби, y — вурдалаки.
var sleepers: Array[Vector2i] = []
var clue_houses: Array[int] = []
var strong_enemy: RunState.StrongEnemy
## Дом с винтовкой, который называет записка голема.
var note_target: int = 0

var _rng := RandomNumberGenerator.new()


static func create(run_seed: int, enemy: RunState.StrongEnemy, stats: TownStats) -> TownPlan:
	var plan := TownPlan.new()
	plan.strong_enemy = enemy
	plan._rng.seed = hash([run_seed, "town"])
	plan.has_big_house = plan._rng.randf() < stats.big_house_chance
	for i in HOUSES + 1:
		plan.loot.append([])
		plan.sleepers.append(Vector2i.ZERO)
	for entry: LootEntry in stats.loot:
		plan._place(entry, stats)
	plan._place_sleepers(stats)
	plan._place_clues(stats)
	return plan


## Свой генератор на каждый дом: правка одного дома не сдвигает остальные.
static func house_rng(run_seed: int, order: int) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([run_seed, "house", order])
	return rng


func _place(entry: LootEntry, stats: TownStats) -> void:
	for i in entry.in_yards:
		yard_loot.append(_stack(entry, 1, stats))
	var piles: Array[int] = _piles(entry.total - entry.in_yards, entry)
	var far: Array[int] = []
	for i in range(FAR_FROM, HOUSES):
		far.append(i)
	for i in piles.size():
		var house: int
		match entry.place:
			LootEntry.Place.ONE_NEAR_START:
				house = _rng.randi_range(0, NEAR - 1) if i == 0 else _pick(0, HOUSES)
			LootEntry.Place.NOT_NEAR_START:
				house = _pick(NEAR, HOUSES)
			LootEntry.Place.FAR_APART:
				house = far.pop_at(_rng.randi_range(0, far.size() - 1))
				if i == 0:
					note_target = house
			_:
				house = _pick(0, HOUSES)
		loot[house].append(_stack(entry, piles[i], stats))
	if has_big_house and entry.is_ammo:
		for count: int in _piles(roundi(entry.total * stats.big_house_ammo_share), entry):
			loot[BIG].append(_stack(entry, count, stats))


## Из двух случайных домов берёт тот, где вещей меньше: пустых домов почти не бывает.
func _pick(from: int, to: int) -> int:
	var a: int = _rng.randi_range(from, to - 1)
	var b: int = _rng.randi_range(from, to - 1)
	return a if loot[a].size() <= loot[b].size() else b


func _piles(total: int, entry: LootEntry) -> Array[int]:
	var piles: Array[int] = []
	var left: int = total
	while left > 0:
		var count: int = mini(_rng.randi_range(entry.pile_min, entry.pile_max), left)
		# Не оставляем в конце огрызок меньше обычной кучки.
		if left - count > 0 and left - count < entry.pile_min:
			count = left if left <= entry.pile_max else left - entry.pile_min
		piles.append(count)
		left -= count
	return piles


func _stack(entry: LootEntry, count: int, stats: TownStats) -> ItemStack:
	var stack := ItemStack.create(entry.id, count)
	if entry.id == &"chainsaw":
		stack.fuel = stats.chainsaw_fuel
	return stack


func _place_sleepers(stats: TownStats) -> void:
	var total: int = stats.zombies + stats.ghouls
	var counts: Array[int] = []
	for i in HOUSES:
		counts.append(stats.min_in_house)
	for i in total - stats.min_in_house * HOUSES:
		var free: Array[int] = []
		for house in HOUSES:
			if counts[house] < stats.max_in_house:
				free.append(house)
		counts[free[_rng.randi() % free.size()]] += 1
	var kinds: Array[bool] = []
	for i in total:
		kinds.append(i < stats.zombies)
	for i in total:
		var swap: int = _rng.randi_range(i, total - 1)
		var held: bool = kinds[i]
		kinds[i] = kinds[swap]
		kinds[swap] = held
	var next: int = 0
	for house in HOUSES:
		for i in counts[house]:
			sleepers[house] += Vector2i(1, 0) if kinds[next] else Vector2i(0, 1)
			next += 1
	if has_big_house:
		sleepers[BIG] = Vector2i(stats.big_house_zombies, stats.big_house_ghouls)


func _place_clues(stats: TownStats) -> void:
	var options: Array[int] = []
	for i in HOUSES:
		# Записка не лежит в том самом доме, который называет.
		if i != note_target:
			options.append(i)
	for i in stats.clue_houses:
		clue_houses.append(options.pop_at(_rng.randi_range(0, options.size() - 1)))
