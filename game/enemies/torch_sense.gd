class_name TorchSense
extends RefCounted
## Свет факела будит спящего: пока факел рядом, враг шевелится, через torch_time секунд просыпается.
## Отошёл или погасил раньше — враг так же постепенно успокаивается и спит дальше.
## Считается у каждого игрока, чтобы все видели, как враг шевелится. Будит только хост.

const RULES: EnemyRules = preload("res://game/enemies/enemy_rules.tres")
const CHECK_TIME: float = 0.1

var _enemy: WalkingEnemy
var _time: float = 0.0
var _check_left: float = randf() * CHECK_TIME
var _torch: HandTorch


func _init(enemy: WalkingEnemy) -> void:
	_enemy = enemy


## Насколько близок к пробуждению, от 0 до 1.
func get_share() -> float:
	return _time / RULES.torch_time


func tick(delta: float) -> void:
	if _enemy.state != Enemy.State.SLEEPING and _enemy.state != Enemy.State.ALERTED:
		_time = 0.0
		return
	_check_left -= delta
	if _check_left <= 0.0:
		_check_left = CHECK_TIME
		_torch = _find_torch()
	if not is_instance_valid(_torch) or not _torch.is_lit:
		_time = maxf(_time - delta, 0.0)
		return
	_torch.warn()
	_time = minf(_time + delta, RULES.torch_time)


## Факел, который светит на врага: ближе torch_distance и не из-за стены.
func _find_torch() -> HandTorch:
	var eye := Vector3.INF
	for node: Node in _enemy.get_tree().get_nodes_in_group(HandTorch.GROUP):
		var torch: HandTorch = node as HandTorch
		if not torch.is_lit:
			continue
		# Точка глаз стоит луча, поэтому сначала грубо.
		if torch.get_chest().distance_to(_enemy.global_position) > RULES.torch_distance + 2.0:
			continue
		if not eye.is_finite():
			eye = EnemyHearing.ear_of(_enemy)
		if lights(_enemy, eye, torch.get_chest(), RULES.torch_distance):
			return torch
	return null


static func lights(enemy: WalkingEnemy, eye: Vector3, chest: Vector3, distance: float) -> bool:
	return eye.distance_to(chest) <= distance and not enemy.is_wall_between(eye, chest)
