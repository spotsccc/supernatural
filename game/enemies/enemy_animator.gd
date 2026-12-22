class_name EnemyAnimator
extends RefCounted
## Выбирает анимацию по состоянию врага. Работает одинаково у хоста и у клиентов:
## скорость ходьбы берёт из того, как враг на самом деле сдвинулся за кадр.
##
## Движения ищет в модели по именам sleep, alert, wake, scream, idle, move, attack.
## Чего в модели нет, строит из поз EnemyPoses. Придёт модель со своими анимациями — код не меняем.

const BLEND: float = 0.2
## Библиотека построенных движений внутри AnimationPlayer.
const BUILT: StringName = &"built"

## С какой скоростью идёт анимация move без ускорения, м/с.
var move_speed: float = 2.5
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
			_play(&"wake", 0.2)
		Enemy.State.HUNTING:
			if previous == Enemy.State.WAKING:
				_play_once(&"scream", 1.0)
			elif previous == Enemy.State.SLEEPING or previous == Enemy.State.ALERTED:
				_play_once(&"wake", 1.6)  # ночь: встаёт быстрее и без крика
			else:
				_play_from_random(&"idle", 0.0)


## Сколько ещё враг занят криком или подъёмом. Хост всё это время не двигает его.
func get_busy_time() -> float:
	return _busy_left


func play_attack() -> void:
	_play_once(&"attack", 1.0)
	_player.seek(0.0)  # второй удар подряд начинаем сначала, а не досматриваем первый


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
		_play(&"idle", BLEND)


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
