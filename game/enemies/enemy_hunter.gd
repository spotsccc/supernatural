class_name EnemyHunter
extends RefCounted
## Охота: выбор цели, погоня, удар. Живёт на хосте, работает только в состоянии HUNTING.
## Днём враг держится своего дома и прячется, если цель ушла на улицу.
## Ночью идёт к точке, которую дал режиссёр ночи (вход, потом алтарь), и отвлекается на игрока, который подошёл близко или ранил его.

const RULES: EnemyRules = preload("res://game/enemies/enemy_rules.tres")
const THINK_TIME: float = 0.2
const HIDE_ATTEMPTS: int = 30
const HIDE_CHECK_TIME: float = 1.0
const EYE_HEIGHT: float = 1.5

var target: Node3D
var _enemy: WalkingEnemy
var _mover: EnemyMover
var _think_left: float = 0.0
var _goal: Vector3
var _stop_distance: float = 0.1

var _cooldown: float = 0.0
## Время с начала замаха. Отрицательное — не бьём.
var _swing_time: float = -1.0
var _has_struck: bool = false

var _outside_time: float = 0.0
var _is_hiding: bool = false
var _hide_check_left: float = 0.0

var _night_goal: Vector3
var _contact_left: float = 0.0


func _init(enemy: WalkingEnemy, mover: EnemyMover) -> void:
	_enemy = enemy
	_mover = mover
	_goal = enemy.global_position


## Началась новая погоня: забываем, что было до сна.
func start() -> void:
	target = null
	_goal = _enemy.global_position
	_outside_time = 0.0
	_is_hiding = false
	_swing_time = -1.0
	_think_left = 0.0


## Можно звать много раз: меняется только точка маршрута, погоня за игроком не сбрасывается.
func set_night_goal(point: Vector3) -> void:
	_night_goal = point


func tick(delta: float) -> void:
	if not is_instance_valid(target):
		target = null  # игрок вышел из игры
	_cooldown -= delta
	_think_left -= delta
	if _think_left <= 0.0:
		_think_left = THINK_TIME
		if _enemy.is_night_hunter:
			_think_night(THINK_TIME)
		else:
			_think_day(THINK_TIME)
	if _swing_time >= 0.0:
		_mover.spread(delta)
		_swing(delta)
	elif is_active(target) and can_reach(target):
		_mover.spread(delta)
		_mover.face(target.global_position - _enemy.global_position, delta)
		if _cooldown <= 0.0:
			_start_swing()
	else:
		_mover.move_to(_goal, _stop_distance, delta)


func on_damaged(info: DamageInfo) -> void:
	if not _enemy.is_night_hunter:
		_hide_check_left = 0.0  # попали с улицы — сразу ищем место получше
		return
	for player: Node3D in _active_players():
		if player.name == str(info.attacker_id):
			target = player
			_contact_left = RULES.night_calm_time
			return


## Цель, на которую можно нападать: в сети, не лежит и не мертва.
static func is_active(player: Node3D) -> bool:
	if player == null or not player.is_inside_tree():
		return false
	var vitals: Node = player.get_node_or_null(^"Vitals")
	return vitals == null or not (vitals.get(&"is_downed") or vitals.get(&"is_dead"))


## Достаёт ли удар. Стоящего на улице днём бьём только у самой двери.
func can_reach(player: Node3D) -> bool:
	var offset: Vector3 = player.global_position - _enemy.global_position
	if absf(offset.y) > 1.5 or Vector2(offset.x, offset.z).length() > _enemy.stats.attack_range:
		return false
	var home: House = _enemy.get_home()
	if home != null and not _enemy.is_night_hunter and not home.contains(_body_of(player)):
		if _distance_outside(home, player.global_position) > RULES.door_reach:
			return false
	return not _enemy.is_wall_between(_body_of(_enemy), _body_of(player))


# --- Удар ---

func _start_swing() -> void:
	_cooldown = _enemy.stats.attack_interval
	_swing_time = 0.0
	_has_struck = false
	_enemy.show_attack()


## Урон проходит в конце замаха и только если цель всё ещё рядом: от удара можно отскочить.
func _swing(delta: float) -> void:
	_swing_time += delta
	if is_active(target) and not _has_struck:
		_mover.face(target.global_position - _enemy.global_position, delta)
	if _swing_time >= _enemy.stats.attack_windup and not _has_struck:
		_has_struck = true
		if is_active(target) and can_reach(target) and target.has_method(&"apply_damage"):
			var direction: Vector3 = (target.global_position - _enemy.global_position).normalized()
			target.call(&"apply_damage", DamageInfo.create(
				_enemy.stats.attack_damage, DamageInfo.Source.ENEMY, _body_of(target), direction))
	if _swing_time >= _enemy.stats.attack_time:
		_swing_time = -1.0


# --- День ---

func _think_day(delta: float) -> void:
	var home: House = _enemy.get_home()
	var inside: Array[Node3D] = []
	var outside: Array[Node3D] = []
	for player: Node3D in _active_players():
		if home != null and home.contains(_body_of(player)):
			inside.append(player)
		elif _enemy.global_position.distance_to(player.global_position) <= RULES.outside_sight:
			outside.append(player)
	# Враг без дома (тестовая сцена, улица) гонится за всеми, кого видит.
	if home == null:
		inside = outside
	_stop_distance = 0.1
	if not inside.is_empty():
		target = _nearest(inside)
		_goal = target.global_position
		_outside_time = 0.0
		_is_hiding = false
		_enemy.disturb()
		return
	_outside_time += delta
	if home == null:
		target = null
		_goal = _enemy.global_position
	elif _outside_time < RULES.hide_delay:
		target = _nearest(outside)
		_goal = target.global_position if target != null else _enemy.global_position
	else:
		target = null
		_hide(home, delta)


func _hide(home: House, delta: float) -> void:
	_hide_check_left -= delta
	if _is_hiding and _hide_check_left > 0.0:
		return
	_hide_check_left = HIDE_CHECK_TIME
	var watchers: Array[Node3D] = _active_players()
	if _is_hiding and not _is_seen(_goal, watchers):
		return
	_is_hiding = true
	_goal = _find_hiding_place(home, watchers)


## Пробуем случайные точки дома: важнее всего, чтобы место не просматривалось с улицы.
func _find_hiding_place(home: House, watchers: Array[Node3D]) -> Vector3:
	var map: RID = _enemy.get_world_3d().navigation_map
	var best: Vector3 = _enemy.global_position
	var best_score: float = INF
	for i: int in HIDE_ATTEMPTS:
		var local := Vector3(
			randf_range(home.bounds.position.x, home.bounds.end.x),
			home.to_local(_enemy.global_position).y,
			randf_range(home.bounds.position.z, home.bounds.end.z))
		var point: Vector3 = home.to_global(local)
		if EnemyMover.has_mesh(map):
			point = NavigationServer3D.map_get_closest_point(map, point)
			if not home.contains(point + Vector3.UP * 0.5):
				continue
		var score: float = _enemy.global_position.distance_to(point)
		if _is_seen(point, watchers):
			score += 1000.0
		for node: Node in _enemy.get_tree().get_nodes_in_group(Enemy.GROUP):
			var other: Enemy = node as Enemy
			if other != _enemy and other.is_alive() and other.global_position.distance_to(point) < 1.2:
				score += 50.0
		if score < best_score:
			best_score = score
			best = point
	return best


func _is_seen(point: Vector3, watchers: Array[Node3D]) -> bool:
	for player: Node3D in watchers:
		var eye: Vector3 = player.global_position + Vector3.UP * EYE_HEIGHT
		for height: float in [0.4, 1.4]:
			if not _enemy.is_wall_between(eye, point + Vector3.UP * height):
				return true
	return false


# --- Ночь ---

func _think_night(delta: float) -> void:
	_contact_left -= delta
	var nearest: Node3D = _nearest(_active_players())
	if nearest != null and _distance_to(nearest) <= RULES.night_aggro_distance:
		# Далёкого обидчика меняем на того, кто стоит рядом.
		if not is_active(target) or _distance_to(target) > RULES.night_aggro_distance:
			target = nearest
		_contact_left = RULES.night_calm_time
	if not is_active(target) or _contact_left <= 0.0:
		target = null
	if target != null:
		_goal = target.global_position
		_stop_distance = 0.1
		return
	_stop_distance = RULES.altar_stop_distance
	_goal = _night_goal


# --- Общее ---

func _active_players() -> Array[Node3D]:
	var players: Array[Node3D] = []
	for node: Node in _enemy.get_tree().get_nodes_in_group(&"players"):
		if node is Node3D and is_active(node as Node3D):
			players.append(node as Node3D)
	return players


func _nearest(players: Array[Node3D]) -> Node3D:
	var best: Node3D = null
	for player: Node3D in players:
		if best == null or _distance_to(player) < _distance_to(best):
			best = player
	return best


func _distance_to(player: Node3D) -> float:
	return _enemy.global_position.distance_to(player.global_position)


static func _body_of(node: Node3D) -> Vector3:
	return node.global_position + Vector3.UP * 0.9


## На сколько метров точка вышла за границы дома по горизонтали.
static func _distance_outside(home: House, point: Vector3) -> float:
	var local: Vector3 = home.to_local(point)
	var inside := Vector3(
		clampf(local.x, home.bounds.position.x, home.bounds.end.x), local.y,
		clampf(local.z, home.bounds.position.z, home.bounds.end.z))
	return local.distance_to(inside)
