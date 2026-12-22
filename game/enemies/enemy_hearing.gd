class_name EnemyHearing
extends RefCounted
## Слух и сон врага. Живёт на хосте: слушает NoiseBus и меняет enemy.state.
## Спит → от шума открыл глаза и осматривается → увидел или снова услышал → сразу бежит и кричит.
## Рана и громкий шум рядом поднимают без осмотра.

const RULES: EnemyRules = preload("res://game/enemies/enemy_rules.tres")
const LOOK_INTERVAL: float = 0.1
## Высота ушей и глаз над опорой. У сидящего на шкафу она упёрлась бы в потолок, см. ear_of.
const EAR_HEIGHT: float = 1.0

var _enemy: WalkingEnemy
## Свои часы вместо часов компьютера: так правило одной секунды верно и в замедлении, и в тестах.
var _clock: float = 0.0
## Когда начался последний отдельный шум. Всё, что пришло в течение секунды после, — тот же шум.
var _noise_started: float = -INF
var _quiet_time: float = 0.0
var _waking_left: float = 0.0
var _look_time: float = 0.0  # сколько секунд назад открыл глаза
var _look_left: float = 0.0


func _init(enemy: WalkingEnemy) -> void:
	_enemy = enemy
	NoiseBus.noise_made.connect(_on_noise)


func tick(delta: float) -> void:
	_clock += delta
	_quiet_time += delta
	match _enemy.state:
		Enemy.State.ALERTED:
			_look_time += delta
			_look_left -= delta
			if _look_left <= 0.0:
				_look_left = LOOK_INTERVAL
				if _sees_anyone():
					wake()
					return
			if _quiet_time >= RULES.alerted_calm_time:
				_enemy.state = Enemy.State.SLEEPING
		Enemy.State.WAKING:
			_waking_left -= delta
			if _waking_left <= 0.0:
				_quiet_time = 0.0
				_enemy.state = Enemy.State.HUNTING
				NoiseBus.report(NoiseEvent.Kind.SCREAM, _ear())
		Enemy.State.HUNTING:
			if not _enemy.is_night_hunter and _quiet_time >= RULES.hunting_calm_time:
				_noise_started = -INF
				_enemy.state = Enemy.State.SLEEPING


## Врага ранили или рядом живая цель: тишина не считается.
func disturb() -> void:
	_quiet_time = 0.0


## Бросается, не осматриваясь.
func wake() -> void:
	disturb()
	if _enemy.state == Enemy.State.SLEEPING or _enemy.state == Enemy.State.ALERTED:
		_waking_left = RULES.waking_time
		_enemy.state = Enemy.State.WAKING


func _on_noise(noise: NoiseEvent) -> void:
	if not _enemy.is_alive() or _enemy.is_night_hunter or not _enemy.is_inside_tree():
		return
	if not noise.is_heard_at(_ear(), _enemy.get_home(), NoiseBus.TABLE):
		return
	disturb()
	if noise.wakes_instantly(_ear(), NoiseBus.TABLE):
		wake()
		return
	if _clock - _noise_started <= RULES.noise_merge_time:
		return
	_noise_started = _clock
	if _enemy.state == Enemy.State.SLEEPING:
		_look_time = 0.0
		_enemy.state = Enemy.State.ALERTED
	elif _enemy.state == Enemy.State.ALERTED:
		wake()


func _sees_anyone() -> bool:
	var eye: Vector3 = _ear()
	for node: Node in _enemy.get_tree().get_nodes_in_group(&"players"):
		var player: Node3D = node as Node3D
		if EnemyHunter.is_active(player) and EnemyGaze.sees(_enemy, eye, player, _look_time):
			return true
	return false


func _ear() -> Vector3:
	return ear_of(_enemy)


## У сидящего на шкафу под самым потолком уши ниже, чем у стоящего.
static func ear_of(enemy: WalkingEnemy) -> Vector3:
	var low: Vector3 = enemy.global_position + Vector3.UP * 0.3
	var ear: Vector3 = enemy.global_position + Vector3.UP * EAR_HEIGHT
	return low if enemy.is_wall_between(low, ear) else ear
