extends Node
## Проверка SteamTransport без Steam: вместо него подделка, которая запоминает вызовы.
## Настоящий Steam здесь не проверяется. Если расширение GodotSteam установлено, тест ещё
## сверяет, что в нём есть все методы и сигналы, которые мы зовём.

const METHODS: Array[StringName] = [
	&"steamInitEx", &"initRelayNetworkAccess", &"run_callbacks", &"createLobby", &"joinLobby",
	&"leaveLobby", &"requestLobbyList", &"addRequestLobbyListStringFilter",
	&"addRequestLobbyListDistanceFilter", &"setLobbyData", &"getLobbyData", &"setLobbyJoinable",
	&"getLobbyOwner", &"getPersonaName",
]
const SIGNALS: Array[StringName] = [&"lobby_created", &"lobby_match_list", &"lobby_joined"]


class FakeSteam extends RefCounted:
	signal lobby_created(result: int, lobby_id: int)
	signal lobby_match_list(lobbies: Array)
	signal lobby_joined(lobby_id: int, permissions: int, locked: bool, response: int)

	var status: int = 0
	var data: Dictionary = {}
	var filters: Dictionary = {}
	var left: Array[int] = []
	var is_joinable: bool = true

	func steamInitEx(_app_id: int, _embed: bool) -> Dictionary:
		return {"status": status, "verbal": "подделка"}

	func initRelayNetworkAccess() -> void:
		pass

	func run_callbacks() -> void:
		pass

	func addRequestLobbyListStringFilter(key: String, value: String, _comparison: int) -> void:
		filters[key] = value

	func addRequestLobbyListDistanceFilter(_distance: int) -> void:
		pass

	func requestLobbyList() -> void:
		lobby_match_list.emit([11, 22])

	func setLobbyData(_lobby: int, key: String, value: String) -> bool:
		data[key] = value
		return true

	func getLobbyData(lobby: int, key: String) -> String:
		return "Лобби %d" % lobby if key == "title" else "3"

	func setLobbyJoinable(_lobby: int, value: bool) -> bool:
		is_joinable = value
		return true

	func createLobby(_type: int, _members: int) -> void:
		lobby_created.emit(1, 77)

	func joinLobby(lobby: int) -> void:
		lobby_joined.emit(lobby, 0, false, 5)

	func leaveLobby(lobby: int) -> void:
		left.append(lobby)

	func getLobbyOwner(_lobby: int) -> int:
		return 1

	func getPersonaName() -> String:
		return "Анна"


class TestTransport extends SteamTransport:
	func _create_peer() -> MultiplayerPeer:
		return FakePeer.new()


class FakePeer extends OfflineMultiplayerPeer:
	func create_host(_port: int) -> Error:
		return OK


var _failed: int = 0
var _lobbies: Array[LobbyInfo] = []
var _hosted: int = 0
var _reasons: PackedStringArray = []


func _ready() -> void:
	var steam := FakeSteam.new()
	var transport := TestTransport.new(steam, "v")
	add_child(transport)
	steam.status = 2
	_check("Steam не запущен", transport.start(480), false)
	steam.status = 0
	_check("Steam запущен", transport.start(480), true)
	transport.hosted.connect(func(_peer: MultiplayerPeer) -> void: _hosted += 1)
	transport.failed.connect(func(reason: String) -> void: _reasons.append(reason))
	transport.list_received.connect(func(list: Array[LobbyInfo]) -> void: _lobbies = list)

	transport.request_list()
	_check("ищем только свою игру и версию", steam.filters, {SteamTransport.GAME_KEY: "v"})
	_check("лобби в списке", _lobbies.size(), 2)
	_check("строка списка", [_lobbies[1].address, _lobbies[1].title, _lobbies[1].players], ["22", "Лобби 22", 3])

	transport.host(4)
	_check("лобби открыто", _hosted, 1)
	transport.publish("Имя", 2, false)
	_check("данные лобби", steam.data, {SteamTransport.GAME_KEY: "v", "title": "Имя", "players": "2"})
	_check("начатая игра не видна", steam.is_joinable, false)
	transport.close()
	_check("из лобби вышли", steam.left, [77] as Array[int])

	transport.join("33")
	_check("отказ во входе объяснён", _reasons.size(), 1)
	_check_extension()
	print("Steam, подделка: ", "всё сошлось" if _failed == 0 else "ошибок %d" % _failed)
	get_tree().quit(mini(_failed, 1))


func _check_extension() -> void:
	if not Engine.has_singleton(&"Steam"):
		print("Расширение GodotSteam не установлено, его методы не сверены")
		return
	var steam: Object = Engine.get_singleton(&"Steam")
	for method: StringName in METHODS:
		_check("в GodotSteam есть метод %s" % method, steam.has_method(method), true)
	for signal_name: StringName in SIGNALS:
		_check("в GodotSteam есть сигнал %s" % signal_name, steam.has_signal(signal_name), true)
	for method: StringName in [&"create_host", &"create_client"]:
		_check("у SteamMultiplayerPeer есть %s" % method, ClassDB.class_has_method(&"SteamMultiplayerPeer", method), true)


func _check(name_of_check: String, actual: Variant, expected: Variant) -> void:
	if actual != expected:
		_failed += 1
		printerr("НЕ СОШЛОСЬ: %s: получили %s, ждали %s" % [name_of_check, actual, expected])
