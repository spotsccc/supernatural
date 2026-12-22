class_name EnemyPoses
extends RefCounted
## Строит анимации из поз прямо в коде, без Blender и платных генераций.
## Подходит любому скелету Meshy: имена костей там одни и те же.
##
## Поза: где таз и как повёрнут, на сколько градусов согнуты кости, куда тянутся кисти и стопы.
## Руки и ноги сгибаются сами (обратная кинематика по двум костям). Всё в координатах скелета:
## +Y вверх, +Z вперёд, +X влево от врага. Длины в метрах для скелета с тазом на высоте 0,94 м,
## для других ростов умножаются на _scale.

const REFERENCE_HIPS: float = 0.94


class Pose:
	var hips := Vector3(0.0, 0.9, 0.0)
	## Поворот таза в градусах: x — наклон вперёд, y — поворот влево, z — завал вправо.
	var turn := Vector3.ZERO
	## Кость → градусы вокруг осей скелета, относительно родителя.
	var bends: Dictionary[StringName, Vector3] = {}
	## Куда тянутся запястья и лодыжки: [левая, правая]. INF — висит как есть.
	var hands: Array[Vector3] = [Vector3.INF, Vector3.INF]
	var feet: Array[Vector3] = [Vector3.INF, Vector3.INF]
	## Куда смотрят локти и колени.
	var elbows := Vector3(0.0, -0.3, -1.0)
	var knees := Vector3(0.0, 0.2, 1.0)
	## Стопы плоско на полу. У лежащего — нет.
	var flat_feet: bool = true
	## Ладони лежат на полу пальцами вперёд, а не торчат вниз. Для четверенек.
	var flat_hands: bool = false


var _skeleton: Skeleton3D
var _track_prefix: String
var _scale: float
var _hips: int
var _globals: Array[Transform3D] = []
var _locals: Array[Transform3D] = []


func _init(player: AnimationPlayer, skeleton: Skeleton3D) -> void:
	_skeleton = skeleton
	_track_prefix = String(player.get_node(player.root_node).get_path_to(skeleton)) + ":"
	_hips = skeleton.find_bone(&"Hips")
	_scale = skeleton.get_bone_global_rest(_hips).origin.y / REFERENCE_HIPS


## Поза в каждый момент задаётся функцией pose_at(доля от 0 до 1) -> Pose.
func bake(length: float, steps: int, is_loop: bool, pose_at: Callable) -> Animation:
	var times: Array[float] = []
	var poses: Array[Pose] = []
	for i: int in steps + 1:
		times.append(length * i / steps)
		poses.append(pose_at.call(float(i) / steps))
	return bake_keys(times, poses, is_loop)


func bake_keys(times: Array[float], poses: Array[Pose], is_loop: bool) -> Animation:
	var animation := Animation.new()
	animation.length = times.back()
	animation.loop_mode = Animation.LOOP_LINEAR if is_loop else Animation.LOOP_NONE
	var position_track: int = animation.add_track(Animation.TYPE_POSITION_3D)
	animation.track_set_path(position_track, NodePath(_track_prefix + "Hips"))
	for bone: int in _skeleton.get_bone_count():
		var track: int = animation.add_track(Animation.TYPE_ROTATION_3D)
		animation.track_set_path(track, NodePath(_track_prefix + _skeleton.get_bone_name(bone)))
	for i: int in poses.size():
		_solve(poses[i])
		animation.position_track_insert_key(position_track, times[i], _locals[_hips].origin)
		for bone: int in _skeleton.get_bone_count():
			animation.rotation_track_insert_key(bone + 1, times[i], _locals[bone].basis.get_rotation_quaternion())
	return animation


func _solve(pose: Pose) -> void:
	_globals.resize(_skeleton.get_bone_count())
	_locals.resize(_skeleton.get_bone_count())
	for bone: int in _skeleton.get_bone_count():
		var rest: Transform3D = _skeleton.get_bone_rest(bone)
		if bone == _hips:
			_locals[bone] = Transform3D(_to_basis(pose.turn) * rest.basis, pose.hips * _scale)
		else:
			_locals[bone] = Transform3D(_bend(bone, pose), rest.origin)
		_update_global(bone)
	for i: int in 2:
		var side: String = ["Left", "Right"][i]
		if pose.hands[i] != Vector3.INF:
			_reach(side + "Arm", side + "ForeArm", side + "Hand", pose.hands[i] * _scale, pose.elbows)
			_update_global(_skeleton.find_bone(side + "Hand"))
			if pose.flat_hands:
				_flatten_hand(_skeleton.find_bone(side + "Hand"), pose.turn.y)
		if pose.feet[i] != Vector3.INF:
			_reach(side + "UpLeg", side + "Leg", side + "Foot", pose.feet[i] * _scale, pose.knees)
			_update_global(_skeleton.find_bone(side + "Foot"))
			if pose.flat_feet:
				_flatten_foot(_skeleton.find_bone(side + "Foot"), pose.turn.y)


## Поворот кости вокруг осей скелета, перенесённых вместе с её родителем.
func _bend(bone: int, pose: Pose) -> Basis:
	var rest: Basis = _skeleton.get_bone_rest(bone).basis
	var bone_name := StringName(_skeleton.get_bone_name(bone))
	if not pose.bends.has(bone_name):
		return rest
	var parent: Basis = _skeleton.get_bone_global_rest(_skeleton.get_bone_parent(bone)).basis.orthonormalized()
	return parent.inverse() * _to_basis(pose.bends[bone_name]) * parent * rest


## Две кости тянутся к точке, сустав между ними смотрит в сторону pole.
func _reach(upper_name: String, lower_name: String, end_name: String, target: Vector3, pole: Vector3) -> void:
	var upper: int = _skeleton.find_bone(upper_name)
	var lower: int = _skeleton.find_bone(lower_name)
	var end: int = _skeleton.find_bone(end_name)
	var from: Vector3 = _globals[upper].origin
	var a: float = _skeleton.get_bone_rest(lower).origin.length()
	var b: float = _skeleton.get_bone_rest(end).origin.length()
	var distance: float = clampf(from.distance_to(target), absf(a - b) + 0.01, a + b - 0.005)
	var direction: Vector3 = (target - from).normalized()
	var side: Vector3 = (pole - direction * pole.dot(direction)).normalized()
	var cosine: float = clampf((a * a + distance * distance - b * b) / (2.0 * a * distance), -1.0, 1.0)
	var joint: Vector3 = from + (direction * cosine + side * sqrt(1.0 - cosine * cosine)) * a
	_aim(upper, lower, joint)
	_update_global(lower)
	_aim(lower, end, from + direction * distance)


## Повернуть кость так, чтобы её ребёнок оказался в направлении точки.
func _aim(bone: int, child: int, point: Vector3) -> void:
	var current: Vector3 = (_globals[bone].basis * _skeleton.get_bone_rest(child).origin).normalized()
	var wanted: Vector3 = (point - _globals[bone].origin).normalized()
	_set_global_basis(bone, Basis(Quaternion(current, wanted)) * _globals[bone].basis)


func _flatten_foot(foot: int, yaw: float) -> void:
	_set_global_basis(foot, Basis(Vector3.UP, deg_to_rad(yaw)) * _skeleton.get_bone_global_rest(foot).basis)


## Кость кисти у Meshy вытянута вдоль своей оси Y.
func _flatten_hand(hand: int, yaw: float) -> void:
	var fingers: Vector3 = _globals[hand].basis.y.normalized()
	var wanted: Vector3 = Vector3(0.0, -0.3, 1.0).normalized().rotated(Vector3.UP, deg_to_rad(yaw))
	_set_global_basis(hand, Basis(Quaternion(fingers, wanted)) * _globals[hand].basis)


func _set_global_basis(bone: int, basis: Basis) -> void:
	var parent: Basis = _globals[_skeleton.get_bone_parent(bone)].basis
	_locals[bone].basis = (parent.inverse() * basis).orthonormalized()
	_update_global(bone)


func _update_global(bone: int) -> void:
	var parent: int = _skeleton.get_bone_parent(bone)
	_globals[bone] = _locals[bone] if parent == -1 else _globals[parent] * _locals[bone]


static func _to_basis(degrees: Vector3) -> Basis:
	return Basis.from_euler(degrees * (PI / 180.0))
