extends Node3D
## Сцена для съёмки ролика про попадания. Зомби идёт на камеру в ночном свете, окно 9:16.
## Мышь — выстрел в точку под курсором. Пробел — выстрел в грудь, Q — в голову.
## 1 — дёрганье тела, 2 — брызги крови, 3 — куски, 4 — пятна крови, 5 — голову разносит (вкл/выкл).
## 0 — всё выключить, 9 — всё включить. T — замедление, R — новый зомби, F1 — подсказка.

const ZOMBIE_SCENE: PackedScene = preload("res://game/enemies/zombie/zombie.tscn")
const SHOT_SOUND: AudioStream = preload("res://game/player/weapon/fx/revolver_shot_1.wav")
const DAMAGE: int = 20
const FLASH_TIME: float = 0.05
const START := Vector3(-3.0, 0.0, 0.0)
const SLOW_MOTION: float = 0.25

var _zombie: Zombie
var _flash := OmniLight3D.new()
var _shot := AudioStreamPlayer.new()

@onready var _camera: Camera3D = $Camera3D
@onready var _help: Label = $UI/Help


func _ready() -> void:
	Hitbox.debug_hits = false
	get_window().size = Vector2i(540, 960)  # вертикальный кадр 9:16
	get_window().move_to_center()
	# Камера стоит на пути зомби и смотрит ему навстречу, луна светит сзади-сбоку.
	_camera.position = Vector3(3.6, 1.4, 0.0)
	_camera.look_at(Vector3(-3.0, 1.1, 0.0))
	$MoonLight.position = Vector3(-4.0, 6.0, -3.0)
	$MoonLight.look_at(Vector3.ZERO)
	# Вспышка и звук выстрела: стреляют «из камеры», самого оружия в кадре нет.
	_flash.light_color = Color(1.0, 0.75, 0.45)
	_flash.light_energy = 5.0
	_flash.omni_range = 9.0
	_flash.visible = false
	_camera.add_child(_flash)
	_shot.stream = SHOT_SOUND
	_shot.volume_db = -6.0
	add_child(_shot)
	_spawn()
	_update_help()
	# Подсказка видна 4 секунды, потом кадр чистый. F1 вернёт её.
	get_tree().create_timer(4.0).timeout.connect(func() -> void: _help.visible = false)


func _spawn() -> void:
	if _zombie != null:
		_zombie.queue_free()
	HitEffects.clear(get_tree())
	_zombie = ZOMBIE_SCENE.instantiate()
	_zombie.move_distance = 5.0  # дойдёт почти до камеры
	_zombie.position = START
	add_child(_zombie)
	# Полоску HP в кадре не показываем (зомби сам включает её видимость, поэтому делаем прозрачной).
	(_zombie.get_node(^"HealthLabel") as Label3D).transparency = 1.0


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var from: Vector3 = _camera.project_ray_origin(event.position)
		_shoot(from, from + _camera.project_ray_normal(event.position) * 50.0)
		return
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	match event.keycode:
		KEY_SPACE:
			_shoot_part(&"Chest")
		KEY_Q:
			_shoot_part(&"Head")
		KEY_1:
			HitEffects.flinch_enabled = not HitEffects.flinch_enabled
		KEY_2:
			HitEffects.blood_enabled = not HitEffects.blood_enabled
		KEY_3:
			HitEffects.chunks_enabled = not HitEffects.chunks_enabled
		KEY_4:
			HitEffects.decals_enabled = not HitEffects.decals_enabled
		KEY_5:
			HitEffects.gore_enabled = not HitEffects.gore_enabled
		KEY_0, KEY_9:
			var on: bool = event.keycode == KEY_9
			HitEffects.flinch_enabled = on
			HitEffects.blood_enabled = on
			HitEffects.chunks_enabled = on
			HitEffects.decals_enabled = on
			HitEffects.gore_enabled = on
		KEY_T:
			Engine.time_scale = 1.0 if Engine.time_scale < 1.0 else SLOW_MOTION
		KEY_R:
			_spawn()
		KEY_F1:
			_help.visible = not _help.visible
	_update_help()


func _shoot_part(part: StringName) -> void:
	var hitbox: Node3D = _zombie.find_child("Hitbox_" + part, true, false).get_node(^"Box/Shape")
	if hitbox != null:
		var from: Vector3 = _camera.global_position
		_shoot(from, from + (hitbox.global_position - from).normalized() * 50.0)


## Луч как у оружия: видит мир и хитбоксы, урон считает хитбокс.
func _shoot(from: Vector3, to: Vector3) -> void:
	_shot.play()
	_flash.visible = true
	get_tree().create_timer(FLASH_TIME).timeout.connect(func() -> void: _flash.visible = false)
	var query := PhysicsRayQueryParameters3D.create(from, to, 1 | Hitbox.LAYER)
	var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty() or not hit["collider"].has_method(&"take_hit"):
		return
	hit["collider"].call(&"take_hit", DAMAGE, hit["position"], (to - from).normalized())


func _update_help() -> void:
	var mark := func(on: bool) -> String: return "вкл" if on else "выкл"
	_help.text = "\n".join([
		"Мышь — выстрел, Пробел — в грудь, Q — в голову",
		"1 дёрганье: %s" % mark.call(HitEffects.flinch_enabled),
		"2 кровь: %s" % mark.call(HitEffects.blood_enabled),
		"3 куски: %s" % mark.call(HitEffects.chunks_enabled),
		"4 пятна: %s" % mark.call(HitEffects.decals_enabled),
		"5 разнос головы: %s" % mark.call(HitEffects.gore_enabled),
		"0/9 всё выкл/вкл, T замедление%s" % (" (вкл)" if Engine.time_scale < 1.0 else ""),
		"R новый зомби, F1 подсказка",
	])
