extends Node
## Путь игрока целиком по настоящей сети, тремя процессами: лобби, забег, итоги, то же лобби.
## Запуск: tests/run_all.sh. Аргумент после «--»: host, stay или leave.
## stay доходит до конца, leave выходит посреди забега, в конце хост закрывает игру.

const TIMEOUT: float = 60.0
const TITLE: String = "Ночная смена"

var _failed: int = 0
## Хост: кому из слотов понадобился бот и осталось ли при этом тело.
var _bots: Array = []


func _ready() -> void:
	get_tree().current_scene = null
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().create_timer(TIMEOUT).timeout.connect(func() -> void:
		printerr("НЕ СОШЛОСЬ: тест не уложился в %d с" % TIMEOUT)
		get_tree().quit(1))
	await get_tree().process_frame
	get_tree().change_scene_to_file(RunLoader.MENU_SCENE)
	await get_tree().scene_changed
	var role: String = OS.get_cmdline_user_args()[0]
	match role:
		"host":
			await _run_host()
		"stay":
			await _run_client(true)
		"leave":
			await _run_client(false)
	print("Лобби, %s: %s" % [role, "всё сошлось" if _failed == 0 else "ошибок %d" % _failed])
	get_tree().quit(mini(_failed, 1))


func _run_host() -> void:
	Lobby.bot_needed.connect(func(slot: LobbySlot, character: Node3D) -> void:
		_bots.append([slot.index, character != null]))
	_check("лобби открыто", Network.host_game(), OK)
	_check("хост в первом слоте", Lobby.slots[0].is_host(), true)
	_check("видно лобби", _screen(^"%LobbyScreen").visible, true)
	Lobby.set_title("  " + TITLE + " ")
	Lobby.set_title("   ")
	_check("пустое название не принимается", Lobby.title, TITLE)
	Lobby.add_bot(1)
	await _until(func() -> bool: return Lobby.get_player_count() == 4)
	_check("люди обходят слот бота", Lobby.slots[1].kind, LobbySlot.Kind.BOT)
	Lobby.remove_bot(1)
	_check("бот убран", Lobby.get_player_count(), 3)

	RunLoader.start_run()
	await RunLoader.run_started
	_check_start()
	_check("вход закрыт", multiplayer.multiplayer_peer.refuse_new_connections, true)
	_check("пустой слот просит бота", _bots, [[1, false]])
	await _until(func() -> bool: return _count(LobbySlot.Kind.HUMAN) == 2)
	_check("вышедшего просит заменить бот, тело цело", _bots.size() == 2 and _bots[1][1], true)
	_check("в забеге по-прежнему четверо", Lobby.get_player_count(), 4)
	await _check_replaced_body()

	RunStats.add_kill(1)
	RunStats.add_kill(1)
	RunStats.add_revive(1, multiplayer.get_peers()[0])
	await get_tree().create_timer(0.5).timeout
	RunState.finish(RunState.Outcome.VICTORY)
	await _until(func() -> bool: return _results().visible)
	await get_tree().create_timer(0.5).timeout
	_results().get_node(^"%ReturnButton").pressed.emit()
	await RunLoader.menu_opened
	_check("временные боты ушли", Lobby.get_player_count(), 2)
	_check("вход снова открыт", multiplayer.multiplayer_peer.refuse_new_connections, false)

	# Второй забег подряд: сеть после возврата в порядке. Из него хост просто выходит.
	await get_tree().create_timer(0.5).timeout
	RunLoader.start_run()
	await RunLoader.run_started
	_check_start()
	await get_tree().create_timer(1.0).timeout
	Network.leave()


func _run_client(is_staying: bool) -> void:
	await get_tree().create_timer(1.0 if is_staying else 1.5).timeout
	_check("подключение началось", Network.join_game("127.0.0.1"), OK)
	await Lobby.entered
	_check("название пришло", Lobby.title, TITLE)
	_check("видно лобби", _screen(^"%LobbyScreen").visible, true)
	await RunLoader.run_started
	_check_start()
	if not is_staying:
		await get_tree().create_timer(0.5).timeout
		Network.leave()
		await RunLoader.menu_opened
		_check("вышел в главное меню", _screen(^"%MainScreen").visible, true)
		return

	await _until(func() -> bool: return _count(LobbySlot.Kind.HUMAN) == 2)
	await _check_replaced_body()

	await _until(func() -> bool: return _results().visible)
	_check("убийства дошли", Array(RunStats.kills), [2, 0, 0, 0])
	_check("подъём дошёл", RunStats.revives.size(), 1)
	_check("итог дошёл", RunState.outcome, RunState.Outcome.VICTORY)
	await RunLoader.menu_opened
	_check("то же лобби", Lobby.title, TITLE)
	_check("видно лобби после забега", _screen(^"%LobbyScreen").visible, true)
	_check("итоги спрятаны", _results().visible, false)
	await RunLoader.run_started
	_check_start()
	await RunLoader.menu_opened
	_check("хост вышел: главное меню", _screen(^"%MainScreen").visible, true)
	_check("причина написана", (_screen(^"%MainScreen").get_node(^"%Notice") as Label).visible, true)
	_check("пауза снята", get_tree().paused, false)


## В момент старта у каждого уже есть весь город и все игроки, а день только начался.
func _check_start() -> void:
	_check("на карте четверо", get_tree().get_nodes_in_group(&"players").size(), 4)
	_check("идёт день", RunState.phase, RunState.Phase.DAY)
	_check("день не шёл на загрузке", RunState.phase_time < 0.2, true)
	var index: int = Lobby.find_slot(multiplayer.get_unique_id()).index
	var me: Node3D = get_tree().current_scene.get_node(NodePath("Players/%d" % multiplayer.get_unique_id()))
	var spawner: PlayerSpawner = get_tree().current_scene.get_node(^"PlayerSpawner")
	_check("стою на своём месте", me.position.distance_to(spawner.get_spawn_position(index)) < 0.5, true)
	print("Старт в ", Time.get_unix_time_from_system())


## Телом вышедшего теперь ходит бот хоста, и это видно у всех. Хост уходит в сторону, бот идёт за ним.
func _check_replaced_body() -> void:
	var slot: LobbySlot = Lobby.slots.filter(func(it: LobbySlot) -> bool:
		return it.is_temporary and it.index > 1)[0]
	await get_tree().create_timer(0.3).timeout
	var body: Player = get_tree().current_scene.get_node_or_null(NodePath("Players/%d" % slot.id)) as Player
	_check("тело вышедшего переименовано", body != null, true)
	if body == null:
		return
	_check("им управляет хост", [body.get_multiplayer_authority(), body.display_name], [1, slot.display_name])
	_check("всего персонажей по-прежнему четверо", get_tree().get_nodes_in_group(&"players").size(), 4)
	var start: Vector3 = body.global_position
	if multiplayer.is_server():
		var me: Player = get_tree().current_scene.get_node(^"Players/1") as Player
		me.global_position += Vector3(12.0, 0.0, 0.0)
		Bots.give_order(me, BotDirector.Order.FOLLOW)
	await get_tree().create_timer(2.5).timeout
	_check("тело идёт за хостом", body.global_position.distance_to(start) > 4.0, true)


func _count(kind: LobbySlot.Kind) -> int:
	return Lobby.slots.filter(func(slot: LobbySlot) -> bool: return slot.kind == kind).size()


func _screen(path: NodePath) -> Control:
	return get_tree().current_scene.get_node(path) as Control


func _results() -> Control:
	return RunOverlay.get_node(^"%ResultsScreen") as Control


func _until(condition: Callable) -> void:
	while not condition.call():
		await get_tree().process_frame


func _check(name_of_check: String, actual: Variant, expected: Variant) -> void:
	if actual != expected:
		_failed += 1
		printerr("НЕ СОШЛОСЬ: %s: получили %s, ждали %s" % [name_of_check, actual, expected])
