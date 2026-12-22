extends Node
## Проверка оружия по настоящей сети: клиент стреляет, хост считает патроны и урон.
## Запуск: tests/run_all.sh. Аргумент после «--»: host или client.

const ARENA: String = "res://tests/arena.tscn"
const TIMEOUT: float = 25.0
## Высоко над площадкой, чтобы ничто не мешало стрелять.
const SPOT: Vector3 = Vector3(0.0, 40.0, 0.0)
const TARGET_NAME: String = "NetTarget"
const SHOVE_NAME: String = "ShoveTarget"

## Мишень есть у обоих под одним именем, здоровье считает хост.
class NetTarget extends Enemy:
	var shoves: int = 0

	func _init() -> void:
		name = TARGET_NAME
		stats = EnemyStats.new()
		stats.max_health = 1000
		var bone := Node3D.new()
		bone.name = "Bone"
		var hitbox := Hitbox.new()
		hitbox.name = "Box"
		hitbox.group = Hitbox.Group.CHEST
		hitbox.owner_enemy = self
		hitbox.collision_layer = Hitbox.LAYER
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(1.5, 3.0, 0.3)
		shape.shape = box
		hitbox.add_child(shape)
		bone.add_child(hitbox)
		add_child(bone)

	func shove(_direction: Vector3, _speed: float, _stun: float) -> void:
		shoves += 1


var _failed: int = 0


func _ready() -> void:
	get_tree().current_scene = null
	get_tree().create_timer(TIMEOUT).timeout.connect(func() -> void:
		printerr("НЕ СОШЛОСЬ: тест не уложился в %d с" % TIMEOUT)
		get_tree().quit(1))
	await get_tree().process_frame
	if "host" in OS.get_cmdline_user_args():
		await _run_host()
	else:
		await _run_client()
	print("Оружие по сети: ", "всё сошлось" if _failed == 0 else "ошибок %d" % _failed)
	get_tree().quit(mini(_failed, 1))


func _run_host() -> void:
	_check("сервер запущен", Network.host_game(), OK)
	await multiplayer.peer_connected
	get_tree().change_scene_to_file(ARENA)
	await _until(func() -> bool: return get_tree().get_nodes_in_group(&"players").size() == 2)
	var client: Node3D = _player(multiplayer.get_peers()[0])
	var inventory: Inventory = client.get_node(^"Inventory")
	var target: Enemy = _add_target()
	var behind: NetTarget = _add_behind()
	var gun := ItemStack.create(&"revolver")
	gun.loaded = 6
	gun.loaded_blessed = 1
	inventory.add(gun)
	inventory.add(ItemStack.create(&"ammo_revolver", 12))
	await _until(func() -> bool: return gun.loaded == 0)
	_check("шесть пуль клиента попали", target.health, 1000 - 6 * 25)
	await _until(func() -> bool: return gun.loaded == 6)
	_check("патроны ушли из кармана", inventory.count_of(&"ammo_revolver"), 6)
	await _until(func() -> bool: return behind.shoves > 0)
	_check("толчок клиента решает хост", [behind.shoves, behind.health], [1, 1000])
	# Клиент заканчивает перезарядку по своим часам: даём ему увидеть полный барабан, потом забираем.
	await get_tree().create_timer(1.0).timeout
	inventory.take_slot(ItemData.Slot.GUN)
	await multiplayer.peer_disconnected


func _run_client() -> void:
	await get_tree().create_timer(1.0).timeout
	_check("клиент создан", Network.join_game("127.0.0.1"), OK)
	await multiplayer.connected_to_server
	get_tree().change_scene_to_file(ARENA)
	await _until(func() -> bool:
		return get_tree().current_scene != null and _player(multiplayer.get_unique_id()) != null)
	var player: Node3D = _player(multiplayer.get_unique_id())
	player.set_physics_process(false)
	player.global_position = SPOT
	var weapon: Weapon = player.get_node(^"Head/Camera3D/Weapon")
	var inventory: Inventory = player.get_node(^"Inventory")
	_add_target()
	var behind: NetTarget = _add_behind()
	await _until(func() -> bool: return inventory.gun != null and inventory.count_of(&"ammo_revolver") == 12)
	inventory.select(1)
	for left: int in [5, 4, 3, 2, 1, 0]:
		await _until(weapon.is_ready)
		weapon.try_fire(weapon.get_parent(), null)
		weapon.release_trigger()
		_check("патрон списан сразу, не дожидаясь хоста", inventory.gun.loaded, left)
	await get_tree().create_timer(0.5).timeout
	_check("после ответа хоста столько же", inventory.gun.loaded, 0)
	weapon.start_reload()
	await _until(func() -> bool: return weapon.is_reloading)
	await _until(func() -> bool: return not weapon.is_reloading)
	_check("клиент перезарядился", inventory.gun.loaded, 6)
	# Толкаем того, кто за спиной: хосту сначала должен прийти разворот.
	player.rotation.y = PI
	await get_tree().create_timer(0.5).timeout
	_check("клиент толкнул", (player as Player).shover.shove(), true)
	_check("сам клиент врага не двигает", behind.shoves, 0)
	await _until(func() -> bool: return inventory.gun == null)
	await get_tree().process_frame
	_check("оружие забрали — руки пустые", weapon.stats, null)


func _add_target() -> Enemy:
	var target := NetTarget.new()
	target.position = SPOT + Vector3(0.0, 1.5, -4.0)
	get_tree().current_scene.add_child(target)
	return target


func _add_behind() -> NetTarget:
	var target := NetTarget.new()
	target.name = SHOVE_NAME
	target.position = SPOT + Vector3(0.0, 0.0, 1.4)
	get_tree().current_scene.add_child(target)
	return target


func _player(id: int) -> Node3D:
	return get_tree().current_scene.get_node_or_null(NodePath("Players/%d" % id)) as Node3D


func _until(condition: Callable) -> void:
	while not condition.call():
		await get_tree().process_frame


func _check(name_of_check: String, actual: Variant, expected: Variant) -> void:
	if actual != expected:
		_failed += 1
		printerr("НЕ СОШЛОСЬ: %s: получили %s, ждали %s" % [name_of_check, actual, expected])
