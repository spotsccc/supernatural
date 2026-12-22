class_name Door
extends Interactable
## Дверь дома. Открывается взглядом, медленно — почти бесшумно. Проснувшийся враг открывает её сам.
## Корень стоит на петле, полотно уходит вдоль +X.

const OPEN_ANGLE: float = deg_to_rad(105.0)
const SWING_TIME: float = 0.45
## Как близко должен подойти бодрствующий враг, чтобы толкнуть дверь, в метрах.
const PUSH_DISTANCE: float = 1.3
const PUSH_CHECK_TIME: float = 0.25
const OPEN_SOUNDS: Array[AudioStream] = [
	preload("res://game/world/sounds/door_open_1.wav"), preload("res://game/world/sounds/door_open_2.wav"),
	preload("res://game/world/sounds/door_open_3.wav"),
]
const CLOSE_SOUNDS: Array[AudioStream] = [
	preload("res://game/world/sounds/door_close_1.wav"), preload("res://game/world/sounds/door_close_2.wav"),
	preload("res://game/world/sounds/door_close_3.wav"),
]

@export var is_open: bool = false
## Ширина полотна: по ней считается середина проёма.
@export var width: float = 1.2

## Выломана: лежит на полу и больше не закрывается. Ставит интерьер по зерну, одинаково у всех.
var is_broken: bool = false

var _swing: float = 1.0
var _check_left: float = 0.0
var _tween: Tween
var _sound := AudioStreamPlayer3D.new()

@onready var _leaf: Node3D = $Leaf


func _ready() -> void:
	_leaf.rotation.y = OPEN_ANGLE * _swing if is_open else 0.0
	_sound.position = Vector3(width * 0.5, 1.1, 0.0)
	_sound.unit_size = 4.0
	_sound.max_distance = 25.0
	add_child(_sound)
	set_physics_process(multiplayer.is_server())


func _physics_process(delta: float) -> void:
	_check_left -= delta
	if _check_left > 0.0 or is_open or is_broken:
		return
	_check_left = PUSH_CHECK_TIME
	for enemy: Enemy in get_tree().get_nodes_in_group(Enemy.GROUP).filter(func(node: Node) -> bool: return node is Enemy):
		if enemy.state == Enemy.State.HUNTING and enemy.global_position.distance_to(get_center()) < PUSH_DISTANCE:
			_set_open.rpc(true, _side_of(enemy.global_position))
			return


## Точка на полу посередине проёма.
func get_center() -> Vector3:
	return to_global(Vector3(width * 0.5, 0.0, 0.0))


## Вернуть дверь в исходный вид перед новой расстановкой.
func reset(open: bool, broken: bool) -> void:
	if _tween != null:
		_tween.kill()
	is_open = open or broken
	is_broken = broken
	_swing = 1.0
	_leaf.transform = Transform3D(Basis(Vector3.UP, OPEN_ANGLE if open else 0.0), Vector3.ZERO)
	if broken:
		# Полотно лежит за порогом, внутри дома: его выбили снаружи.
		_leaf.transform = Transform3D(Basis(Vector3.UP, 0.35) * Basis(Vector3.RIGHT, -PI * 0.5 + 0.03), Vector3(0.1, 0.09, -0.5))
	for shape: Node in _leaf.find_children("*", "CollisionShape3D", true, false):
		(shape as CollisionShape3D).disabled = broken


func _get_prompt(_player: Node3D) -> String:
	if is_broken:
		return ""
	return "Закрыть дверь" if is_open else "Открыть дверь"


func _interact(player: Node3D) -> void:
	_set_open.rpc(not is_open, _side_of(player.global_position))


## Полотно уходит от того, кто открывает: иначе оно бьёт его самого.
func _side_of(point: Vector3) -> float:
	return 1.0 if to_local(point).z > 0.0 else -1.0


@rpc("authority", "call_local", "reliable")
func _set_open(open: bool, side: float) -> void:
	is_open = open
	if open:
		_swing = side
	if _tween != null:
		_tween.kill()
	_tween = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_tween.tween_property(_leaf, ^"rotation:y", OPEN_ANGLE * _swing if open else 0.0, SWING_TIME)
	if open:
		_play(OPEN_SOUNDS)
	else:
		_tween.tween_callback(_play.bind(CLOSE_SOUNDS))  # хлопает, когда полотно дошло до косяка


func _play(sounds: Array[AudioStream]) -> void:
	_sound.stream = sounds.pick_random()
	_sound.pitch_scale = randf_range(0.94, 1.06)
	_sound.play()
