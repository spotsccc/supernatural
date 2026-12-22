class_name WaveDirector
extends Node
## Режиссёр волн. Работает только на хосте.
## В начале ночи считает всех неубитых врагов, добавляет лесных и собирает из них пачки по четыре.
## Пачка появляется вместе у края карты и бежит в церковь через один вход. Пачки идут через равные
## промежутки всю ночь, чтобы не было ни пауз, ни толпы. Кто спал рядом с игроками, просыпается на месте.

## Выше этой точки над алтарём ничего не стоит: по лучу к ней видно, что враг уже в зале.
const ALTAR_SIGHT_HEIGHT: float = 1.6
const INSIDE_DISTANCE: float = 6.0
const WORLD_MASK: int = 1
const MAIN_GATE: StringName = &"Gate"


## Враг, который ждёт за краем карты.
class Waiting:
	var scene_path: String
	## 0 — полное здоровье. Раненный днём возвращается раненым.
	var health: int

	func _init(p_scene_path: String, p_health: int = 0) -> void:
		scene_path = p_scene_path
		health = p_health


## Враг, который ещё не дошёл до своего входа.
class Led:
	var enemy: Enemy
	var entrance: Vector3


@export var stats: NightStats

var altar_position: Vector3 = Vector3.ZERO

## Волна — список пачек, пачка — список Waiting.
var _waves: Array[Array] = []
var _queue: Array[Array] = []
var _led: Array[Led] = []
var _entrances: Array[Node] = []
var _wave: int = -1
var _is_strong_pending: bool = false
var _cooldown: float = 0.0
var _interval: float = 0.0  # пауза между пачками этой волны, с

@onready var _enemies: Node3D = $"../Enemies"
@onready var _spawner: MultiplayerSpawner = $"../EnemySpawner"


func _ready() -> void:
	_spawner.spawn_function = _create_enemy


func _physics_process(delta: float) -> void:
	if multiplayer.is_server() and RunState.is_night():
		tick(delta)


## Хост: началась волна 0, 1 или 2.
func begin_wave(wave: int) -> void:
	if wave == 0:
		_plan_night()
	if _waves.is_empty():
		return
	_wave = wave
	_queue.append_array(_waves[wave])
	var is_last: bool = wave == _waves.size() - 1
	var time: float = RunState.TIMINGS.wave - (stats.last_pack_lead if is_last else 0.0)
	# В последней волне делим на промежутки между пачками: первая выходит сразу, последняя ровно в срок.
	_interval = time / maxi(_queue.size() - int(is_last), 1)
	_cooldown = 0.0
	if is_last:
		_spawn_strong()


func tick(delta: float) -> void:
	_lead_to_altar()
	_cooldown -= delta
	if _cooldown <= 0.0 and not _queue.is_empty() and get_alive_count() + _queue[0].size() <= _get_limit():
		_cooldown = _interval
		_spawn_pack(_queue.pop_front())


## Убиты все, кто должен был прийти за ночь.
func is_night_cleared() -> bool:
	return not _waves.is_empty() and _wave == _waves.size() - 1 and _queue.is_empty() \
		and get_alive_count() == 0


func get_alive_count() -> int:
	return _get_alive().size()


## Размеры волн в пачках. Сумма всегда равна total: последняя волна забирает остаток.
static func split(total: int, shares: Array[float]) -> Array[int]:
	var sizes: Array[int] = []
	var left: int = total
	for i in shares.size() - 1:
		sizes.append(mini(roundi(total * shares[i]), left))
		left -= sizes[i]
	sizes.append(left)
	return sizes


func _plan_night() -> void:
	_entrances = get_tree().get_nodes_in_group(&"church_entrance")
	_entrances.shuffle()
	_is_strong_pending = true
	_queue.clear()
	_led.clear()
	_wave = 0
	var day: Array[Enemy] = _get_alive()
	day.sort_custom(func(a: Enemy, b: Enemy) -> bool:
		return NightPlayers.distance_to_nearest(get_tree(), a.global_position) \
			< NightPlayers.distance_to_nearest(get_tree(), b.global_position))
	# Зомби и вурдалаки бегут с разной скоростью, поэтому в пачке все одного вида.
	var kinds: Dictionary[String, Array] = {}
	var awake: int = 0
	for enemy: Enemy in day:
		# Исчезнуть на глазах у игрока враг не может.
		if awake < _get_limit() and \
				NightPlayers.distance_to_nearest(get_tree(), enemy.global_position) < stats.min_spawn_distance:
			awake += 1
			_lead(enemy, _pick_entrance())
		else:
			_add_waiting(kinds, Waiting.new(enemy.scene_file_path, enemy.health))
			enemy.queue_free()
	for i in stats.forest_zombies:
		_add_waiting(kinds, Waiting.new(stats.zombie_scene.resource_path))
	for i in stats.forest_ghouls:
		_add_waiting(kinds, Waiting.new(stats.ghoul_scene.resource_path))
	var packs: Array[Array] = _make_packs(kinds)
	var sizes: Array[int] = split(packs.size(), stats.wave_shares)
	# Неполную пачку выпускаем вместе с сильным врагом. Иначе ночь могла начаться с одного зомби
	# и полминуты тишины после него.
	if not packs.is_empty() and packs.back().size() < stats.pack_size:
		packs.insert(packs.size() - sizes.back(), packs.pop_back())
	_waves.clear()
	var from: int = 0
	for size: int in sizes:
		_waves.append(packs.slice(from, from + size))
		from += size


static func _add_waiting(kinds: Dictionary[String, Array], waiting: Waiting) -> void:
	(kinds.get_or_add(waiting.scene_path, []) as Array).append(waiting)


## Полные пачки одного вида вразнобой. Остатки разных видов складываются вместе, чтобы не приходили
## по одному. Неполная пачка бывает только одна, она стоит последней.
func _make_packs(kinds: Dictionary[String, Array]) -> Array[Array]:
	var packs: Array[Array] = []
	var rest: Array = []
	for members: Array in kinds.values():
		members.shuffle()  # раненые днём не должны собраться в одну пачку
		var full: int = members.size() - members.size() % stats.pack_size
		for i in range(0, full, stats.pack_size):
			packs.append(members.slice(i, i + stats.pack_size))
		rest.append_array(members.slice(full))
	var full_rest: int = rest.size() - rest.size() % stats.pack_size
	for i in range(0, full_rest, stats.pack_size):
		packs.append(rest.slice(i, i + stats.pack_size))
	packs.shuffle()
	if full_rest < rest.size():
		packs.append(rest.slice(full_rest))
	return packs


func _get_alive() -> Array[Enemy]:
	var alive: Array[Enemy] = []
	for node: Node in get_tree().get_nodes_in_group(Enemy.GROUP):
		var enemy: Enemy = node as Enemy
		if enemy != null and enemy.is_alive() and not enemy.is_queued_for_deletion():
			alive.append(enemy)
	return alive


## Для сильного врага держим одно место, чтобы он вышел ровно с третьей волной.
func _get_limit() -> int:
	return stats.max_alive - int(_is_strong_pending)


func _spawn_strong() -> void:
	_is_strong_pending = false
	if RunState.strong_enemy == RunState.StrongEnemy.GOLEM:
		_spawn(Waiting.new(stats.golem_scene.resource_path), _pick_spawn_point(), _find_entrance(MAIN_GATE))
	else:
		# Призрак идёт сквозь стены, вход ему не нужен.
		_spawn(Waiting.new(stats.ghost_scene.resource_path), _pick_spawn_point(), null)


## Вся пачка появляется рядом и бежит через один вход.
func _spawn_pack(pack: Array) -> void:
	var center: Vector3 = _pick_spawn_point()
	var entrance: Node3D = _pick_entrance()
	var turn: float = randf() * TAU
	for i in pack.size():
		var angle: float = turn + TAU * i / pack.size()
		_spawn(pack[i], center + Vector3(cos(angle), 0.0, sin(angle)) * stats.pack_spread, entrance)


func _spawn(waiting: Waiting, at: Vector3, entrance: Node3D) -> void:
	var enemy: Enemy = _spawner.spawn([waiting.scene_path, at]) as Enemy
	if waiting.health > 0:
		enemy.health = waiting.health
	_lead(enemy, entrance)


## Выполняется у всех: MultiplayerSpawner передаёт клиентам те же данные.
func _create_enemy(data: Array) -> Node:
	var enemy: Node3D = (load(data[0]) as PackedScene).instantiate()
	enemy.position = _enemies.to_local(data[1])
	return enemy


## Волна 1 идёт через один вход, волна 2 через два, волна 3 через все.
func _pick_entrance() -> Node3D:
	if _entrances.is_empty():
		return null
	return _entrances[randi() % mini(_wave + 1, _entrances.size())] as Node3D


func _find_entrance(entrance_name: StringName) -> Node3D:
	for entrance: Node in _entrances:
		if entrance.name == entrance_name:
			return entrance as Node3D
	return null


## Точка у края карты, не на глазах у игроков. Если все рядом с кем-то, берём самую далёкую.
func _pick_spawn_point() -> Vector3:
	var hidden: Array[Vector3] = []
	var farthest: Vector3 = altar_position
	var farthest_distance: float = -1.0
	for marker: Node in get_tree().get_nodes_in_group(&"night_spawn"):
		var point: Vector3 = (marker as Node3D).global_position
		var distance: float = NightPlayers.distance_to_nearest(get_tree(), point)
		if distance >= stats.min_spawn_distance:
			hidden.append(point)
		if distance > farthest_distance:
			farthest = point
			farthest_distance = distance
	return farthest if hidden.is_empty() else hidden[randi() % hidden.size()]


## Сначала ведём врага к его входу, а от входа к алтарю.
func _lead(enemy: Enemy, entrance: Node3D) -> void:
	if entrance == null:
		enemy.start_night(altar_position)
		return
	var led := Led.new()
	led.enemy = enemy
	led.entrance = entrance.global_position
	_led.append(led)
	enemy.start_night(led.entrance)


func _lead_to_altar() -> void:
	for i in range(_led.size() - 1, -1, -1):
		var led: Led = _led[i]
		if not is_instance_valid(led.enemy) or not led.enemy.is_alive():
			_led.remove_at(i)
		elif _flat_distance(led.enemy.global_position, led.entrance) <= stats.entrance_radius \
				or _is_inside(led.enemy):
			_led.remove_at(i)
			led.enemy.start_night(altar_position)


## Враг попал в зал другим путём, например погнался за игроком. Возвращать его ко входу незачем.
func _is_inside(enemy: Enemy) -> bool:
	if _flat_distance(enemy.global_position, altar_position) > INSIDE_DISTANCE:
		return false
	var query := PhysicsRayQueryParameters3D.create(
		enemy.global_position + Vector3.UP * ALTAR_SIGHT_HEIGHT,
		altar_position + Vector3.UP * ALTAR_SIGHT_HEIGHT, WORLD_MASK, [enemy.get_rid()])
	return enemy.get_world_3d().direct_space_state.intersect_ray(query).is_empty()


static func _flat_distance(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
