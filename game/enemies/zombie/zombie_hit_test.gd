extends Node3D
## Тест попаданий без стрельбы: каждые полторы секунды «стреляет» в зомби
## из точки камеры в случайную часть тела. Последний выстрел смертельный.
## Запуск: открыть zombie_hit_test.tscn и нажать F6. R — новый зомби, C — показать хитбоксы,
## пробел — пауза стрельбы, P — проверка хитбоксов лучами (результат в Output),
## H — показывать точку попадания и имя хитбокса.

const ZOMBIE_SCENE: PackedScene = preload("res://game/enemies/zombie/zombie.tscn")
const TARGET_HEIGHTS: Array[float] = [1.6, 1.2, 0.9, 1.55, 0.5]  # голова, грудь, живот, голова, ноги
const SHOT_INTERVAL: float = 1.5

var _zombie: Zombie
var _shots: int = 0
var _timer: float = 0.0

@onready var _camera: Camera3D = $Camera3D
@onready var _label: Label = $Label


var _paused: bool = false


func _ready() -> void:
	Hitbox.debug_hits = true
	_spawn()
	# Для автопроверки: «мумия» держит руки вытянутыми, ждём, пока анимация разгонится.
	_zombie.walk_index = 1
	_paused = true
	get_tree().create_timer(1.0).timeout.connect(func() -> void:
		probe_hitboxes()
		_paused = false)


func _spawn() -> void:
	if _zombie != null:
		_zombie.queue_free()
	_zombie = ZOMBIE_SCENE.instantiate()
	_zombie.move_distance = 1.5
	add_child(_zombie)
	_shots = 0
	_timer = 0.0


func _process(delta: float) -> void:
	_timer += delta
	if _paused or _timer < SHOT_INTERVAL or not _zombie.is_alive():
		return
	_timer = 0.0
	var height: float = TARGET_HEIGHTS[_shots % TARGET_HEIGHTS.size()]
	var point: Vector3 = _zombie.global_position + Vector3(randf_range(-0.05, 0.05), height, 0.0)
	var direction: Vector3 = (point - _camera.global_position).normalized()
	_shots += 1
	var last: bool = _shots >= TARGET_HEIGHTS.size()
	_label.text = "Выстрел %d в высоту %.1f м%s   (R — заново)" % [_shots, height, ", смертельный" if last else ""]
	# Стреляем настоящим лучом, как оружие: урон считает хитбокс, в который попали.
	var query := PhysicsRayQueryParameters3D.create(_camera.global_position, _camera.global_position + direction * 50.0, 1 | Hitbox.LAYER)
	var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(query)
	var target: Object = hit.get("collider")
	if target == null or not target.has_method(&"take_hit"):
		print("[тест] выстрел %d мимо хитбоксов" % _shots)
		target = _zombie
	else:
		point = hit["position"]
	target.call(&"take_hit", 999 if last else 10, point, direction)


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed):
		return
	match event.keycode:
		KEY_R:
			_spawn()
		KEY_C:
			# Показ коллизий работает только для форм, созданных после включения: пересоздаём зомби.
			get_tree().debug_collisions_hint = not get_tree().debug_collisions_hint
			_spawn()
		KEY_SPACE:
			_paused = not _paused
		KEY_P:
			probe_hitboxes()
		KEY_H:
			Hitbox.debug_hits = not Hitbox.debug_hits


## Пускает настоящие лучи (как у оружия) в контрольные точки и пишет, куда попали.
func probe_hitboxes() -> void:
	# Ставим зомби лицом к камере и замораживаем, чтобы «сбоку» значило сбоку на экране.
	_zombie.set_physics_process(false)
	_zombie.rotation.y = 0.0
	_zombie.position.x = 0.0
	await get_tree().physics_frame
	await get_tree().physics_frame
	var skeleton: Skeleton3D = _zombie.find_child("Skeleton3D", true, false)
	var bone := func(bone_name: String) -> Vector3:
		return skeleton.global_transform * skeleton.get_bone_global_pose(skeleton.find_bone(bone_name)).origin
	var head: Vector3 = bone.call("Head") + Vector3(0, 0.12, 0)  # центр головы: кость Head у подбородка
	var side: Vector3 = _camera.global_basis.x  # вправо на экране
	var checks: Dictionary = {
		"кисть левой руки (должно попасть)": bone.call("LeftHand"),
		"предплечье правой руки (должно попасть)": (bone.call("RightForeArm") + bone.call("RightHand")) / 2.0,
		"центр головы (должно попасть)": head,
		"грудь (должно попасть)": bone.call("Spine01"),
		"колено (должно попасть)": bone.call("LeftLeg"),
		"рядом с головой, 15 см сбоку от центра (мимо)": head + side * 0.15,
		"над головой, 25 см (мимо)": head + Vector3(0, 0.25, 0),
		"между головой и плечом (мимо)": (bone.call("neck") + bone.call("Head")) / 2.0 + side * 0.14,
	}
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	for label: String in checks:
		var target: Vector3 = checks[label]
		var from: Vector3 = _camera.global_position
		var to: Vector3 = from + (target - from).normalized() * 50.0
		var query := PhysicsRayQueryParameters3D.create(from, to, 1 | Hitbox.LAYER)
		var hit: Dictionary = space.intersect_ray(query)
		var what: String = "мимо"
		if not hit.is_empty():
			var collider: Node = hit["collider"]
			what = collider.get_parent().name if collider is Hitbox else String(collider.name)
		print("[хитбоксы] ", label, ": ", what, (" @ " + str(hit["position"])) if not hit.is_empty() else "")
	_zombie.set_physics_process(true)
