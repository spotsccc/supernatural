class_name StubEnemy
extends Enemy
## Заглушка врага: капсула, которая идёт по прямой к заданной точке и останавливается рядом.
## Нужна, пока настоящих врагов нет в общей ветке. Пути к настоящим сценам пишут в night_stats.tres.

const STOP_DISTANCE: float = 1.5

var _goal: Vector3
var _has_goal: bool = false


func _physics_process(delta: float) -> void:
	if not multiplayer.is_server() or not _has_goal or not is_alive():
		return
	var offset: Vector3 = _goal - global_position
	offset.y = 0.0
	if offset.length() > STOP_DISTANCE:
		global_position += offset.normalized() * stats.move_speed * delta


func _on_night_started(target: Vector3) -> void:
	_goal = target
	_has_goal = true


func _on_killed(_info: DamageInfo) -> void:
	queue_free()
