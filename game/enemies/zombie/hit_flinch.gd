class_name HitFlinch
extends SkeletonModifier3D
## Реакция тела на попадания поверх анимации.
## Анимация ставит позу, а этот модификатор после неё докручивает кости.
## У каждой кости своя пружина: пуля даёт ей скорость, кость резко отлетает, проскакивает
## обратно и успокаивается. Поэтому зомби дёргается и качается, не прерывая шаг.

## Частота пружины, рад/с. Больше — резче рывок и быстрее возврат. Пик примерно через 1.2 / FREQUENCY с.
const FREQUENCY: float = 11.5
## Затухание: 1 — вернётся без качания, меньше — качнётся туда-обратно.
const DAMPING: float = 0.42
## При таком затухании кость доходит примерно до этой доли от «скорость / частота».
const PEAK_SHARE: float = 0.6
## Дальше этого угла кость не уйдёт, даже если стрелять очередью, радианы.
const MAX_ANGLE: float = 1.1
const MAX_STEP: float = 1.0 / 120.0

## Кость → поворот сейчас и его скорость. Вектор: направление — ось (в координатах скелета), длина — угол.
var _angles: Dictionary[int, Vector3] = {}
var _speeds: Dictionary[int, Vector3] = {}
## То же для сдвига таза: тело отшатывается и приседает.
var _offset: Vector3 = Vector3.ZERO
var _offset_speed: Vector3 = Vector3.ZERO


## Толкнуть кость. axis — глобальная ось, angle — на сколько радиан она отлетит в пике.
func kick(bone: int, axis: Vector3, angle: float) -> void:
	if bone == -1 or axis.is_zero_approx():
		return
	var local_axis: Vector3 = (get_skeleton().global_basis.orthonormalized().inverse() * axis).normalized()
	_speeds[bone] = _speeds.get(bone, Vector3.ZERO) + local_axis * angle * FREQUENCY / PEAK_SHARE
	if not _angles.has(bone):
		_angles[bone] = Vector3.ZERO


## Сдвинуть таз. offset — глобальный, на сколько метров он уйдёт в пике.
func push(offset: Vector3) -> void:
	var local: Vector3 = get_skeleton().global_basis.orthonormalized().inverse() * offset
	_offset_speed += local * FREQUENCY / PEAK_SHARE


func _process_modification_with_delta(delta: float) -> void:
	var skeleton: Skeleton3D = get_skeleton()
	if skeleton == null or (_angles.is_empty() and _offset_speed.is_zero_approx() and _offset.is_zero_approx()):
		return
	_simulate(delta)

	var hips: int = skeleton.find_bone(&"Hips")
	skeleton.set_bone_pose_position(hips, skeleton.get_bone_pose_position(hips) + _offset)

	# Родители раньше детей: у кости-родителя номер всегда меньше.
	var bones: Array = _angles.keys()
	bones.sort()
	for bone: int in bones:
		var turn: Vector3 = _angles[bone]
		if turn.length() < 0.0005:
			continue
		# Ось из пространства скелета переводим в пространство родителя кости.
		var parent: int = skeleton.get_bone_parent(bone)
		var parent_basis := Basis.IDENTITY
		if parent != -1:
			parent_basis = skeleton.get_bone_global_pose(parent).basis.orthonormalized()
		var local_axis: Vector3 = (parent_basis.inverse() * turn).normalized()
		skeleton.set_bone_pose_rotation(bone,
			Quaternion(local_axis, turn.length()) * skeleton.get_bone_pose_rotation(bone))


## Пружины считаем мелкими шагами, чтобы при низком FPS они не разлетались.
func _simulate(delta: float) -> void:
	var steps: int = maxi(1, ceili(minf(delta, 0.1) / MAX_STEP))
	var step: float = minf(delta, 0.1) / steps
	for i in steps:
		for bone: int in _angles:
			_speeds[bone] += _spring(_angles[bone], _speeds[bone]) * step
			_angles[bone] = (_angles[bone] + _speeds[bone] * step).limit_length(MAX_ANGLE)
		_offset_speed += _spring(_offset, _offset_speed) * step
		_offset = (_offset + _offset_speed * step).limit_length(0.25)
	for bone: int in _angles.keys():
		if _angles[bone].length() < 0.001 and _speeds[bone].length() < 0.01:
			_angles.erase(bone)
			_speeds.erase(bone)


func _spring(value: Vector3, speed: Vector3) -> Vector3:
	return -FREQUENCY * FREQUENCY * value - 2.0 * DAMPING * FREQUENCY * speed
