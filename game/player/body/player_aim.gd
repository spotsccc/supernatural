class_name PlayerAim
extends SkeletonModifier3D
## Поверх анимации: ноги смотрят туда, куда идём, корпус и голова за взглядом, кисти лежат на оружии.
## Работает на любом скелете с именами костей Meshy. Что показывать, решает PlayerBody.
## Все углы в радианах, оси модели: лицо в +Z, левая рука в +X.

const TORSO: Array[StringName] = [&"Spine02", &"Spine01", &"Spine"]
## Кисть лежит чуть позади рукояти: начало кости в запястье, а держит ладонь.
const WRIST_OFFSET: Vector3 = Vector3(0.0, -0.025, 0.085)
## Куда смотрит локоть: вниз, наружу и немного назад.
const ELBOW_HINT: Vector3 = Vector3(0.55, -1.0, -0.25)
const MAX_STRETCH: float = 0.995

var pitch: float = 0.0
## Доля наклона, которую берёт корпус.
var torso_share: float = 0.45
## Разворот корпуса боком к цели, левым плечом вперёд.
var torso_turn: float = 0.0
## Разворот ног относительно взгляда, когда игрок идёт боком.
var leg_turn: float = 0.0
## Узлы, на которых лежат кисти, или null. Ось -Z вдоль пальцев, +Y к большому пальцу.
var right_grip: Node3D
var left_grip: Node3D
var right_weight: float = 0.0
var left_weight: float = 0.0

var _bones: Dictionary[StringName, int] = {}


func _process_modification_with_delta(_delta: float) -> void:
	var skeleton: Skeleton3D = get_skeleton()
	if skeleton == null:
		return
	if not is_zero_approx(leg_turn):
		_turn(skeleton, &"Hips", Vector3.UP, leg_turn)
	var turn: float = (torso_turn - leg_turn) / TORSO.size()
	var lean: float = -pitch * torso_share / TORSO.size()  # лицо в +Z, поэтому вверх — это минус вокруг X
	for bone: StringName in TORSO:
		_turn(skeleton, bone, Vector3.UP, turn)
		_turn(skeleton, bone, Vector3.RIGHT, lean)
	_turn(skeleton, &"Head", Vector3.UP, -torso_turn)
	_turn(skeleton, &"Head", Vector3.RIGHT, -pitch * (1.0 - torso_share))
	_reach(skeleton, "Right", right_grip, right_weight, -1.0)
	_reach(skeleton, "Left", left_grip, left_weight, 1.0)


## Повернуть кость вокруг оси модели, а не самой кости.
func _turn(skeleton: Skeleton3D, bone_name: StringName, axis: Vector3, angle: float) -> void:
	var bone: int = _find(skeleton, bone_name)
	_set_basis(skeleton, bone, Basis(axis, angle) * skeleton.get_bone_global_pose(bone).basis)


## Дотянуться кистью до рукояти: две кости и локоть (теорема косинусов).
func _reach(skeleton: Skeleton3D, side: String, grip: Node3D, weight: float, outward: float) -> void:
	if weight <= 0.0 or not is_instance_valid(grip) or not grip.is_inside_tree():
		return
	var upper: int = _find(skeleton, StringName(side + "Arm"))
	var lower: int = _find(skeleton, StringName(side + "ForeArm"))
	var hand: int = _find(skeleton, StringName(side + "Hand"))
	var shoulder: Vector3 = skeleton.get_bone_global_pose(upper).origin
	var elbow: Vector3 = skeleton.get_bone_global_pose(lower).origin
	var wrist: Transform3D = skeleton.get_bone_global_pose(hand)

	var target: Transform3D = skeleton.global_transform.affine_inverse() * grip.global_transform
	var goal: Vector3 = wrist.origin.lerp(target * WRIST_OFFSET, weight)
	var upper_length: float = shoulder.distance_to(elbow)
	var lower_length: float = elbow.distance_to(wrist.origin)
	var direction: Vector3 = shoulder.direction_to(goal)
	var distance: float = clampf(shoulder.distance_to(goal),
		absf(upper_length - lower_length) + 0.01, (upper_length + lower_length) * MAX_STRETCH)
	goal = shoulder + direction * distance

	var hint := Vector3(ELBOW_HINT.x * outward, ELBOW_HINT.y, ELBOW_HINT.z)
	var old_hint: Vector3 = elbow - shoulder.lerp(wrist.origin, 0.5)
	hint = old_hint.normalized().lerp(hint.normalized(), weight)
	hint = (hint - direction * hint.dot(direction)).normalized()
	var along: float = (upper_length ** 2 - lower_length ** 2 + distance ** 2) / (2.0 * distance)
	var aside: float = sqrt(maxf(upper_length ** 2 - along ** 2, 0.0))
	var new_elbow: Vector3 = shoulder + direction * along + hint * aside

	_point(skeleton, upper, elbow - shoulder, new_elbow - shoulder)
	var moved: Vector3 = skeleton.get_bone_global_pose(hand).origin - new_elbow
	_point(skeleton, lower, moved, goal - new_elbow)

	# Кость кисти: Y вдоль пальцев, Z к большому пальцу. X достраиваем сами: у левой руки оружия
	# узел отражён, и его собственный X смотрит не туда.
	var fingers: Vector3 = -target.basis.z.normalized()
	var thumb: Vector3 = (target.basis.y - fingers * target.basis.y.dot(fingers)).normalized()
	var held := Basis(fingers.cross(thumb), fingers, thumb)
	var free: Basis = skeleton.get_bone_global_pose(hand).basis.orthonormalized()
	_set_basis(skeleton, hand, free.slerp(held, weight))


func _point(skeleton: Skeleton3D, bone: int, from: Vector3, to: Vector3) -> void:
	var turn := Basis(Quaternion(from.normalized(), to.normalized()))
	_set_basis(skeleton, bone, turn * skeleton.get_bone_global_pose(bone).basis)


## Только поворот: положение и размер кости остаются от анимации.
func _set_basis(skeleton: Skeleton3D, bone: int, basis_in_model: Basis) -> void:
	var parent: int = skeleton.get_bone_parent(bone)
	var parent_basis: Basis = Basis.IDENTITY if parent == -1 else skeleton.get_bone_global_pose(parent).basis
	skeleton.set_bone_pose_rotation(bone, (parent_basis.inverse() * basis_in_model).get_rotation_quaternion())


func _find(skeleton: Skeleton3D, bone_name: StringName) -> int:
	if not _bones.has(bone_name):
		_bones[bone_name] = skeleton.find_bone(bone_name)
	return _bones[bone_name]
