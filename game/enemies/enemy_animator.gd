class_name EnemyAnimator
extends RefCounted
## Выбирает анимацию по состоянию врага. Работает одинаково у хоста и у клиентов:
## скорость ходьбы берёт из того, как враг на самом деле сдвинулся за кадр.
##
## Движения ищет в модели по именам sleep, alert, wake, scream, idle, move, attack, snuff,
## death_a (кубарем вперёд) и death_b (отброшен на спину).
## Чего в модели нет, строит из поз EnemyPoses. Придёт модель со своими анимациями — код не меняем.

const RULES: EnemyRules = preload("res://game/enemies/enemy_rules.tres")
const BLEND: float = 0.2
const LOOPED: Array[StringName] = [&"sleep", &"alert", &"idle", &"move", &"snuff"]
## Библиотека построенных движений внутри AnimationPlayer.
const BUILT: StringName = &"built"

## С какой скоростью идёт анимация move без ускорения, м/с.
var move_speed: float = 2.5
## На какой секунде wake начинается крик, если он снят вместе с подъёмом. 0 — крик отдельно, в scream.
## Подъём растягиваем так, чтобы рот открылся ровно тогда, когда крик услышит дом.
var scream_at: float = 0.0
## Кричит, стоя на месте. Зомби так не делает: поднялся и сразу побежал.
var is_scream_in_place: bool = true
## Враг стоит у алтаря: вместо покоя гасит свечу.
var is_snuffing: bool = false
## Анимацию включает сам владелец (режим съёмки у зомби).
var is_manual: bool = false
## Одинаковые для всех врагов одного вида, поэтому строим один раз.
static var _libraries: Dictionary[StringName, AnimationLibrary] = {}

var _player: AnimationPlayer
var _names: Dictionary[StringName, StringName] = {}
var _state: Enemy.State = Enemy.State.HUNTING
var _busy_left: float = 0.0  # пока идёт крик, подъём или удар, ходьбу не включаем
var _last_position: Vector3 = Vector3.INF
var _speed: float = 0.0


func _init(player: AnimationPlayer, _skeleton: Skeleton3D) -> void:
	_player = player
	# Анимация обновляет кости в physics-кадре, как и физика. Иначе хитбоксы на костях
	# отстают от модели на кадр и пуля «проходит» сквозь руку.
	_player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_PHYSICS
	for role: StringName in LOOPED:
		if _player.has_animation(role):
			_player.get_animation(role).loop_mode = Animation.LOOP_LINEAR


## Задать, какая анимация модели играет роль move, attack и так далее.
func use(role: StringName, animation: StringName) -> void:
	_names[role] = animation


## Построить недостающее. key — вид врага, build возвращает словарь «роль → Animation».
func add_built(key: StringName, build: Callable) -> void:
	if not _libraries.has(key):
		var library := AnimationLibrary.new()
		var animations: Dictionary = build.call()
		for role: StringName in animations:
			library.add_animation(role, animations[role])
		_libraries[key] = library
	_player.add_animation_library(BUILT, _libraries[key])


func show_state(previous: Enemy.State, state: Enemy.State) -> void:
	_state = state
	_busy_left = 0.0
	match state:
		Enemy.State.SLEEPING:
			_play_from_random(&"sleep", 0.0 if previous == state else 0.8)
		Enemy.State.ALERTED:
			_play(&"alert", 0.4)
		Enemy.State.WAKING:
			_play(&"wake", 0.2, scream_at / RULES.waking_time if scream_at > 0.0 else 1.0)
		Enemy.State.HUNTING:
			if previous == Enemy.State.WAKING and not is_scream_in_place:
				_play(&"move", 0.3)
			elif previous == Enemy.State.WAKING and scream_at > 0.0:
				_play_once(&"wake", 1.0)
				_player.seek(scream_at)
				_busy_left -= scream_at
			elif previous == Enemy.State.WAKING:
				_play_once(&"scream", 1.0)
			elif previous == Enemy.State.SLEEPING or previous == Enemy.State.ALERTED:
				_play_once(&"wake", 1.6)  # ночь: встаёт быстрее и без крика
				if scream_at > 0.0:
					_busy_left = scream_at / 1.6
			else:
				_play_from_random(&"idle", 0.0)


## Сколько ещё враг занят криком или подъёмом. Хост всё это время не двигает его.
func get_busy_time() -> float:
	return _busy_left


func play_attack() -> void:
	_play_once(&"attack", 1.0)
	_player.seek(0.0)  # второй удар подряд начинаем сначала, а не досматриваем первый


## Есть ли в самой модели такое движение.
func has_own(role: StringName) -> bool:
	return _player.has_animation(_names.get(role, role))


func play_death(role: StringName) -> void:
	_player.speed_scale = 1.0
	_player.play(_names.get(role, role), 0.08)


func get_speed() -> float:
	return _speed


func set_speed(speed: float) -> void:
	_player.speed_scale = speed


func stop() -> void:
	_player.pause()


func tick(delta: float, position: Vector3) -> void:
	if _last_position != Vector3.INF and delta > 0.0:
		var moved: Vector3 = position - _last_position
		_speed = lerpf(_speed, Vector2(moved.x, moved.z).length() / delta, minf(delta * 10.0, 1.0))
	_last_position = position
	_busy_left = maxf(_busy_left - delta, 0.0)
	if is_manual or _state != Enemy.State.HUNTING or _busy_left > 0.0:
		return
	if _speed > 0.3:
		_play(&"move", BLEND, clampf(_speed / move_speed, 0.4, 1.6))
	else:
		_play(&"snuff" if is_snuffing and has_own(&"snuff") else &"idle", BLEND)


func _resolve(role: StringName) -> StringName:
	var own: StringName = _names.get(role, role)
	return own if _player.has_animation(own) else StringName("%s/%s" % [BUILT, role])


func _play(role: StringName, blend: float, speed: float = 1.0) -> void:
	_player.play(_resolve(role), blend, speed)


func _play_once(role: StringName, speed: float) -> void:
	_play(role, 0.12, speed)
	_busy_left = _player.current_animation_length / speed


## Чтобы толпа не двигалась в ногу, начинаем с разного места.
func _play_from_random(role: StringName, blend: float) -> void:
	_play(role, blend)
	_player.seek(randf() * _player.current_animation_length, true)
