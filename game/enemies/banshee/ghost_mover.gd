class_name GhostMover
extends EnemyMover
## Движение призрака: по прямой к цели, стены и навигационная сетка не мешают.
## Высоту держит по полу под собой, а рядом с целью подстраивается под её этаж.

## Ближе этого расстояния по горизонтали поднимается или опускается к цели.
const FLOOR_SEEK_DISTANCE: float = 5.0

var _goal_height: float = 0.0
var _is_near_goal: bool = false


func move_to(goal: Vector3, stop_distance: float, delta: float) -> bool:
	var offset: Vector3 = _flat(goal - _enemy.global_position)
	var left: float = offset.length()
	_is_near_goal = left <= FLOOR_SEEK_DISTANCE
	_goal_height = goal.y
	if left <= stop_distance:
		shift(Vector3.ZERO, delta)  # дошла по горизонтали, но цель может быть этажом выше
		return true
	face(offset, delta)
	shift(offset.normalized() * minf(_enemy.stats.move_speed * delta, left), delta)
	return false


## Живые соседи призрака не толкают.
func spread(_delta: float) -> void:
	pass


func shift(offset: Vector3, delta: float) -> void:
	var to: Vector3 = _enemy.global_position + _flat(offset)
	if _is_near_goal:
		var speed: float = (_enemy.stats as BansheeStats).rise_speed
		to.y = move_toward(to.y, _goal_height, speed * delta)
	else:
		to.y = _floor_height(to, to.y, delta)
	_enemy.global_position = to
