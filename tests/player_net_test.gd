extends Node
## Проверка игрока по настоящей сети, хост и клиент в двух процессах: подбор, замена, выбрасывание,
## урон, бинт, падение, подъём, третье падение и выпадение вещей.
## Клиент действует настоящими клавишами. Хост наносит урон и поднимает.

const ARENA: String = "res://tests/arena.tscn"
const TIMEOUT: float = 50.0
## Дольше этого ни один шаг не ждёт другую сторону.
const STEP_TIMEOUT: float = 12.0
## Запас на дорогу пакета туда и обратно.
const LAG: float = 0.4

var _failed: int = 0
var _noises: Array[NoiseEvent.Kind] = []


func _ready() -> void:
	# Переживаем смену сцены: площадка должна стать текущей сценой, как город в игре.
	get_tree().current_scene = null
	get_tree().create_timer(TIMEOUT).timeout.connect(func() -> void:
		printerr("НЕ СОШЛОСЬ: тест не уложился в %d с" % TIMEOUT)
		get_tree().quit(1))
	await get_tree().process_frame
	if "host" in OS.get_cmdline_user_args():
		await _run_host()
	else:
		await _run_client()
	print("Игрок по сети: ", "всё сошлось" if _failed == 0 else "ошибок %d" % _failed)
	get_tree().quit(mini(_failed, 1))


func _run_host() -> void:
	NoiseBus.noise_made.connect(func(noise: NoiseEvent) -> void: _noises.append(noise.kind))
	_check("сервер запущен", Network.host_game(), OK)
	await multiplayer.peer_connected
	get_tree().change_scene_to_file(ARENA)
	await _until("оба игрока на площадке", func() -> bool: return get_tree().get_nodes_in_group(Player.GROUP).size() == 2)
	await _wait(0.5)
	var me: Player = _player(1)
	var client: Player = _player(multiplayer.get_peers()[0])

	# Подбор: быстро, потом тихо с заменой занятого слота, потом выбрасывание.
	_drop_before(client, &"axe")
	await _until("клиент поднял топор", func() -> bool: return client.inventory.melee != null)
	_check("короткое нажатие шумит", _noises, [NoiseEvent.Kind.INTERACT_FAST] as Array[NoiseEvent.Kind])
	_noises.clear()
	_drop_before(client, &"chainsaw")
	await _until("клиент поднял пилу", func() -> bool: return client.inventory.melee.id == &"chainsaw")
	await _wait(0.05)  # поднятое удаляется в конце кадра
	_check("удержание тихое", _noises, [NoiseEvent.Kind.INTERACT_SLOW] as Array[NoiseEvent.Kind])
	_check("старое оружие легло на землю", _get_ground_ids(), [&"axe"])
	await _until("клиент выбросил пилу", func() -> bool: return client.inventory.melee == null)
	await _wait(0.1)
	_check("выброшенное лежит рядом", _get_ground_ids(), [&"axe", &"chainsaw"])

	# Урон и бинт.
	var friendly: DamageInfo = _damage(50.0)
	friendly.attacker_id = 1
	client.apply_damage(friendly)
	_check("урона по своим нет", client.vitals.health, 100)
	client.inventory.add(ItemStack.create(&"bandage"))
	client.apply_damage(_damage(30.0))
	_check("урон прошёл", client.vitals.health, 70)
	await _until("клиент перевязался", func() -> bool: return client.vitals.health == 100)
	await _wait(LAG)  # клиент должен увидеть лечение до следующего удара
	_check("бинт потрачен", client.inventory.count_of(&"bandage"), 0)

	# Первое падение: хост подходит и поднимает.
	client.apply_damage(_damage(500.0))
	_check("первое падение", [client.vitals.is_downed, client.vitals.is_dead], [true, false])
	client.apply_damage(_damage(500.0))
	_check("лежачего не добить", client.vitals.is_dead, false)
	me.global_position = client.global_position + Vector3(1.0, 0.0, 0.0)
	await _wait(LAG)
	_aim(me, client.global_position + Vector3.UP * 0.3)
	await _wait(0.1)
	_press(&"interact", true)
	await _wait(1.0)
	var left: float = client.vitals.bleedout_left
	_check("помощь видна", client.vitals.reviver_id, 1)
	await _wait(3.0)
	_check("пока поднимают, время стоит", client.vitals.bleedout_left, left)
	_check("за 4 секунды ещё не поднят", client.vitals.is_downed, true)
	await _wait(1.3)
	_press(&"interact", false)
	_check("поднят с 30 здоровья", [client.vitals.is_downed, client.vitals.health], [false, 30])

	# Второе падение, потом третье с вещами в карманах.
	client.apply_damage(_damage(500.0))
	_check("второе падение ещё не смерть", client.vitals.is_downed, true)
	client.vitals.revive(1)
	for id: StringName in [&"axe", &"revolver", &"bandage"]:
		client.inventory.add(ItemStack.create(id))
	var gun: ItemStack = client.inventory.gun
	gun.loaded = 4
	client.inventory.sync()
	for item: Node in get_tree().get_nodes_in_group(WorldItem.GROUP):
		item.free()
	await _wait(LAG)
	client.apply_damage(_damage(500.0))
	_check("третье падение убивает", [client.vitals.is_downed, client.vitals.is_dead], [false, true])
	await _wait(0.1)
	_check("вещи выпали", _get_ground_ids(), [&"axe", &"bandage", &"revolver"])
	_check("инвентарь пуст", range(Inventory.SLOTS).all(func(i: int) -> bool:
		return client.inventory.get_slot(i) == null), true)
	await _wait(LAG * 2.0)

	# Без помощи лежачий умирает сам.
	me.apply_damage(_damage(500.0))
	_check("времени на помощь 45 с", me.vitals.bleedout_left, 45.0)
	me.vitals.bleedout_left = 0.5
	await _wait(0.8)
	_check("без помощи умирает", me.vitals.is_dead, true)
	# Клиент мог уйти раньше, поэтому ждём пустой список, а не сигнал.
	await _until("клиент закончил", func() -> bool: return multiplayer.get_peers().is_empty())


func _run_client() -> void:
	await get_tree().create_timer(1.0).timeout
	_check("клиент создан", Network.join_game("127.0.0.1"), OK)
	await multiplayer.connected_to_server
	get_tree().change_scene_to_file(ARENA)
	await _until("оба игрока на площадке", func() -> bool: return get_tree().get_nodes_in_group(Player.GROUP).size() == 2)
	var me: Player = _player(multiplayer.get_unique_id())
	var host: Player = _player(1)
	var inventory: Inventory = me.inventory

	await _look_at_item(me, &"axe")
	await _tap(&"interact", 0.1)
	await _until("топор в инвентаре", func() -> bool: return inventory.melee != null)
	_check("топор в руках", inventory.get_selected().id, &"axe")
	await _look_at_item(me, &"chainsaw")
	await _tap(&"interact", 1.2)
	await _until("пила в инвентаре", func() -> bool: return inventory.melee.id == &"chainsaw")
	await _wait(LAG)
	await _tap(&"drop", 0.05)
	await _until("пила выброшена", func() -> bool: return inventory.melee == null)

	await _until("пришёл урон", func() -> bool: return me.vitals.health == 70)
	await _tap(&"bandage", 1.0)
	await _wait(LAG)
	_check("прерванный бинт не лечит", [me.vitals.health, inventory.count_of(&"bandage")], [70, 1])
	await _tap(&"bandage", 4.2)
	await _until("бинт вылечил", func() -> bool: return me.vitals.health == 100)

	await _until("пришло падение", func() -> bool: return me.vitals.is_downed)
	_check("лежачий не действует", me.can_act(), false)
	var start: Vector3 = me.global_position
	Input.action_press(&"move_back")
	await _wait(0.5)
	Input.action_release(&"move_back")
	var crawled: float = me.global_position.distance_to(start)
	_check("лежачий ползёт", crawled > 0.2 and crawled < 0.6, true)
	await _until("видно, как напарник поднимает", func() -> bool:
		return (host.get_node(^"Body") as PlayerBody).get_role() == PlayerBody.REVIVE)
	await _until("напарник поднял", func() -> bool: return not me.vitals.is_downed)
	_check("встал с 30 здоровья", [me.vitals.health, me.vitals.revived_by], [30, 1])

	await _until("пришла смерть", func() -> bool: return me.vitals.is_dead)
	_check("клиент видит три падения", me.vitals.downs, 3)
	await _wait(LAG)
	_check("клиент видит выпавшее", _get_ground_ids(), [&"axe", &"bandage", &"revolver"])
	_check("патроны остались в револьвере", _find_item(&"revolver").stack.loaded, 4)
	_check("наблюдает за живым", me.spectator.target, host)
	await _until("хост умер", func() -> bool: return host.vitals.is_dead)
	await _wait(0.1)
	_check("наблюдать больше не за кем", me.spectator.target, null)


func _damage(amount: float) -> DamageInfo:
	return DamageInfo.create(amount, DamageInfo.Source.ENEMY, Vector3.ZERO, Vector3.FORWARD)


func _drop_before(player: Player, id: StringName) -> void:
	WorldItemSpawner.drop(get_tree(), ItemStack.create(id), player.global_position + Vector3(0.0, 0.06, -1.0))


func _find_item(id: StringName) -> WorldItem:
	for node: Node in get_tree().get_nodes_in_group(WorldItem.GROUP):
		if (node as WorldItem).stack.id == id:
			return node as WorldItem
	return null


func _get_ground_ids() -> Array:
	var ids: Array = []
	for node: Node in get_tree().get_nodes_in_group(WorldItem.GROUP):
		ids.append((node as WorldItem).stack.id)
	ids.sort_custom(func(a: StringName, b: StringName) -> bool: return String(a) < String(b))
	return ids


func _look_at_item(me: Player, id: StringName) -> void:
	await _until("предмет появился", func() -> bool: return _find_item(id) != null)
	_aim(me, _find_item(id).global_position)
	await _until("предмет под прицелом", func() -> bool: return is_instance_valid(me.interactor.target) and me.interactor.target == _find_item(id))


func _aim(player: Player, point: Vector3) -> void:
	var offset: Vector3 = point - player.get_eyes().origin
	player.rotation.y = atan2(-offset.x, -offset.z)
	(player.get_node(^"Head") as Node3D).rotation.x = atan2(offset.y, Vector2(offset.x, offset.z).length())


func _tap(action: StringName, seconds: float) -> void:
	_press(action, true)
	await _wait(seconds)
	_press(action, false)


func _press(action: StringName, is_pressed: bool) -> void:
	var event: InputEvent = InputMap.action_get_events(action)[0].duplicate()
	event.set(&"pressed", is_pressed)
	Input.parse_input_event(event)


func _player(id: int) -> Player:
	return get_tree().current_scene.get_node(NodePath("Players/%d" % id)) as Player


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _until(step: String, condition: Callable) -> void:
	var deadline: int = Time.get_ticks_msec() + int(STEP_TIMEOUT * 1000.0)
	while not condition.call():
		if Time.get_ticks_msec() > deadline:
			printerr("НЕ СОШЛОСЬ: не дождались: ", step)
			get_tree().quit(1)
			return
		await get_tree().process_frame


func _check(name_of_check: String, actual: Variant, expected: Variant) -> void:
	if actual != expected:
		_failed += 1
		printerr("НЕ СОШЛОСЬ: %s: получили %s, ждали %s" % [name_of_check, actual, expected])
