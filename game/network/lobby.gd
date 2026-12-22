extends Node
## Автозагрузка Lobby: название и четыре слота. Меняет только хост, остальные видят копию.
## Слоты живут и во время забега: по ним создаются персонажи и считаются итоги.

## Мы вошли в лобби и знаем, кто в нём сидит.
signal entered
## Сменилось название или состав.
signal changed
## Хост: персонажем этого слота должен управлять бот. Кто делает ботов, подписывается сюда.
## character — тело вышедшего игрока со всеми вещами, его нужно взять под управление и
## назвать str(slot.id). null значит, что персонажа ещё нет и его нужно создать:
## тело на месте старта ставит PlayerSpawner.spawn_player(slot.id, slot.index).
signal bot_needed(slot: LobbySlot, character: Node3D)
## Хост: человек вышел во время забега. slot уже занят ботом, old_id — прежнее имя персонажа.
signal player_replaced(slot: LobbySlot, old_id: int)

const MAX_TITLE_LENGTH: int = 32
const MAX_NAME_LENGTH: int = 24
const REJECT_DELAY: float = 2.0

var title: String = ""
var slots: Array[LobbySlot] = []

## Идёт забег: новых игроков не пускаем, а вышедших заменяют боты.
var _is_run_active: bool = false
var _is_entered: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for i in Network.SETTINGS.max_players:
		slots.append(LobbySlot.create(i))
	Network.opened.connect(_on_network_opened)
	Network.closed.connect(_on_network_closed)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)


## Сидим ли мы в лобби. false, если сцену запустили отдельно из редактора.
func is_active() -> bool:
	return _is_entered


func find_slot(id: int) -> LobbySlot:
	for slot: LobbySlot in slots:
		if slot.kind != LobbySlot.Kind.EMPTY and slot.id == id:
			return slot
	return null


func get_player_count() -> int:
	return slots.filter(func(slot: LobbySlot) -> bool: return slot.kind != LobbySlot.Kind.EMPTY).size()


## Хост: переименовать лобби.
func set_title(new_title: String) -> void:
	var clean: String = new_title.strip_edges().left(MAX_TITLE_LENGTH)
	if multiplayer.is_server() and not clean.is_empty():
		title = clean
		_sync()


## Хост: посадить бота в свободный слот.
func add_bot(index: int) -> void:
	if multiplayer.is_server() and slots[index].kind == LobbySlot.Kind.EMPTY:
		slots[index].set_bot(false)
		_sync()


## Хост: освободить слот, занятый ботом.
func remove_bot(index: int) -> void:
	if multiplayer.is_server() and slots[index].kind == LobbySlot.Kind.BOT:
		slots[index].clear()
		_sync()


## Хост: закрыть вход и добрать ботов до четырёх. Зовёт RunLoader.
func begin_run() -> void:
	_is_run_active = true
	# Движок сам рассылает мир каждому, кто подключился, ещё до проверки в _request_enter.
	multiplayer.multiplayer_peer.refuse_new_connections = true
	for slot: LobbySlot in slots:
		if slot.kind == LobbySlot.Kind.EMPTY:
			slot.set_bot(true)
	_sync()


## Хост: снова открыть вход и убрать временных ботов. Зовёт RunLoader.
func end_run() -> void:
	_is_run_active = false
	multiplayer.multiplayer_peer.refuse_new_connections = false
	for slot: LobbySlot in slots:
		if slot.is_temporary:
			slot.clear()
	_sync()


func _on_network_opened() -> void:
	if not multiplayer.is_server():
		_request_enter.rpc_id(1, Network.get_player_name(), Network.VERSION)
		return
	var host_name: String = _clean_name(Network.get_player_name(), 0)
	slots[0].set_human(1, host_name)
	title = ("Лобби %s" % host_name).left(MAX_TITLE_LENGTH) if not Network.get_player_name().is_empty() \
		else "Новое лобби"
	_sync()


func _on_network_closed(_reason: String) -> void:
	_is_run_active = false
	_is_entered = false
	title = ""
	for slot: LobbySlot in slots:
		slot.clear()


func _on_peer_disconnected(id: int) -> void:
	if not multiplayer.is_server():
		return
	var slot: LobbySlot = find_slot(id)
	if slot == null:
		return
	if _is_run_active:
		slot.set_bot(true)
		player_replaced.emit(slot, id)
	else:
		slot.clear()
	_sync()


## Клиент просит место. Хост проверяет сам: лобби могло заполниться, пока клиент подключался.
@rpc("any_peer", "call_remote", "reliable")
func _request_enter(player_name: String, version: String) -> void:
	if not multiplayer.is_server():
		return
	var id: int = multiplayer.get_remote_sender_id()
	if find_slot(id) != null:
		return
	if version != Network.VERSION:
		_reject(id, "У вас и у хоста разные версии игры.")
	elif _is_run_active:
		_reject(id, "Игра в этом лобби уже началась.")
	else:
		for slot: LobbySlot in slots:
			if slot.kind == LobbySlot.Kind.EMPTY:
				slot.set_human(id, _clean_name(player_name, slot.index))
				_sync()
				return
		_reject(id, "В лобби нет свободных мест.")


func _reject(id: int, reason: String) -> void:
	_receive_rejection.rpc_id(id, reason)
	# Клиент отключится сам, как только прочтёт причину. Если нет, отключаем его мы.
	await get_tree().create_timer(REJECT_DELAY).timeout
	if id in multiplayer.get_peers():
		multiplayer.multiplayer_peer.disconnect_peer(id)


@rpc("authority", "call_remote", "reliable")
func _receive_rejection(reason: String) -> void:
	Network.leave(reason)


func _clean_name(player_name: String, index: int) -> String:
	var clean: String = player_name.strip_edges().left(MAX_NAME_LENGTH)
	return clean if not clean.is_empty() else "Игрок %d" % (index + 1)


func _sync() -> void:
	if not Network.is_active():
		return
	Network.publish_lobby(title, get_player_count(), not _is_run_active and get_player_count() < slots.size())
	var data: Array = slots.map(func(slot: LobbySlot) -> Array: return slot.to_array())
	# Рассылаем только тем, кто уже сидит в слоте: отказ не должен выглядеть как вход.
	for slot: LobbySlot in slots:
		if slot.kind == LobbySlot.Kind.HUMAN and slot.id in multiplayer.get_peers():
			_receive.rpc_id(slot.id, title, data)
	_apply_changes()


@rpc("authority", "call_remote", "reliable")
func _receive(new_title: String, data: Array) -> void:
	title = new_title
	for i in slots.size():
		slots[i].from_array(data[i])
	_apply_changes()


func _apply_changes() -> void:
	if not _is_entered:
		_is_entered = true
		entered.emit()
	changed.emit()
