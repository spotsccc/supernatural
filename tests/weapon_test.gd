extends Node3D
## Проверка оружия без окна: игрок по-настоящему стреляет и бьёт по мишеням с хитбоксами.
## godot --headless --fixed-fps 60 --path . res://tests/weapon_test.tscn
## Аргумент после «--»: какой набор проверок запустить, table или rules. Без него оба.

const PLAYER_SCENE: PackedScene = preload("res://game/player/player.tscn")
const ZOMBIE_SCENE: PackedScene = preload("res://game/enemies/zombie/zombie.tscn")
const MAX_HITS: int = 20
const EYE_HEIGHT: float = 1.62
const PARTS: Array[Hitbox.Group] = [Hitbox.Group.HEAD, Hitbox.Group.CHEST, Hitbox.Group.LEFT_LEG]
const POSES: int = 12  # в стольких позах походки проверяем дробь

## Мишень: один хитбокс на уровне глаз и здоровье врага.
class Target extends Enemy:
	var knockback: float = 0.0
	var last: DamageInfo
	var shoves: int = 0

	func _init(group: Hitbox.Group, max_health: int, size: Vector3 = Vector3.ONE * 0.4) -> void:
		stats = EnemyStats.new()
		stats.max_health = max_health
		var bone := Node3D.new()
		var hitbox := Hitbox.new()
		hitbox.group = group
		hitbox.owner_enemy = self
		hitbox.collision_layer = Hitbox.LAYER
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = size
		shape.shape = box
		hitbox.add_child(shape)
		bone.add_child(hitbox)
		add_child(bone)

	func shove(_direction: Vector3, _speed: float, _stun: float) -> void:
		shoves += 1

	func _on_damaged(info: DamageInfo, _damage: int) -> void:
		last = info

	func _on_killed(info: DamageInfo) -> void:
		last = info


var _failed: int = 0
var _player: Player
var _weapon: Weapon
var _inventory: Inventory
var _noises: Array[NoiseEvent] = []


func _ready() -> void:
	NoiseBus.noise_made.connect(func(noise: NoiseEvent) -> void: _noises.append(noise))
	_player = PLAYER_SCENE.instantiate()
	_player.name = "1"
	add_child(_player)
	_player.set_physics_process(false)
	_weapon = _player.get_node(^"Head/Camera3D/Weapon")
	_inventory = _player.get_node(^"Inventory")
	await _wait(0.5)
	var only: PackedStringArray = OS.get_cmdline_user_args()
	if only.is_empty() or "table" in only:
		await _test_table()
		await _test_shotgun()
	if only.is_empty() or "rules" in only:
		await _test_magazine()
		await _test_switching()
		await _test_melee()
		await _test_swings()
		await _test_shove()
		await _test_chainsaw()
		await _test_host_checks()
	print("Проверка оружия: ", "всё сошлось" if _failed == 0 else "ошибок %d" % _failed)
	get_tree().quit(mini(_failed, 1))


# --- Таблица попаданий: голова / тело / конечности ---

func _test_table() -> void:
	var rows: Array = [
		[&"", 100, [10, 10, 10]], [&"", 50, [5, 5, 5]],
		[&"axe", 100, [3, 3, 3]], [&"axe", 50, [2, 2, 2]],
		[&"revolver", 100, [2, 4, 6]], [&"revolver", 50, [1, 2, 3]],
		[&"rifle", 100, [1, 1, 2]], [&"rifle", 50, [1, 1, 1]],
		[&"rifle", 900, [4, 7]],
		[&"empty_saw", 100, [4, 4, 4]], [&"empty_saw", 50, [2, 2, 2]],
	]
	for row: Array in rows:
		for i: int in (row[2] as Array).size():
			_hold(&"chainsaw" if row[0] == &"empty_saw" else row[0], 100, 0.0)
			var target: Target = _add_target(PARTS[i], row[1], 1.3)
			var hits: int = 0
			while target.is_alive() and hits < MAX_HITS:
				await _use_once()
				hits += 1
			_check("%s по %d здоровья, часть %d" % [row[0] if row[0] else &"кулаки", row[1], i], hits, row[2][i])
			target.free()


## По настоящему зомби, в разных позах походки: у него руки и ноги всё время в движении.
func _test_shotgun() -> void:
	var weakest: Dictionary[float, int] = {}
	for distance: float in [2.5, 5.0, 10.0, 12.0, 20.0, 21.0]:
		for part: String in ["Chest", "Head"]:
			var least: int = 9999
			var most: int = 0
			for pose: int in POSES:
				_hold(&"shotgun", 4)
				var zombie: Node3D = await _add_zombie(Vector3(0.0, 0.0, -distance), pose)
				var before: int = zombie.get(&"health")
				_look_at((zombie.find_child("Hitbox_" + part, true, false) as Node3D).get_node(^"Box/Shape").global_position)
				await _use_once()
				var damage: int = before - int(zombie.get(&"health"))
				least = mini(least, damage)
				most = maxi(most, damage)
				zombie.free()
			print("дробовик, %s м, прицел %s: урон %d–%d" % [distance, part, least, most])
			weakest[distance] = mini(weakest.get(distance, 9999), least)
	_check("2,5 м: один выстрел убивает", weakest[2.5] >= 100, true)
	_check("5 м: два выстрела убивают", weakest[5.0] >= 50, true)
	_check("20 м: дробь ещё достаёт", weakest[20.0] > 0, true)
	_check("дальше 20 м урона нет", weakest[21.0], 0)
	_look_at(Vector3(0.0, EYE_HEIGHT, -5.0))

	# Трое в ряд на 5 м: каждый ловит свой столбик дробин.
	_hold(&"shotgun", 4)
	var row: Array[Target] = []
	for x: float in [-0.88, 0.0, 0.88]:
		var target: Target = _add_target(Hitbox.Group.CHEST, 100, 5.0, Vector3(0.5, 1.4, 0.2))
		target.position.x = x
		row.append(target)
	await _use_once()
	for target: Target in row:
		_check("5 м: трое получают по 54", target.health, 46)
	_check("дробовик отбрасывает", row[1].last.knockback > 2.0, true)
	await _use_once()
	for target: Target in row:
		_check("5 м: второй выстрел убивает", target.is_alive(), false)
		target.free()

	for case: Array in [[9.5, 162], [12.0, 81], [14.0, 81]]:
		_hold(&"shotgun", 4)
		var wall: Target = _add_target(Hitbox.Group.CHEST, 1000, case[0], Vector3(12.0, 6.0, 0.1))
		await _use_once()
		_check("дробовик, все дробины на %s м" % case[0], 1000 - wall.health, case[1])
		wall.free()


# --- Патроны ---

func _test_magazine() -> void:
	var target: Target = _add_target(Hitbox.Group.CHEST, 10000, 5.0)
	_hold(&"revolver", 3)
	_inventory.gun.loaded_blessed = 1
	var blessed: Array[bool] = []
	for i: int in 3:
		await _use_once()
		blessed.append(target.last.is_blessed)
	_check("освящённый патрон уходит первым", blessed, [true, false, false] as Array[bool])
	_check("магазин пуст", _inventory.gun.loaded, 0)
	var health: int = target.health
	await _use_once()
	_check("пустой не стреляет", target.health, health)
	_check("запаса нет, перезаряжать нечем", _weapon.is_reloading, false)

	var ammo := ItemStack.create(&"ammo_revolver", 10)
	ammo.blessed = 2
	_inventory.add(ammo)
	_weapon.start_reload()
	await _wait(0.5)
	_check("идёт перезарядка", _weapon.is_reloading, true)
	_check("не стреляет, пока перезаряжается", _weapon.try_fire(_weapon.get_parent(), null), false)
	_weapon.release_trigger()
	await _wait(2.3)
	_check("перезарядка из кармана", [_inventory.gun.loaded, _inventory.gun.loaded_blessed, _inventory.count_of(&"ammo_revolver")], [6, 2, 4])

	_hold(&"shotgun", 0)
	_inventory.add(ItemStack.create(&"ammo_shotgun", 6))
	_weapon.start_reload()
	await _wait(1.5)
	_check("дробовик заряжают по одному", _inventory.gun.loaded, 2)
	health = target.health
	await _use_once()
	_check("выстрел прерывает перезарядку", [target.health < health, _inventory.gun.loaded, _weapon.is_reloading], [true, 1, false])
	_weapon.start_reload()
	await _wait(3.0)
	_check("полный дробовик", [_inventory.gun.loaded, _inventory.count_of(&"ammo_shotgun")], [4, 1])

	_hold(&"rifle", 1)
	_inventory.add(ItemStack.create(&"ammo_revolver", 5))
	_weapon.start_reload()
	await _wait(3.0)
	_check("чужие патроны не подходят", _inventory.gun.loaded, 1)

	_hold(&"revolver", 6)
	_noises.clear()
	_look_at(Vector3(0.0, 10.0, 0.1))
	await _use_once()
	_check("промах тоже тратит патрон и шумит", [_inventory.gun.loaded, _noises.size(), _noises[0].kind], [5, 1, NoiseEvent.Kind.REVOLVER])
	_look_at(Vector3(0.0, EYE_HEIGHT, -5.0))
	target.free()


# --- Ближний бой ---

## Слот меняется посреди кадра, и бот в том же кадре жмёт на спуск: руки должны быть уже новыми.
func _test_switching() -> void:
	_hold(&"revolver", 6)
	await _wait(0.6)
	_inventory.select(0)
	_check("сразу после смены в руках кулаки", [_weapon.stats, _weapon.get_loaded()], [Arsenal.FISTS, 1.0])
	_weapon.try_fire(_weapon.get_parent(), null)
	_weapon.release_trigger()
	await _wait(0.6)
	_check("убранный револьвер не стреляет", _inventory.gun.loaded, 6)


func _test_melee() -> void:
	_hold(&"axe")
	_inventory.melee.sharp_hits = 10
	for case: Array in [[100, 2], [50, 1], [100, 2], [50, 1], [100, 2], [100, 2]]:
		var target: Target = _add_target(Hitbox.Group.CHEST, case[0], 1.3)
		for hit: int in case[1]:
			_check("%d здоровья: жив до удара %d заточенным топором" % [case[0], hit + 1], target.is_alive(), true)
			await _use_once()
		_check("%d здоровья: заточенный топор убивает за %d" % case, target.is_alive(), false)
		target.free()
	_check("заточки хватает на 10 ударов", _inventory.melee.sharp_hits, 0)
	_noises.clear()
	var far: Target = _add_target(Hitbox.Group.CHEST, 100, 2.2)
	await _use_once()
	_check("топор не достаёт до 2,2 м", far.health, 100)
	_check("взмах шумит один раз", _noises.size(), 1)
	far.free()
	_player.vitals.stamina = 100.0
	var cost: float = Arsenal.get_stats(_inventory.melee).stamina_cost
	_check("полных сил хватает на два удара и чуть-чуть бега", [int(100.0 / cost), 100.0 - 2.0 * cost > 0.0], [2, true])
	_player.vitals.stamina = 10.0
	await _wait(0.5)
	_check("без сил топором не взмахнуть", _weapon.try_fire(_weapon.get_parent(), null), false)
	_weapon.release_trigger()


## Взмахи идут по очереди, третий отбрасывает сильнее. Урон у всех один. После паузы счёт сначала.
func _test_swings() -> void:
	await _wait(5.2)
	_hold(&"axe")
	var target: Target = _add_target(Hitbox.Group.CHEST, 1000, 1.3)
	var knocks: Array[float] = []
	var damages: Array[int] = []
	for i: int in 5:
		var before: int = target.health
		await _use_once()
		knocks.append(target.last.knockback)
		damages.append(before - target.health)
	_check("третий взмах отбрасывает сильнее", knocks, [1.5, 1.5, 3.0, 1.5, 1.5] as Array[float])
	_check("урон у всех взмахов один", damages, [34, 34, 34, 34, 34] as Array[int])
	target.free()
	await _wait(5.2)
	# Долгий бой на своих силах: ждём их перед каждым ударом, а счёт взмахов не сбивается.
	_player.vitals.stamina = 100.0
	var order: Array[int] = []
	while order.size() < 7:
		await get_tree().process_frame
		if _weapon.is_ready() and _weapon.try_fire(_weapon.get_parent(), null):
			order.append(_weapon.get("_swing_index"))
			_weapon.release_trigger()
	_check("взмахи чередуются и у уставшего", order, [0, 1, 2, 0, 1, 2, 0] as Array[int])
	await _wait(6.5)
	_player.vitals.stamina = 100.0
	_weapon.try_fire(_weapon.get_parent(), null)
	_weapon.release_trigger()
	_check("после паузы снова первый", _weapon.get("_swing_index"), 0)
	await _wait(1.3)


## Толчок не тратит силы, но больше трёх подряд не выйдет. Сквозь стену и за спину не достаёт.
func _test_shove() -> void:
	_hold(&"axe")
	while not _weapon.is_ready():
		await get_tree().process_frame
	var ahead: Target = _add_target(Hitbox.Group.CHEST, 100, 1.4)
	var behind: Target = _add_target(Hitbox.Group.CHEST, 100, -1.4)
	var far: Target = _add_target(Hitbox.Group.CHEST, 100, 2.4)
	for target: Target in [ahead, behind, far]:
		target.position.y = 0.0  # толчок смотрит, где враг стоит, а не где его хитбокс
	await _wait(0.1)
	_player.vitals.stamina = 100.0
	var done: Array[bool] = []
	for i: int in 4:
		done.append(_player.shover.shove())
		if i == 0:
			_check("пока толкает, топором не взмахнуть", _weapon.try_fire(_weapon.get_parent(), null), false)
			_weapon.release_trigger()
			_check("и второй раз сразу не толкнуть", _player.shover.shove(), false)
		await _wait(0.62)
	_check("толчков подряд три", done, [true, true, true, false] as Array[bool])
	_check("задело только того, кто впереди и рядом", [ahead.shoves, behind.shoves, far.shoves], [3, 0, 0])
	_check("толчок не ранит и не тратит силы", [ahead.health, _player.vitals.stamina], [100, 100.0])
	await _wait(1.0)
	var wall := _add_wall(-0.8)
	await _wait(0.1)
	_check("отдохнул и снова толкает", _player.shover.shove(), true)
	_check("сквозь стену не толкнуть", ahead.shoves, 3)
	for node: Node in [wall, ahead, behind, far]:
		node.free()
	await _wait(0.5)


func _add_wall(z: float) -> StaticBody3D:
	var wall := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(4.0, 4.0, 0.2)
	shape.shape = box
	wall.add_child(shape)
	wall.position = Vector3(0.0, 1.5, z)
	add_child(wall)
	return wall


func _test_chainsaw() -> void:
	for case: Array in [[100, 1.0], [50, 0.5]]:
		_hold(&"chainsaw", 0, 6.0)
		var target: Target = _add_target(Hitbox.Group.LEFT_LEG, case[0], 1.2)
		await _wait(0.6)
		_weapon.try_fire(_weapon.get_parent(), null)
		var time: float = 0.0
		while target.is_alive() and time < 3.0:
			await get_tree().process_frame
			time += get_process_delta_time()
		_check("пила режет %d здоровья за %s с (вышло %.2f)" % [case[0], case[1], time], absf(time - case[1]) < 0.12, true)
		_weapon.release_trigger()
		target.free()

	_hold(&"chainsaw", 0, 6.0)
	await _wait(0.6)
	_noises.clear()
	_weapon.try_fire(_weapon.get_parent(), null)
	await _wait(5.8)
	_check("бензин почти кончился", _inventory.melee.fuel > 0.0, true)
	_check("пила шумит всё время", _noises.size() >= 11 and _noises[0].kind == NoiseEvent.Kind.CHAINSAW, true)
	await _wait(0.4)
	_check("бака хватает на 6 с", _inventory.melee.fuel, 0.0)
	_check("пустая пила бьёт как дубинка", _weapon.stats.source, DamageInfo.Source.CHAINSAW_EMPTY)
	_weapon.release_trigger()
	_inventory.add(ItemStack.create(&"canister"))
	await _wait(1.6)
	_weapon.start_reload()
	await _wait(2.3)
	_check("канистра заливает полный бак", [_inventory.melee.fuel, _inventory.count_of(&"canister")], [6.0, 0])


# --- Хост не верит на слово ---

func _test_host_checks() -> void:
	var host: WeaponHost = _weapon.get_node(^"Host")
	var target: Target = _add_target(Hitbox.Group.CHEST, 1000, 6.0)
	await _wait(0.1)
	var path: NodePath = target.get_child(0).get_child(0).get_path()
	var point: Vector3 = target.global_position
	_hold(&"revolver", 6)
	await _wait(0.6)
	host.send_shot(&"revolver", [[path, point]])
	host.send_shot(&"revolver", [[path, point]])
	_check("два выстрела сразу: второй отклонён", [target.health, _inventory.gun.loaded], [975, 5])
	await _wait(0.4)
	host.send_shot(&"rifle", [[path, point]])
	_check("чужое оружие отклонено", target.health, 975)
	host.send_shot(&"revolver", [[path, point], [path, point], [path, point]])
	_check("одна пуля — одно попадание", target.health, 950)
	await _wait(0.4)
	host.send_shot(&"revolver", [[path, point + Vector3.UP * 5.0]])
	_check("точка не на цели", target.health, 950)
	await _wait(0.7)
	host.send_strike(&"", [[path, point]])
	_check("кулаком за 6 м не достать", target.health, 950)

	var wall: StaticBody3D = _add_wall(-3.0)
	await _wait(0.4)
	host.send_shot(&"revolver", [[path, point]])
	_check("сквозь стену нельзя", target.health, 950)
	await _use_once()
	_check("и стрелок сам в стену упирается", target.health, 950)
	wall.free()

	var friend: Node3D = PLAYER_SCENE.instantiate()
	friend.name = "77"
	friend.position = Vector3(0.0, 0.0, -3.0)
	add_child(friend)
	await _use_once()
	_check("пуля пролетает сквозь напарника", target.health, 925)
	friend.free()
	target.free()


# --- Помощники ---

func _hold(id: StringName, loaded: int = 0, fuel: float = 0.0) -> void:
	_inventory.melee = null
	_inventory.gun = null
	_inventory.pockets.fill(null)
	if not id.is_empty():
		var stack := ItemStack.create(id)
		stack.loaded = loaded
		stack.fuel = fuel
		_inventory.add(stack)
	_inventory.selected = 1 if _inventory.gun != null else 0
	_inventory.sync()


## Ждёт готовности, один раз нажимает на спуск и ждёт, пока удар дойдёт.
func _use_once() -> void:
	_player.vitals.stamina = 100.0  # силы здесь не проверяем
	while not _weapon.is_ready():
		await get_tree().process_frame
	_weapon.try_fire(_weapon.get_parent(), null)
	_weapon.release_trigger()
	await _wait(_weapon.stats.strike_delay + 0.05)


func _add_target(group: Hitbox.Group, health: int, distance: float, size: Vector3 = Vector3.ONE * 0.4) -> Target:
	var target := Target.new(group, health, size)
	target.position = Vector3(0.0, EYE_HEIGHT, -distance)
	add_child(target)
	return target


## Зомби лицом к игроку, замерший в одной из поз походки.
func _add_zombie(at: Vector3, pose: int) -> Node3D:
	var zombie: Node3D = ZOMBIE_SCENE.instantiate()
	zombie.position = at
	add_child(zombie)
	var animation: AnimationPlayer = zombie.find_child("AnimationPlayer", true, false)
	# Походку включаем сами: вне съёмки зомби выбирает анимацию по делу, а не по номеру.
	animation.play(Zombie.WALKS.keys()[pose % Zombie.WALKS.size()])
	animation.seek(animation.current_animation_length * pose / POSES, true)
	animation.pause()
	zombie.set_physics_process(false)
	zombie.rotation.y = 0.0
	zombie.position = at
	await get_tree().physics_frame
	await get_tree().physics_frame
	await get_tree().physics_frame
	return zombie


func _look_at(point: Vector3) -> void:
	var head: Node3D = _player.get_node(^"Head")
	var to_point: Vector3 = point - head.global_position
	_player.rotation.y = atan2(-to_point.x, -to_point.z)
	head.rotation.x = atan2(to_point.y, Vector2(to_point.x, to_point.z).length())


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _check(name_of_check: String, actual: Variant, expected: Variant) -> void:
	if actual != expected:
		_failed += 1
		printerr("НЕ СОШЛОСЬ: %s: получили %s, ждали %s" % [name_of_check, actual, expected])
