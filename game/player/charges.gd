class_name Charges
extends RefCounted
## Сколько раз подряд можно сделать приём: толчок или рывок. Возвращаются по одному, пока отдыхаешь.
## Выносливость приёмы не тратят: они занимают игрока, пока та копится на удар.

var left: int
var maximum: int
var _recovery: float
var _rest: float = 0.0


func _init(count: int, recovery: float) -> void:
	maximum = count
	left = count
	_recovery = recovery


func tick(delta: float) -> void:
	if left >= maximum:
		return
	_rest += delta
	if _rest >= _recovery:
		_rest = 0.0
		left += 1


func take() -> bool:
	if left <= 0:
		return false
	left -= 1
	_rest = 0.0
	return true
