class_name BotMover
extends RefCounted
## Ноги бота: путь по навигационной сетке, двери, осторожный шаг рядом со спящими.
## Сам никого не двигает: заполняет намерения Player, а дальше бот ходит тем же кодом, что и человек.

const REPATH_TIME: float = 0.4
const POINT_REACHED: float = 0.3
const NEIGHBOR_DISTANCE: float = 0.9
## Столько секунд без движения значит, что бот упёрся.
const STUCK_TIME: float = 0.5
const STUCK_SPEED: float = 0.4
const SIDESTEP_TIME: float = 0.5
## После этого запаса сил бот не бежит: взмаху топора нужно 25.
const SPRINT_STAMINA: float = 40.0
const LOOK_AHEAD: float = 1.0
const DOOR_REACH: float = 1.6

## Красться. Решает мозг: ведущий крадётся или рядом спят.
var is_sneaking: bool = false
var can_sprint: bool = false

var _player: Player
var _path: PackedVector3Array = PackedVector3Array()
var _path_index: int = 0
var _repath_left: float = 0.0
var _stuck_time: float = 0.0
var _sidestep_left: float = 0.0
var _side: float = 1.0
var _direction: Vector3 = Vector3.ZERO


func _init(player: Player) -> void:
	_player = player


func stop() -> void:
	_player.move_input = Vector2.ZERO
	_player.wants_sprint = false
	_player.wants_crouch = is_sneaking
	_direction = Vector3.ZERO
	_stuck_time = 0.0


## Шаг к точке. Возвращает true, если уже пришли.
func go_to(goal: Vector3, stop_distance: float, delta: float, is_hurrying: bool = false) -> bool:
	var left: Vector3 = goal - _player.global_position
	if flat(left).length() <= stop_distance and absf(left.y) < 1.5:
		stop()
		return true
	if _player.interactor.is_holding:
		stop()  # открывает дверь
		return false
	_repath_left -= delta
	if _repath_left <= 0.0:
		_repath_left = REPATH_TIME
		_find_path(goal)
	step(flat(_next_point(goal) - _player.global_position), is_hurrying)
	_check_stuck(delta)
	return false


## Шаг в сторону без поиска пути, например назад от врага.
func step(direction: Vector3, is_hurrying: bool = false) -> void:
	_direction = (direction.normalized() + _push_from_players()).limit_length(1.0)
	if _sidestep_left > 0.0:
		_direction = _direction.rotated(Vector3.UP, _side * PI * 0.4)
	# Смотреть бот может в другую сторону, поэтому переводим направление в его координаты.
	var local: Vector3 = _player.global_basis.inverse() * _direction
	_player.move_input = Vector2(local.x, local.z)
	_player.wants_crouch = is_sneaking
	_player.wants_sprint = is_hurrying and can_sprint and not is_sneaking \
		and _player.vitals.stamina > SPRINT_STAMINA


func get_direction() -> Vector3:
	return _direction


## Точка чуть впереди: в дом бот должен входить уже крадучись.
func get_point_ahead() -> Vector3:
	return _player.global_position + _direction * LOOK_AHEAD


## Ближайшее место, где можно стоять.
func snap_to_mesh(point: Vector3) -> Vector3:
	var map: RID = _player.get_world_3d().navigation_map
	return NavigationServer3D.map_get_closest_point(map, point) if EnemyMover.has_mesh(map) else point


static func flat(vector: Vector3) -> Vector3:
	return Vector3(vector.x, 0.0, vector.z)


func _find_path(goal: Vector3) -> void:
	var map: RID = _player.get_world_3d().navigation_map
	_path = PackedVector3Array()
	_path_index = 0
	if EnemyMover.has_mesh(map):
		_path = NavigationServer3D.map_get_path(map, _player.global_position, goal, true)


func _next_point(goal: Vector3) -> Vector3:
	while _path_index < _path.size():
		if flat(_path[_path_index] - _player.global_position).length() > POINT_REACHED:
			return _path[_path_index]
		_path_index += 1
	# Путь пройден. Без сетки идём прямо, а на сетке стоим у её края: ближе не подойти.
	return goal if _path.is_empty() else _player.global_position


func _push_from_players() -> Vector3:
	var push := Vector3.ZERO
	for node: Node in _player.get_tree().get_nodes_in_group(Player.GROUP):
		var other: Player = node as Player
		if other == null or other == _player or not other.vitals.is_active():
			continue
		var away: Vector3 = flat(_player.global_position - other.global_position)
		var distance: float = away.length()
		if distance < NEIGHBOR_DISTANCE and distance > 0.001:
			push += away / distance * (1.0 - distance / NEIGHBOR_DISTANCE)
	return push


## Упёрлись: сначала пробуем открыть дверь перед собой, иначе обходим боком.
func _check_stuck(delta: float) -> void:
	_sidestep_left -= delta
	if _direction.is_zero_approx() or flat(_player.get_real_velocity()).length() > STUCK_SPEED:
		_stuck_time = 0.0
		return
	_stuck_time += delta
	if _stuck_time < STUCK_TIME:
		return
	_stuck_time = 0.0
	var door: Interactable = _find_door()
	if door != null:
		_player.interactor.start_hold(door)
		return
	_side = -_side
	_sidestep_left = SIDESTEP_TIME


## У двери есть тихий способ, у свечей и лежачих нет. Предметы тоже тихие, но двери не заслоняют.
func _find_door() -> Interactable:
	var from: Vector3 = _player.global_position + Vector3.UP * Player.NOISE_HEIGHT
	var query := PhysicsRayQueryParameters3D.create(
		from, from + _direction * DOOR_REACH, Interactable.LAYER)
	query.collide_with_areas = true
	query.collide_with_bodies = false
	var hit: Dictionary = _player.get_world_3d().direct_space_state.intersect_ray(query)
	var found: Interactable = null if hit.is_empty() else hit["collider"] as Interactable
	if found == null or found is WorldItem or not found.has_quiet_way or found.get_prompt(_player).is_empty():
		return null
	return found
