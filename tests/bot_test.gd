extends Node
## Поведение бота без сети: учебный дом со спящими и церковь ночью.
## Человека изображает обычный Player: его ведут нажатия клавиш, как настоящего.

const CHURCH: PackedScene = preload("res://game/night/test/test_church.tscn")
const BANSHEE: PackedScene = preload("res://game/enemies/banshee/banshee.tscn")
const PLAYER_SCENE: PackedScene = preload("res://game/player/player.tscn")
const STREET: Vector3 = Vector3(-2.5, 0.05, 9.0)
const ROOM: Vector3 = Vector3(-2.5, 0.05, 1.0)

var _failed: int = 0
var _noises: Array[NoiseEvent] = []
var _world: Node3D
var _players: Node3D
var _human: Player
var _bot: Player
var _brain: BotBrain


func _ready() -> void:
	NoiseBus.noise_made.connect(func(noise: NoiseEvent) -> void: _noises.append(noise))
	await _test_follow()
	await _test_quiet_house()
	await _test_waits_for_awake()
	await _test_no_shots_near_sleepers()
	await _test_out_of_ammo()
	await _test_revive()
	await _test_items()
	await _test_gift()
	await _test_bandage()
	await _test_orders()
	await _test_night()
	print("Боты: ", "всё сошлось" if _failed == 0 else "ошибок %d" % _failed)
	get_tree().quit(mini(_failed, 1))


func _test_follow() -> void:
	await _open_house(STREET, STREET + Vector3(8.0, 0.0, 3.0))
	await _wait(4.0)
	_check("бот подошёл к человеку", _gap() < 4.0, true)
	_check("но не вплотную", _gap() > 1.0, true)
	Input.action_press(&"crouch")
	_human.rotation.y = -PI / 2.0
	Input.action_press(&"move_forward")
	await _wait(0.5)
	_noises.clear()
	await _wait(3.0)
	_check("крадётся за крадущимся", _bot.is_crouching, true)
	_check("и не шумит", _noises.size(), 0)
	_check("и не отстаёт", _gap() < 5.0, true)
	Input.action_release(&"crouch")
	await _wait(1.0)
	_check("встаёт вместе с ним", _bot.is_crouching, false)
	Input.action_release(&"move_forward")

	var other: Player = _add_player(2, STREET + Vector3(-9.0, 0.0, 0.0))
	_human.vitals.apply_damage(_make_damage(500.0))
	_human.vitals._die()
	await _wait(5.0)
	_check("ведущий умер: идёт за другим живым", _brain.get_leader(), other)
	_check("дошёл до него", _bot.global_position.distance_to(other.global_position) < 4.0, true)


## Человек уже в доме и просто идёт стоя. Бот всё равно крадётся мимо спящих.
func _test_quiet_house() -> void:
	await _open_house(ROOM, STREET)
	var sleepers: Array[WalkingEnemy] = [
		_world.spawn(EnemyArena.ZOMBIE, Vector3(-4.0, 0.0, 2.5), Enemy.State.SLEEPING),
		_world.spawn(EnemyArena.GHOUL, Vector3(-1.0, 0.0, 2.5), Enemy.State.SLEEPING),
	]
	_give(_bot, &"revolver", 6)
	_noises.clear()
	await _wait(9.0)
	_check("вошёл в дом за человеком", _world.house.contains(_bot.global_position + Vector3.UP), true)
	_check("никого не разбудил", sleepers.all(func(enemy: Enemy) -> bool:
		return enemy.state == Enemy.State.SLEEPING), true)
	_check("не стрелял", _noises.any(func(noise: NoiseEvent) -> bool:
		return noise.kind == NoiseEvent.Kind.REVOLVER), false)
	_check("спящие целы", sleepers.all(func(enemy: Enemy) -> bool:
		return enemy.health == enemy.stats.max_health), true)


func _test_waits_for_awake() -> void:
	await _open_house(STREET + Vector3(-4.0, 0.0, 3.0), STREET + Vector3(-2.0, 0.0, 3.0))
	_give(_bot, &"revolver", 6)
	var enemy: WalkingEnemy = _world.spawn(EnemyArena.ZOMBIE, STREET + Vector3(3.0, 0.0, 0.0), Enemy.State.SLEEPING)
	await _wait(2.0)
	_check("в спящего на виду не стреляет", _bot.inventory.gun.loaded, 6)
	enemy._hearing.wake()
	await _wait(1.5)
	_check("в просыпающегося тоже", _bot.inventory.gun.loaded, 6)
	await _wait(6.0)
	_check("проснувшегося убил", enemy.is_alive(), false)
	_check("человек цел", _human.vitals.health, 100)


## Один враг проснулся, второй спит рядом. Стрелять нельзя, бить можно.
func _test_no_shots_near_sleepers() -> void:
	await _open_house(ROOM, ROOM + Vector3(-1.0, 0.0, 0.0))
	_give(_bot, &"revolver", 6)
	_give(_bot, &"axe")
	_world.spawn(EnemyArena.ZOMBIE, Vector3(4.0, 0.0, -3.0), Enemy.State.SLEEPING)
	var awake: WalkingEnemy = _world.spawn(EnemyArena.ZOMBIE, Vector3(-1.0, 0.0, -2.0), Enemy.State.HUNTING)
	await _wait(9.0)
	_check("рядом спят: ни одного выстрела", _bot.inventory.gun.loaded, 6)
	_check("проснувшегося зарубил", awake.is_alive(), false)


## Кроме револьвера с одним патроном, ничего нет: после выстрела бот дерётся кулаками.
func _test_out_of_ammo() -> void:
	await _open_house(STREET + Vector3(-4.0, 0.0, 3.0), STREET + Vector3(-2.0, 0.0, 3.0))
	_give(_bot, &"revolver", 1)
	var enemy: WalkingEnemy = _world.spawn(EnemyArena.ZOMBIE, STREET + Vector3(3.0, 0.0, 0.0), Enemy.State.HUNTING)
	await _wait(2.5)
	_check("последний патрон потратил", _bot.inventory.gun.loaded, 0)
	_check("перешёл на кулаки", _bot.inventory.selected, 0)
	var health: int = enemy.health
	await _wait(6.0)
	_check("и бьёт ими", not is_instance_valid(enemy) or enemy.health < health, true)


func _test_revive() -> void:
	await _open_house(STREET, STREET + Vector3(6.0, 0.0, 0.0))
	var second: BotBrain = Bots.add_brain(_add_player(-3, STREET + Vector3(7.0, 0.0, 2.0)))
	_human.vitals.apply_damage(_make_damage(500.0))
	_check("человек упал", _human.vitals.is_downed, true)
	await _wait(3.0)
	_check("поднимает один бот, второй не толпится",
		[_brain.job, second.job].count(BotBrain.Job.REVIVE), 1)
	await _wait(6.0)
	_check("человек поднят", [_human.vitals.is_active(), _human.vitals.health], [true, 30])


func _test_items() -> void:
	await _open_house(STREET, STREET + Vector3(2.0, 0.0, 2.0))
	var around: Vector3 = STREET + Vector3(3.0, 0.0, 2.0)
	_drop(&"bandage", around + Vector3(-0.5, 0.0, 1.0))
	_drop(&"ammo_rifle", around + Vector3(0.5, 0.0, 1.0), 5)
	_drop(&"revolver", around)
	_drop(&"ammo_revolver", around + Vector3(0.5, 0.0, -0.5), 12)
	_drop(&"axe", ROOM + Vector3(0.0, 0.0, -2.0))
	_noises.clear()
	await _wait(9.0)
	_check("взял оружие", _bot.inventory.gun != null and _bot.inventory.gun.id == &"revolver", true)
	_check("взял патроны к нему и зарядил", _bot.inventory.gun.loaded + _bot.inventory.count_of(&"ammo_revolver"), 12)
	_check("зарядил", _bot.inventory.gun.loaded, 6)
	_check("чужие патроны и бинт оставил",
		[_bot.inventory.count_of(&"ammo_rifle"), _bot.inventory.count_of(&"bandage")], [0, 0])
	_check("дом не обыскивал", _bot.inventory.melee, null)
	_check("брал тихо", _noises.any(func(noise: NoiseEvent) -> bool:
		return noise.kind == NoiseEvent.Kind.INTERACT_FAST), false)


func _test_gift() -> void:
	await _open_house(STREET, STREET + Vector3(0.0, 0.0, 2.5))
	_give(_human, &"bandage")
	_give(_human, &"axe")
	_give(_bot, &"chainsaw")
	await _wait(1.0)
	_human.rotation.y = atan2(-(_bot.global_position - _human.global_position).x, -(_bot.global_position - _human.global_position).z)
	_human.inventory.select(2)
	_human.dropper.drop_selected()
	await _wait(3.0)
	_check("бинт от игрока взял", _bot.inventory.count_of(&"bandage"), 1)
	_human.rotation.y = atan2(-(_bot.global_position - _human.global_position).x, -(_bot.global_position - _human.global_position).z)
	_human.inventory.select(0)
	_human.dropper.drop_selected()
	await _wait(4.0)
	_check("оружие сменил на подаренное", _bot.inventory.melee.id, &"axe")
	var ground: Array[Node] = get_tree().get_nodes_in_group(WorldItem.GROUP)
	_check("прежнее лежит на земле", ground.map(func(item: WorldItem) -> StringName: return item.stack.id), [&"chainsaw"])


func _test_bandage() -> void:
	await _open_house(STREET, STREET + Vector3(2.0, 0.0, 2.0))
	_give(_bot, &"bandage")
	_bot.vitals.apply_damage(_make_damage(60.0))
	await _wait(5.0)
	_check("перевязался", _bot.vitals.health, 90)


func _test_orders() -> void:
	await _open_house(STREET, STREET + Vector3(2.0, 0.0, 2.0))
	RunState.phase = RunState.Phase.DAY
	await _wait(1.0)
	_press_order()
	var place: Vector3 = _bot.global_position
	_human.global_position += Vector3(-9.0, 0.0, 2.0)
	await _wait(3.0)
	_check("«стой здесь»: стоит", _bot.global_position.distance_to(place) < 1.0, true)
	_press_order()
	await _wait(4.0)
	_check("«за мной»: пришёл", _gap() < 4.0, true)
	var near: Player = _add_player(2, _bot.global_position + Vector3(1.0, 0.0, 0.0))
	near.global_position = _human.global_position + Vector3(8.0, 0.0, 0.0)
	_bot.global_position = near.global_position + Vector3(1.0, 0.0, 0.0)
	await _wait(3.0)
	_check("идёт за тем, кто позвал, а не за ближайшим", _brain.get_leader(), _human)
	RunState.reset()


func _test_night() -> void:
	await _open_church()
	var altar: Altar = get_tree().get_first_node_in_group(Altar.GROUP)
	_give(_bot, &"revolver", 6)
	_give(_bot, &"ammo_revolver", 0, 12)
	RunState.ring_bell()
	(_world.get_node(^"Night/WaveDirector") as WaveDirector).set_physics_process(false)
	await _wait(9.0)
	_check("ночью стоит у алтаря, хотя человек снаружи",
		_bot.global_position.distance_to(altar.global_position) < 4.5, true)
	altar._extinguish_one()
	await _wait(6.0)
	_check("зажёг погасшую свечу", altar.get_lit_count(), 5)
	var enemy: WalkingEnemy = EnemyArena.ZOMBIE.instantiate()
	enemy.position = Vector3(0.0, 0.05, 8.0)
	_world.add_child(enemy)
	enemy.start_night(altar.global_position)
	await _wait(8.0)
	_check("ночного врага убил", enemy.is_alive(), false)
	_check("и вернулся к алтарю", _bot.global_position.distance_to(altar.global_position) < 4.5, true)
	await _check_salt(altar)
	_press_order()
	_human.global_position = Vector3(1.0, 0.05, 3.0)
	await _wait(2.0)
	_check("ночью тоже слушает «стой здесь»", Bots.get_stay_point(_bot) != null, true)
	RunState.reset()


## Соль боту дали игроки. Топором призрака не взять, пока он не пойман.
func _check_salt(altar: Altar) -> void:
	_give(_bot, &"axe")
	_give(_bot, SaltPlacer.SALT)
	_bot.inventory.gun = null
	var ghost: Banshee = BANSHEE.instantiate()
	ghost.position = Vector3(0.0, 0.05, 8.0)
	_world.add_child(ghost)
	ghost.start_night(altar.global_position)
	var was_trapped: bool = false
	for tick: int in 150:
		await _wait(0.1)
		if not is_instance_valid(ghost) or not ghost.is_alive():
			break
		was_trapped = was_trapped or ghost.is_trapped()
	_check("насыпал соль и поймал призрака", was_trapped, true)
	_check("соль потратил", _bot.inventory.count_of(SaltPlacer.SALT), 0)
	_check("ранил призрака в круге", not is_instance_valid(ghost) or ghost.health < ghost.stats.max_health, true)
	if is_instance_valid(ghost):
		ghost.queue_free()
	_bot.vitals.health = _bot.stats.max_health


# ---------- Сцены ----------

func _open_house(human_at: Vector3, bot_at: Vector3) -> void:
	_close()
	_world = EnemyArena.new()
	add_child(_world)
	await (_world as EnemyArena).ready_to_play
	_players = Node3D.new()
	_world.add_child(_players)
	var items := Node3D.new()
	items.name = "Items"
	_world.add_child(items)
	var spawner := WorldItemSpawner.new()
	_world.add_child(spawner)
	spawner.spawn_path = spawner.get_path_to(items)
	_add_team(human_at, bot_at)


func _open_church() -> void:
	_close()
	_world = CHURCH.instantiate()
	add_child(_world)
	_players = _world.get_node(^"Players")
	await TestNavigation.bake(_world)
	RunState.start_run()
	_add_team(Vector3(3.0, 0.05, 14.0), Vector3(0.0, 0.05, 13.0))


func _close() -> void:
	if _world != null:
		_world.free()
	RunState.reset()
	_noises.clear()


func _add_team(human_at: Vector3, bot_at: Vector3) -> void:
	_human = _add_player(1, human_at)
	_bot = _add_player(-2, bot_at)
	_brain = Bots.add_brain(_bot)


func _add_player(id: int, at: Vector3) -> Player:
	var player: Player = PLAYER_SCENE.instantiate()
	player.name = str(id)
	player.position = at
	_players.add_child(player)
	return player


func _give(player: Player, id: StringName, loaded: int = 0, count: int = 1) -> void:
	var stack := ItemStack.create(id, count)
	stack.loaded = loaded
	player.inventory.add(stack)


func _drop(id: StringName, at: Vector3, count: int = 1) -> void:
	WorldItemSpawner.drop(get_tree(), ItemStack.create(id, count), Vector3(at.x, 0.06, at.z))


func _make_damage(amount: float) -> DamageInfo:
	return DamageInfo.create(amount, DamageInfo.Source.ENEMY, Vector3.ZERO, Vector3.ZERO)


func _press_order() -> void:
	var event := InputEventAction.new()
	event.action = &"bot_order"
	event.pressed = true
	Bots._unhandled_input(event)


func _gap() -> float:
	return _human.global_position.distance_to(_bot.global_position)


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds, true, true).timeout


func _check(name_of_check: String, actual: Variant, expected: Variant) -> void:
	if actual != expected:
		_failed += 1
		printerr("НЕ СОШЛОСЬ: %s: получили %s, ждали %s" % [name_of_check, actual, expected])
