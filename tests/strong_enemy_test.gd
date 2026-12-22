extends Node3D
## Проверка банши, круга из соли и флеш-голема без окна:
## godot --headless --fixed-fps 60 --path . res://tests/strong_enemy_test.tscn
## Числа попаданий взяты из спецификации. Код выхода 1, если что-то не сошлось.

const S := Enemy.State
const BANSHEE: PackedScene = preload("res://game/enemies/banshee/banshee.tscn")
const GOLEM: PackedScene = preload("res://game/enemies/golem/golem.tscn")
const NIGHT_STATS: NightStats = preload("res://game/night/night_stats.tres")
const PLAYER_ARENA: PackedScene = preload("res://tests/arena.tscn")
const CHURCH: PackedScene = preload("res://game/night/test/test_church.tscn")
const REVOLVER: float = 25.0
const SHOTGUN: float = 110.0
const RIFLE: float = 130.0
const AXE: float = 60.0
const APPEAR_TIME: float = 3.4  # с запасом: оба появляются дольше двух секунд


class FakePlayer extends CharacterBody3D:
	var damage_taken: float = 0.0
	var hits: int = 0

	func _init() -> void:
		var shape := CollisionShape3D.new()
		shape.shape = CapsuleShape3D.new()
		shape.position.y = 1.0
		add_child(shape)
		add_to_group(&"players")

	func apply_damage(info: DamageInfo) -> void:
		damage_taken += info.amount
		hits += 1


var _failed: int = 0
var _arena: EnemyArena


func _ready() -> void:
	_test_night_scenes()
	for test: Callable in [
		_test_banshee_immunity, _test_salt_circle, _test_salt_waits, _test_banshee_walls,
		_test_banshee_attack, _test_banshee_deaths, _test_golem_rifle, _test_golem_immunity,
		_test_golem_melee, _test_golem_head_is_open, _test_golem_area, _test_golem_deaths,
		_test_voices,
	]:
		await _start()
		await test.call()
	await _clear()
	await _test_salt_in_hand()
	await _test_golem_gate()
	print("Сильные враги: ", "всё сошлось" if _failed == 0 else "ошибок %d" % _failed)
	get_tree().quit(mini(_failed, 1))


func _test_night_scenes() -> void:
	_check("ночь зовёт банши", NIGHT_STATS.ghost_scene, BANSHEE)
	_check("ночь зовёт голема", NIGHT_STATS.golem_scene, GOLEM)


# --- Банши ---

func _test_banshee_immunity() -> void:
	var ghost: Banshee = _arena.spawn(BANSHEE, Vector3(0, 0, 10), S.HUNTING)
	_check("здоровье банши", ghost.health, 400)
	for source: DamageInfo.Source in [
			DamageInfo.Source.REVOLVER, DamageInfo.Source.SHOTGUN, DamageInfo.Source.RIFLE,
			DamageInfo.Source.AXE, DamageInfo.Source.CHAINSAW, DamageInfo.Source.FISTS]:
		_hit(ghost, "Chest", 50.0, source)
		_check("обычный удар проходит насквозь, источник %d" % source, ghost.health, 400)
	_check("обычная пуля летит дальше", _hitbox(ghost, "Chest").lets_through(false), true)
	_check("освящённая попадает", _hitbox(ghost, "Chest").lets_through(true), false)
	_hit(ghost, "Chest", REVOLVER, DamageInfo.Source.REVOLVER, true)
	_check("освящённый револьвер ранит", ghost.health, 375)
	_hit(ghost, "Head", RIFLE, DamageInfo.Source.RIFLE, true)
	_check("освящённая винтовка в голову", ghost.health, 115)
	_hit(ghost, "Chest", SHOTGUN, DamageInfo.Source.SHOTGUN, true)
	_check("освящённый дробовик", ghost.health, 5)


func _test_salt_circle() -> void:
	var ghost: Banshee = _arena.spawn(BANSHEE, Vector3(0, 0, 10), S.HUNTING)
	ghost.start_night(Vector3(0, 0, -20))
	await _wait(APPEAR_TIME)
	var circle: SaltCircle = SaltCircle.place(get_tree(), ghost.global_position + Vector3(0.6, 0, 0))
	await _wait(0.1)
	_check("поймана", [ghost.is_trapped(), circle.captive], [true, ghost])
	_check("в круге пуля не пролетает", _hitbox(ghost, "Chest").lets_through(false), false)
	_hit(ghost, "Chest", REVOLVER, DamageInfo.Source.REVOLVER)
	_check("в круге ранит обычный револьвер", ghost.health, 375)
	_hit(ghost, "Chest", AXE, DamageInfo.Source.AXE)
	_check("в круге ранит топор", ghost.health, 315)
	_hit(ghost, "Chest", 6.0, DamageInfo.Source.CHAINSAW)
	_check("в круге ранит пила", ghost.health, 309)
	var player: FakePlayer = _player(ghost.global_position + Vector3(1.2, 0, 0))
	await _wait(7.7)
	_check("8 секунд ещё не прошли", ghost.is_trapped(), true)
	_check("из круга не выходит", _flat(ghost.global_position, circle.global_position) < 1.5, true)
	_check("в круге не бьёт", player.hits, 0)
	await _wait(0.4)
	_check("через 8 секунд свободна", ghost.is_trapped(), false)
	_check("круг исчез", is_instance_valid(circle), false)
	_hit(ghost, "Chest", AXE, DamageInfo.Source.AXE)
	_check("снова неуязвима", ghost.health, 309)


## Круг, насыпанный заранее, ждёт призрака сколько угодно, а зомби его не портят.
func _test_salt_waits() -> void:
	var circle: SaltCircle = SaltCircle.place(get_tree(), Vector3(0, 0, 8))
	var zombie: WalkingEnemy = _arena.spawn(EnemyArena.ZOMBIE, Vector3(0, 0, 8), S.SLEEPING)
	await _wait(12.0)
	_check("пустой круг лежит", is_instance_valid(circle), true)
	zombie.queue_free()
	var ghost: Banshee = _arena.spawn(BANSHEE, Vector3(0, 0, 14), S.HUNTING)
	ghost.start_night(Vector3(0, 0, -20))
	await _wait(APPEAR_TIME + 2.0)
	_check("поймал ту, что плыла мимо", ghost.is_trapped(), true)
	_hit(ghost, "Chest", 999.0, DamageInfo.Source.AXE)
	await _wait(0.1)
	_check("со смертью призрака круг исчезает", [ghost.state, is_instance_valid(circle)], [S.DEAD, false])


## Настоящий игрок: соль из кармана по кнопке атаки ложится кругом перед ним и тратится.
func _test_salt_in_hand() -> void:
	var arena: Node3D = PLAYER_ARENA.instantiate()
	add_child(arena)
	_add_salt_spawner(arena)
	await _wait(0.3)
	var player: Player = arena.get_node(^"Players/1")
	player.inventory.add(ItemStack.create(SaltPlacer.SALT))
	_check("пока выбрано оружие, соли в руке нет", player.salt_placer.is_held(), false)
	for index: int in 8:
		player.inventory.select(index)
		if player.salt_placer.is_held():
			break
	_check("соль в руке видна", [player.salt_placer.is_held(), player.salt_placer.visible], [true, true])
	var click := InputEventAction.new()
	click.action = &"shoot"
	click.pressed = true
	player._handle_action(click)
	await _wait(0.1)
	var circles: Node = arena.get_node(^"Circles")
	_check("круг лежит", circles.get_child_count(), 1)
	_check("соль потрачена", [player.inventory.count_of(SaltPlacer.SALT), player.salt_placer.visible], [0, false])
	if circles.get_child_count() == 1:
		var offset: Vector3 = (circles.get_child(0) as Node3D).global_position - player.global_position
		_check_near("перед игроком", offset.dot(-player.global_basis.z), 1.6, 0.1)
		_check_near("на полу", offset.y, 0.0, 0.1)
	arena.queue_free()
	await _wait(0.1)


func _test_banshee_walls() -> void:
	var ghost: Banshee = _arena.spawn(BANSHEE, Vector3(3, 0, 10), S.HUNTING)
	ghost.start_night(Vector3(3, 0, 0))
	await _wait(APPEAR_TIME - 1.0)
	var start: Vector3 = ghost.global_position
	await _wait(1.0)
	_check_near("скорость 3,5 м/с", _flat(start, ghost.global_position), 3.5, 0.3)
	await _wait(3.0)
	_check("прошла сквозь глухую стену", _arena.house.contains(ghost.global_position + Vector3.UP * 0.5), true)
	_check("гасит свечи", ghost.mode, Banshee.Mode.SNUFF)


func _test_banshee_attack() -> void:
	var ghost: Banshee = _arena.spawn(BANSHEE, Vector3(0, 0, 10), S.HUNTING)
	ghost.start_night(Vector3(0, 0, -20))
	var player: FakePlayer = _player(Vector3(3, 0, 10))
	await _wait(APPEAR_TIME + 3.0)
	_check("погналась", ghost.mode, Banshee.Mode.HUNT)
	_check_near("удар раз в 2 с", await _measure_interval(player), 2.0, 0.1)
	_check_near("урон 25", player.damage_taken, player.hits * 25.0, 0.1)


func _test_banshee_deaths() -> void:
	for variant: int in 2:
		var ghost: Banshee = _arena.spawn(BANSHEE, Vector3(variant * 3.0, 0, 10), S.HUNTING)
		ghost.death_variant = variant
		_hit(ghost, "Chest", 999.0, DamageInfo.Source.REVOLVER, true)
		_check("банши умерла, вариант %d" % variant, ghost.state, S.DEAD)
		await _wait(0.2)
		_check("идёт своя смерть", _animation(ghost), [&"death_burn", &"death_fade"][variant])
	await _wait(3.6)
	for node: Node in get_tree().get_nodes_in_group(Enemy.GROUP):
		_check("от банши осталась только зола", (node.get_node(^"Model") as Node3D).visible, false)


# --- Голем ---

func _test_golem_rifle() -> void:
	for case: Array in [["Chest", false, 7], ["Head", false, 4], ["Chest", true, 5], ["Head", true, 3]]:
		var golem: Golem = _arena.spawn(GOLEM, Vector3(0, 0, 10), S.HUNTING)
		_check("здоровье голема", golem.health, 900)
		var shots: int = 0
		while golem.is_alive() and shots < 20:
			_hit(golem, case[0], RIFLE, DamageInfo.Source.RIFLE, case[1])
			shots += 1
		_check("винтовка, %s, освящённая: %s" % [case[0], case[1]], shots, case[2])
		golem.queue_free()


func _test_golem_immunity() -> void:
	var golem: Golem = _arena.spawn(GOLEM, Vector3(0, 0, 10), S.HUNTING)
	for blessed: bool in [false, true]:
		_hit(golem, "Head", REVOLVER, DamageInfo.Source.REVOLVER, blessed)
		_hit(golem, "Head", SHOTGUN, DamageInfo.Source.SHOTGUN, blessed)
		_check("револьвер и дробовик не берут, освящённые: %s" % blessed, golem.health, 900)
	_check("пуля в нём вязнет", _hitbox(golem, "Chest").lets_through(false), false)
	_check("вместо крови светлые брызги", _count_wounds(), 0)


func _test_golem_melee() -> void:
	var golem: Golem = _arena.spawn(GOLEM, Vector3(0, 0, 10), S.HUNTING)
	_hit(golem, "Chest", AXE, DamageInfo.Source.AXE)
	_check("топор ранит", golem.health, 840)
	_hit(golem, "Chest", 6.0, DamageInfo.Source.CHAINSAW)
	_check("пила ранит", golem.health, 834)
	golem.start_night(Vector3(0, 0, -20))
	await _wait(APPEAR_TIME)
	var start: Vector3 = golem.global_position
	for i: int in 10:
		_hit(golem, "Chest", 6.0, DamageInfo.Source.CHAINSAW)
		await _wait(0.1)
	_check("пила его не останавливает", _flat(start, golem.global_position) > 2.0, true)


## Голова низко сидит между плеч: проверяем, что спереди её не закрывает хитбокс груди.
func _test_golem_head_is_open() -> void:
	var golem: Golem = _arena.spawn(GOLEM, Vector3(0, 0, 10), S.HUNTING)
	await _wait(APPEAR_TIME)
	var head: Vector3 = _hitbox(golem, "Head").global_position
	var from: Vector3 = golem.global_position + Vector3(0, 1.6, 8)
	var query := PhysicsRayQueryParameters3D.create(from, head, 4)
	var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(query)
	_check("выстрел в лицо попадает в голову", hit.get("collider"), _hitbox(golem, "Head"))


func _test_golem_area() -> void:
	var golem: Golem = _arena.spawn(GOLEM, Vector3(0, 0, 10), S.HUNTING)
	golem.start_night(Vector3(0, 0, -20))
	var near: FakePlayer = _player(Vector3(0, 0, 14))
	await _wait(APPEAR_TIME)
	var side: FakePlayer = _player(near.global_position + Vector3(1.0, 0, 0))
	var far: FakePlayer = _player(near.global_position + Vector3(0, 0, 4.0))
	await _wait(0.1)
	near.hits = 0
	side.hits = 0
	near.damage_taken = 0.0
	_check_near("удар раз в 2,5 с", await _measure_interval(near), 2.5, 0.1)
	_check_near("урон 100", near.damage_taken, near.hits * 100.0, 0.1)
	_check("достаётся и соседу", side.hits, near.hits)
	_check("дальнему нет", far.hits, 0)


func _test_golem_deaths() -> void:
	for variant: int in 2:
		var golem: Golem = _arena.spawn(GOLEM, Vector3(variant * 5.0 - 5.0, 0, 11), S.HUNTING)
		golem.death_variant = variant
		_hit(golem, "Chest", 9999.0, DamageInfo.Source.RIFLE)
		await _wait(0.2)
		_check("смерть голема %d" % variant, [golem.state, _animation(golem)], [S.DEAD, [&"death_a", &"death_b"][variant]])
	var camera := Camera3D.new()
	add_child(camera)
	camera.global_position = Vector3(-2, 1.6, 15)
	camera.make_current()
	var widest: float = 0.0
	for i: int in 200:
		await get_tree().physics_frame
		widest = maxf(widest, camera.position.distance_to(Vector3(-2, 1.6, 15)))
	_check("падение туши трясёт камеру", widest > 0.03, true)
	_check("куски мяса лежат", get_tree().get_nodes_in_group(HitEffects.GROUP).size() > 10, true)
	await _wait(2.0)
	_check_near("камера вернулась на место", camera.position.distance_to(Vector3(-2, 1.6, 15)), 0.0, 0.001)
	camera.queue_free()


func _test_voices() -> void:
	var ghost: Banshee = _arena.spawn(BANSHEE, Vector3(-3, 0, 10), S.HUNTING)
	var voice: EnemyVoice = ghost.find_children("*", "EnemyVoice", true, false)[0]
	voice.stop()
	voice.finished.emit()  # крик доиграл
	await _wait(3.0)
	_check("после крика банши шепчет", voice.stream in ghost.sounds.murmur, true)
	var golem: Golem = _arena.spawn(GOLEM, Vector3(3, 0, 10), S.HUNTING)
	_check("пуля револьвера вязнет в големе", _hitbox(golem, "Chest").absorbs(DamageInfo.Source.REVOLVER), true)
	_check("пуля винтовки ранит голема", _hitbox(golem, "Chest").absorbs(DamageInfo.Source.RIFLE), false)
	_hit(golem, "Chest", REVOLVER, DamageInfo.Source.REVOLVER)
	voice = golem.find_children("*", "EnemyVoice", true, false)[0]
	_check("завязшая пуля шлёпает", voice.stream in golem.sounds.absorb, true)
	var gate := Marker3D.new()
	gate.add_to_group(&"church_entrance")
	_arena.add_child(gate)
	gate.global_position = golem.global_position + Vector3.FORWARD
	_check("перед воротами голем ещё на улице", golem.is_in_church(), false)
	gate.global_position = golem.global_position + Vector3.BACK
	_check("за воротами он в церкви", golem.is_in_church(), true)
	gate.queue_free()


## Ставим голема у боковой двери: в церковь он всё равно идёт вокруг, через главные ворота.
func _test_golem_gate() -> void:
	# В учебной церкви своей сетки нет, печём такую же, как для обычных врагов.
	var region := NavigationRegion3D.new()
	region.navigation_mesh = EnemyArena.make_navigation_mesh()
	region.add_child(CHURCH.instantiate())
	add_child(region)
	# Собираем карту сразу. В фоне Godot при быстрых кадрах не успевает, а иногда и вовсе теряет сетку.
	# На пустой карте ближайшая точка — начало координат, то есть голем появился бы уже в церкви.
	NavigationServer3D.map_set_use_async_iterations(get_world_3d().navigation_map, false)
	NavigationServer3D.region_set_use_async_iterations(region.get_rid(), false)
	await _wait(0.1)  # стены учебной церкви строятся не сразу
	region.bake_navigation_mesh(false)
	var map: RID = get_world_3d().navigation_map
	await _wait(0.2)
	_check("сетка испеклась", NavigationServer3D.map_get_closest_point_owner(map, Vector3.ZERO).is_valid(), true)
	var gate: Vector3
	var others: Array[Vector3] = []
	for node: Node in get_tree().get_nodes_in_group(&"church_entrance"):
		var place: Vector3 = (node as Node3D).global_position
		if node.name == WideNavigation.MAIN_GATE:
			gate = place
		else:
			others.append(place)
	var altar: Vector3 = (get_tree().get_first_node_in_group(&"night_altar") as Node3D).global_position
	_check("у церкви есть и другие входы", others.is_empty(), false)
	for other: Vector3 in others:
		var outward: Vector3 = (other - altar).slide(Vector3.UP).normalized()
		var golem: Golem = GOLEM.instantiate()
		var start: Vector3 = other + outward * 5.0
		golem.position = NavigationServer3D.map_get_closest_point(map, start)
		_check("появился снаружи у бокового входа", _flat(golem.position, start) < 1.0, true)
		add_child(golem, true)
		# Сетка голема печётся в настоящем времени, а игра в проверке идёт быстрее.
		var deadline: int = Time.get_ticks_msec() + 15000
		while golem.get_navigation_map() == map and Time.get_ticks_msec() < deadline:
			await get_tree().process_frame
			OS.delay_msec(5)
		golem.start_night(altar)
		var nearest_gate: float = INF
		var nearest_other: float = INF
		for i: int in 60 * 60:
			await get_tree().physics_frame
			nearest_gate = minf(nearest_gate, _flat(golem.global_position, gate))
			nearest_other = minf(nearest_other, _flat(golem.global_position, other))
			if golem.is_snuffing:
				break
		_check("дошёл до алтаря от входа %s" % other, golem.is_snuffing, true)
		_check("через главные ворота", nearest_gate < 1.5, true)
		_check("а не через боковой вход", nearest_other > 1.0, true)
		golem.queue_free()
		await _wait(0.1)
	region.queue_free()


# --- Помощники ---

func _start() -> void:
	await _clear()
	_arena = EnemyArena.new()
	add_child(_arena)
	_add_salt_spawner(_arena)
	await _arena.ready_to_play


func _add_salt_spawner(parent: Node) -> void:
	var circles := Node3D.new()
	circles.name = "Circles"
	parent.add_child(circles)
	var spawner := SaltCircleSpawner.new()
	parent.add_child(spawner)
	spawner.spawn_path = spawner.get_path_to(circles)


func _clear() -> void:
	if _arena != null:
		_arena.queue_free()
		_arena = null
	for player: Node in get_tree().get_nodes_in_group(&"players"):
		player.queue_free()
	HitEffects.clear(get_tree())
	await get_tree().physics_frame
	await get_tree().physics_frame


func _player(at: Vector3) -> FakePlayer:
	var player := FakePlayer.new()
	player.name = str(-100 - get_child_count())
	player.position = at
	add_child(player)
	return player


func _hitbox(enemy: Enemy, part: String) -> Hitbox:
	return enemy.find_child("Hitbox_" + part, true, false).get_node(^"Box")


func _hit(enemy: Enemy, part: String, amount: float, source: DamageInfo.Source, is_blessed: bool = false) -> void:
	var hitbox: Hitbox = _hitbox(enemy, part)
	var info := DamageInfo.create(amount, source, hitbox.global_position, Vector3.FORWARD)
	info.is_blessed = is_blessed
	info.uses_multipliers = source not in [DamageInfo.Source.FISTS, DamageInfo.Source.CHAINSAW]
	hitbox.apply_damage(info)


func _animation(enemy: Enemy) -> StringName:
	return (enemy.get_node(^"Model").find_child("AnimationPlayer", true, false) as AnimationPlayer).current_animation


## Пятна крови и раны на теле: их оставляет только настоящий урон.
func _count_wounds() -> int:
	var count: int = 0
	for node: Node in get_tree().get_nodes_in_group(HitEffects.GROUP):
		count += int(node is Decal)
	return count


## Сколько секунд проходит между двумя ударами подряд.
func _measure_interval(player: FakePlayer) -> float:
	var waited: int = 0
	var ticks: int = 0
	var first: int = player.hits
	while player.hits < first + 2 and waited < 600:
		await get_tree().physics_frame
		waited += 1
		ticks += int(player.hits > first)
	return float(ticks) / Engine.physics_ticks_per_second


func _wait(seconds: float) -> void:
	for i: int in roundi(seconds * Engine.physics_ticks_per_second):
		await get_tree().physics_frame


func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _check_near(name_of_check: String, actual: float, expected: float, tolerance: float) -> void:
	if absf(actual - expected) > tolerance:
		_failed += 1
		printerr("НЕ СОШЛОСЬ: %s: получили %.2f, ждали %.2f" % [name_of_check, actual, expected])


func _check(name_of_check: String, actual: Variant, expected: Variant) -> void:
	if actual != expected:
		_failed += 1
		printerr("НЕ СОШЛОСЬ: %s: получили %s, ждали %s" % [name_of_check, actual, expected])
