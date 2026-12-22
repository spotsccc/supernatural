extends Node3D
## Проверка сна, погони и ночи без окна:
## godot --headless --fixed-fps 60 --path . res://tests/enemy_test.tscn
## С ключом --fixed-fps игровое время идёт быстрее настоящего, поэтому 20 и 60 секунд тишины ждём честно.
## Код выхода 1, если что-то не сошлось.

const S := Enemy.State
const AXE_DAMAGE: float = 60.0


## Игрок для врагов: лежит в группе players, считает полученный урон.
class FakePlayer extends CharacterBody3D:
	var damage_taken: float = 0.0
	var hits: int = 0

	func _init() -> void:
		var shape := CollisionShape3D.new()
		shape.shape = CapsuleShape3D.new()
		shape.position.y = 1.0
		add_child(shape)
		add_to_group(&"players")

	func apply_damage(info: DamageInfo) -> void:
		damage_taken += info.amount
		hits += 1


class FakeVitals extends Node:
	var is_downed: bool = false
	var is_dead: bool = false


var _failed: int = 0
var _arena: EnemyArena
var _screams: int = 0


func _ready() -> void:
	NoiseBus.noise_made.connect(func(noise: NoiseEvent) -> void:
		_screams += int(noise.kind == NoiseEvent.Kind.SCREAM))
	for test: Callable in [
		_test_three_quiet_kills, _test_chain, _test_merge_and_calm, _test_loud_shot,
		_test_quiet_kill_while_waking, _test_wound_wakes, _test_hunt_and_attack, _test_threshold,
		_test_hunting_calm, _test_ghoul, _test_night, _test_knock_and_death,
	]:
		await _start()
		await test.call()
	print("Враги: ", "всё сошлось" if _failed == 0 else "ошибок %d" % _failed)
	get_tree().quit(mini(_failed, 1))


## Трое с топорами одновременно бьют трёх спящих в голову. Четвёртый только настораживается.
func _test_three_quiet_kills() -> void:
	var victims: Array[WalkingEnemy] = [
		_zombie(Vector3(-3.5, 0, -3)), _zombie(Vector3(-1.5, 0, -3)), _zombie(Vector3(-2.5, 0, -0.5))]
	var neighbor: WalkingEnemy = _zombie(Vector3(-1.5, 0, 2.5))
	for i: int in 3:
		_axe(victims[i], "Head")
		await _wait(0.25)  # люди не попадают кадр в кадр
	for victim: WalkingEnemy in victims:
		_check("спящий убит одним ударом в голову", victim.state, S.DEAD)
	await _wait(3.0)
	_check("сосед только насторожен", neighbor.state, S.ALERTED)
	_check("никто не закричал", _screams, 0)
	await _wait(20.0)
	_check("сосед снова спит", neighbor.state, S.SLEEPING)


## Два шума подряд будят ближнего, его крик будит второго, крик второго — третьего.
func _test_chain() -> void:
	var near: WalkingEnemy = _zombie(Vector3(-3.0, 0, -3))
	var middle: WalkingEnemy = _zombie(Vector3(-1.0, 0, 0.5))
	var far: WalkingEnemy = _zombie(Vector3(-0.5, 0, 3))
	NoiseBus.report(NoiseEvent.Kind.MELEE, Vector3(-3.0, 1.0, -2.0))
	await _wait(0.1)
	_check("первый шум настораживает двоих", [near.state, middle.state, far.state], [S.ALERTED, S.ALERTED, S.SLEEPING])
	await _wait(1.1)
	NoiseBus.report(NoiseEvent.Kind.STEP, Vector3(-3.0, 1.0, -2.0))
	await _wait(0.1)
	_check("второй шум будит ближнего", [near.state, middle.state], [S.WAKING, S.ALERTED])
	await _wait(1.8)
	_check("2 секунды ещё не прошли", [near.state, _screams], [S.WAKING, 0])
	await _wait(0.3)
	_check("крик будит второго", [near.state, middle.state, _screams], [S.HUNTING, S.WAKING, 1])
	_check("дальний насторожился от крика", far.state, S.ALERTED)
	await _wait(4.5)
	_check("проснулся весь дом", [near.state, middle.state, far.state, _screams], [S.HUNTING, S.HUNTING, S.HUNTING, 3])


func _test_merge_and_calm() -> void:
	var enemy: WalkingEnemy = _zombie(Vector3(-3, 0, -3))
	for i: int in 5:
		NoiseBus.report(NoiseEvent.Kind.MELEE, Vector3(-3, 1, -1))
		await _wait(0.19)
	_check("удары за секунду — один шум", enemy.state, S.ALERTED)
	await _wait(18.0)
	_check("ещё насторожен", enemy.state, S.ALERTED)
	await _wait(2.5)
	_check("20 с тишины — уснул", enemy.state, S.SLEEPING)


func _test_loud_shot() -> void:
	var near: WalkingEnemy = _zombie(Vector3(-3, 0, -3))
	var far: WalkingEnemy = _zombie(Vector3(4.0, 0, -2))
	NoiseBus.report(NoiseEvent.Kind.REVOLVER, Vector3(-4.0, 1.0, 3.0))
	_check("выстрел рядом будит сразу, далеко настораживает", [near.state, far.state], [S.WAKING, S.ALERTED])


func _test_quiet_kill_while_waking() -> void:
	var enemy: WalkingEnemy = _zombie(Vector3(-3, 0, -3))
	NoiseBus.report(NoiseEvent.Kind.REVOLVER, Vector3(-3, 1, -1))
	await _wait(1.5)
	_axe(enemy, "Head")
	await _wait(2.0)
	_check("убит до крика", [enemy.state, _screams], [S.DEAD, 0])


func _test_wound_wakes() -> void:
	var enemy: WalkingEnemy = _zombie(Vector3(-3, 0, -3))
	_axe(enemy, "Chest")
	_check("раненый просыпается", [enemy.state, enemy.health], [S.WAKING, 40])


func _test_hunt_and_attack() -> void:
	var enemy: WalkingEnemy = _zombie(Vector3(3.5, 0, -3))
	var player: FakePlayer = _player(Vector3(-3.5, 0, -3))
	enemy.state = S.HUNTING
	await _wait(1.8)
	var start: Vector3 = enemy.global_position
	await _wait(1.0)
	_check_near("скорость зомби 2,5 м/с", start.distance_to(enemy.global_position), 2.5, 0.4)
	await _wait(5.0)
	_check("обошёл перегородку через проём", enemy.global_position.distance_to(player.global_position) < 1.7, true)
	player.hits = 0
	await _wait(6.0)
	_check_near("удар раз в 1,5 с", player.hits, 4.0, 0.5)
	_check("урон 20", player.damage_taken / 20.0 == roundf(player.damage_taken / 20.0), true)
	var vitals := FakeVitals.new()
	vitals.name = "Vitals"
	vitals.is_downed = true
	player.add_child(vitals)
	await _wait(1.0)
	player.hits = 0
	await _wait(3.0)
	_check("лежачего не бьёт", player.hits, 0)
	player.queue_free()
	await _wait(0.5)
	_check("пережил выход игрока", enemy.state, S.HUNTING)


## Днём не выходит, достаёт на метр за дверь, через 5 с прячется туда, где с улицы не видно.
func _test_threshold() -> void:
	var enemy: WalkingEnemy = _zombie(Vector3(-2.5, 0, 0))
	var player: FakePlayer = _player(EnemyArena.DOOR + Vector3(0, 0, 0.8))
	enemy.state = S.HUNTING
	await _wait(3.8)
	_check("бьёт стоящего за дверью", player.hits > 0, true)
	player.global_position = EnemyArena.DOOR + Vector3(0, 0, 1.3)
	await _wait(0.6)
	player.hits = 0
	var is_out: bool = false
	for i: int in 30:
		await _wait(0.1)
		is_out = is_out or not _arena.house.contains(enemy.global_position)
	_check("дальше метра не достаёт", player.hits, 0)
	# Дорога до укрытия бывает разной длины.
	var eye: Vector3 = player.global_position + Vector3.UP * 1.5
	var is_hidden: bool = false
	for i: int in 120:
		await _wait(0.1)
		is_hidden = enemy.is_wall_between(eye, enemy.global_position + Vector3.UP * 1.4)
		if is_hidden:
			break
	_check("спрятался", is_hidden, true)
	await _wait(6.0)
	for side: float in [-0.3, 0.0, 0.3]:
		var edge: Vector3 = enemy.global_position + Vector3(side, 1.4, 0.0)
		_check("из укрытия не торчит, край %.1f" % side, enemy.is_wall_between(eye, edge), true)
	_check("порог не переступал", is_out or not _arena.house.contains(enemy.global_position), false)
	player.global_position = Vector3(-2.5, 0, 0)
	await _wait(4.0)
	_check("вошедшего снова атакует", player.hits > 0, true)


func _test_hunting_calm() -> void:
	var enemy: WalkingEnemy = _zombie(Vector3(-3, 0, -3))
	enemy.state = S.HUNTING
	await _wait(58.0)
	_check("погоня ещё идёт", enemy.state, S.HUNTING)
	await _wait(3.0)
	_check("60 с тишины — уснул", enemy.state, S.SLEEPING)


func _test_ghoul() -> void:
	var enemy: WalkingEnemy = _arena.spawn(EnemyArena.GHOUL, Vector3(0, 0, 17), S.HUNTING)
	enemy.start_night(Vector3(0, 0, 6))
	var widest: float = 0.0
	var start: float = enemy.global_position.z
	for i: int in 10:
		await _wait(0.1)
		widest = maxf(widest, absf(enemy.global_position.x))
	_check("вурдалак петляет", widest > 0.3, true)
	_check_near("и быстро приближается", start - enemy.global_position.z, 5.0, 1.0)
	var player: FakePlayer = _player(Vector3(3, 0, 8))
	await _wait(1.5)
	player.hits = 0
	player.damage_taken = 0.0
	await _wait(4.0)
	_check_near("удар раз в 0,8 с", player.hits, 5.0, 0.5)
	_check_near("урон 12", player.damage_taken, player.hits * 12.0, 0.1)
	_revolver(enemy, "Head")
	_check("одна пуля в голову", enemy.state, S.DEAD)


func _test_night() -> void:
	var altar := Vector3(8, 0, 12)
	var enemy: WalkingEnemy = _zombie(Vector3(-2.5, 0, 2))
	enemy.start_night(EnemyArena.DOOR + Vector3(0, 0, 4))
	_check("ночью встаёт без крика", [enemy.state, _screams], [S.HUNTING, 0])
	await _wait(5.0)
	_check("ночью порог не держит", _arena.house.contains(enemy.global_position), false)
	enemy.start_night(altar)
	await _wait(8.0)
	_check("дошёл до алтаря и стоит", _flat(enemy.global_position, altar) < 2.2, true)
	var player: FakePlayer = _player(altar + Vector3(-4, 0, 0))
	await _wait(3.0)
	_check("отвлёкся на близкого игрока", player.hits > 0, true)
	player.global_position = altar + Vector3(-20, 0, -6)
	enemy.start_night(altar)
	await _wait(3.0)
	_check("гонится ещё 6 с", _flat(enemy.global_position, altar) > 4.0, true)
	player.global_position = Vector3(-14, 0, -8)
	await _wait(12.0)
	_check("вернулся к алтарю", _flat(enemy.global_position, altar) < 2.2, true)
	player.global_position = altar + Vector3(-7, 0, 0)
	var info := DamageInfo.create(10.0, DamageInfo.Source.REVOLVER, enemy.global_position + Vector3.UP, Vector3.RIGHT)
	info.attacker_id = player.name.to_int()
	enemy.apply_damage(info)
	await _wait(2.0)
	_check("пошёл за тем, кто ранил", _flat(enemy.global_position, altar) > 2.5, true)


func _test_knock_and_death() -> void:
	var enemy: WalkingEnemy = _zombie(Vector3(4.0, 0, -2))
	enemy.state = S.HUNTING
	for i: int in 3:
		var info := DamageInfo.create(1.0, DamageInfo.Source.OTHER, enemy.global_position + Vector3.UP, Vector3.RIGHT)
		enemy.apply_damage(info)
	await _wait(1.0)
	_check("отбрасывание не уносит сквозь стену", _arena.house.contains(enemy.global_position), true)
	enemy.take_damage(999)
	await _wait(0.5)
	_check("труп стал тряпичной куклой", (enemy.get_node(^"Body") as ZombieBody).is_ragdoll(), true)


# --- Помощники ---

func _start() -> void:
	if _arena != null:
		_arena.queue_free()
	for player: Node in get_tree().get_nodes_in_group(&"players"):
		player.queue_free()
	await get_tree().physics_frame
	await get_tree().physics_frame
	_screams = 0
	_arena = EnemyArena.new()
	add_child(_arena)
	await _arena.ready_to_play


func _zombie(at: Vector3) -> WalkingEnemy:
	return _arena.spawn(EnemyArena.ZOMBIE, at, S.SLEEPING)


func _player(at: Vector3) -> FakePlayer:
	var player := FakePlayer.new()
	player.name = str(-100 - get_child_count())
	player.position = at
	add_child(player)
	return player


## Удар топором: урон через хитбокс и шум удара, как у настоящего оружия.
func _axe(enemy: WalkingEnemy, part: String) -> void:
	_hit(enemy, part, AXE_DAMAGE, DamageInfo.Source.AXE)
	NoiseBus.report(NoiseEvent.Kind.MELEE, enemy.global_position + Vector3.UP)


func _revolver(enemy: WalkingEnemy, part: String) -> void:
	_hit(enemy, part, 25.0, DamageInfo.Source.REVOLVER)


func _hit(enemy: WalkingEnemy, part: String, amount: float, source: DamageInfo.Source) -> void:
	var hitbox: Hitbox = enemy.find_child("Hitbox_" + part, true, false).get_node(^"Box")
	hitbox.apply_damage(DamageInfo.create(amount, source, hitbox.global_position, Vector3.FORWARD))


func _wait(seconds: float) -> void:
	for i: int in roundi(seconds * Engine.physics_ticks_per_second):
		await get_tree().physics_frame


func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _check_near(name_of_check: String, actual: float, expected: float, tolerance: float) -> void:
	if absf(actual - expected) > tolerance:
		_failed += 1
		printerr("НЕ СОШЛОСЬ: %s: получили %.2f, ждали %.2f" % [name_of_check, actual, expected])


func _check(name_of_check: String, actual: Variant, expected: Variant) -> void:
	if actual != expected:
		_failed += 1
		printerr("НЕ СОШЛОСЬ: %s: получили %s, ждали %s" % [name_of_check, actual, expected])
