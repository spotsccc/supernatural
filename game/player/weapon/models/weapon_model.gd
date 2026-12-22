class_name WeaponModel
extends Node3D
## Вид оружия в руках: модель, руки и её движения. Правил и урона здесь нет.
## Двигается сам корень сцены, а модель лежит внутри него там, где ей удобно держаться.
## Ствол смотрит в -Z, рукоять в начале координат. Дуло отмечает нода Muzzle.

## Слой, на котором лежит оружие от первого лица: вспышка выстрела его не засвечивает.
const VIEW_LAYER: int = 2
const Z_CLIP_SCALE: float = 0.2
const DOWN_POSE: Vector3 = Vector3(0.0, -0.28, 0.06)
const DOWN_TILT: float = -40.0  # градусы

## Пила сейчас режет цель, а не воздух.
var is_cutting: bool = false

var _tween: Tween


func _ready() -> void:
	for node: Node in find_children("*", "MeshInstance3D", true, false):
		_prepare_mesh(node as MeshInstance3D)


func get_muzzle_position() -> Vector3:
	var muzzle: Node3D = get_node_or_null(^"Muzzle") as Node3D
	return Vector3.ZERO if muzzle == null else muzzle.position


## Чужое оружие: обычная глубина и тень.
func make_remote() -> void:
	for node: Node in find_children("*", "MeshInstance3D", true, false):
		var part: MeshInstance3D = node as MeshInstance3D
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		for surface: int in part.get_surface_override_material_count():
			var material: BaseMaterial3D = part.get_surface_override_material(surface) as BaseMaterial3D
			if material != null:
				material.use_z_clip_scale = false


## Достаём снизу.
func play_equip(time: float) -> void:
	position = DOWN_POSE
	rotation_degrees = Vector3(DOWN_TILT, 0.0, 0.0)
	_start_tween()
	_pose(Vector3.ZERO, Vector3.ZERO, time, Tween.TRANS_BACK, Tween.EASE_OUT)


## interval — сколько времени до следующего выстрела, за него надо успеть перезарядить затвор.
func play_shot(_interval: float) -> void:
	pass


func play_dry_click() -> void:
	pass


## index — какой по счёту взмах подряд, с нуля.
func play_swing(_stats: WeaponStats, _index: int) -> void:
	pass


## Удар дошёл до цели.
func play_strike() -> void:
	pass


## time — вся перезарядка, а если патроны вставляют по одному, то один патрон.
func play_reload(time: float, _is_one_by_one: bool) -> void:
	_start_tween()
	_pose(DOWN_POSE * 0.6, Vector3(DOWN_TILT * 0.7, 0.0, 12.0), time * 0.2)
	_tween.tween_interval(time * 0.55)
	_pose(Vector3.ZERO, Vector3.ZERO, time * 0.25, Tween.TRANS_BACK, Tween.EASE_OUT)


func stop_reload() -> void:
	_start_tween()
	_pose(Vector3.ZERO, Vector3.ZERO, 0.18)


func set_running(_is_on: bool) -> void:
	pass


func on_stage_changed() -> void:
	pass


func _start_tween() -> void:
	if _tween != null:
		_tween.kill()
	_tween = create_tween()


## Добавляет в очередь движение всего оружия. Поворот в градусах.
func _pose(
	to: Vector3, turn: Vector3, time: float,
	trans: Tween.TransitionType = Tween.TRANS_QUAD, ease_type: Tween.EaseType = Tween.EASE_IN_OUT
) -> void:
	_tween.tween_property(self, ^"position", to, time).set_trans(trans).set_ease(ease_type)
	_tween.parallel().tween_property(self, ^"rotation_degrees", turn, time).set_trans(trans).set_ease(ease_type)


## Настройки «оружие в руках»: отдельный слой, без тени, и глубина сжата, чтобы ствол не протыкал стены.
## Материал свой у каждой копии, потому что у чужого оружия глубина обычная.
func _prepare_mesh(part: MeshInstance3D) -> void:
	part.layers = VIEW_LAYER
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for surface: int in part.get_surface_override_material_count():
		if part.get_active_material(surface) is ShaderMaterial:
			continue  # пламя факела: глубину сжимает его собственный шейдер
		var material: BaseMaterial3D = part.get_active_material(surface).duplicate() as BaseMaterial3D
		material.use_z_clip_scale = true
		material.z_clip_scale = Z_CLIP_SCALE
		# Чистый металл ночью чёрный: отражать там нечего.
		material.metallic = minf(material.metallic, 0.6)
		part.set_surface_override_material(surface, material)
	part.material_override = null
