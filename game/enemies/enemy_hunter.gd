class_name EnemyHunter
extends RefCounted
## Охота: выбор цели, погоня, удар. Живёт на хосте, работает только в состоянии HUNTING.
## Днём враг держится своего дома и прячется, если цель ушла на улицу.
## Ночью идёт к точке, которую дал режиссёр ночи (вход, потом алтарь), и отвлекается на игрока, который подошёл близко или ранил его.

const RULES: EnemyRules = preload("res://game/enemies/enemy_rules.tres")
const THINK_TIME: float = 0.2
## Шаг сетки, по которой ищем укрытие, в метрах.
const HIDE_STEP: float = 0.7
## Полширины тела: за углом должен скрыться весь враг, а не только его середина.
const HIDE_MARGIN: float = 0.45
const HIDE_CHECK_TIME: float = 1.0
const INTERRUPT_PAUSE: float = 0.3
const EYE_HEIGHT: float = 1.5
## На бегу ближе этого к жертве не подходит, иначе влезет ей в камеру, м.
const LUNGE_STOP: float = 1.15
## Цель дальше этой доли досягаемости бьём на бегу: стоя можно промахнуться, если она шагнёт назад.
const LUNGE_SHARE: float = 0.9
## Столько секунд после удара на бегу его ещё несёт вперёд.
const LUNGE_SLIDE: float = 0.2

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
## Бьёт, не переставая бежать.
var _is_lunging: bool = false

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
			_start_swing(_can_lunge() and _is_far())
	elif _cooldown <= 0.0 and _can_lunge() and _is_within(target, _enemy.stats.attack_lead_range):
		_start_swing(true)
	else:
		_mover.move_to(_goal, _stop_distance, delta)


func on_damaged(info: DamageInfo) -> void:
	if not _enemy.is_night_hunter:
		_hide_check_left = 0.0  # попали с улицы — сразу ищем место получше
		return
	for player: Node3D in get_active_players():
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
	return _is_within(player, _enemy.stats.attack_range)


func _is_within(player: Node3D, reach: float) -> bool:
	var offset: Vector3 = player.global_position - _enemy.global_position
	if absf(offset.y) > 1.5 or Vector2(offset.x, offset.z).length() > reach:
		return false
	var home: House = _enemy.get_home()
	if home != null and not _enemy.is_night_hunter and not home.contains(_body_of(player)):
		if _distance_outside(home, player.global_position) > RULES.door_reach:
			return false
	return not _enemy.is_wall_between(_body_of(_enemy), _body_of(player))


# --- Удар ---

func _start_swing(is_lunging: bool) -> void:
	_cooldown = _enemy.stats.attack_interval
	_swing_time = 0.0
	_has_struck = false
	_is_lunging = is_lunging
	_enemy.show_attack(is_lunging)


## Бить на бегу умеет не каждый. Выглянувшего на улицу днём бьём по-старому, с порога.
func _can_lunge() -> bool:
	if _enemy.stats.attack_move_speed <= 0.0 or not is_active(target):
		return false
	var home: House = _enemy.get_home()
	return home == null or _enemy.is_night_hunter or home.contains(_body_of(target))


func _is_far() -> bool:
	return _distance_flat(target.global_position) > _enemy.stats.attack_range * LUNGE_SHARE


## Бежит за целью весь замах. В последний миг уже не сворачивает, а летит, куда смотрит.
func _lunge(is_committed: bool, delta: float) -> void:
	var stats: EnemyStats = _enemy.stats
	var offset: Vector3 = target.global_position - _enemy.global_position
	if not _is_lunging:
		# Замахнулся стоя, а цель пятится: срывается за ней, не прерывая удара.
		if is_committed or not _is_far() or not _can_lunge():
			return
		_is_lunging = true
		_enemy.show_attack(true, _swing_time)
	if _distance_flat(target.global_position) > LUNGE_STOP:
		_mover.advance(_enemy.global_basis.z if is_committed else offset, stats.attack_move_speed, delta)


## Урон проходит в конце замаха и только если цель всё ещё рядом и перед врагом: от удара можно уйти.
func _swing(delta: float) -> void:
	_swing_time += delta
	if is_active(target) and not _has_struck:
		var is_committed: bool = _swing_time > _enemy.stats.attack_windup - _enemy.stats.attack_commit
		if not is_committed:
			_mover.face(target.global_position - _enemy.global_position, delta)
		_lunge(is_committed, delta)
	if _swing_time >= _enemy.stats.attack_windup and not _has_struck:
		_has_struck = true
		_enemy.strike(target)
	elif _has_struck and _is_lunging and is_active(target) and _distance_flat(target.global_position) > LUNGE_STOP:
		var slide: float = 1.0 - (_swing_time - _enemy.stats.attack_windup) / LUNGE_SLIDE
		if slide > 0.0:
			_mover.advance(_enemy.global_basis.z, _enemy.stats.attack_move_speed * slide, delta)
	if _swing_time >= _enemy.stats.attack_time:
		_swing_time = -1.0


## Замах сорвали. Следующий начнёт не сразу, иначе ответить на толчок было бы нечем.
func interrupt() -> void:
	_swing_time = -1.0
	_cooldown = INTERRUPT_PAUSE


func is_swinging() -> bool:
	return _swing_time >= 0.0


## Стоит ли цель перед врагом. Кто вплотную, тот всегда перед ним.
func is_facing(player: Node3D) -> bool:
	var offset: Vector3 = player.global_position - _enemy.global_position
	offset.y = 0.0
	return offset.length() < 0.5 \
		or rad_to_deg(_enemy.global_basis.z.angle_to(offset)) <= _enemy.stats.attack_half_angle


## Замахнулся, но ещё не ударил: самое время отскочить.
func is_winding_up() -> bool:
	return is_swinging() and not _has_struck


## Ночь: дошёл до своей точки, рядом никого.
func has_arrived() -> bool:
	return _enemy.is_night_hunter and target == null \
		and _distance_flat(_night_goal) <= RULES.altar_stop_distance + 0.1


## Удар по одной цели. Сила берётся из чисел врага.
func hit(player: Node3D) -> void:
	if not player.has_method(&"apply_damage"):
		return
	var direction: Vector3 = (player.global_position - _enemy.global_position).normalized()
	player.call(&"apply_damage", DamageInfo.create(
		_enemy.stats.attack_damage, DamageInfo.Source.ENEMY, _body_of(player), direction))


# --- День ---

func _think_day(delta: float) -> void:
	var home: House = _enemy.get_home()
	var inside: Array[Node3D] = []
	var outside: Array[Node3D] = []
	for player: Node3D in get_active_players():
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
	var watchers: Array[Node3D] = get_active_players()
	if _is_hiding and not _is_seen(_goal, watchers):
		return
	_is_hiding = true
	_goal = _find_hiding_place(home, watchers)


## Обходим весь дом по сетке, самые глубокие места первыми, и берём первое, где врага
## не видно целиком и куда есть дорога. Если такого нет, хватит места, где не видно середины тела.
func _find_hiding_place(home: House, watchers: Array[Node3D]) -> Vector3:
	var places: Array[Vector3] = _list_places(home)
	var scores: Dictionary[Vector3, float] = {}
	for place: Vector3 in places:
		scores[place] = _score_place(place, watchers)
	places.sort_custom(func(a: Vector3, b: Vector3) -> bool: return scores[a] < scores[b])
	for margin: float in [HIDE_MARGIN, 0.0]:
		for place: Vector3 in places:
			if not _is_body_seen(place, margin, watchers) and _mover.can_walk_to(place):
				return place
	for place: Vector3 in places:
		if _mover.can_walk_to(place):
			return place  # спрятаться негде: хотя бы уходим подальше от стрелка
	return _enemy.global_position


func _list_places(home: House) -> Array[Vector3]:
	var map: RID = _enemy.get_navigation_map()
	var has_mesh: bool = EnemyMover.has_mesh(map)
	var places: Array[Vector3] = []
	var height: float = home.to_local(_enemy.global_position).y
	# Сдвиг сетки случайный, чтобы враги не вставали каждый раз в одни и те же точки.
	var x: float = home.bounds.position.x + randf() * HIDE_STEP
	while x < home.bounds.end.x:
		var z: float = home.bounds.position.z + randf() * HIDE_STEP
		while z < home.bounds.end.z:
			var place: Vector3 = home.to_global(Vector3(x, height, z))
			if has_mesh:
				place = NavigationServer3D.map_get_closest_point(map, place)
			if home.contains(place + Vector3.UP * 0.5) and absf(place.y - _enemy.global_position.y) < 1.0:
				places.append(place)
			z += HIDE_STEP
		x += HIDE_STEP
	return places


## Меньше — лучше: дальше от тех, кто снаружи, ближе идти, не вплотную к другому врагу.
func _score_place(place: Vector3, watchers: Array[Node3D]) -> float:
	var score: float = _enemy.global_position.distance_to(place) * 0.5
	var nearest: float = INF
	for player: Node3D in watchers:
		nearest = minf(nearest, player.global_position.distance_to(place))
	if nearest != INF:
		score -= nearest
	for node: Node in _enemy.get_tree().get_nodes_in_group(Enemy.GROUP):
		var other: Enemy = node as Enemy
		if other != null and other != _enemy and other.is_alive() and other.global_position.distance_to(place) < 1.2:
			score += 50.0
	return score


func _is_body_seen(place: Vector3, margin: float, watchers: Array[Node3D]) -> bool:
	if _is_seen(place, watchers):
		return true
	if margin == 0.0:
		return false
	for side: Vector3 in [Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK]:
		if _is_seen(place + side * margin, watchers):
			return true
	return false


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
	var nearest: Node3D = _nearest(get_active_players())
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

func _distance_flat(point: Vector3) -> float:
	var offset: Vector3 = point - _enemy.global_position
	return Vector2(offset.x, offset.z).length()


## Все, на кого сейчас можно нападать.
func get_active_players() -> Array[Node3D]:
	var players: Array[Node3D] = []
	for node: Node in _enemy.get_tree().get_nodes_in_group(&"players"):
		if node is Node3D and is_active(node as Node3D):
			players.append(node as Node3D)
	return players


func get_nearest_player() -> Node3D:
	return _nearest(get_active_players())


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
