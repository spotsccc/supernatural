class_name EnemyMover
extends RefCounted
## Ноги врага: путь по навигационной сетке, петляние, расхождение с соседями, порог дома.
## Живёт на хосте. Тело врага движется из кода и само в стены не упирается, поэтому каждый шаг
## прижимаем к сетке. Если сетки на сцене нет, идём прямо и останавливаемся перед стеной.

const REPATH_TIME: float = 0.3
const POINT_REACHED: float = 0.2
const NEIGHBOR_DISTANCE: float = 0.8
const NEIGHBOR_PUSH: float = 0.9
## Ближе этого расстояния враг перестаёт петлять и кидается прямо.
const WEAVE_STOP_DISTANCE: float = 2.5
## Насколько далеко от сетки враг ещё считается стоящим на ней.
const MESH_TOLERANCE: float = 1.0
const FALL_SPEED: float = 5.0
## Прыжок со шкафа: сколько длится, на сколько подлетает и как далеко от шкафа приземляется.
const LEAP_TIME: float = 0.4
const LEAP_RISE: float = 0.12
const LEAP_DISTANCES: Array[float] = [1.8, 1.3, 0.9]
## Ниже этой высоты враг просто сходит на пол.
const LEAP_MIN_DROP: float = 0.5
const LEAP_MAX_DROP: float = 3.0

var _enemy: WalkingEnemy
var _path: PackedVector3Array = PackedVector3Array()
var _path_index: int = 0
var _repath_left: float = 0.0
var _weave_time: float = randf() * 10.0
var _leap_from: Vector3
var _leap_to: Vector3
var _leap_time: float = -1.0  # отрицательное — не в прыжке


func _init(enemy: WalkingEnemy) -> void:
	_enemy = enemy


## Шаг к цели. Возвращает true, если уже пришли.
func move_to(goal: Vector3, stop_distance: float, delta: float) -> bool:
	var stats: EnemyStats = _enemy.stats
	var left: float = _flat(goal - _enemy.global_position).length()
	if left <= stop_distance:
		return true
	_repath_left -= delta
	if _repath_left <= 0.0:
		# Небольшой разброс, чтобы толпа не искала путь в один и тот же кадр.
		_repath_left = REPATH_TIME * randf_range(0.8, 1.2)
		_find_path(goal)
	var direction: Vector3 = _flat(_next_point(goal) - _enemy.global_position).normalized()
	if stats.weave_angle > 0.0 and left > WEAVE_STOP_DISTANCE:
		_weave_time += delta
		var side: float = sin(_weave_time * TAU / stats.weave_period)
		direction = direction.rotated(Vector3.UP, deg_to_rad(stats.weave_angle) * side)
	face(direction, delta)
	direction = (direction + _push_from_neighbors()).limit_length(1.0)
	shift(direction * minf(stats.move_speed * delta, left), delta)
	return false


## Шаг прямо на жертву во время замаха: путь искать поздно, она уже рядом и на виду.
func advance(direction: Vector3, speed: float, delta: float) -> void:
	var step: Vector3 = (_flat(direction).normalized() + _push_from_neighbors()).limit_length(1.0)
	shift(step * speed * delta, delta)
	_repath_left = 0.0  # старый путь начинается там, откуда враг уже убежал


## Пока враг стоит и бьёт, соседи всё равно расходятся, а не дерутся из одной точки.
func spread(delta: float) -> void:
	var push: Vector3 = _push_from_neighbors()
	if not push.is_zero_approx():
		shift(push.limit_length(1.0) * delta, delta)


## Враг спал на шкафу: спрыгнуть в сторону жертвы, а если там стена, то перед собой.
## false — прыгать не с чего или некуда.
func try_leap(prey: Node3D) -> bool:
	var from: Vector3 = _enemy.global_position
	var directions: Array[Vector3] = [_flat(_enemy.global_basis.z).normalized()]
	if prey != null:
		directions.push_front(_flat(prey.global_position - from).normalized())
	for direction: Vector3 in directions:
		for distance: float in LEAP_DISTANCES:
			var above: Vector3 = from + direction * distance + Vector3.UP * 0.3
			if _enemy.is_wall_between(from + Vector3.UP * 0.3, above):
				continue
			var floor_hit: Dictionary = _enemy.cast_to_world(above, above + Vector3.DOWN * LEAP_MAX_DROP)
			if floor_hit.is_empty() or from.y - (floor_hit["position"] as Vector3).y < LEAP_MIN_DROP:
				continue
			var place: Vector3 = floor_hit["position"]
			var map: RID = _enemy.get_navigation_map()
			if has_mesh(map) and NavigationServer3D.map_get_closest_point(map, place).distance_to(place) > 0.4:
				continue  # там другая мебель
			_leap_from = from
			_leap_to = place
			_leap_time = 0.0
			return true
	return false


func is_leaping() -> bool:
	return _leap_time >= 0.0


func leap(delta: float) -> void:
	_leap_time += delta
	var part: float = minf(_leap_time / LEAP_TIME, 1.0)
	var point: Vector3 = _leap_from.lerp(_leap_to, part)
	# По высоте падает с ускорением, как настоящее тело.
	point.y = lerpf(_leap_from.y, _leap_to.y, part * part) + LEAP_RISE * 4.0 * part * (1.0 - part)
	_enemy.global_position = point
	face(_leap_to - _leap_from, delta)
	if part >= 1.0:
		_leap_time = -1.0


## Поворот лицом к направлению. Модель смотрит в +Z.
func face(direction: Vector3, delta: float) -> void:
	if _flat(direction).is_zero_approx():
		return
	var yaw: float = atan2(direction.x, direction.z)
	_enemy.global_rotation.y = rotate_toward(_enemy.global_rotation.y, yaw, _enemy.stats.turn_speed * delta)


## Сдвинуть врага: и шаг, и отбрасывание. Не пускает сквозь стены, а днём и за порог.
func shift(offset: Vector3, delta: float) -> void:
	var from: Vector3 = _enemy.global_position
	var to: Vector3 = from + _flat(offset)
	var map: RID = _enemy.get_navigation_map()
	if has_mesh(map) and _is_on_mesh(map, from):
		to = NavigationServer3D.map_get_closest_point(map, to)
	elif _hits_wall(from, to):
		to = from
	var home: House = _enemy.get_home()
	if home != null and not _enemy.is_night_hunter:
		to = _keep_inside(home, to)
	to.y = _floor_height(to, from.y, delta)
	_enemy.global_position = to


## Есть ли дорога. Сетка бывает и на крышке сундука, но зайти туда нельзя.
func can_walk_to(point: Vector3) -> bool:
	var map: RID = _enemy.get_navigation_map()
	if not has_mesh(map):
		return true
	var path: PackedVector3Array = NavigationServer3D.map_get_path(map, _enemy.global_position, point, true)
	return not path.is_empty() and path[path.size() - 1].distance_to(point) < 0.3


static func has_mesh(map: RID) -> bool:
	return NavigationServer3D.map_get_iteration_id(map) > 0 and not NavigationServer3D.map_get_regions(map).is_empty()


func _is_on_mesh(map: RID, point: Vector3) -> bool:
	return NavigationServer3D.map_get_closest_point(map, point).distance_to(point) <= MESH_TOLERANCE


func _find_path(goal: Vector3) -> void:
	var map: RID = _enemy.get_navigation_map()
	_path = PackedVector3Array()
	_path_index = 0
	if has_mesh(map):
		_path = NavigationServer3D.map_get_path(map, _enemy.global_position, goal, true)


func _next_point(goal: Vector3) -> Vector3:
	while _path_index < _path.size():
		if _flat(_path[_path_index] - _enemy.global_position).length() > POINT_REACHED:
			return _path[_path_index]
		_path_index += 1
	# Путь пройден. На сетке стоим у её края: цель за стеной или на улице.
	return goal if _path.is_empty() else _path[_path.size() - 1]


func _push_from_neighbors() -> Vector3:
	var push := Vector3.ZERO
	for node: Node in _enemy.get_tree().get_nodes_in_group(Enemy.GROUP):
		var other: Enemy = node as Enemy
		if other == null or other == _enemy or not other.is_alive():
			continue
		var away: Vector3 = _enemy.global_position - other.global_position
		if absf(away.y) > 1.5:
			continue  # другой этаж
		away = _flat(away)
		var distance: float = away.length()
		if distance < NEIGHBOR_DISTANCE and distance > 0.001:
			push += away / distance * (1.0 - distance / NEIGHBOR_DISTANCE) * NEIGHBOR_PUSH
	return push


## Границы дома в его координатах: по x и z не даём выйти, высоту не трогаем.
func _keep_inside(home: House, point: Vector3) -> Vector3:
	var local: Vector3 = home.to_local(point)
	local.x = clampf(local.x, home.bounds.position.x, home.bounds.end.x)
	local.z = clampf(local.z, home.bounds.position.z, home.bounds.end.z)
	return home.to_global(local)


func _hits_wall(from: Vector3, to: Vector3) -> bool:
	if from.is_equal_approx(to):
		return false
	var chest := Vector3.UP * 0.9
	var ahead: Vector3 = (to - from).normalized() * 0.4
	return _enemy.is_wall_between(from + chest, to + chest + ahead)


## Сетка лежит чуть выше пола, а на лестнице идёт ступенями, поэтому высоту берём у самого пола.
func _floor_height(point: Vector3, current: float, delta: float) -> float:
	var hit: Dictionary = _enemy.cast_to_world(
		Vector3(point.x, current + 0.7, point.z), Vector3(point.x, current - 1.5, point.z))
	var target: float = point.y if hit.is_empty() else (hit["position"] as Vector3).y
	return move_toward(current, target, FALL_SPEED * delta)


static func _flat(vector: Vector3) -> Vector3:
	return Vector3(vector.x, 0.0, vector.z)
