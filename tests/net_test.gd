extends Node
## Проверка общих интерфейсов по настоящей сети: хост и клиент в двух процессах, город целиком.
## Запуск: tests/run_all.sh. Аргумент после «--»: host или client.

const GHOUL: String = "res://game/enemies/ghoul/ghoul.tscn"
const TIMEOUT: float = 25.0

var _failed: int = 0


func _ready() -> void:
	# Переживаем смену сцены: город должен стать текущей сценой, как в игре.
	get_tree().current_scene = null
	get_tree().create_timer(TIMEOUT).timeout.connect(func() -> void:
		printerr("НЕ СОШЛОСЬ: тест не уложился в %d с" % TIMEOUT)
		get_tree().quit(1))
	await get_tree().process_frame
	if "host" in OS.get_cmdline_user_args():
		await _run_host()
	else:
		await _run_client()
	print("Сеть: ", "всё сошлось" if _failed == 0 else "ошибок %d" % _failed)
	get_tree().quit(mini(_failed, 1))


func _run_host() -> void:
	_check("сервер запущен", Network.host_game(), OK)
	await _until(func() -> bool: return Lobby.get_player_count() == 2)
	RunLoader.start_run()
	await RunLoader.run_started
	var client: Node3D = _player(multiplayer.get_peers()[0])
	WorldItemSpawner.drop(get_tree(), ItemStack.create(&"ammo_rifle", 30), client.global_position)
	await get_tree().create_timer(1.0).timeout
	# Последний: до него в городе уже лежит лут.
	var item: WorldItem = get_tree().current_scene.get_node(^"Items").get_child(-1)
	item.interact(client, false)
	_check("лишние патроны остались лежать", item.stack.count, 10)
	var ghoul: Enemy = (load(GHOUL) as PackedScene).instantiate()
	ghoul.name = "TestGhoul"
	ghoul.state = Enemy.State.SLEEPING
	ghoul.position = client.global_position + Vector3(3.0, 0.0, 0.0)
	get_tree().current_scene.get_node(^"Enemies").add_child(ghoul)
	# Клиент успевает увидеть его спящим: колокол будит всех врагов города.
	await get_tree().create_timer(1.0).timeout
	RunState.ring_bell()
	await get_tree().create_timer(1.5).timeout
	var shot := DamageInfo.create(
		999.0, DamageInfo.Source.RIFLE, ghoul.global_position + Vector3.UP * 0.3, Vector3.FORWARD)
	# От слабого толчка враг может упасть готовой анимацией, а клиент ниже ждёт тряпичную куклу.
	shot.knockback = WalkingEnemy.RAGDOLL_KNOCK
	ghoul.apply_damage(shot)
	await multiplayer.peer_disconnected


func _run_client() -> void:
	await get_tree().create_timer(1.0).timeout
	_check("клиент создан", Network.join_game("127.0.0.1"), OK)
	await _until(func() -> bool: return get_tree().current_scene != null and get_tree().current_scene.has_node(^"Enemies/TestGhoul"))
	var ghoul: Enemy = get_tree().current_scene.get_node(^"Enemies/TestGhoul")
	_check("клиент видит спящего врага", ghoul.state, Enemy.State.SLEEPING)
	await _until(func() -> bool: return RunState.phase == RunState.Phase.WAVE_1)
	await get_tree().create_timer(0.5).timeout
	_check("зерно забега пришло", RunState.run_seed != 0, true)
	# Бот появляется позже нас и раньше забирал камеру: клиент смотрел из головы хоста.
	var mine: Camera3D = _player(multiplayer.get_unique_id()).get_node(^"Head/Camera3D")
	_check("клиент смотрит своей камерой", get_viewport().get_camera_3d(), mine)
	var inventory: Inventory = _player(multiplayer.get_unique_id()).get_node(^"Inventory")
	_check("патроны пришли в карманы", inventory.count_of(&"ammo_rifle"), 20)
	# Последний: до него в городе уже лежит лут.
	var item: WorldItem = get_tree().current_scene.get_node(^"Items").get_child(-1)
	_check("остаток на земле виден клиенту", item.stack.count, 10)
	await _until(func() -> bool: return ghoul.state == Enemy.State.DEAD)
	await get_tree().create_timer(0.3).timeout
	_check("у клиента труп упал", (ghoul.get_node(^"Body") as ZombieBody).is_ragdoll(), true)


func _player(id: int) -> Node3D:
	return get_tree().current_scene.get_node(NodePath("Players/%d" % id)) as Node3D


func _until(condition: Callable) -> void:
	while not condition.call():
		await get_tree().process_frame


func _check(name_of_check: String, actual: Variant, expected: Variant) -> void:
	if actual != expected:
		_failed += 1
		printerr("НЕ СОШЛОСЬ: %s: получили %s, ждали %s" % [name_of_check, actual, expected])
