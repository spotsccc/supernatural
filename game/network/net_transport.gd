class_name NetTransport
extends Node
## Способ соединить игроков: прямой IP или Steam. Остальная игра о разнице не знает,
## она получает готовый MultiplayerPeer и дальше работает с обычными RPC.
## Ответы приходят сигналами, потому что Steam отвечает не сразу.

signal hosted(peer: MultiplayerPeer)
signal joined(peer: MultiplayerPeer)
signal failed(reason: String)
signal list_received(lobbies: Array[LobbyInfo])


## Открыть лобби на max_players человек вместе с хостом.
func host(_max_players: int) -> void:
	pass


func join(_address: String) -> void:
	pass


## Попросить список открытых лобби. Ответ приходит в list_received.
func request_list() -> void:
	var nothing: Array[LobbyInfo] = []
	list_received.emit(nothing)


## Обновить то, что видно в поиске. is_open = false прячет лобби.
func publish(_title: String, _players: int, _is_open: bool) -> void:
	pass


func close() -> void:
	pass


## Имя игрока, если транспорт его знает.
func get_player_name() -> String:
	return ""
