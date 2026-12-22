extends Node
## Проверка движения одного игрока без сети: скорости, выносливость, шум, поза, бот.

class FakeEnemy extends Enemy:
	pass

const ARENA: PackedScene = preload("res://tests/arena.tscn")

var _failed: int = 0
var _noises: Array[NoiseEvent.Kind] = []
var _arena: TestArena
var _player: Player


func _ready() -> void:
	NoiseBus.noise_made.connect(func(noise: NoiseEvent) -> void: _noises.append(noise.kind))
	_arena = ARENA.instantiate()
	add_child(_arena)
	_player = _arena.get_node(^"Players/1")
	await _wait(0.3)
	await _test_speeds()
	await _test_dodge()
	await _test_stamina()
	await _test_low_ceiling()
	await _test_bot()
	await _test_body()
	_test_ping()
	print("Игрок: ", "всё сошлось" if _failed == 0 else "ошибок %d" % _failed)
	get_tree().quit(mini(_failed, 1))


func _test_speeds() -> void:
	_check("шаг 4 м/с", await _measure([&"move_forward"]), 4.0)
	_check("от шага только шум шага", _only(NoiseEvent.Kind.STEP), true)
	_check("бег 6,5 м/с", await _measure([&"move_forward", &"sprint"]), 6.5)
	_check("от бега шум бега", NoiseEvent.Kind.RUN in _noises, true)
	_check("крадучись 2 м/с", await _measure([&"move_forward", &"crouch"]), 2.0)
	_check("крадучись тихо", _noises.is_empty(), true)
	_check("назад не бегают", await _measure([&"move_back", &"sprint"]), 4.0)
	Input.action_press(&"jump")
	await _wait(0.1)
	Input.action_release(&"jump")
	_check("прыжок шумит", NoiseEvent.Kind.JUMP in _noises, true)
	await _wait(1.2)


## Рывок — кнопка бега вместе с шагом вбок. Два подряд, силы не тратит.
func _test_dodge() -> void:
	_player.vitals.stamina = 100.0
	_noises.clear()
	var steps: Array[float] = []
	for i: int in 3:
		steps.append(await _dodge(&"move_right"))
	_check("рывок вправо на 2 м, третий подряд не выходит",
		[absf(steps[0] - 2.2) < 0.35, absf(steps[1] - 2.2) < 0.35, steps[2] < 1.5], [true, true, true])
	_check("рывок не тратит силы и слышен как бег",
		[_player.vitals.stamina, NoiseEvent.Kind.RUN in _noises], [100.0, true])
	await _wait(3.2)
	_check("рывок влево", await _dodge(&"move_left") < -1.8, true)
	await _wait(1.6)
	# Бежал наискосок и отпустил «вперёд»: это не рывок.
	for action: StringName in [&"move_forward", &"move_right", &"sprint"]:
		Input.action_press(action)
	await _wait(0.3)
	Input.action_release(&"move_forward")
	await _wait(0.1)
	_check("отпустил «вперёд» — не рванул", _player.dodger.charges.left, 2)
	Input.action_release(&"sprint")
	Input.action_release(&"move_right")
	await _wait(1.2)


## На сколько метров вправо унесло за нажатие.
func _dodge(side: StringName) -> float:
	var start: Vector3 = _player.global_position
	Input.action_press(side)
	Input.action_press(&"sprint")
	await _wait(0.25)
	Input.action_release(side)
	Input.action_release(&"sprint")
	await _wait(0.2)
	return (_player.global_position - start).dot(_player.global_basis.x)


func _test_stamina() -> void:
	var vitals: Vitals = _player.vitals
	vitals.stamina = 100.0
	_check("взмах топора тратит 40", [vitals.try_spend_stamina(40.0), vitals.stamina], [true, 60.0])
	await _wait(0.8)
	_check("первую секунду не возвращается", vitals.stamina, 60.0)
	await _wait(1.2)
	_check("потом по 20 в секунду", absf(vitals.stamina - 80.0) < 3.0, true)
	vitals.stamina = 60.0
	Input.action_press(&"move_forward")
	Input.action_press(&"sprint")
	await _wait(1.0)
	_check("бег тратит 30 в секунду", absf(vitals.stamina - 30.0) < 1.5, true)
	await _wait(1.2)
	_check("на нуле бег кончается", [_player.is_sprinting, vitals.is_exhausted], [false, true])
	_check("без сил не взмахнуть", vitals.try_spend_stamina(25.0), false)
	Input.action_release(&"sprint")
	Input.action_release(&"move_forward")


func _test_low_ceiling() -> void:
	Input.action_press(&"crouch")
	await _wait(0.3)
	var ceiling := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(3.0, 0.2, 3.0)
	shape.shape = box
	ceiling.add_child(shape)
	_arena.add_child(ceiling)
	ceiling.global_position = _player.global_position + Vector3.UP * 1.5
	Input.action_release(&"crouch")
	await _wait(0.2)
	_check("под низким потолком не встать", _player.is_crouching, true)
	ceiling.free()
	await _wait(0.2)
	_check("без потолка встаёт", _player.is_crouching, false)


func _test_bot() -> void:
	var bot: Player = _arena.add_player(-1)
	await _wait(0.2)
	_check("бот не перехватывает экран", [bot.is_local_human(), bot.has_node(^"Hud")], [false, false])
	var start: Vector3 = bot.global_position
	bot.move_input = Vector2(0.0, -1.0)
	await _wait(1.0)
	_check("бот идёт по намерениям", absf(bot.global_position.distance_to(start) - 4.0) < 0.5, true)
	bot.vitals.apply_damage(DamageInfo.create(200.0, DamageInfo.Source.ENEMY, Vector3.ZERO, Vector3.ZERO))
	_check("бот падает", bot.vitals.is_downed, true)
	bot.move_input = Vector2.ZERO
	bot.queue_free()


## Тело напарника: движение по состоянию, кисть на рукояти, своё тело даёт только тень.
func _test_body() -> void:
	var mate: Player = _arena.add_player(-2)
	mate.position = _player.position + Vector3(8.0, 0.0, 0.0)
	var body: PlayerBody = mate.get_node(^"Body")
	await _wait(0.3)
	_check("стоит", body.get_role(), PlayerBody.IDLE)
	mate.move_input = Vector2(0.0, -1.0)
	await _wait(0.6)
	_check("идёт", body.get_role(), PlayerBody.WALK)
	mate.wants_sprint = true
	await _wait(0.6)
	_check("бежит", body.get_role(), PlayerBody.RUN)
	mate.wants_sprint = false
	mate.wants_crouch = true
	await _wait(0.6)
	_check("крадётся", body.get_role(), PlayerBody.CROUCH_WALK)
	mate.wants_crouch = false
	mate.move_input = Vector2.ZERO

	for id: StringName in [&"shotgun", &"revolver"]:
		mate.inventory.take_slot(ItemData.Slot.GUN)
		mate.inventory.add(ItemStack.create(id))
		mate.inventory.selected = 1
		await _wait(0.8)
		_check("кисть на рукояти: %s" % id, await _get_grip_gap(mate) < 0.03, true)
		_check("рука от первого лица скрыта: %s" % id, _get_grip(mate).visible, false)
	mate.vitals.apply_damage(DamageInfo.create(200.0, DamageInfo.Source.ENEMY, Vector3.ZERO, Vector3.ZERO))
	await _wait(0.3)
	_check("лежит раненый", body.get_role(), PlayerBody.DOWNED_IDLE)
	mate.move_input = Vector2(0.0, -1.0)
	await _wait(0.6)
	_check("ползёт", body.get_role(), PlayerBody.CRAWL)
	mate.vitals.set_reviver(1)
	await _wait(0.1)
	_check("поднимает напарника", (_player.get_node(^"Body") as PlayerBody).get_role(), PlayerBody.REVIVE)
	mate.vitals.bleedout_left = 0.01
	mate.vitals.set_reviver(0)
	await _wait(0.2)
	_check("умер лёжа, не вставая", body.get_role(), PlayerBody.DEATH_DOWNED)
	var shadow_only := GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	_check("от своего тела только тень", _get_body_mesh(_player).cast_shadow, shadow_only)
	_check("тело напарника видно", _get_body_mesh(mate).cast_shadow != shadow_only, true)
	mate.queue_free()


func _get_body_mesh(player: Player) -> MeshInstance3D:
	return player.get_node(^"Body").find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D


func _get_grip(player: Player) -> Node3D:
	return (player.get_node(^"Head/Camera3D/Weapon") as Weapon).get_model().get_node(^"Hand") as Node3D


## Насколько запястье далеко от места, где ему положено держать оружие.
func _get_grip_gap(player: Player) -> float:
	var skeleton: Skeleton3D = player.get_node(^"Body").find_children("*", "Skeleton3D", true, false)[0]
	# Позу после модификаторов скелет отдаёт только внутри своего обновления.
	await skeleton.skeleton_updated
	var wrist: Vector3 = skeleton.global_transform * skeleton.get_bone_global_pose(skeleton.find_bone(&"RightHand")).origin
	return wrist.distance_to(_get_grip(player).global_transform * PlayerAim.WRIST_OFFSET)


func _test_ping() -> void:
	var eyes: Transform3D = _player.get_eyes()
	var point: Vector3 = eyes.origin - eyes.basis.z * 10.0
	point.y = 0.06
	var item: WorldItem = WorldItemSpawner.drop(get_tree(), ItemStack.create(&"bandage"), point)
	_player.pinger.ping()
	_check("мимо цели метки нет", _player.pinger.target, null)
	_player.get_node(^"Head").look_at(point)
	_player.pinger.ping()
	_check("метка встаёт на предмет", _player.pinger.target, item)
	var enemy := FakeEnemy.new()
	_arena.add_child(enemy)
	enemy.global_position = eyes.origin + eyes.basis.x * 8.0 - Vector3.UP * eyes.origin.y
	_player.get_node(^"Head").look_at(enemy.global_position + Vector3.UP * 1.5)
	_player.pinger.ping()
	_check("новая метка на враге заменяет старую", _player.pinger.target, enemy)


## Средняя скорость за секунду после разгона, округлённая до 0,5: замер ошибается на кадр.
func _measure(actions: Array[StringName]) -> float:
	for action: StringName in actions:
		Input.action_press(action)
	await _wait(0.4)
	_noises.clear()
	var start: Vector3 = _player.global_position
	var frames: int = 60
	for i in frames:
		await get_tree().physics_frame
	var speed: float = _player.global_position.distance_to(start) * Engine.physics_ticks_per_second / frames
	for action: StringName in actions:
		Input.action_release(action)
	return snappedf(speed, 0.5)


func _only(kind: NoiseEvent.Kind) -> bool:
	return not _noises.is_empty() and _noises.all(func(made: NoiseEvent.Kind) -> bool: return made == kind)


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds, true, true).timeout


func _check(name_of_check: String, actual: Variant, expected: Variant) -> void:
	if actual != expected:
		_failed += 1
		printerr("НЕ СОШЛОСЬ: %s: получили %s, ждали %s" % [name_of_check, actual, expected])
