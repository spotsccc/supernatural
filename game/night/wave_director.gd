class_name WaveDirector
extends Node
## Режиссёр волн. Работает только на хосте.
## В начале ночи считает всех неубитых врагов, добавляет лесных и делит их на три волны.
## Первая волна по возможности состоит из тех, кто уже рядом с игроками: они просыпаются на месте.
## Остальные уходят с карты и возвращаются от её края, когда приходит их волна и есть место.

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

var _waves: Array[Array] = []
var _queue: Array[Waiting] = []
var _led: Array[Led] = []
var _entrances: Array[Node] = []
var _wave: int = -1
var _is_strong_pending: bool = false
var _cooldown: float = 0.0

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
	if wave == _waves.size() - 1:
		_spawn_strong()


func tick(delta: float) -> void:
	_lead_to_altar()
	_cooldown -= delta
	if _cooldown <= 0.0 and not _queue.is_empty() and get_alive_count() < _get_limit():
		_cooldown = stats.spawn_interval
		_spawn(_queue.pop_front(), _pick_entrance())


## Убиты все, кто должен был прийти за ночь.
func is_night_cleared() -> bool:
	return not _waves.is_empty() and _wave == _waves.size() - 1 and _queue.is_empty() \
		and get_alive_count() == 0


func get_alive_count() -> int:
	return _get_alive().size()


## Размеры волн. Сумма всегда равна total: последняя волна забирает остаток.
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
	var sizes: Array[int] = split(
		day.size() + stats.forest_zombies + stats.forest_ghouls, stats.wave_shares)
	var awake: int = mini(mini(sizes[0], day.size()), _get_limit())
	var reserve: Array[Waiting] = []
	for i in day.size():
		if i < awake:
			_lead(day[i], _pick_entrance())
		else:
			reserve.append(Waiting.new(day[i].scene_file_path, day[i].health))
			day[i].queue_free()
	for i in stats.forest_zombies:
		reserve.append(Waiting.new(stats.zombie_scene.resource_path))
	for i in stats.forest_ghouls:
		reserve.append(Waiting.new(stats.ghoul_scene.resource_path))
	reserve.shuffle()
	_waves.clear()
	sizes[0] -= awake
	var from: int = 0
	for size: int in sizes:
		_waves.append(reserve.slice(from, from + size))
		from += size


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
		_spawn(Waiting.new(stats.golem_scene.resource_path), _find_entrance(MAIN_GATE))
	else:
		# Призрак идёт сквозь стены, вход ему не нужен.
		_spawn(Waiting.new(stats.ghost_scene.resource_path), null)


func _spawn(waiting: Waiting, entrance: Node3D) -> void:
	var enemy: Enemy = _spawner.spawn([waiting.scene_path, _pick_spawn_point()]) as Enemy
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
	var picked: Vector3 = farthest if hidden.is_empty() else hidden[randi() % hidden.size()]
	var angle: float = randf() * TAU
	return picked + Vector3(cos(angle), 0.0, sin(angle)) * randf() * stats.spawn_spread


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
