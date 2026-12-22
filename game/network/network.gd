extends Node
## Автозагрузка Network: соединение с другими игроками.
## Прячет, чем соединяемся (IP или Steam), и сообщает, когда связь появилась и пропала.
## Кто сидит в лобби, знает Lobby, загрузку и возврат из забега ведёт RunLoader.

## Связь есть: у хоста сразу, у клиента после ответа хоста.
signal opened
## Связь закрыта. reason пустой, если вышли сами.
signal closed(reason: String)
## Создать лобби или войти не получилось.
signal failed(reason: String)
signal lobby_list_received(lobbies: Array[LobbyInfo])

const SETTINGS: NetworkSettings = preload("res://game/network/network_settings.tres")
## Разные версии вместе не играют. Поднимать, когда меняются RPC или состав сцен.
const VERSION: String = "1"

## Почему связь закрылась или не появилась. Меню показывает это и стирает.
var last_reason: String = ""

var _ip := IpTransport.new(SETTINGS.port)
## null, если Steam не запущен или расширения нет.
var _steam: SteamTransport
## Чем соединены сейчас. null, пока ни с кем не соединены.
var _active: NetTransport
var _connect_timer := Timer.new()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_connect_timer.one_shot = true
	_connect_timer.timeout.connect(_fail.bind("Хост не отвечает."))
	add_child(_connect_timer)
	_add_transport(_ip)
	_start_steam()
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.connection_failed.connect(_fail.bind("Не удалось подключиться к хосту."))
	multiplayer.server_disconnected.connect(_on_server_disconnected)


func is_steam_available() -> bool:
	return _steam != null


func is_active() -> bool:
	return _active != null


func is_using_steam() -> bool:
	return _active != null and _active == _steam


## Создать лобби: в Steam, если он запущен, иначе по IP.
func host_lobby() -> void:
	_host_with(_steam if _steam != null else _ip as NetTransport)


## Войти в лобби из списка.
func join_lobby(info: LobbyInfo) -> void:
	_join_with(_steam, info.address)


func request_lobby_list() -> void:
	(_steam if _steam != null else _ip as NetTransport).request_list()


## Открыть лобби по IP. Ответ нужен сразу, поэтому возвращаем ошибку.
func host_game() -> Error:
	_host_with(_ip)
	return OK if is_active() else ERR_CANT_CREATE


## Подключиться по IP.
func join_game(address: String) -> Error:
	_join_with(_ip, address)
	return OK if is_active() else ERR_CANT_CONNECT


## Что показывать в поиске. Зовёт Lobby на хосте.
func publish_lobby(title: String, players: int, is_open: bool) -> void:
	if _active != null:
		_active.publish(title, players, is_open)


## Разорвать связь. Остальные узнают об этом сразу, а не по таймауту.
func leave(reason: String = "") -> void:
	if _active == null:
		return
	last_reason = reason
	_reset()
	closed.emit(reason)


## Имя из Steam или пусто.
func get_player_name() -> String:
	return _active.get_player_name() if _active != null else ""


func _start_steam() -> void:
	if not Engine.has_singleton(&"Steam"):
		return
	var transport := SteamTransport.new(Engine.get_singleton(&"Steam"), VERSION)
	if transport.start(SETTINGS.steam_app_id):
		_steam = transport
		_add_transport(_steam)
	else:
		transport.free()


func _add_transport(transport: NetTransport) -> void:
	add_child(transport)
	transport.hosted.connect(_on_hosted.bind(transport))
	transport.joined.connect(_on_joined.bind(transport))
	transport.failed.connect(_fail)
	transport.list_received.connect(lobby_list_received.emit)


func _host_with(transport: NetTransport) -> void:
	_reset()
	_active = transport
	transport.host(SETTINGS.max_players)


func _join_with(transport: NetTransport, address: String) -> void:
	_reset()
	_active = transport
	_connect_timer.start(SETTINGS.connect_timeout)
	transport.join(address)


func _on_hosted(peer: MultiplayerPeer, transport: NetTransport) -> void:
	# Steam мог ответить уже после того, как игрок нажал «Назад».
	if transport != _active:
		peer.close()
		transport.close()
		return
	multiplayer.multiplayer_peer = peer
	opened.emit()


func _on_joined(peer: MultiplayerPeer, transport: NetTransport) -> void:
	if transport != _active:
		peer.close()
		transport.close()
		return
	multiplayer.multiplayer_peer = peer


func _on_connected_to_server() -> void:
	_connect_timer.stop()
	opened.emit()


func _on_server_disconnected() -> void:
	leave("Хост вышел, игра закончилась.")


func _fail(reason: String) -> void:
	last_reason = reason
	_reset()
	failed.emit(reason)


func _reset() -> void:
	_connect_timer.stop()
	if multiplayer.multiplayer_peer != null:
		multiplayer.multiplayer_peer.close()
	# С «офлайновым» пиром is_server() возвращает true, и сцены можно запускать отдельно от сети.
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	var transport: NetTransport = _active
	_active = null
	if transport != null:
		transport.close()
