class_name Dodger
extends Node
## Рывок вбок: короткий быстрый шаг, чтобы уйти с пути удара. Работает у хозяина игрока, как и вся ходьба.
## Выносливость не тратит, но больше двух подряд не выйдет.

var charges: Charges
var _time_left: float = 0.0
var _direction: Vector3 = Vector3.ZERO

@onready var _player: Player = get_parent() as Player


func _ready() -> void:
	charges = Charges.new(_player.stats.dodge_charges, _player.stats.dodge_recovery)


func _physics_process(delta: float) -> void:
	charges.tick(delta)


## side: -1 влево, 1 вправо. false — игрок занят, в воздухе или устал.
func start(side: float) -> bool:
	if is_dodging() or not _player.can_act() or _player.is_crouching or not _player.is_on_floor():
		return false
	if not charges.take():
		return false
	_time_left = _player.stats.dodge_time
	_direction = (_player.global_basis.x * signf(side)).normalized()
	return true


func is_dodging() -> bool:
	return _time_left > 0.0


## Скорость на этот шаг физики. Последний шаг отдаёт обычную ходьбу, чтобы игрока не несло дальше.
func advance(delta: float) -> Vector3:
	var stats: PlayerStats = _player.stats
	_time_left -= delta
	if _time_left <= 0.0 or not _player.can_act():
		_time_left = 0.0
		return _direction * stats.walk_speed
	return _direction * stats.dodge_distance / stats.dodge_time
