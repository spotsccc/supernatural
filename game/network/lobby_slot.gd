class_name LobbySlot
extends RefCounted
## Одно из четырёх мест в лобби и в забеге.

enum Kind { EMPTY, HUMAN, BOT }

var index: int = 0
var kind: Kind = Kind.EMPTY
## Имя ноды персонажа в Players: id игрока в сети, у бота отрицательное число.
var id: int = 0
var display_name: String = ""
## Бот только на этот забег: занял пустой слот при запуске или заменил вышедшего.
## После забега место снова свободно.
var is_temporary: bool = false


static func create(p_index: int) -> LobbySlot:
	var slot := LobbySlot.new()
	slot.index = p_index
	return slot


func is_host() -> bool:
	return kind == Kind.HUMAN and id == MultiplayerPeer.TARGET_PEER_SERVER


func clear() -> void:
	kind = Kind.EMPTY
	id = 0
	display_name = ""
	is_temporary = false


func set_human(peer_id: int, player_name: String) -> void:
	kind = Kind.HUMAN
	id = peer_id
	display_name = player_name
	is_temporary = false


func set_bot(p_is_temporary: bool) -> void:
	kind = Kind.BOT
	id = -(index + 1)
	display_name = "Бот %d" % (index + 1)
	is_temporary = p_is_temporary


func to_array() -> Array:
	return [kind, id, display_name, is_temporary]


func from_array(data: Array) -> void:
	kind = data[0]
	id = data[1]
	display_name = data[2]
	is_temporary = data[3]
