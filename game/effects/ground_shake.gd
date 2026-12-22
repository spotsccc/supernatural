class_name GroundShake
extends Node
## Тряска камеры от тяжёлых шагов и ударов рядом. Каждый игрок трясёт свою камеру сам.
## Двигаем только position камеры и прибавляем разницу: поворот и сдвиги камеры занимает отдача оружия.

const DECAY: float = 4.5
const FREQUENCY: float = 21.0

var _camera: Camera3D
var _strength: float = 0.0
var _time: float = 0.0
var _offset: Vector3 = Vector3.ZERO


## strength — размах рядом с ударом, в метрах. К краю радиуса reach тряска сходит на нет.
static func at(tree: SceneTree, point: Vector3, strength: float, reach: float) -> void:
	var camera: Camera3D = tree.root.get_camera_3d()
	if camera == null:
		return
	var power: float = strength * clampf(1.0 - camera.global_position.distance_to(point) / reach, 0.0, 1.0)
	if power <= 0.0:
		return
	var shake: GroundShake = camera.get_node_or_null(^"GroundShake") as GroundShake
	if shake == null:
		shake = GroundShake.new()
		shake.name = "GroundShake"
		camera.add_child(shake)
	shake._strength = maxf(shake._strength, power)


func _enter_tree() -> void:
	_camera = get_parent() as Camera3D


func _process(delta: float) -> void:
	if _strength == 0.0:
		return
	_time += delta
	_strength *= exp(-DECAY * delta)
	var next := Vector3.ZERO
	if _strength > 0.0005:
		# Больше всего бьёт вверх-вниз, как от удара по земле.
		next = Vector3(sin(_time * FREQUENCY * 0.7) * 0.4, sin(_time * FREQUENCY * TAU * 0.4), 0.0) * _strength
	else:
		_strength = 0.0
	_camera.position += next - _offset
	_offset = next
