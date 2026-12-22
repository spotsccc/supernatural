extends Node
## Настоящий город: лобби с одним человеком, три бота, дома, церковь и первая волна.
## Ночь до финала проверяет bot_run_test, а забег целиком — tests/balance.
## Человека ведут по сетке нажатия клавиш: он обходит два дома и бьёт в колокол. Ночью он не воюет.
## Аргумент verbose печатает ход забега. Части houses и night можно гонять порознь и одновременно.

const HOUSES: int = 2
const WALK_LIMIT: float = 90.0

var _failed: int = 0
var _town: Town
var _outcome: RunState.Outcome = RunState.Outcome.NONE
var _night_time: float = 0.0
var _human: Player
var _only_houses: bool = "houses" in OS.get_cmdline_user_args()
var _only_night: bool = "night" in OS.get_cmdline_user_args()
var _is_verbose: bool = "verbose" in OS.get_cmdline_user_args()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().current_scene = null
	await get_tree().process_frame
	_check("лобби открыто", Network.host_game(), OK)
	RunLoader.start_run()
	await RunLoader.run_started
	_town = get_tree().current_scene as Town
	_human = _town.get_node(^"Players/1")
	RunState.run_finished.connect(func(outcome: RunState.Outcome) -> void: _outcome = outcome)
	await _wait(1.0)  # после загрузки ещё собирается сетка пути и ставится алтарь
	_check("в забеге четверо", get_tree().get_nodes_in_group(Player.GROUP).size(), 4)
	_check("трое из них боты", _get_bots().size(), 3)

	Input.action_press(&"crouch")
	for interior: HouseInterior in _town.get_interiors().slice(0, 0 if _only_night else HOUSES):
		var sleepers: Array[Enemy] = _get_sleepers(interior.get_parent() as House)
		var inside: Vector3 = _get_middle(interior.get_parent() as House)
		await _walk_to(inside)
		await _wait(8.0)
		var house: House = interior.get_parent() as House
		_check("в доме «%s» есть спящие" % interior.title, sleepers.is_empty(), false)
		_check("боты рядом в доме «%s»" % interior.title, _are_bots_near(), true)
		await _shut_bots_out(interior)
		_check("боты сами открыли двери дома «%s»" % interior.title, _are_bots_near(), true)
		_check("в доме «%s» никто не проснулся" % interior.title, sleepers.all(func(enemy: Enemy) -> bool:
			return enemy.state == Enemy.State.SLEEPING), true)
		_print_state(house.name)
	Input.action_release(&"crouch")
	if _only_houses:
		_finish()
		return

	var altar: Altar = get_tree().get_first_node_in_group(Altar.GROUP)
	await _walk_to(altar.global_position + altar.global_basis.z * 2.5)
	await _wait(12.0)
	_print_state("церковь")
	_check("все в церкви", get_tree().get_nodes_in_group(Player.GROUP).all(NightPlayers.is_on_grounds), true)
	# Дома команда не обыскивала, а с кулаками против пачек ночи не дерутся.
	for bot: Player in _get_bots():
		bot.inventory.add(ItemStack.create(&"axe", 1))
	(_town.get_node(^"Night/Bell0") as Bell).interact(_human, false)
	_check("колокол начал ночь", RunState.phase, RunState.Phase.WAVE_1)
	# Если все упадут, игра сама уйдёт в меню, поэтому следим и за объявлением итога.
	while _outcome == RunState.Outcome.NONE and RunState.phase == RunState.Phase.WAVE_1:
		_night_time = RunState.night_time
		await _wait(1.0)
		if roundi(_night_time) % 10 == 0:
			_print_state("ночь")
	# Команда здесь с одними топорами и может не устоять. Важно, что враги дошли до церкви и боты дрались.
	_check("в первой волне боты кого-то убили", Array(RunStats.kills).max() > 0, true)
	_finish()


func _finish() -> void:
	print("Забег в городе: %s, итог %s на %d-й секунде ночи" % [
		"всё сошлось" if _failed == 0 else "ошибок %d" % _failed,
		RunState.Outcome.keys()[_outcome], roundi(_night_time)])
	get_tree().quit(mini(_failed, 1))


func _get_bots() -> Array[Player]:
	var bots: Array[Player] = []
	for node: Node in get_tree().get_nodes_in_group(BotBrain.GROUP):
		bots.append(node.get_parent() as Player)
	return bots


## Рядом и на виду, а не за стеной. Последний в цепочке может остаться в открытых дверях.
func _are_bots_near() -> bool:
	return _get_bots().all(_is_near)


func _is_near(bot: Player) -> bool:
	var query := PhysicsRayQueryParameters3D.create(
		bot.get_eyes().origin, _human.get_eyes().origin, 1, Player.get_all_rids(get_tree()))
	return bot.global_position.distance_to(_human.global_position) < 6.0 \
		and bot.get_world_3d().direct_space_state.intersect_ray(query).is_empty()


## Боты остаются на улице, а все двери дома закрыты: к человеку надо пройти самим.
func _shut_bots_out(interior: HouseInterior) -> void:
	var threshold: Transform3D = interior.global_transform * interior.thresholds[interior.front_threshold]
	var outside: Vector3 = threshold.origin + (threshold.origin - _human.global_position).normalized() * 3.0
	for bot: Player in _get_bots():
		bot.global_position = NavigationServer3D.map_get_closest_point(bot.get_world_3d().navigation_map, outside)
		outside += threshold.basis.x
	for door: Door in interior.get_doors():
		if door.is_open:
			door.interact(_human, true)
	await _wait(1.0)
	# Выломанную дверь не закрыть: через неё человека видно с улицы.
	if interior.get_doors().all(func(door: Door) -> bool: return not door.is_broken):
		_check("боты за дверью", _get_bots().any(_is_near), false)
	for second: int in 20:
		if _are_bots_near():
			break
		_print_state("за дверью")
		await _wait(1.0)


func _get_sleepers(house: House) -> Array[Enemy]:
	var sleepers: Array[Enemy] = []
	for node: Node in get_tree().get_nodes_in_group(Enemy.GROUP):
		if house.contains((node as Node3D).global_position + Vector3.UP):
			sleepers.append(node as Enemy)
	return sleepers


func _get_middle(house: House) -> Vector3:
	var middle: Vector3 = house.to_global(house.bounds.get_center())
	middle.y = house.global_position.y
	return NavigationServer3D.map_get_closest_point(house.get_world_3d().navigation_map, middle)


## Идёт по сетке, как человек: смотрит вперёд и держит W. Закрытую дверь на пути открывает.
func _walk_to(goal: Vector3) -> void:
	var map: RID = _human.get_world_3d().navigation_map
	var time: float = 0.0
	while time < WALK_LIMIT and Vector2(goal.x - _human.global_position.x, goal.z - _human.global_position.z).length() > 0.7:
		var path: PackedVector3Array = NavigationServer3D.map_get_path(map, _human.global_position, goal, true)
		for point: Vector3 in path:
			var offset := Vector3(point.x - _human.global_position.x, 0.0, point.z - _human.global_position.z)
			if offset.length() > 0.35:
				_human.rotation.y = atan2(-offset.x, -offset.z)
				break
		for interior: HouseInterior in _town.get_interiors():
			for door: Door in interior.get_doors():
				if not door.is_open and door.get_center().distance_to(_human.global_position) < 1.5:
					_human.interactor.target = door
					door.interact(_human, true)
					Input.action_release(&"move_forward")
					await _wait(0.6)
		Input.action_press(&"move_forward")
		await _wait(0.1)
		time += 0.1
	Input.action_release(&"move_forward")
	if time >= WALK_LIMIT:
		_print_state("человек застрял в %s по пути в %s" % [_human.global_position, goal])
		for node: Node in get_tree().get_nodes_in_group(Player.GROUP):
			print((node as Player).global_position)
	_check("человек дошёл", time < WALK_LIMIT, true)


func _print_state(title: String) -> void:
	if not _is_verbose:
		return
	var parts: PackedStringArray = []
	for node: Node in get_tree().get_nodes_in_group(Player.GROUP):
		var player: Player = node as Player
		var brain: BotBrain = player.get_node_or_null(^"BotBrain") as BotBrain
		parts.append("%s: %d%s %s %s %.0fм %s" % [player.name, player.vitals.health,
			"†" if player.vitals.is_dead else ("↓" if player.vitals.is_downed else ""),
			"-" if brain == null else BotBrain.Job.keys()[brain.job],
			[player.inventory.gun, player.inventory.melee].map(func(stack: ItemStack) -> String:
				return "-" if stack == null else String(stack.id)), player.global_position.distance_to(_human.global_position),
			"в доме" if House.find_at(get_tree(), player.global_position + Vector3.UP) != null else "снаружи"])
	print("%s, ночь %d с | %s" % [title, RunState.night_time, " | ".join(parts)])


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds, false, true).timeout


func _check(name_of_check: String, actual: Variant, expected: Variant) -> void:
	if actual != expected:
		_failed += 1
		printerr("НЕ СОШЛОСЬ: %s: получили %s, ждали %s" % [name_of_check, actual, expected])
