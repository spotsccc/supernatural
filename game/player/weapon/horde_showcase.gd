extends "res://game/player/weapon/shooting_showcase.gd"
## Сцена для ролика про стрельбу: по той же ночной улице на игрока идёт толпа зомби.
## 1, 2, 3, 4 — шаг ролика, каждый добавляет к предыдущему одно улучшение (см. Step).
## V — дубль целиком: толпа возвращается на место, и игрок сам стреляет по ближайшим.
## Мышь, ЛКМ, E, R, T, F1 работают как в сцене shooting_showcase.

enum Step {
	MVP,       ## пистолет, зомби только дёргаются
	IMPACT,    ## кровь, куски, головы взрываются
	WEIGHT,    ## ещё и отдача с тряской
	REVOLVER,  ## револьвер со всеми эффектами
}

const STEP_NAMES: Array[String] = ["MVP", "попадания", "отдача и тряска", "револьвер"]
const HORDE_HEALTH: int = 50  # хватает одного попадания в голову или двух в грудь
const HORDE_POINTS: Array[Vector2] = [  # x и z, ближние первыми
	Vector2(0.3, -4.2), Vector2(1.1, -4.9), Vector2(0.4, -5.9), Vector2(1.2, -6.9),
	Vector2(0.2, -7.7), Vector2(0.8, -8.6), Vector2(1.8, -9.3), Vector2(-0.5, -9.6),
	Vector2(0.4, -10.5), Vector2(1.3, -11.3), Vector2(-1.2, -11.6), Vector2(0.5, -12.6),
	Vector2(2.1, -13.0), Vector2(-0.4, -13.8), Vector2(1.0, -14.8), Vector2(0.1, -16.0),
]

const HORDE_HURRY: float = 0.7  # добавка к скорости шага, м/с: толпа должна напирать
const HORDE_ANIM_SPEED: float = 2.0
const STOP_DISTANCE: float = 1.8
const CAMERA_FOV: float = 66.0  # чуть ближе, чем в игре: зомби крупнее на экране телефона

@export var take_shots: int = 10

var step: Step = Step.REVOLVER


func _ready() -> void:
	super()
	(_player.get_node(^"Head/Camera3D") as Camera3D).fov = CAMERA_FOV


## Подгоняем толпу: двигаем узел-дорогу, а шаг анимации ускоряем под новую скорость.
## Во время запинки от попадания анимация медленнее обычной, тогда зомби не двигаем.
func _physics_process(delta: float) -> void:
	for road: Node3D in _zombies.get_children():
		var zombie: Zombie = road.get_child(0) as Zombie
		var animation: AnimationPlayer = zombie.find_child("AnimationPlayer", true, false)
		if not zombie.is_alive() or animation.speed_scale < 1.0:
			continue
		animation.speed_scale = HORDE_ANIM_SPEED
		if zombie.global_position.z < -STOP_DISTANCE:
			road.position.z += HORDE_HURRY * delta


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		var index: int = [KEY_1, KEY_2, KEY_3, KEY_4].find(event.physical_keycode)
		if index >= 0:
			step = index as Step
	super(event)  # после этого сработает _on_stage_changed


## Настраивает оружие и кровь под текущий шаг. Клавиши 1–3 сцена-основа понимает как этапы,
## но это вызывается после, поэтому последнее слово за шагом.
func _on_stage_changed() -> void:
	Weapon.stage = Weapon.Stage.JUICY if step == Step.REVOLVER else Weapon.Stage.BASIC
	Weapon.is_recoil_forced = step == Step.WEIGHT
	var is_gore: bool = step != Step.MVP
	HitEffects.blood_enabled = is_gore
	HitEffects.chunks_enabled = is_gore
	HitEffects.decals_enabled = is_gore
	HitEffects.gore_enabled = is_gore
	_update_help()


func _exit_tree() -> void:
	super()
	Weapon.is_recoil_forced = false


## На шаге MVP стреляем каждому в грудь, дальше в голову ближайшему.
func play_take() -> void:
	if _is_busy:
		return
	_is_busy = true
	_on_stage_changed()
	reset()
	await _wait(0.3)
	for shot: int in take_shots:
		var alive: Array[Zombie] = _alive_zombies()
		if alive.is_empty():
			break
		var is_mvp: bool = step == Step.MVP
		var target: Zombie = alive[shot % mini(alive.size(), 5)] if is_mvp else alive[0]
		var part: String = "Chest" if is_mvp else "Head"
		var hitbox: Node3D = target.find_child("Hitbox_" + part, true, false).get_node(^"Box/Shape")
		await _aim_at(hitbox.global_position)
		await _fire()
	await _wait(1.0)
	_is_busy = false


## Живые зомби, ближние первыми.
func _alive_zombies() -> Array[Zombie]:
	var alive: Array[Zombie] = []
	for road: Node in _zombies.get_children():
		var zombie: Zombie = road.get_child(0) as Zombie
		if zombie.is_alive():
			alive.append(zombie)
	alive.sort_custom(func(a: Zombie, b: Zombie) -> bool:
		return a.global_position.z > b.global_position.z)
	return alive


func _spawn_zombies() -> void:
	for road: Node in _zombies.get_children():
		_zombies.remove_child(road)
		road.queue_free()
	for i: int in HORDE_POINTS.size():
		# Зомби ходит вдоль своей оси X, поэтому кладём его в узел, у которого X смотрит на игрока.
		var road: Node3D = Node3D.new()
		road.position = Vector3(HORDE_POINTS[i].x, 0.0, HORDE_POINTS[i].y)
		road.rotation.y = -PI / 2.0
		_zombies.add_child(road)
		var zombie: Zombie = ZOMBIE_SCENE.instantiate()
		zombie.max_health = HORDE_HEALTH
		zombie.health = HORDE_HEALTH
		zombie.move_distance = absf(HORDE_POINTS[i].y)
		zombie.rotation.y = PI / 2.0  # сразу лицом к игроку
		road.add_child(zombie)
		zombie.walk_index = i % Zombie.WALKS.size()
		(zombie.get_node(^"HealthLabel") as Label3D).transparency = 1.0


func _update_help() -> void:
	_help.text = "\n".join([
		"Шаг %d: %s   (1, 2, 3, 4)" % [step + 1, STEP_NAMES[step]],
		"V снять дубль целиком",
		"ЛКМ выстрел, E серия из %d" % SERIES_SHOTS,
		"R всё на место",
		"T замедление%s, F1 подсказка" % (" (вкл)" if Engine.time_scale < 1.0 else ""),
	])
