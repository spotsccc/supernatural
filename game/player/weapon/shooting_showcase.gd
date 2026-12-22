extends Node3D
## Сцена для съёмки ролика «стрельба до и после»: ночная улица, окно 9:16. Игрок стоит на месте.
## 1, 2, 3 — этап стрельбы. V — дубль целиком: бутылки, телега, зомби.
## На втором этапе у зомби нет крови и кусков, только реакция тела на попадание.
## E — серия из 6 выстрелов в текущую цель, C — следующая цель (дерево, камень, металл).
## G — следующий вариант звука револьвера (слышно на третьем этапе).
## R — всё вернуть на место, T — замедление, F1 — подсказка. Мышь и ЛКМ работают как в игре.

const PLAYER_SCENE: PackedScene = preload("res://game/player/player.tscn")
const ZOMBIE_SCENE: PackedScene = preload("res://game/enemies/zombie/zombie.tscn")
const SERIES_SHOTS: int = 6
const SLOW_MOTION: float = 0.25
const AIM_TIME: float = 0.28  # за сколько прицел переходит на следующую цель
const ZOMBIE_POINTS: Array[Vector3] = [Vector3(0.7, 0.0, -10.0), Vector3(-0.3, 0.0, -17.0)]

const SOUNDS: Dictionary[String, Array] = {
	".357 Магнум": [preload("fx/revolver_shot_1.wav"), preload("fx/revolver_shot_2.wav"), preload("fx/revolver_shot_3.wav")],
	".357 с эхом": [preload("fx/shots/echo_1.wav")],
	"вестерн": [preload("fx/shots/western_1.wav"), preload("fx/shots/western_2.wav"), preload("fx/shots/western_3.wav")],
	".357 + вестерн": [preload("fx/shots/mix_1.wav"), preload("fx/shots/mix_2.wav"), preload("fx/shots/mix_3.wav")],
}

var _player: Player
var _sound_index: int = 0
var _target_index: int = 0
var _is_busy: bool = false

@onready var _targets: Array[Node] = $AimPoints.get_children()
@onready var _bottles: Array[Node] = $Bottles.get_children()
@onready var _zombies: Node3D = $Zombies
@onready var _help: Label = $UI/Help


func _ready() -> void:
	Hitbox.debug_hits = false
	get_window().size = Vector2i(540, 960)  # вертикальный кадр 9:16
	get_window().move_to_center()
	_player = PLAYER_SCENE.instantiate()
	_player.name = "1"  # без сети наш id равен 1, поэтому игрок считает себя своим
	add_child(_player)
	_player.set_physics_process(false)  # стоит как вкопанный: все этапы снимаются из одной точки
	(_player.get_node(^"TargetMarker") as Node3D).visible = false
	Weapon.is_ammo_endless = true
	var inventory: Inventory = _player.get_node(^"Inventory")
	inventory.gun = ItemStack.create(&"revolver")
	inventory.gun.loaded = SERIES_SHOTS
	inventory.selected = 1
	inventory.sync()
	_spawn_zombies()
	_look_at_point(Vector3(0.0, 1.3, -12.0))
	_on_stage_changed()
	get_tree().create_timer(6.0).timeout.connect(func() -> void: _help.visible = false)


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	match event.physical_keycode:
		KEY_1:
			Weapon.stage = Weapon.Stage.BARE
		KEY_2:
			Weapon.stage = Weapon.Stage.BASIC
		KEY_3:
			Weapon.stage = Weapon.Stage.JUICY
		KEY_V:
			play_take()
		KEY_E:
			_fire_series()
		KEY_C:
			_target_index = (_target_index + 1) % _targets.size()
			_aim_at((_targets[_target_index] as Node3D).global_position)
		KEY_G:
			use_sound((_sound_index + 1) % SOUNDS.size())
			_fire()
		KEY_R:
			reset()
		KEY_T:
			Engine.time_scale = 1.0 if Engine.time_scale < 1.0 else SLOW_MOTION
		KEY_F1:
			_help.visible = not _help.visible
	_on_stage_changed()


## В самой игре этап всегда третий, а патроны кончаются.
func _exit_tree() -> void:
	Weapon.stage = Weapon.Stage.JUICY
	Weapon.is_ammo_endless = false


## Возвращает улицу в исходный вид, чтобы дубли разных этапов совпадали.
func reset() -> void:
	Weapon.clear_holes(get_tree())
	HitEffects.clear(get_tree())
	for bottle: Node in _bottles:
		bottle.call(&"restore")
	_spawn_zombies()
	_look_at_point(Vector3(0.0, 1.3, -12.0))


## Один и тот же дубль для любого этапа: три бутылки, два выстрела в телегу, зомби.
func play_take() -> void:
	if _is_busy:
		return
	_is_busy = true
	_on_stage_changed()
	reset()
	await _wait(0.5)
	for i: int in [1, 2, 3]:
		await _aim_at((_bottles[i] as Node3D).global_position + Vector3.UP * 0.12)
		await _fire()
	var cart: Vector3 = (_targets[0] as Node3D).global_position
	for offset: Vector3 in [Vector3.ZERO, Vector3(0.22, 0.12, 0.0)]:
		await _aim_at(cart + offset)
		await _fire()
	# Три пули в грудь, дальше в голову, пока не упадёт.
	var zombie: Zombie = _zombies.get_child(0).get_child(0) as Zombie
	var shots: int = 0
	while zombie.is_alive() and shots < SERIES_SHOTS:
		var part: String = "Chest" if shots < 3 else "Head"
		var hitbox: Node3D = zombie.find_child("Hitbox_" + part, true, false).get_node(^"Box/Shape")
		await _aim_at(hitbox.global_position)
		await _fire()
		shots += 1
	await _wait(1.2)
	_is_busy = false


## Меняет звук третьего этапа, чтобы сравнить варианты на слух.
func use_sound(index: int) -> void:
	_sound_index = index
	Arsenal.BY_ITEM[&"revolver"].shot_sounds.assign(SOUNDS.values()[index])


func _spawn_zombies() -> void:
	for road: Node in _zombies.get_children():
		_zombies.remove_child(road)
		road.queue_free()
	for i: int in ZOMBIE_POINTS.size():
		# Зомби ходит вдоль своей оси X, поэтому кладём его в узел, у которого X смотрит на игрока.
		var road: Node3D = Node3D.new()
		road.position = ZOMBIE_POINTS[i]
		road.rotation.y = -PI / 2.0
		_zombies.add_child(road)
		var zombie: Zombie = ZOMBIE_SCENE.instantiate()
		zombie.move_distance = 9.0
		zombie.rotation.y = PI / 2.0  # сразу лицом к игроку
		road.add_child(zombie)
		zombie.walk_index = i
		(zombie.get_node(^"HealthLabel") as Label3D).transparency = 1.0


## Поворачивает игрока точно на цель, как это сделала бы мышь.
func _look_at_point(point: Vector3) -> void:
	var angles: Vector2 = _angles_to(point)
	_player.rotation.y = angles.y
	(_player.get_node(^"Head") as Node3D).rotation.x = angles.x


func _angles_to(point: Vector3) -> Vector2:
	var head: Node3D = _player.get_node(^"Head")
	var to_target: Vector3 = point - head.global_position
	return Vector2(
		atan2(to_target.y, Vector2(to_target.x, to_target.z).length()),
		atan2(-to_target.x, -to_target.z)
	)


## То же, но плавно: рука переводит прицел с разгоном и торможением.
func _aim_at(point: Vector3) -> void:
	var angles: Vector2 = _angles_to(point)
	var tween: Tween = create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	tween.tween_property(_player, ^"rotation:y", angles.y, AIM_TIME)
	tween.tween_property(_player.get_node(^"Head"), ^"rotation:x", angles.x, AIM_TIME)
	await tween.finished


## Стреляет, как только оружие готово.
func _fire() -> void:
	var weapon: Weapon = _player.get_node(^"Head/Camera3D/Weapon")
	var camera: Camera3D = _player.get_node(^"Head/Camera3D")
	while not weapon.try_fire(camera, _player):
		await get_tree().process_frame
	await _wait(0.12)


func _fire_series() -> void:
	if _is_busy:
		return
	_is_busy = true
	for i: int in SERIES_SHOTS:
		await _fire()
	_is_busy = false


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


## Кровь, куски и разнос головы оставляем только третьему этапу. Дёрганье и запинка есть всегда.
func _on_stage_changed() -> void:
	var is_juicy: bool = Weapon.stage == Weapon.Stage.JUICY
	HitEffects.blood_enabled = is_juicy
	HitEffects.chunks_enabled = is_juicy
	HitEffects.decals_enabled = is_juicy
	HitEffects.gore_enabled = is_juicy
	_update_help()


func _update_help() -> void:
	_help.text = "\n".join([
		"Этап %d   (1, 2, 3)" % Weapon.stage,
		"V снять дубль целиком",
		"ЛКМ выстрел, E серия из %d" % SERIES_SHOTS,
		"G звук: %s" % SOUNDS.keys()[_sound_index],
		"C другая цель, R всё на место",
		"T замедление%s, F1 подсказка" % (" (вкл)" if Engine.time_scale < 1.0 else ""),
	])
