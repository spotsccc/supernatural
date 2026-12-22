extends Node3D
## Проверка общих интерфейсов без окна и сети:
## godot --headless --path . res://tests/core_test.tscn
## Код выхода 1, если что-то не сошлось.

class FakeEnemy extends Enemy:
	pass

var _failed: int = 0


func _ready() -> void:
	_test_damage()
	_test_inventory()
	_test_run_state()
	await _test_noise()
	print("Проверка ядра: ", "всё сошлось" if _failed == 0 else "ошибок %d" % _failed)
	get_tree().quit(mini(_failed, 1))


func _check(name_of_check: String, actual: Variant, expected: Variant) -> void:
	if actual != expected:
		_failed += 1
		printerr("НЕ СОШЛОСЬ: %s: получили %s, ждали %s" % [name_of_check, actual, expected])


## Число попаданий до смерти из таблицы оружия: голова / тело / конечности.
func _test_damage() -> void:
	var S := DamageInfo.Source
	var rows: Array = [
		[S.REVOLVER, 25.0, 100, [2, 4, 6]], [S.REVOLVER, 25.0, 50, [1, 2, 3]],
		[S.AXE, 60.0, 100, [1, 2, 3]], [S.AXE, 60.0, 50, [1, 1, 2]],
		[S.RIFLE, 130.0, 100, [1, 1, 2]], [S.RIFLE, 130.0, 50, [1, 1, 1]],
		[S.FISTS, 10.0, 100, [10, 10, 10]], [S.CHAINSAW_EMPTY, 25.0, 50, [2, 2, 2]],
		[S.RIFLE, 130.0, 900, [4, 7]], [S.RIFLE, 195.0, 900, [3, 5]],
	]
	var groups: Array = [Hitbox.Group.HEAD, Hitbox.Group.CHEST, Hitbox.Group.LEFT_LEG]
	for row: Array in rows:
		for i in (row[3] as Array).size():
			var enemy := FakeEnemy.new()
			enemy.stats = EnemyStats.new()
			enemy.stats.max_health = row[2]
			add_child(enemy)
			var hits: int = 0
			while enemy.is_alive() and hits < 100:
				var info := DamageInfo.create(row[1], row[0], Vector3.ZERO, Vector3.FORWARD)
				info.uses_multipliers = row[0] in [S.REVOLVER, S.AXE, S.RIFLE]
				info.multiplier = Hitbox.MULTIPLIER[groups[i]]
				enemy.apply_damage(info)
				hits += 1
			_check("%s по %d hp, часть %d" % [S.find_key(row[0]), row[2], i], hits, row[3][i])
			_check("после смерти DEAD", enemy.state, Enemy.State.DEAD)
			enemy.free()


func _test_inventory() -> void:
	var inventory := Inventory.new()
	add_child(inventory)
	_check("топор помещается", inventory.add(ItemStack.create(&"axe")), null)
	_check("второй топор не помещается", inventory.add(ItemStack.create(&"axe")) != null, true)
	var ammo := ItemStack.create(&"ammo_revolver", 14)
	ammo.blessed = 6
	_check("14 патронов помещаются", inventory.add(ammo), null)
	_check("патроны заняли два кармана", inventory.pockets[1].count, 2)
	var taken: ItemStack = inventory.take(&"ammo_revolver", 7)
	_check("сначала освящённые", [taken.count, taken.blessed], [7, 6])
	_check("осталось", inventory.count_of(&"ammo_revolver"), 7)
	inventory.add(ItemStack.create(&"bandage"))
	inventory.add(ItemStack.create(&"salt"))
	inventory.add(ItemStack.create(&"canister"))
	var left: ItemStack = inventory.add(ItemStack.create(&"bandage", 1))
	_check("пятый карман не появляется", left != null and left.count == 1, true)
	_check("слот освобождается", inventory.take_slot(ItemData.Slot.MELEE).id, &"axe")
	inventory.free()


func _test_run_state() -> void:
	RunState.start_run()
	_check("забег начинается днём", RunState.phase, RunState.Phase.DAY)
	RunState.ring_bell()
	_check("колокол начинает ночь", RunState.phase, RunState.Phase.WAVE_1)
	_check("Тьма ещё не дошла", RunState.is_darkness_active(), false)
	RunState._process(9.0)
	_check("Тьма дошла до церкви", RunState.is_darkness_active(), true)
	RunState._process(112.0)
	RunState._process(121.0)
	_check("третья волна", RunState.phase, RunState.Phase.WAVE_3)
	RunState._process(121.0)
	_check("рассвет даёт победу", RunState.outcome, RunState.Outcome.VICTORY)
	RunState.reset()


func _test_noise() -> void:
	var house := House.new()
	house.bounds = AABB(Vector3(-10.0, -1.0, -10.0), Vector3(20.0, 4.0, 20.0))
	add_child(house)
	var wall := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.2, 4.0, 20.0)
	shape.shape = box
	wall.add_child(shape)
	house.add_child(wall)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var heard: Array[NoiseEvent] = []
	NoiseBus.noise_made.connect(func(noise: NoiseEvent) -> void: heard.append(noise))
	NoiseBus.report(NoiseEvent.Kind.MELEE, Vector3(-1.0, 1.0, 0.0))
	NoiseBus.report(NoiseEvent.Kind.RIFLE, Vector3(-9.0, 1.0, 0.0))
	NoiseBus.report(NoiseEvent.Kind.RIFLE, Vector3(-12.0, 1.0, 0.0))
	var table: NoiseTable = NoiseBus.TABLE
	_check("удар слышно за 4 м без стены", heard[0].is_heard_at(Vector3(-5.0, 1.0, 0.0), house, table), true)
	_check("стена режет радиус вдвое", heard[0].is_heard_at(Vector3(3.0, 1.0, 0.0), house, table), false)
	_check("за стеной вплотную слышно", heard[0].is_heard_at(Vector3(1.0, 1.0, 0.0), house, table), true)
	_check("удар не будит сразу", heard[0].wakes_instantly(Vector3(-2.0, 1.0, 0.0), table), false)
	_check("выстрел рядом будит сразу", heard[1].wakes_instantly(Vector3(-3.0, 1.0, 0.0), table), true)
	_check("выстрел далеко сразу не будит", heard[1].wakes_instantly(Vector3(5.0, 1.0, 0.0), table), false)
	_check("с улицы не слышно", heard[2].is_heard_at(Vector3(-9.0, 1.0, 0.0), house, table), false)
