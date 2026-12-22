class_name LobbyInfo
extends RefCounted
## Одна строка в поиске лобби.

## Что передать в Network.join_lobby(): у Steam это номер лобби.
var address: String = ""
var title: String = ""
## Сколько слотов занято, вместе с ботами.
var players: int = 0


static func create(p_address: String, p_title: String, p_players: int) -> LobbyInfo:
	var info := LobbyInfo.new()
	info.address = p_address
	info.title = p_title
	info.players = p_players
	return info
