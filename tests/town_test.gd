extends Node3D
## Проверка города на многих зёрнах: лут ровно по таблице, всё достижимо, улики верные,
## а по дверям, крыльцу и лестницам проходит настоящая капсула игрока.
## godot --headless --fixed-fps 60 --path . res://tests/town_test.tscn -- [сколько зёрен] [с какого]
## run_all.sh делит зёрна на четыре процесса. То, что от зёрен не зависит, проверяет только первый.

const TOWN: PackedScene = preload("res://game/world/town.tscn")
const EYE: float = 1.62
const WORLD: int = 1
const WALK_SPEED: float = 4.0
const NIGHT_STATS: NightStats = preload("res://game/night/night_stats.tres")
## Заглушки врагов из теста ночи: встают в десятки раз быстрее настоящих моделей.
const STUB_ZOMBIE: PackedScene = preload("res://game/night/stub/stub_zombie.tscn")
const STUB_GHOUL: PackedScene = preload("res://game/night/stub/stub_ghoul.tscn")
## Кость должна быть не ближе к стене или мебели, в метрах.
const BONE_RADIUS: float = 0.08

var _failed: int = 0
var _town: Town
var _map: RID
var _start: Vector3
## Сеток всего две, и точки в домах повторяются, поэтому долгий поиск пути от старта помним.
var _connected: Dictionary[Array, bool] = {}
## Где кости спящего в его осях.
var _zombie_bones: Array[Vector3] = []
var _ghoul_bones: Array[Vector3] = []
var _perched_total: int = 0


func _ready() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var count: int = int(args[0]) if not args.is_empty() else 200
	var first: int = int(args[1]) if args.size() > 1 else 1
	_town = TOWN.instantiate()
	add_child(_town)
	_map = get_world_3d().navigation_map
	# Без окна кадры летят быстрее фоновой сборки карты, поэтому собираем её сразу.
	NavigationServer3D.map_set_use_async_iterations(_map, false)
	NavigationServer3D.region_set_use_async_iterations((_town.get_node(^"Navigation") as NavigationRegion3D).get_rid(), false)
	_start = (get_tree().get_nodes_in_group(&"player_spawns")[0] as Node3D).global_position
	_test_markers()
	_zombie_bones = await _measure_sleeper(NIGHT_STATS.zombie_scene)
	_ghoul_bones = await _measure_sleeper(NIGHT_STATS.ghoul_scene)
	# Дальше проверяем места, а не самих врагов. Свойства константы менять нельзя, а ресурс общий.
	var stats: NightStats = NIGHT_STATS
	stats.zombie_scene = STUB_ZOMBIE
	stats.ghoul_scene = STUB_GHOUL
	_town.get_node(^"Enemies").process_mode = Node.PROCESS_MODE_DISABLED
	var had_big_house: bool = _town.plan.has_big_house
	for run_seed in range(first, first + count):
		var enemy: RunState.StrongEnemy = (run_seed % 2) as RunState.StrongEnemy
		_town.build(run_seed, enemy)
		# Новая мебель встаёт в физику за кадр, а карте на смену сетки с большим домом нужно три.
		for i in 1 if _town.plan.has_big_house == had_big_house else 3:
			await get_tree().physics_frame
		had_big_house = _town.plan.has_big_house
		_test_loot(run_seed)
		_test_sleepers(run_seed)
		_test_clues(run_seed, enemy)
		if run_seed == first:
			_test_all_beds(run_seed)
		if _failed > 20:
			break
	if first == 1:
		_test_big_house_share()
		_test_repeat()
		await _test_hands()
		await _test_walk()
	_check("вурдалаки бывают на шкафах", _perched_total > 0, true)
	print("Вурдалаков на шкафах: %.1f за забег" % (float(_perched_total) / count))
	print("Город, зёрен %d: " % count, "всё сошлось" if _failed == 0 else "ошибок %d" % _failed)
	get_tree().quit(mini(_failed, 1))


func _test_big_house_share() -> void:
	var big_houses: int = 0
	for run_seed in range(1, 1001):
		big_houses += int(TownPlan.create(run_seed, RunState.StrongEnemy.GHOST, Town.STATS).has_big_house)
	_check("доля городов с большим домом около 35 %%, вышло %.3f" % (big_houses / 1000.0), absf(big_houses / 1000.0 - 0.35) < 0.05, true)


func _test_markers() -> void:
	for row: Array in [[&"altar", 1], [&"holy_water", 3], [&"whetstone", 1], [&"bell", 1], [&"church_entrance", 3], [&"church_grounds", 1], [&"player_spawns", 4]]:
		_check("меток %s" % row[0], get_tree().get_nodes_in_group(row[0]).size(), row[1])


func _test_loot(run_seed: int) -> void:
	var found: Dictionary[StringName, int] = {}
	var places: Array = []
	for item: WorldItem in _town.get_node(^"Items").get_children():
		places.append([item.stack, item.global_position])
	for chest: Chest in _town.find_children("*", "Chest", true, false):
		for stack: ItemStack in chest.stacks:
			places.append([stack, chest.global_position + Vector3(0, 0.6, 0)])
	var near_revolvers: int = 0
	var rifle_houses: Dictionary[int, bool] = {}
	for place: Array in places:
		var stack: ItemStack = place[0]
		var point: Vector3 = place[1]
		found[stack.id] = found.get(stack.id, 0) + stack.count
		var order: int = _order_at(point)
		match stack.id:
			&"revolver":
				near_revolvers += int(order in [0, 1])
			&"rifle":
				rifle_houses[order] = true
				_check("зерно %d: винтовка далеко от старта" % run_seed, order >= TownPlan.FAR_FROM and order < TownPlan.BIG, true)
			&"chainsaw":
				_check("зерно %d: пила не у старта" % run_seed, order >= TownPlan.NEAR, true)
				_check("зерно %d: бак пилы полон" % run_seed, stack.fuel, Arsenal.BY_ITEM[&"chainsaw"].fuel_capacity)
		if not _can_take(point):
			_fail("зерно %d: %s в точке %s (дом %d) не достать" % [run_seed, stack.id, point, order])
	for entry: LootEntry in Town.STATS.loot:
		var expected: int = entry.total
		if _town.plan.has_big_house and entry.is_ammo:
			expected += roundi(entry.total / 3.0)
		_check("зерно %d: количество %s" % [run_seed, entry.id], found.get(entry.id, 0), expected)
	_check("зерно %d: лишних видов нет" % run_seed, found.size(), Town.STATS.loot.size())
	_check("зерно %d: топоры во дворах" % run_seed, places.filter(func(p: Array) -> bool: return p[0].id == &"axe" and _order_at(p[1]) < 0).size(), 2)
	_check("зерно %d: револьвер у старта" % run_seed, near_revolvers >= 1, true)
	_check("зерно %d: винтовки в разных домах" % run_seed, rifle_houses.size(), 2)


func _order_at(point: Vector3) -> int:
	var house: House = House.find_at(get_tree(), point)
	if house == null:
		return -1
	var order: int = (house.get_node(^"Interior") as HouseInterior).order
	return order if order >= 0 else TownPlan.BIG


## Есть ли место на сетке, откуда рука дотягивается до вещи и ничто не загораживает взгляд.
func _can_take(point: Vector3) -> bool:
	for reach: float in [0.7, 1.1, 1.5, 0.3]:
		for i in 12:
			var side := Vector3(cos(TAU * i / 12.0), 0, sin(TAU * i / 12.0)) * reach
			var foot: Vector3 = NavigationServer3D.map_get_closest_point(_map, Vector3(point.x, point.y - 0.7, point.z) + side)
			var eye: Vector3 = foot + Vector3(0, EYE, 0)
			if eye.distance_to(point) > Interactable.MAX_DISTANCE or point.y < foot.y - 0.1:
				continue
			var ray := PhysicsRayQueryParameters3D.create(eye, point.move_toward(eye, 0.12), WORLD)
			if get_world_3d().direct_space_state.intersect_ray(ray).is_empty() and _is_connected(foot):
				return true
	return false


func _is_connected(point: Vector3) -> bool:
	var key: Array = [_town.plan.has_big_house, point.snappedf(0.01)]
	if not _connected.has(key):
		var path: PackedVector3Array = NavigationServer3D.map_get_path(_map, _start, point, false)
		_connected[key] = not path.is_empty() and path[-1].distance_to(point) < 0.3
	return _connected[key]


func _test_sleepers(run_seed: int) -> void:
	var total := Vector2i.ZERO
	for order in TownPlan.HOUSES:
		var here: Vector2i = _town.plan.sleepers[order]
		total += here
		_check("зерно %d: в доме %d спят 3–5" % [run_seed, order], here.x + here.y >= 3 and here.x + here.y <= 5, true)
	_check("зерно %d: зомби и вурдалаки" % run_seed, total, Vector2i(20, 12))
	var enemies: Array[Node] = _town.get_node(^"Enemies").get_children()
	_check("зерно %d: врагов всего" % run_seed, enemies.size(), 42 if _town.plan.has_big_house else 32)
	var bodies: Array[Array] = []
	var perched: int = 0
	for enemy: Node3D in enemies:
		var is_zombie: bool = enemy.scene_file_path == STUB_ZOMBIE.resource_path
		_check_bed("зерно %d" % run_seed, enemy.global_transform, _zombie_bones if is_zombie else _ghoul_bones)
		bodies.append((_zombie_bones if is_zombie else _ghoul_bones).map(func(bone: Vector3) -> Vector3: return enemy.global_transform * bone))
		var ground: Vector3 = enemy.global_position
		if enemy.global_position.y - _floor_under(enemy) > 0.5:
			perched += 1
			ground = enemy.global_transform * Vector3(0.0, 0.0, 0.9)
			ground.y = _floor_under(enemy)
		var foot: Vector3 = NavigationServer3D.map_get_closest_point(_map, ground)
		if House.find_at(get_tree(), enemy.global_position) == null or foot.distance_to(ground) > 0.35 or not _is_connected(foot):
			_fail("зерно %d: спящий в точке %s недостижим, сетка в %.2f м" % [run_seed, enemy.global_position, foot.distance_to(ground)])
		_check("зерно %d: враг спит" % run_seed, (enemy as Enemy).state, Enemy.State.SLEEPING)
	for i in bodies.size():
		for k in i:
			if enemies[i].global_position.distance_to(enemies[k].global_position) < 3.0 and _is_overlapping(bodies[i], bodies[k]):
				_fail("зерно %d: спящие стоят друг в друге в %s" % [run_seed, enemies[i].global_position.snappedf(0.01)])
	_perched_total += perched


## Пол перед спящим: у сидящего на шкафу он заметно ниже.
func _floor_under(enemy: Node3D) -> float:
	var from: Vector3 = enemy.global_transform * Vector3(0.0, 0.3, 0.9)
	var ray := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 3.0, WORLD)
	var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(ray)
	return enemy.global_position.y if hit.is_empty() else hit.position.y


func _is_overlapping(one: Array, other: Array) -> bool:
	for a: Vector3 in one:
		for b: Vector3 in other:
			if a.distance_to(b) < 0.1:
				return true
	return false


## Настоящий враг засыпает далеко за городом, и мы запоминаем, где у него голова, руки и ноги.
func _measure_sleeper(scene: PackedScene) -> Array[Vector3]:
	var enemy: Enemy = scene.instantiate()
	enemy.state = Enemy.State.SLEEPING
	enemy.position = Vector3(0, 0, 500)
	add_child(enemy)
	for i in 30:
		await get_tree().physics_frame
	var bones: Array[Vector3] = []
	for skeleton: Skeleton3D in enemy.find_children("*", "Skeleton3D", true, false):
		var to_enemy: Transform3D = enemy.global_transform.affine_inverse() * skeleton.global_transform
		for i in skeleton.get_bone_count():
			bones.append(to_enemy * skeleton.get_bone_global_pose(i).origin)
	_check("%s: кости найдены" % enemy.name, bones.size() > 10, true)
	enemy.free()
	return bones


## Все точки сна с разными поворотами, а не только занятые в этом забеге.
func _test_all_beds(run_seed: int) -> void:
	for interior: HouseInterior in _town.get_interiors():
		for i in interior.sleep_points.size():
			for turn in 8:
				var bed := interior.global_transform * Transform3D(Basis(Vector3.UP, TAU * turn / 8), interior.sleep_points[i])
				_check_bed("зерно %d, дом «%s», точка %d" % [run_seed, interior.title, i], bed, _zombie_bones)
				_check_bed("зерно %d, дом «%s», точка %d" % [run_seed, interior.title, i], bed, _ghoul_bones)


## Ни одна кость не в стене, не в мебели и не за стеной.
func _check_bed(title: String, bed: Transform3D, bones: Array[Vector3]) -> void:
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var ball := SphereShape3D.new()
	ball.radius = BONE_RADIUS
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = ball
	query.collision_mask = WORLD
	var middle: Vector3 = bed.origin + Vector3(0, 0.25, 0)
	for bone: Vector3 in bones:
		var point: Vector3 = bed * bone
		# Стопы касаются пола, поэтому смотрим чуть выше него.
		point.y = maxf(point.y, bed.origin.y + BONE_RADIUS + 0.05)
		query.transform.origin = point
		var ray := PhysicsRayQueryParameters3D.create(middle, point, WORLD)
		if not space.intersect_shape(query, 1).is_empty() or not space.intersect_ray(ray).is_empty():
			var hit: Array[Dictionary] = space.intersect_shape(query, 1)
			var what: String = str((hit[0].collider as Node).get_path()).right(50) if not hit.is_empty() else "стену по пути"
			_fail("%s: спящий в %s упирается в %s (%s)" % [title, bed.origin.snappedf(0.01), point.snappedf(0.01), what])
			return


func _test_clues(run_seed: int, enemy: RunState.StrongEnemy) -> void:
	var ghost: int = 0
	var golem: int = 0
	var notes: Array[Node] = []
	for interior: HouseInterior in _town.get_interiors():
		var names: String = ",".join(interior.get_node(^"Filling").get_children().map(func(n: Node) -> String: return n.name))
		ghost += int("Frost" in names and "MirrorCovered" in names and "SaltLine" in names)
		golem += int("Hook" in names and "BloodTrail" in names and "Splinters" in names)
		notes.append_array(interior.find_children("*", "TownNote", true, false))
	var is_ghost: bool = enemy == RunState.StrongEnemy.GHOST
	_check("зерно %d: домов с уликами призрака" % run_seed, ghost, 2 if is_ghost else 0)
	_check("зерно %d: домов с уликами голема" % run_seed, golem, 0 if is_ghost else 2)
	_check("зерно %d: записок" % run_seed, notes.size(), 0 if is_ghost else 1)
	for note: TownNote in notes:
		var named: bool = false
		for interior: HouseInterior in _town.get_interiors():
			var has_rifle: bool = _town.plan.loot[interior.order].any(func(s: ItemStack) -> bool: return s.id == &"rifle")
			named = named or (interior.title in note.text and has_rifle)
		_check("зерно %d: записка называет дом с винтовкой" % run_seed, named, true)
		_check("зерно %d: записку видно" % run_seed, _can_take(note.global_position), true)


## Два игрока с одним зерном обязаны получить один и тот же город.
func _test_repeat() -> void:
	_town.build(77, RunState.StrongEnemy.GOLEM)
	var first: String = _describe()
	_town.build(78, RunState.StrongEnemy.GHOST)
	var other: String = _describe()
	_town.build(77, RunState.StrongEnemy.GOLEM)
	_check("одно зерно даёт один город", _describe() == first, true)
	_check("разные зёрна дают разные города", other == first, false)


func _describe() -> String:
	var parts: PackedStringArray = []
	for interior: HouseInterior in _town.get_interiors():
		for node: Node3D in interior.get_node(^"Filling").get_children():
			parts.append("%s %s" % [node.name, node.global_position.snappedf(0.01)])
	for item: WorldItem in _town.get_node(^"Items").get_children():
		parts.append("%s %d %s" % [item.stack.id, item.stack.count, item.global_position.snappedf(0.01)])
	return "\n".join(parts)


## Капсула игрока идёт по сетке от улицы в каждую комнату каждого дома и во все входы церкви.
func _test_walk() -> void:
	var run_seed: int = 1
	while not TownPlan.create(run_seed, RunState.StrongEnemy.GHOST, Town.STATS).has_big_house:
		run_seed += 1
	_town.build(run_seed, RunState.StrongEnemy.GHOST)
	for node: Node in _town.get_node(^"Enemies").get_children() + get_tree().get_nodes_in_group(&"players"):
		node.queue_free()
	for door: Door in _town.find_children("*", "Door", true, false):
		door.reset(true, false)
		# Распахнутое полотно может стоять поперёк угла, здесь проверяем только проёмы.
		door.get_node(^"Leaf").process_mode = Node.PROCESS_MODE_DISABLED
		for shape: CollisionShape3D in door.get_node(^"Leaf").find_children("*", "CollisionShape3D", true, false):
			shape.disabled = true
	for i in 3:
		await get_tree().physics_frame
	var walkers: Array[Dictionary] = []
	for interior: HouseInterior in _town.get_interiors():
		var goals: Array[Vector3] = []
		for i in interior.sleep_points.size():
			goals.append(interior.to_global(interior.sleep_points[i]))
		var front: Transform3D = interior.global_transform * interior.thresholds[interior.front_threshold]
		walkers.append(_walker(interior.title, front * Vector3(0, -0.35, 3.2), goals))
	var gates: Array[Vector3] = []
	for marker: Node3D in get_tree().get_nodes_in_group(&"church_entrance"):
		gates.append(marker.global_transform * Vector3(0, -0.15, 3.0))
		gates.append((get_tree().get_first_node_in_group(&"altar") as Node3D).global_position + Vector3(0, 0, 1.6))
	walkers.append(_walker("Церковь", gates[0], gates))
	for marker: Node3D in get_tree().get_nodes_in_group(&"night_spawn"):
		walkers.append(_walker("Волна " + marker.name, marker.global_position, [gates[1]]))
	var left: int = 60 * 240
	while left > 0 and walkers.any(func(w: Dictionary) -> bool: return not w.goals.is_empty()):
		left -= 1
		await get_tree().physics_frame
		for walker: Dictionary in walkers:
			_step(walker)
	_check("все прошли свои маршруты за 4 минуты", left > 0, true)


## Сундуки отдают всё, что в них лежало, двери открываются и закрываются.
func _test_hands() -> void:
	var player := Node3D.new()
	add_child(player)
	var items: Node = _town.get_node(^"Items")
	for chest: Chest in _town.find_children("*", "Chest", true, false):
		var inside: int = chest.stacks.size()
		var before: int = items.get_child_count()
		chest.interact(player, false)
		_check("%s открыт" % chest.name, chest.is_open, true)
		_check("%s: вещи выложены" % chest.name, items.get_child_count() - before, inside)
	for door: Door in _town.find_children("*", "Door", true, false):
		if door.is_broken:
			continue
		var was_open: bool = door.is_open
		player.global_position = door.get_center() + door.global_basis.z
		door.interact(player, false)
		_check("%s переключилась" % door.name, door.is_open, not was_open)
	await get_tree().create_timer(1.0).timeout
	for item: WorldItem in items.get_children():
		_check("%s из сундука можно взять" % item.stack.id, _can_take(item.global_position), true)
	player.free()
	# Дальше ходят проверочные тела: двери им открыть некому.
	for door: Door in _town.find_children("*", "Door", true, false):
		door.reset(true, false)


func _walker(title: String, from: Vector3, goals: Array[Vector3]) -> Dictionary:
	var body := CharacterBody3D.new()
	body.collision_layer = 0
	body.collision_mask = WORLD
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.35
	capsule.height = 1.8
	shape.shape = capsule
	shape.position.y = 0.9
	body.add_child(shape)
	add_child(body)
	body.global_position = from + Vector3(0, 0.1, 0)
	return {"title": title, "body": body, "goals": goals.duplicate(), "path": PackedVector3Array(), "stuck": 0}


func _step(walker: Dictionary) -> void:
	var body: CharacterBody3D = walker.body
	if walker.goals.is_empty():
		return
	var goal: Vector3 = walker.goals[0]
	if walker.path.is_empty():
		walker.path = NavigationServer3D.map_get_path(_map, body.global_position, goal, true)
		walker.stuck = 0
	var next: Vector3 = walker.path[0]
	var flat: Vector3 = (next - body.global_position) * Vector3(1, 0, 1)
	if flat.length() < 0.12:
		walker.path.remove_at(0)
		if walker.path.is_empty():
			if absf(body.global_position.y - goal.y) > 0.5:
				_fail("%s: шли в %s, оказались в %s" % [walker.title, goal, body.global_position])
			walker.goals.remove_at(0)
		return
	var speed: Vector3 = flat.normalized() * minf(WALK_SPEED, flat.length() * 60.0)
	body.velocity = Vector3(speed.x, body.velocity.y - 9.8 / 60.0, speed.z)
	var before: Vector3 = body.global_position
	body.move_and_slide()
	walker.stuck = walker.stuck + 1 if before.distance_to(body.global_position) < 0.01 else 0
	if walker.stuck > 60:
		var wall: String = "ничего"
		for i in body.get_slide_collision_count():
			wall = str((body.get_slide_collision(i).get_collider() as Node).get_path()).right(60)
		_fail("%s: застряли в %s по пути в %s, следующая точка %s, упёрлись в %s" % [walker.title, body.global_position, goal, next, wall])
		body.global_position = goal + Vector3(0, 0.1, 0)
		walker.path = PackedVector3Array()
		walker.goals.remove_at(0)


func _check(name_of_check: String, actual: Variant, expected: Variant) -> void:
	if actual != expected:
		_fail("%s: получили %s, ждали %s" % [name_of_check, actual, expected])


func _fail(text: String) -> void:
	_failed += 1
	printerr("НЕ СОШЛОСЬ: ", text)
