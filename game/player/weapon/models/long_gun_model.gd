extends WeaponModel
## Дробовик и винтовка: после выстрела передёргивают рычаг или затвор, это и есть их пауза.
## Движение рычага и затвора записано в самой модели, здесь наклоны оружия и руки.

@export_group("Затвор")
## Анимация модели: rack у дробовика, bolt у винтовки.
@export var action_animation: StringName
## Через сколько после выстрела берёмся за затвор и сколько это длится, в секундах.
@export var action_delay: float = 0.25
@export var action_time: float = 0.5
## Как наклоняется всё оружие, пока затвор открыт. Наклон в градусах.
@export var action_pose: Vector3 = Vector3.ZERO
@export var action_tilt: Vector3 = Vector3.ZERO
## Куда правая рука тянется к затвору. Ноль — рука и так на рычаге.
@export var action_hand_reach: Vector3 = Vector3.ZERO

@export_group("Перезарядка")
@export var reload_pose: Vector3 = Vector3.ZERO
@export var reload_tilt: Vector3 = Vector3.ZERO
## Куда левая рука уходит за патроном и куда его вставляет.
@export var pocket_reach: Vector3 = Vector3(-0.05, -0.3, 0.18)
@export var load_reach: Vector3 = Vector3(0.0, -0.03, 0.16)

var _left_tween: Tween
var _right_tween: Tween

@onready var _animation: AnimationPlayer = $Gun.find_child("AnimationPlayer", true, false)
@onready var _right_hand: Node3D = $Hand
@onready var _right_rest: Vector3 = _right_hand.position
@onready var _left_hand: Node3D = $LeftHand
@onready var _left_rest: Vector3 = _left_hand.position


func play_shot(_interval: float) -> void:
	_reset_parts()
	_animation.play(&"fire")
	_start_tween()
	_tween.tween_interval(action_delay)
	_tween.tween_callback(_work_action.bind(action_time))
	_pose(action_pose, action_tilt, action_time * 0.4)
	_tween.tween_interval(action_time * 0.15)
	_pose(Vector3.ZERO, Vector3.ZERO, action_time * 0.7, Tween.TRANS_BACK, Tween.EASE_OUT)


func play_dry_click() -> void:
	_animation.play(&"fire")


func play_reload(time: float, is_one_by_one: bool) -> void:
	_reset_parts()
	_start_tween()
	_pose(reload_pose, reload_tilt, minf(time * 0.3, 0.3), Tween.TRANS_BACK, Tween.EASE_OUT)
	if is_one_by_one:
		_loop_left_hand(time)
		return
	# Открываем затвор, вставляем обойму, закрываем.
	_work_action(time * 0.4)
	_tween.tween_callback(_animation.pause)
	_tween.tween_callback(_loop_left_hand.bind(time * 0.5))
	_tween.tween_interval(time * 0.48)
	_tween.tween_callback(_return_left_hand)
	_tween.tween_callback(_work_action.bind(time * 0.4, true))
	_pose(action_pose, action_tilt, time * 0.1)
	_pose(Vector3.ZERO, Vector3.ZERO, time * 0.16, Tween.TRANS_BACK, Tween.EASE_OUT)


## Перезарядка кончилась или её прервали выстрелом.
func stop_reload() -> void:
	super()
	_return_left_hand()
	if _animation.assigned_animation == action_animation and _animation.current_animation_position > 0.0:
		_animation.play(action_animation)
	elif action_hand_reach.is_zero_approx():
		_work_action(action_time)  # дослать патрон рычагом


func _reset_parts() -> void:
	for tween: Tween in [_left_tween, _right_tween]:
		if tween != null:
			tween.kill()
	_right_hand.position = _right_rest
	_left_hand.position = _left_rest


## Весь ход затвора за time секунд. is_second_half — продолжить с открытого.
func _work_action(time: float, is_second_half: bool = false) -> void:
	var length: float = _animation.get_animation(action_animation).length
	_animation.play(action_animation, -1.0, length / time)
	_animation.seek(length * 0.5 if is_second_half else 0.0, true)
	if action_hand_reach.is_zero_approx():
		return
	if _right_tween != null:
		_right_tween.kill()
	_right_tween = create_tween()
	_right_tween.tween_property(_right_hand, ^"position", _right_rest + action_hand_reach, time * 0.18) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_right_tween.tween_interval(time * 0.5)
	_right_tween.tween_property(_right_hand, ^"position", _right_rest, time * 0.25) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)


## Рука раз за разом ходит за патроном, а оружие вздрагивает, когда он входит.
func _loop_left_hand(time: float) -> void:
	if _left_tween != null:
		_left_tween.kill()
	_left_tween = create_tween().set_loops()
	_left_tween.tween_property(_left_hand, ^"position", _left_rest + pocket_reach, time * 0.4) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_left_tween.tween_property(_left_hand, ^"position", _left_rest + load_reach, time * 0.45) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_left_tween.tween_property($Gun, ^"position:y", 0.012, time * 0.05)
	_left_tween.tween_property($Gun, ^"position:y", 0.0, time * 0.1)


func _return_left_hand() -> void:
	if _left_tween != null:
		_left_tween.kill()
	$Gun.position.y = 0.0
	_left_tween = create_tween()
	_left_tween.tween_property(_left_hand, ^"position", _left_rest, 0.16)
