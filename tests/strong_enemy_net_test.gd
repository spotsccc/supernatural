extends Node3D
## Банши, круг из соли и голем по настоящей сети: клиент должен видеть то же, что хост.
## godot --headless --path . res://tests/strong_enemy_net_test.tscn -- host (и второй процесс с client)

const CHURCH: PackedScene = preload("res://game/night/test/test_church.tscn")
const NIGHT_STATS: NightStats = preload("res://game/night/night_stats.tres")
const TIMEOUT: float = 40.0

var _failed: int = 0
var _night: Node3D


func _ready() -> void:
	get_tree().create_timer(TIMEOUT).timeout.connect(func() -> void:
		printerr("НЕ СОШЛОСЬ: тест не уложился в %d с" % TIMEOUT)
		get_tree().quit(1))
	if "host" in OS.get_cmdline_user_args():
		await _run_host()
	else:
		await _run_client()
	print("Сильные враги по сети: ", "всё сошлось" if _failed == 0 else "ошибок %d" % _failed)
	get_tree().quit(mini(_failed, 1))


func _run_host() -> void:
	_check("сервер запущен", Network.host_game(), OK)
	await multiplayer.peer_connected
	_open_church()
	await _wait(1.5)
	var ghost: Banshee = _add(NIGHT_STATS.ghost_scene, Vector3(0, 0, 4))
	var golem: Golem = _add(NIGHT_STATS.golem_scene, Vector3(3, 0, 4))
	await _wait(2.0)
	SaltCircle.place(get_tree(), ghost.global_position)
	_hit(golem, DamageInfo.Source.REVOLVER, 25.0)
	await _wait(2.0)
	_hit(ghost, DamageInfo.Source.AXE, 100.0)
	_hit(golem, DamageInfo.Source.RIFLE, 130.0)
	await _wait(1.0)
	_hit(ghost, DamageInfo.Source.AXE, 999.0)
	_hit(golem, DamageInfo.Source.AXE, 999.0)
	await multiplayer.peer_disconnected


func _run_client() -> void:
	await _wait(1.0)
	_check("клиент создан", Network.join_game("127.0.0.1"), OK)
	await multiplayer.connected_to_server
	_open_church()
	var enemies: Node = _night.get_node(^"Enemies")
	var circles: Node = _night.get_node(^"SaltCircles")
	while enemies.get_child_count() < 2:
		await get_tree().process_frame
	var ghost: Banshee
	var golem: Golem
	for node: Node in enemies.get_children():
		if node is Banshee:
			ghost = node
		elif node is Golem:
			golem = node
	_check("обычная пуля клиента пролетает сквозь банши", ghost.lets_through(false), true)
	while circles.get_child_count() == 0:
		await get_tree().process_frame
	await _wait(0.5)
	_check("клиент видит, что она в круге", [ghost.is_trapped(), ghost.lets_through(false)], [true, false])
	_check("револьвер голема не ранил", golem.health, 900)
	while ghost.health == 400:
		await get_tree().process_frame
	await _wait(0.3)
	_check("здоровье у клиента", [ghost.health, golem.health], [300, 770])
	while ghost.is_alive() or golem.is_alive():
		await get_tree().process_frame
	await _wait(0.5)
	_check("у клиента идёт анимация смерти банши", _animation(ghost).begins_with("death"), true)
	_check("у клиента идёт анимация смерти голема", _animation(golem).begins_with("death"), true)
	_check("круг исчез и у клиента", circles.get_child_count(), 0)


func _open_church() -> void:
	RunState.reset()
	var church: Node3D = CHURCH.instantiate()
	add_child(church)
	_night = church.get_node(^"Night")


func _add(scene: PackedScene, at: Vector3) -> WalkingEnemy:
	var spawner: MultiplayerSpawner = _night.get_node(^"EnemySpawner")
	return spawner.spawn([scene.resource_path, at]) as WalkingEnemy


func _hit(enemy: Enemy, source: DamageInfo.Source, amount: float) -> void:
	enemy.apply_damage(DamageInfo.create(amount, source, enemy.global_position + Vector3.UP, Vector3.FORWARD))


func _animation(enemy: Enemy) -> String:
	return (enemy.get_node(^"Model").find_child("AnimationPlayer", true, false) as AnimationPlayer).current_animation


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _check(name_of_check: String, actual: Variant, expected: Variant) -> void:
	if actual != expected:
		_failed += 1
		printerr("НЕ СОШЛОСЬ: %s: получили %s, ждали %s" % [name_of_check, actual, expected])
