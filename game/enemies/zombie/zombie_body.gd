class_name ZombieBody
extends Node
## «Тело» зомби: тряпичная кукла (ragdoll) после смерти и вздрагивание от попаданий.
##
## Ragdoll: каждая важная кость получает физическое тело-капсулу (PhysicalBone3D),
## соединённое с соседями суставом с ограничениями. Пока зомби жив, тел нет вообще,
## они создаются только в момент смерти: живые зомби не тратят физику.
## Вздрагивание: HitFlinch докручивает кости поверх анимации, как на пружинах.

## Слой физики для костей трупа. Кости сталкиваются только с миром (маска 1),
## но не друг с другом и не ловят лучи выстрелов (те ищут только слой 1).
const RAGDOLL_LAYER: int = 1 << 4

## Кость → (кость, до которой тянется капсула; радиус капсулы в метрах; тип сустава).
## Плечи (Shoulder) пропущены: рука крепится сразу к груди.
const BONES: Dictionary = {
	# Позвоночник в этом скелете идёт снизу вверх: Hips → Spine02 → Spine01 → Spine → neck.
	&"Hips": [&"Spine02", 0.13, &"spine"],
	&"Spine02": [&"Spine01", 0.11, &"spine"],
	&"Spine01": [&"Spine", 0.12, &"spine"],
	&"Spine": [&"neck", 0.1, &"spine"],  # верх груди: тоньше, чтобы не торчать над плечами
	&"neck": [&"Head", 0.05, &"spine"],
	&"Head": [&"head_end", 0.085, &"neck"],
	&"LeftArm": [&"LeftForeArm", 0.045, &"shoulder"],
	&"LeftForeArm": [&"LeftHand", 0.04, &"elbow"],
	&"LeftHand": [&"", 0.04, &"wrist"],
	&"RightArm": [&"RightForeArm", 0.045, &"shoulder"],
	&"RightForeArm": [&"RightHand", 0.04, &"elbow"],
	&"RightHand": [&"", 0.04, &"wrist"],
	&"LeftUpLeg": [&"LeftLeg", 0.07, &"hip"],
	&"LeftLeg": [&"LeftFoot", 0.055, &"knee"],
	&"LeftFoot": [&"LeftToeBase", 0.045, &"wrist"],
	&"RightUpLeg": [&"RightLeg", 0.07, &"hip"],
	&"RightLeg": [&"RightFoot", 0.055, &"knee"],
	&"RightFoot": [&"RightToeBase", 0.045, &"wrist"],
}
## Тип сустава → (насколько может отклониться, градусы; насколько может провернуться, градусы).
const JOINTS: Dictionary = {
	&"spine": [10.0, 5.0],
	&"neck": [25.0, 15.0],
	&"shoulder": [55.0, 20.0],
	&"elbow": [40.0, 3.0],
	&"wrist": [20.0, 5.0],
	&"hip": [40.0, 8.0],
	&"knee": [40.0, 3.0],
}
## Масса части тела, кг. Всё, чего нет в списке, весит 2 кг.
const MASS: Dictionary = {&"Hips": 10.0, &"Spine02": 7.0, &"Spine01": 7.0, &"Spine": 7.0,
	&"Head": 4.0, &"LeftUpLeg": 6.0, &"RightUpLeg": 6.0, &"LeftLeg": 4.0, &"RightLeg": 4.0}

## Сила удара пули в саму кость при смерти, Н·с.
@export var death_impulse: float = 14.0
## С какой скоростью тело отбрасывает при смерти, м/с, и какая доля уходит вверх.
## Оружие с сильным толчком (дробовик) добавляет к death_speed: см. get_death_speed.
@export var death_speed: float = 5.0
@export var death_lift: float = 0.25
## Общая сила вздрагивания: 1 — как задумано, 2 — вдвое сильнее.
@export var flinch_scale: float = 1.0

## Толчок до этой скорости, м/с, считается обычным (револьвер, кулак, топор) и труп не разгоняет.
const PLAIN_KNOCK: float = 1.5
## На сколько м/с труп летит быстрее за каждый лишний м/с толчка.
const KNOCK_TO_SPEED: float = 1.4

var _skeleton: Skeleton3D
var _flinch: HitFlinch
var _simulator: PhysicalBoneSimulator3D
var _head_hider: BoneHider
var _hitboxes: Array[Hitbox] = []


## enemy — тот, кому хитбоксы передают урон (сам зомби).
func setup(skeleton: Skeleton3D, enemy: Node) -> void:
	_skeleton = skeleton
	_flinch = HitFlinch.new()
	_skeleton.add_child(_flinch)
	_build_hitboxes(enemy)


## Включает или выключает все хитбоксы (у трупа выключены: пули пролетают насквозь).
func set_hitboxes_enabled(enabled: bool) -> void:
	for hitbox in _hitboxes:
		for shape: CollisionShape3D in hitbox.find_children("*", "CollisionShape3D", false):
			shape.set_deferred(&"disabled", not enabled)


## Хитбоксы лежат в сцене зомби (Model/Armature/Skeleton3D/Hitbox_*/Box): каждый висит
## на своей кости через BoneAttachment3D. Здесь только сообщаем им, кому передавать урон.
func _build_hitboxes(enemy: Node) -> void:
	# find_children ищет по встроенным типам, поэтому ищем StaticBody3D и проверяем скрипт.
	for node: Node in _skeleton.find_children("*", "StaticBody3D", true, false):
		if node is Hitbox:
			(node as Hitbox).owner_enemy = enemy
			_hitboxes.append(node as Hitbox)


## Хитбокс, в который попала точка: от него зависит реакция, и к нему крепим рану.
## Меряем до поверхности формы, а не до центра: иначе попадание в бедро считалось бы животом.
func nearest_hitbox(point: Vector3) -> Hitbox:
	var best: Hitbox = null
	var best_distance: float = INF
	for hitbox in _hitboxes:
		var distance: float = _distance_to_hitbox(hitbox, point)
		if distance < best_distance:
			best_distance = distance
			best = hitbox
	return best


func _distance_to_hitbox(hitbox: Hitbox, point: Vector3) -> float:
	var best: float = INF
	for node: Node in hitbox.find_children("*", "CollisionShape3D", false):
		var shape: CollisionShape3D = node as CollisionShape3D
		var local: Vector3 = shape.to_local(point)
		if shape.shape is BoxShape3D:
			var outside: Vector3 = local.abs() - (shape.shape as BoxShape3D).size * 0.5
			best = minf(best, outside.max(Vector3.ZERO).length() + minf(outside[outside.max_axis_index()], 0.0))
		elif shape.shape is CapsuleShape3D:
			var capsule: CapsuleShape3D = shape.shape as CapsuleShape3D
			var half: float = capsule.height * 0.5 - capsule.radius
			var on_axis := Vector3(0.0, clampf(local.y, -half, half), 0.0)
			best = minf(best, local.distance_to(on_axis) - capsule.radius)
	return best


## Ближайшая к точке кость из списка BONES. Точка в глобальных координатах.
func nearest_bone(point: Vector3) -> StringName:
	var best: StringName = &"Spine01"
	var best_distance: float = INF
	for bone_name: StringName in BONES:
		var from: Vector3 = _bone_global_position(bone_name)
		var child_name: StringName = BONES[bone_name][0]
		var to: Vector3 = from if child_name.is_empty() else _bone_global_position(child_name)
		var distance: float = point.distance_to(Geometry3D.get_closest_point_to_segment(point, from, to))
		distance -= BONES[bone_name][1]  # толстые кости «ближе»
		if distance < best_distance:
			best_distance = distance
			best = bone_name
	return best


## Живой зомби: тело реагирует по-разному, смотря куда попали.
## Все углы — для strength = 1, в градусах: на столько кость отлетает в пике.
func flinch(point: Vector3, direction: Vector3, strength: float = 1.0) -> void:
	if _simulator != null:
		return
	var push: Vector3 = Vector3(direction.x, 0.0, direction.z).normalized()
	if push.is_zero_approx():
		push = -_skeleton.global_basis.z
	# Поворот вокруг back запрокидывает верх кости туда, куда летела пуля.
	var back: Vector3 = Vector3.UP.cross(push)
	# Попали левее или правее середины тела — корпус разворачивает в эту сторону.
	var arm: Vector3 = point - _bone_global_position(&"Spine01")
	var twist: float = clampf(arm.cross(push).y / 0.15, -1.0, 1.0)

	var hitbox: Hitbox = nearest_hitbox(point)
	var group: Hitbox.Group = hitbox.group if hitbox != null else Hitbox.Group.CHEST
	match group:
		Hitbox.Group.HEAD:
			# Голову резко запрокидывает, корпус тянется за ней, руки взлетают.
			_kick(&"Head", back, 34.0 * strength)
			_kick(&"neck", back, 20.0 * strength)
			_kick(&"Head", Vector3.UP, randf_range(-25.0, 25.0) * strength)
			_kick(&"Spine", back, 9.0 * strength)
			_kick(&"Spine01", back, 7.0 * strength)
			_flail(back, 14.0 * strength)
			_flinch.push(push * 0.05 * strength)
		Hitbox.Group.CHEST:
			# Грудь уходит назад и разворачивается, голова по инерции клюёт вперёд.
			for bone_name: StringName in [&"Spine02", &"Spine01", &"Spine"]:
				_kick(bone_name, back, 11.0 * strength)
				_kick(bone_name, Vector3.UP, twist * 11.0 * strength)
			_kick(&"neck", back, -16.0 * strength)
			_kick(&"Head", back, -20.0 * strength)
			_flail(back, -20.0 * strength)
			_flinch.push(push * 0.08 * strength)
		Hitbox.Group.STOMACH:
			# Сгибается пополам: таз назад, верх вперёд.
			for bone_name: StringName in [&"Spine02", &"Spine01", &"Spine"]:
				_kick(bone_name, back, -14.0 * strength)
			_kick(&"Head", back, -16.0 * strength)
			_flail(back, -24.0 * strength)
			_flinch.push((push * 0.12 + Vector3.DOWN * 0.03) * strength)
		Hitbox.Group.LEFT_ARM, Hitbox.Group.RIGHT_ARM:
			# Руку отбрасывает, плечо уходит за ней.
			var side: String = "Left" if group == Hitbox.Group.LEFT_ARM else "Right"
			var shoulder: Vector3 = _bone_global_position(StringName(side + "Arm"))
			var axis: Vector3 = (point - shoulder).cross(push)
			if axis.length() < 0.02:
				axis = back
			_kick(StringName(side + "Arm"), axis, 42.0 * strength)
			_kick(StringName(side + "ForeArm"), axis, 24.0 * strength)
			for bone_name: StringName in [&"Spine01", &"Spine"]:
				_kick(bone_name, Vector3.UP, signf(twist) * 13.0 * strength)
				_kick(bone_name, back, 4.0 * strength)
			_flinch.push(push * 0.04 * strength)
		Hitbox.Group.LEFT_LEG, Hitbox.Group.RIGHT_LEG:
			# Нога подламывается: колено сгибается, тело проседает и валится в эту сторону.
			var side: String = "Left" if group == Hitbox.Group.LEFT_LEG else "Right"
			var right: Vector3 = _skeleton.global_basis.x.normalized()  # ось сгиба колена
			_kick(StringName(side + "UpLeg"), right, -26.0 * strength)
			_kick(StringName(side + "Leg"), right, 48.0 * strength)
			var forward: Vector3 = _skeleton.global_basis.z.normalized()
			var lean: float = -1.0 if side == "Left" else 1.0
			_kick(&"Spine02", forward, lean * 12.0 * strength)
			_kick(&"Spine01", right, 12.0 * strength)
			_flail(back, -22.0 * strength)
			_flinch.push((push * 0.03 + Vector3.DOWN * 0.08) * strength)


func _kick(bone_name: StringName, axis: Vector3, degrees: float) -> void:
	_flinch.kick(_skeleton.find_bone(bone_name), axis, deg_to_rad(degrees * flinch_scale))


## Обе руки болтаются по инерции, каждая чуть по-своему.
func _flail(axis: Vector3, degrees: float) -> void:
	for side: String in ["Left", "Right"]:
		_kick(StringName(side + "Arm"), axis, degrees * randf_range(0.6, 1.3))
		_kick(StringName(side + "ForeArm"), axis, degrees * randf_range(0.5, 1.4))


## Смерть: включаем физику костей и отбрасываем тело туда, куда летела пуля.
## Если точки нет (direction == ZERO), тело просто оседает под своим весом.
func start_ragdoll(point: Vector3, direction: Vector3, knock: float = 0.0) -> void:
	if _simulator == null:
		_build_ragdoll()
		_simulator.physical_bones_start_simulation()
	if direction == Vector3.ZERO:
		return
	var push: Vector3 = Vector3(direction.x, 0.0, direction.z).normalized()
	var ground: float = _skeleton.global_position.y
	var hit_height: float = maxf(point.y - ground, 0.3)
	# Скорость получает всё тело, а не одна кость: иначе суставы гасят толчок и труп складывается
	# на месте. Чем ближе часть тела к высоте попадания, тем сильнее её уносит, ступни почти стоят.
	for node: Node in _simulator.get_children():
		var body: PhysicalBone3D = node as PhysicalBone3D
		var height: float = maxf(body.global_position.y - ground, 0.0)
		var share: float = clampf(1.0 - absf(height - hit_height) / 1.6, 0.0, 1.0) * clampf(height / 0.9, 0.05, 1.0)
		var velocity: Vector3 = (push + Vector3.UP * death_lift) * get_death_speed(knock) * share
		body.apply_central_impulse(velocity * body.mass)
	# И отдельный удар в саму кость, чтобы её дёрнуло и тело закрутило.
	var bone_name: StringName = nearest_bone(point)
	var hit_body: PhysicalBone3D = _simulator.get_node_or_null(NodePath(String(bone_name))) as PhysicalBone3D
	if hit_body != null:
		hit_body.apply_impulse(direction.normalized() * death_impulse, point - hit_body.global_position)


func get_death_speed(knock: float) -> float:
	return death_speed + maxf(knock - PLAIN_KNOCK, 0.0) * KNOCK_TO_SPEED


## Голову разносит: прячем её и закрываем шею рваным мясом.
func burst_head() -> void:
	if _head_hider != null:
		return
	_head_hider = BoneHider.new()
	_head_hider.bone = _skeleton.find_bone(&"Head")
	_skeleton.add_child(_head_hider)  # последним, то есть после ragdoll
	var neck := BoneAttachment3D.new()
	neck.bone_name = "neck"
	_skeleton.add_child(neck)
	var stump: MeshInstance3D = HitEffects.make_stump()
	neck.add_child(stump)
	var head_rest: Transform3D = _skeleton.get_bone_rest(_head_hider.bone)
	stump.position = head_rest.origin * 0.85


## Середина груди: под ней натекает лужа крови.
func chest_position() -> Vector3:
	if _simulator != null:
		# У трупа кости двигает физика, а скелет сам этого не показывает: берём физическое тело.
		return (_simulator.get_node(^"Spine01") as Node3D).global_position
	return _bone_global_position(&"Spine01")


func is_ragdoll() -> bool:
	return _simulator != null


func _build_ragdoll() -> void:
	_flinch.active = false
	set_hitboxes_enabled(false)
	_simulator = PhysicalBoneSimulator3D.new()
	_skeleton.add_child(_simulator)
	# Порядок важен: родительские кости идут в BONES раньше детей.
	for bone_name: StringName in BONES:
		var body: PhysicalBone3D = _make_bone(bone_name)
		# Суставы строятся в момент добавления в дерево по ТЕКУЩЕМУ положению тел.
		# Поэтому сначала ставим тело туда, где кость сейчас (в позе последнего кадра анимации),
		# и только потом добавляем. Иначе все тела стоят в нуле, суставы «запоминают»
		# неправильные расстояния, и при падении кости разъезжаются и растягивают кожу.
		var bone: int = _skeleton.find_bone(bone_name)
		body.transform = _skeleton.get_bone_global_pose(bone) * body.body_offset
		_simulator.add_child(body)


## Капсула от кости до её «ребёнка». Повторяет то, что делает в редакторе
## кнопка Skeleton3D → Create Physical Skeleton, но с нашими радиусами и суставами.
func _make_bone(bone_name: StringName) -> PhysicalBone3D:
	var info: Array = BONES[bone_name]
	var shape_info: Array = _capsule_for(bone_name, 1.0)
	var body_offset: Transform3D = shape_info[0]
	var half_height: float = shape_info[2]

	var body := PhysicalBone3D.new()
	body.name = String(bone_name)
	body.bone_name = String(bone_name)
	body.body_offset = body_offset
	# Сустав стоит в начале кости. Его ось X должна смотреть вдоль кости (у тела это -Z):
	# у конусного сустава X — ось, вокруг которой «проворот» (twist), а конус отклонения
	# строится вокруг неё. Без этого поворота ограничения работали по чужим осям
	# и кости гнулись почти куда угодно.
	body.joint_offset = Transform3D(Basis(Vector3.UP, PI / 2.0), Vector3(0, 0, half_height))
	body.mass = MASS.get(bone_name, 2.0)
	body.linear_damp = 0.2
	body.angular_damp = 4.0
	body.collision_layer = RAGDOLL_LAYER
	body.collision_mask = 1
	body.friction = 0.9

	body.joint_type = PhysicalBone3D.JOINT_TYPE_CONE
	var limits: Array = JOINTS[info[2]]
	body.set(&"joint_constraints/swing_span", limits[0])
	body.set(&"joint_constraints/twist_span", limits[1])
	body.set(&"joint_constraints/softness", 0.8)
	body.set(&"joint_constraints/relaxation", 1.0)

	body.add_child(shape_info[1])
	return body


## Капсула вдоль кости: от её начала до начала «ребёнка» из BONES.
## Возвращает [положение центра капсулы относительно кости, CollisionShape3D, половина длины].
## Ось -Z этого положения смотрит вдоль кости — так же делает кнопка Create Physical Skeleton.
func _capsule_for(bone_name: StringName, scale: float) -> Array:
	var info: Array = BONES[bone_name]
	var child: int = _skeleton.find_bone(info[0]) if not StringName(info[0]).is_empty() else -1
	# Куда смотрит кость (в её собственных координатах) и какой она длины.
	var along: Vector3 = _skeleton.get_bone_rest(child).origin if child != -1 else Vector3(0, 0.1, 0)
	var radius: float = info[1] * scale
	var half_height: float = maxf(along.length() * 0.5, info[1])
	var up: Vector3 = Vector3.UP if not Vector3.UP.cross(along).is_zero_approx() else Vector3.BACK
	var center := Transform3D(Basis.looking_at(along, up), Vector3.ZERO)
	center.origin = center.basis * Vector3(0, 0, -half_height)

	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = radius
	# Капсула со скруглёнными концами: длина кости + немного запаса на стыках.
	capsule.height = maxf(half_height * 2.0 + radius * (scale - 1.0) * 2.0, radius * 2.0 + 0.01)
	shape.shape = capsule
	# Капсула Godot вытянута по Y, а кость смотрит по -Z: кладём капсулу вдоль кости.
	shape.transform = Transform3D(Basis(Vector3.RIGHT, PI / 2.0), Vector3.ZERO)
	return [center, shape, half_height]


func _bone_global_position(bone_name: StringName) -> Vector3:
	var bone: int = _skeleton.find_bone(bone_name)
	if bone == -1:  # head_end есть не у всех моделей
		bone = _skeleton.find_bone(&"Head")
	return _skeleton.global_transform * _skeleton.get_bone_global_pose(bone).origin
