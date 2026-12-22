class_name PlayerSpawner
extends MultiplayerSpawner
## Создаёт персонажей в городе по слотам лобби. Работает на хосте, клиентам приходят копии.
## Места старта — ноды Marker3D в группе POINTS_GROUP. Без них игроки встают рядом с DEFAULT_POINT.

const PLAYER_SCENE: PackedScene = preload("res://game/player/player.tscn")
const POINTS_GROUP: StringName = &"player_spawns"
const DEFAULT_POINT: Vector3 = Vector3(0.0, 0.1, 52.0)
const DEFAULT_GAP: float = 1.5


func _init() -> void:
	# Место старта едет вместе с командой на создание. Синхронизатор положения его не передаст:
	# им распоряжается хозяин персонажа, а не хост.
	spawn_function = _create


func _ready() -> void:
	if not multiplayer.is_server():
		return
	Lobby.player_replaced.connect(_on_player_replaced)
	# Ждём весь город, чтобы персонаж появился в готовом мире.
	owner.ready.connect(_spawn_all, CONNECT_ONE_SHOT)


func get_spawn_position(index: int) -> Vector3:
	var points: Array[Node] = get_tree().get_nodes_in_group(POINTS_GROUP)
	if index < points.size():
		return (points[index] as Node3D).global_position
	return DEFAULT_POINT + Vector3(index * DEFAULT_GAP, 0.0, 0.0)


func _spawn_all() -> void:
	if not Lobby.is_active():
		# Город запустили из редактора без лобби: играем одни.
		spawn_player(multiplayer.get_unique_id(), 0)
		return
	for slot: LobbySlot in Lobby.slots:
		if slot.kind == LobbySlot.Kind.HUMAN:
			spawn_player(slot.id, slot.index)
		elif slot.kind == LobbySlot.Kind.BOT:
			Lobby.bot_needed.emit(slot, null)


## Хост: создать персонажа у всех. id — имя ноды: id игрока в сети, у бота отрицательное число.
func spawn_player(id: int, index: int) -> Player:
	var slot: LobbySlot = Lobby.find_slot(id)
	var display_name: String = slot.display_name if slot != null else ""
	return spawn([id, get_spawn_position(index), display_name]) as Player


func _create(data: Array) -> Node:
	var player: Player = PLAYER_SCENE.instantiate()
	player.name = str(data[0])
	player.position = data[1]
	player.display_name = data[2]
	return player


func _on_player_replaced(slot: LobbySlot, old_id: int) -> void:
	var character: Node3D = get_node(spawn_path).get_node_or_null(str(old_id))
	# Пока ботов в игре нет, управлять телом некому, и оно исчезает.
	if Lobby.bot_needed.get_connections().is_empty() and character != null:
		character.queue_free()
	Lobby.bot_needed.emit(slot, character)
