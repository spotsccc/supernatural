extends Node
## Все пробные сцены: команда на местах, снаряжение по доле добычи, враги те, что обещаны,
## сильный враг приходит по колоколу, после итогов проба начинается заново.
## Именем сцены после «--» можно проверить только её.

const FOLDER: String = "res://game/playtest/"
const HOUSES: Array[String] = ["loot_house", "loot_big_house"]
const CHURCHES: Array[String] = ["church_80", "church_40"]
const FIGHTS: Array[String] = ["ghost_80", "ghost_40", "butcher_80", "butcher_40"]

var _failed: int = 0
var _scene: String
var _town: Town
var _playtest: Playtest


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().current_scene = null
	await get_tree().process_frame
	var only: PackedStringArray = OS.get_cmdline_user_args()
	if only.is_empty() or "playtest" in only:
		await _test_template()
	for scene: String in HOUSES + CHURCHES + FIGHTS:
		if not only.is_empty() and scene not in only:
			continue
		_scene = scene
		get_tree().change_scene_to_file(FOLDER + scene + ".tscn")
		await get_tree().scene_changed
		await _open()
		_test_team()
		if scene in HOUSES:
			await _test_house()
		else:
			_test_loot()
			await _test_night()
	print("Пробные сцены: %s" % ("всё сошлось" if _failed == 0 else "ошибок %d" % _failed))
	get_tree().quit(mini(_failed, 1))


## Заготовку легко запустить по ошибке: она должна открыть пробу, а не упасть.
func _test_template() -> void:
	_scene = "playtest"
	get_tree().change_scene_to_file(FOLDER + "playtest.tscn")
	await get_tree().scene_changed
	await get_tree().scene_changed
	_check("открылась проба дома", get_tree().current_scene.scene_file_path, Playtest.DEFAULT_SCENE)
	await _open()
	_test_team()


func _open() -> void:
	_town = get_tree().current_scene as Town
	_playtest = _town.get_node(^"Playtest")
	await _wait(1.5)


func _test_team() -> void:
	_check("в команде", _playtest.team.size(), _playtest.setup.bots + 1)
	_check("первым идёт человек", _playtest.team[0].is_local_human(), true)
	var map: RID = _playtest.team[0].get_world_3d().navigation_map
	for player: Player in _playtest.team:
		var here: Vector3 = player.global_position
		var ground: Vector3 = NavigationServer3D.map_get_closest_point(map, here)
		_check("%s стоит на полу, а не в мебели" % player.name, here.distance_to(ground) < 0.5, true)


func _test_house() -> void:
	var house: House = _playtest.house
	var human: Player = _playtest.team[0]
	var door: Vector3 = house.global_transform * house.bounds.get_center()
	_check("человек снаружи", house.contains(human.global_position + Vector3.UP), false)
	_check("человек смотрит на дом", rad_to_deg((-human.global_basis.z).angle_to(BotMover.flat(door - human.global_position))) < 30.0, true)
	var plan: TownPlan = _town.plan
	var order: int = TownPlan.BIG if house.name == &"BigHouse" else (house.get_node(^"Interior") as HouseInterior).order
	var enemies: int = _town.get_node(^"Enemies").get_child_count()
	_check("спящие только в этом доме", enemies, plan.sleepers[order].x + plan.sleepers[order].y)
	_check("вещи дома на месте", _playtest._items_total, plan.loot[order].size())
	_check("время стоит", RunState.phase_time, 0.0)
	# Проходим дом мгновенно: забираем одну вещь и выходим.
	var outside: Vector3 = human.global_position
	human.global_position = NavigationServer3D.map_get_closest_point(human.get_world_3d().navigation_map, door)
	await _wait(1.0)
	for item: Node in get_tree().get_nodes_in_group(WorldItem.GROUP):
		if _playtest._is_in_house(item as Node3D):
			item.free()
			break
	human.global_position = outside
	await _wait(0.5)
	_check("счёт после выхода", "вынесли 1 из %d" % plan.loot[order].size() in (_playtest.get_node(^"Label") as Label).text, true)


## На руках и на полу вместе ровно столько, сколько обещает доля.
func _test_loot() -> void:
	var expected: Dictionary[StringName, int] = _playtest.setup.get_loot(Town.STATS)
	var found: Dictionary[StringName, int] = {}
	var stacks: Array[ItemStack] = []
	for player: Player in _playtest.team:
		for i in Inventory.SLOTS:
			stacks.append(player.inventory.get_slot(i))
	for item: Node in get_tree().get_nodes_in_group(WorldItem.GROUP):
		if (item as Node3D).global_position.distance_to(_playtest.team[0].global_position) < 5.0:
			stacks.append((item as WorldItem).stack)
	for stack: ItemStack in stacks:
		if stack != null:
			found[stack.id] = found.get(stack.id, 0) + stack.count
			if stack.loaded > 0:
				var ammo: StringName = Arsenal.BY_ITEM[stack.id].ammo_id
				found[ammo] = found.get(ammo, 0) + stack.loaded
	for id: StringName in expected:
		_check("предмет %s" % id, found.get(id, 0), expected[id])
	_check("лишних предметов нет", found.size(), expected.size())
	_check("у человека винтовка", _playtest.team[0].inventory.gun.id, &"rifle")


func _test_night() -> void:
	var setup: PlaytestSetup = _playtest.setup
	var total: int = Town.STATS.zombies + Town.STATS.ghouls
	if not setup.only_strong_enemy:
		_check("недобитых", _get_enemies().size(), total - roundi(total * setup.day_kills_share))
	_check("сначала сумерки", RunState.phase, RunState.Phase.DUSK)
	(_town.get_node(^"Night/Bell0") as Bell).interact(_playtest.team[0], false)
	await _wait(1.0)
	if not setup.only_strong_enemy:
		_check("колокол начал первую волну", RunState.phase, RunState.Phase.WAVE_1)
		return
	_check("сразу последняя волна", RunState.phase, RunState.Phase.WAVE_3)
	_check("враг один", _get_enemies().size(), 1)
	var enemy: Enemy = _get_enemies()[0]
	_check("враг тот самый", enemy is Banshee, setup.strong_enemy == PlaytestSetup.Foe.GHOST)
	enemy.free()
	await _wait(0.2)
	_check("без врага наступает рассвет", RunState.outcome, RunState.Outcome.VICTORY)
	await _wait(Network.SETTINGS.results_delay + 0.5)
	_check("итоги открыты", get_tree().paused, true)
	RunLoader.return_to_lobby()
	await RunLoader.menu_opened
	await _open()
	_check("проба началась заново", RunState.phase, RunState.Phase.DUSK)
	_check("команда снова собрана", _playtest.team.size(), setup.bots + 1)


func _get_enemies() -> Array[Node]:
	return get_tree().get_nodes_in_group(Enemy.GROUP).filter(func(node: Node) -> bool:
		return (node as Enemy).is_alive() and not node.is_queued_for_deletion())


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds, true, true).timeout


func _check(name_of_check: String, actual: Variant, expected: Variant) -> void:
	if actual != expected:
		_failed += 1
		printerr("НЕ СОШЛОСЬ: %s, %s: получили %s, ждали %s" % [_scene, name_of_check, actual, expected])
