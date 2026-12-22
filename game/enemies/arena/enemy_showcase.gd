extends Node3D
## Показ врагов в учебном доме: четыре сценки с подписями, игроков изображают капсулы.
## Запуск: F6, клавиши 1–4 включают сценку заново. Для съёмки номер можно передать после «--»:
## godot --path . --write-movie out.avi --fixed-fps 30 res://game/enemies/arena/enemy_showcase.tscn -- 1

const S := Enemy.State


class Dummy extends CharacterBody3D:
	var _mesh := MeshInstance3D.new()

	func _init(color: Color) -> void:
		var shape := CollisionShape3D.new()
		shape.shape = CapsuleShape3D.new()
		(shape.shape as CapsuleShape3D).radius = 0.3
		(shape.shape as CapsuleShape3D).height = 1.7
		shape.position.y = 0.85
		add_child(shape)
		var capsule := CapsuleMesh.new()
		capsule.radius = 0.25
		capsule.height = 1.7
		var material := StandardMaterial3D.new()
		material.albedo_color = color
		capsule.material = material
		_mesh.mesh = capsule
		_mesh.position.y = 0.85
		add_child(_mesh)
		add_to_group(&"players")

	func apply_damage(_info: DamageInfo) -> void:
		var tween: Tween = create_tween()
		tween.tween_property(_mesh, ^"scale", Vector3(1.15, 0.9, 1.15), 0.06)
		tween.tween_property(_mesh, ^"scale", Vector3.ONE, 0.15)


var _arena: EnemyArena
var _dummies: Array[Dummy] = []
var _take: int = 0  # номер запуска: старая сценка замечает, что её сменили

@onready var _camera: Camera3D = $Camera3D
@onready var _caption: Label = $UI/Caption


func _ready() -> void:
	var arguments: PackedStringArray = OS.get_cmdline_user_args()
	if arguments.is_empty():
		_play(1)
		return
	await _play(arguments[0].to_int())
	get_tree().quit()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		var index: int = [KEY_1, KEY_2, KEY_3, KEY_4].find(event.physical_keycode)
		if index >= 0:
			_play(index + 1)


func _play(scene: int) -> void:
	_take += 1
	var take: int = _take
	if _arena != null:
		_arena.queue_free()
	for dummy: Dummy in _dummies:
		dummy.queue_free()
	_dummies.clear()
	HitEffects.clear(get_tree())
	await get_tree().physics_frame
	# Клавишу могли нажать ещё раз, пока ждали: играет только последний запуск.
	if take != _take:
		return
	_arena = EnemyArena.new()
	add_child(_arena)
	await _arena.ready_to_play
	if take != _take:
		return
	await _play_scene(scene, take)


## Потомок показывает свои сценки (strong_showcase.gd).
func _play_scene(scene: int, take: int) -> void:
	match scene:
		1: await _play_look_around(take)
		2: await _play_pack(take)
		3: await _play_ghoul(take)
		4: await _play_deaths(take)


## Глазами игрока: зомби спит стоя, вурдалак на шкафу. Шум, взгляд, бросок.
func _play_look_around(take: int) -> void:
	var dummy: Dummy = _add_dummy(Vector3(-1.4, 0, 1.6))
	dummy.visible = false
	_look_from(dummy.position + Vector3(0, 1.62, 0), Vector3(-3.0, 1.3, -3.0))
	_add_wardrobe(Vector3(-1.6, 0, -3.7))
	_arena.spawn(EnemyArena.GHOUL, Vector3(-1.6, 2.06, -3.68), S.SLEEPING)
	var zombie: WalkingEnemy = _arena.spawn(EnemyArena.ZOMBIE, Vector3(-3.6, 0, -2.4), S.SLEEPING, -0.9)
	_caption.text = "Спят: зомби стоя, вурдалак на шкафу"
	await _wait(3.0)
	if take != _take:
		return
	_caption.text = "Скрипнул пол: зомби открыл глаза и ищет"
	NoiseBus.report(NoiseEvent.Kind.STEP, zombie.global_position + Vector3.UP)
	while zombie.state != S.HUNTING:
		await get_tree().physics_frame
		if take != _take:
			return
	_caption.text = "Увидел и сразу бежит"
	await _wait(2.4)
	if take != _take:
		return
	zombie.queue_free()
	_caption.text = "Выстрел: вурдалак бросается без осмотра"
	await _wait(0.8)
	if take != _take:
		return
	NoiseBus.report(NoiseEvent.Kind.REVOLVER, dummy.position + Vector3.UP)
	await _wait(2.6)


## Пачка из четырёх бежит на игрока.
func _play_pack(take: int) -> void:
	var dummy: Dummy = _add_dummy(Vector3(9.0, 0, 9.0))
	dummy.visible = false
	_look_from(dummy.position + Vector3(0, 1.62, 0), Vector3(0.0, 1.0, 9.0))
	_caption.text = "Ночью забегают пачками по четыре"
	for i in 4:
		var enemy: WalkingEnemy = _arena.spawn(
			EnemyArena.ZOMBIE, Vector3(-12.0 - 0.9 * (i % 2), 0, 8.2 + 0.55 * i), S.HUNTING, PI / 2.0)
		enemy.start_night(dummy.position)
	await _wait(6.0)


func _add_wardrobe(at: Vector3) -> void:
	var wardrobe: Node3D = (load("res://game/world/props/wardrobe.scn") as PackedScene).instantiate()
	wardrobe.position = at
	_arena.add_child(wardrobe)


func _play_ghoul(take: int) -> void:
	_look_from(Vector3(0.6, 1.5, 13.8), Vector3(0.0, 0.7, 9.0))
	var dummy: Dummy = _add_dummy(Vector3(2.4, 0, 9.0))
	_caption.text = "Вурдалак: на четвереньках, петляет"
	var ghouls: Array[WalkingEnemy] = [
		_arena.spawn(EnemyArena.GHOUL, Vector3(-9, 0, 8.6), S.HUNTING, 1.5),
		_arena.spawn(EnemyArena.GHOUL, Vector3(-12, 0, 9.8), S.HUNTING, 1.5)]
	for ghoul: WalkingEnemy in ghouls:
		ghoul.start_night(dummy.position)
	await _wait(5.0)
	if take != _take:
		return
	_strike(ghouls[0], 25.0, DamageInfo.Source.REVOLVER)
	await _wait(0.8)
	if take != _take:
		return
	_strike(ghouls[1], 25.0, DamageInfo.Source.REVOLVER)
	await _wait(2.5)


func _play_deaths(take: int) -> void:
	_look_from(Vector3(1.0, 1.9, 14.6), Vector3(1.0, 0.7, 9.0))
	var dummy: Dummy = _add_dummy(Vector3(4.2, 0, 9.0))
	var shots: Array[Dictionary] = [
		{"text": "Револьвер в грудь стоящему", "scene": EnemyArena.ZOMBIE, "from": 1.5, "walks": 0.0, "knock": 0.8},
		{"text": "Револьвер в спину на ходу", "scene": EnemyArena.ZOMBIE, "from": -3.5, "walks": 1.9, "knock": 0.8, "in_back": true},
		{"text": "Дробовик вплотную", "scene": EnemyArena.ZOMBIE, "from": 2.6, "walks": 0.0, "knock": 6.0},
		{"text": "Вурдалак на бегу", "scene": EnemyArena.GHOUL, "from": -7.0, "walks": 1.3, "knock": 0.8},
		{"text": "Дробовик по вурдалаку", "scene": EnemyArena.GHOUL, "from": 2.6, "walks": 0.0, "knock": 6.0}]
	for shot: Dictionary in shots:
		_caption.text = shot["text"]
		var enemy: WalkingEnemy = _arena.spawn(shot["scene"], Vector3(shot["from"], 0, 9.0), S.HUNTING, PI / 2.0)
		enemy.stats = enemy.stats.duplicate()
		enemy.stats.animated_death_share = 1.0  # показываем готовые смерти, а не случай
		if shot["walks"] > 0.0:
			enemy.start_night(dummy.position)
		else:
			enemy.set_physics_process(false)  # стоит и ждёт выстрела, а не идёт к игроку
		await _wait(maxf(shot["walks"], 0.8))
		if take != _take:
			return
		var chest: Hitbox = enemy.find_child("Hitbox_Chest", true, false).get_node(^"Box")
		var direction: Vector3 = (chest.global_position - dummy.position).slide(Vector3.UP).normalized()
		if shot.has("in_back"):
			direction = -direction
		var info := DamageInfo.create(999.0, DamageInfo.Source.REVOLVER, chest.global_position, direction)
		info.knockback = shot["knock"]
		chest.apply_damage(info)
		await _wait(2.8)
		if take != _take:
			return
		enemy.queue_free()


func _look_from(from: Vector3, to: Vector3) -> void:
	_camera.position = from
	_camera.look_at(to)


func _add_dummy(at: Vector3) -> Dummy:
	var dummy := Dummy.new([Color(0.25, 0.5, 0.75), Color(0.75, 0.6, 0.2), Color(0.35, 0.65, 0.35)][_dummies.size() % 3])
	dummy.name = str(-1 - _dummies.size())
	dummy.position = at
	add_child(dummy, true)
	_dummies.append(dummy)
	return dummy


## Удар в голову с шумом топора.
func _strike(enemy: WalkingEnemy, amount: float = 60.0, source := DamageInfo.Source.AXE) -> void:
	var hitbox: Hitbox = enemy.find_child("Hitbox_Head", true, false).get_node(^"Box")
	var from: Vector3 = _dummies[0].global_position
	for dummy: Dummy in _dummies:
		if dummy.global_position.distance_to(enemy.global_position) < from.distance_to(enemy.global_position):
			from = dummy.global_position
	var direction: Vector3 = (hitbox.global_position - from).slide(Vector3.UP).normalized()
	hitbox.apply_damage(DamageInfo.create(amount, source, hitbox.global_position, direction))
	NoiseBus.report(NoiseEvent.Kind.MELEE, enemy.global_position + Vector3.UP)


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds, true, true).timeout
