class_name SteamTransport
extends NetTransport
## Лобби и соединение через Steam (расширение GodotSteam).
## К классам расширения обращаемся по имени, а не напрямую: без него или без запущенного Steam
## проект должен открываться и работать по IP.

## В приложении 480 лобби создают разработчики со всего мира. По этой метке отличаем свои.
const GAME_KEY: String = "supernatural_demo"
const TITLE_KEY: String = "title"
const PLAYERS_KEY: String = "players"

# Значения перечислений Steam. Через Object их не достать по имени.
const _RESULT_OK: int = 1
const _LOBBY_TYPE_PUBLIC: int = 2
const _COMPARISON_EQUAL: int = 0
const _DISTANCE_WORLDWIDE: int = 3
const _ENTER_SUCCESS: int = 1
const _INIT_OK: int = 0

var _steam: Object
var _version: String
var _lobby_id: int = 0
## Лобби, в которое просимся. Хосту сигнал о входе в своё лобби приходит тоже, его пропускаем.
var _joining_id: int = 0


## steam — синглтон Steam, в тестах подделка. version — чтобы не видеть лобби старых сборок.
func _init(steam: Object, version: String) -> void:
	_steam = steam
	_version = version
	# Ответы Steam нужны и на загрузке, и на экране итогов, когда игра стоит на паузе.
	process_mode = Node.PROCESS_MODE_ALWAYS


## Возвращает false, если Steam не запущен.
func start(app_id: int) -> bool:
	var result: Dictionary = _steam.call(&"steamInitEx", app_id, false)
	if result.get("status", -1) != _INIT_OK:
		print("Steam недоступен: ", result.get("verbal", ""))
		return false
	# Соединение идёт через серверы Valve, поэтому порты на роутере открывать не нужно.
	_steam.call(&"initRelayNetworkAccess")
	_steam.connect(&"lobby_created", _on_lobby_created)
	_steam.connect(&"lobby_match_list", _on_lobby_match_list)
	_steam.connect(&"lobby_joined", _on_lobby_joined)
	return true


func _process(_delta: float) -> void:
	_steam.call(&"run_callbacks")


func _exit_tree() -> void:
	close()


func host(max_players: int) -> void:
	_steam.call(&"createLobby", _LOBBY_TYPE_PUBLIC, max_players)


func join(address: String) -> void:
	_joining_id = address.to_int()
	_steam.call(&"joinLobby", _joining_id)


func request_list() -> void:
	_steam.call(&"addRequestLobbyListStringFilter", GAME_KEY, _version, _COMPARISON_EQUAL)
	_steam.call(&"addRequestLobbyListDistanceFilter", _DISTANCE_WORLDWIDE)
	_steam.call(&"requestLobbyList")


func publish(title: String, players: int, is_open: bool) -> void:
	if _lobby_id == 0:
		return
	_steam.call(&"setLobbyData", _lobby_id, TITLE_KEY, title)
	_steam.call(&"setLobbyData", _lobby_id, PLAYERS_KEY, str(players))
	# Закрытое лобби Steam сам убирает из списка.
	_steam.call(&"setLobbyJoinable", _lobby_id, is_open)


func close() -> void:
	if _lobby_id != 0:
		_steam.call(&"leaveLobby", _lobby_id)
	_lobby_id = 0
	_joining_id = 0


func get_player_name() -> String:
	return _steam.call(&"getPersonaName")


func _on_lobby_created(result: int, lobby_id: int) -> void:
	if result != _RESULT_OK:
		failed.emit("Steam не создал лобби (код %d)." % result)
		return
	_lobby_id = lobby_id
	_steam.call(&"setLobbyData", lobby_id, GAME_KEY, _version)
	var peer: MultiplayerPeer = _create_peer()
	if peer == null or peer.call(&"create_host", 0) != OK:
		close()
		failed.emit("Steam не открыл соединение.")
		return
	hosted.emit(peer)


func _on_lobby_match_list(lobby_ids: Array) -> void:
	var lobbies: Array[LobbyInfo] = []
	for id: int in lobby_ids:
		lobbies.append(LobbyInfo.create(
			str(id),
			_steam.call(&"getLobbyData", id, TITLE_KEY),
			str(_steam.call(&"getLobbyData", id, PLAYERS_KEY)).to_int()
		))
	list_received.emit(lobbies)


func _on_lobby_joined(lobby_id: int, _permissions: int, _locked: bool, response: int) -> void:
	if lobby_id != _joining_id:
		# Своё лобби или ответ на вход, который уже отменили.
		if lobby_id != _lobby_id:
			_steam.call(&"leaveLobby", lobby_id)
		return
	_joining_id = 0
	if response != _ENTER_SUCCESS:
		failed.emit("Не удалось войти: лобби закрыто или уже заполнено.")
		return
	_lobby_id = lobby_id
	var peer: MultiplayerPeer = _create_peer()
	if peer == null or peer.call(&"create_client", _steam.call(&"getLobbyOwner", lobby_id), 0) != OK:
		close()
		failed.emit("Steam не соединил с хостом.")
		return
	joined.emit(peer)


func _create_peer() -> MultiplayerPeer:
	return ClassDB.instantiate(&"SteamMultiplayerPeer") as MultiplayerPeer
