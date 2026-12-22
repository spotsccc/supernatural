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
	if _arena != null:
		_arena.queue_free()
	for dummy: Dummy in _dummies:
		dummy.queue_free()
	_dummies.clear()
	HitEffects.clear(get_tree())
	await get_tree().physics_frame
	_arena = EnemyArena.new()
	add_child(_arena)
	await _arena.ready_to_play
	await _play_scene(scene, _take)


## Потомок показывает свои сценки (strong_showcase.gd).
func _play_scene(scene: int, take: int) -> void:
	match scene:
		1: await _play_quiet_kills(take)
		2: await _play_chain(take)
		3: await _play_ghoul(take)
		4: await _play_deaths(take)


func _play_quiet_kills(take: int) -> void:
	_look_from(Vector3(-2.1, 6.4, 3.6), Vector3(-2.1, 0.0, -0.7))
	var victims: Array[WalkingEnemy] = [
		_arena.spawn(EnemyArena.ZOMBIE, Vector3(-3.4, 0, -2.6), S.SLEEPING, 0.3),
		_arena.spawn(EnemyArena.ZOMBIE, Vector3(-1.2, 0, -2.3), S.SLEEPING, -0.5),
		_arena.spawn(EnemyArena.GHOUL, Vector3(-1.0, 0, 0.6), S.SLEEPING, 0.8)]
	_arena.spawn(EnemyArena.ZOMBIE, Vector3(-3.4, 0, 2.0), S.SLEEPING, 1.6)
	var spots: Array[Vector3] = [Vector3(-2.4, 0, -3.3), Vector3(-0.1, 0, -3.2), Vector3(-0.1, 0, 0.0)]
	for i: int in 3:
		_add_dummy(Vector3(-2.5, 0, 5.0 + i))
	_caption.text = "Трое крадутся к трём спящим"
	for i: int in 3:
		_walk(_dummies[i], [Vector3(-2.5, 0, 3.0), spots[i]], 2.0)
	await _wait(5.0)
	if take != _take:
		return
	_caption.text = "Удары в пределах секунды считаются одним шумом"
	for victim: WalkingEnemy in victims:
		_strike(victim)
	await _wait(2.5)
	_caption.text = "Четвёртый только ворочается: дом не проснулся"
	await _wait(4.0)


func _play_chain(take: int) -> void:
	_look_from(Vector3(-1.4, 9.2, 5.4), Vector3(-1.4, 0.0, 0.9))
	_arena.spawn(EnemyArena.ZOMBIE, Vector3(-3.0, 0, -2.4), S.SLEEPING, 0.3)
	_arena.spawn(EnemyArena.ZOMBIE, Vector3(-1.0, 0, 0.0), S.SLEEPING, 1.4)
	_arena.spawn(EnemyArena.ZOMBIE, Vector3(-0.6, 0, 2.6), S.SLEEPING, -1.2)
	var dummy: Dummy = _add_dummy(Vector3(-3.6, 0, -1.4 + 2.0))
	_caption.text = "Первый шум: ближние насторожились"
	await _wait(1.0)
	NoiseBus.report(NoiseEvent.Kind.MELEE, Vector3(-3.0, 1.0, -1.6))
	await _wait(3.0)
	if take != _take:
		return
	_caption.text = "Второй шум: один просыпается, бросается в погоню и будит остальных"
	NoiseBus.report(NoiseEvent.Kind.STEP, Vector3(-3.0, 1.0, -1.6))
	await _wait(2.6)
	_walk(dummy, [Vector3(-2.5, 0, 3.2), Vector3(-2.5, 0, 6.6)], 4.0)
	await _wait(3.4)
	if take != _take:
		return
	_caption.text = "Днём за порог не выходят"
	await _wait(4.0)
	_caption.text = "Через 5 секунд прячутся вглубь дома"
	await _wait(4.5)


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


func _walk(dummy: Dummy, points: Array[Vector3], speed: float) -> void:
	var tween: Tween = dummy.create_tween()
	var from: Vector3 = dummy.position
	for point: Vector3 in points:
		tween.tween_property(dummy, ^"position", point, from.distance_to(point) / speed)
		from = point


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
