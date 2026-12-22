class_name SearchScreen
extends PanelContainer
## Поиск лобби: список из Steam и прямое подключение по IP.

signal closed

const ROW_SCENE: PackedScene = preload("res://game/ui/menu/lobby_list_row.tscn")
const NO_STEAM_TEXT: String = "Steam не запущен, поэтому списка лобби нет. Можно подключиться по IP."

@onready var _status: Label = %Status
@onready var _list: VBoxContainer = %List
@onready var _address: LineEdit = %Address
@onready var _refresh_button: Button = %RefreshButton
@onready var _join_button: Button = %JoinButton
@onready var _host_button: Button = %HostButton


func _ready() -> void:
	_refresh_button.pressed.connect(_refresh)
	_join_button.pressed.connect(_join_by_ip)
	_address.text_submitted.connect(func(_text: String) -> void: _join_by_ip())
	_host_button.pressed.connect(Network.host_game)
	(%BackButton as Button).pressed.connect(_on_back_pressed)
	Network.lobby_list_received.connect(_show_lobbies)
	Network.failed.connect(_on_network_failed)
	visibility_changed.connect(_on_visibility_changed)


func _on_visibility_changed() -> void:
	if is_visible_in_tree():
		_set_busy(false)
		_refresh()


func _refresh() -> void:
	_clear_list()
	_refresh_button.disabled = not Network.is_steam_available()
	if not Network.is_steam_available():
		_status.text = NO_STEAM_TEXT
		return
	_status.text = "Ищем лобби…"
	Network.request_lobby_list()


func _show_lobbies(lobbies: Array[LobbyInfo]) -> void:
	# Пока Steam отвечал, игрок мог уже начать вход: его сообщение не затираем.
	if not is_visible_in_tree() or Network.is_active():
		return
	_clear_list()
	_status.text = "Открытых лобби нет. Создайте своё." if lobbies.is_empty() else "Нажмите на лобби, чтобы войти."
	for info: LobbyInfo in lobbies:
		var row: LobbyListRow = ROW_SCENE.instantiate()
		_list.add_child(row)
		row.setup(info)
		row.pressed.connect(_join_lobby.bind(info))


func _join_lobby(info: LobbyInfo) -> void:
	_set_busy(true)
	Network.join_lobby(info)


func _join_by_ip() -> void:
	var address: String = _address.text.strip_edges()
	_set_busy(true)
	Network.join_game(address if not address.is_empty() else "127.0.0.1")


func _on_back_pressed() -> void:
	Network.leave()  # отменяем вход, если он ещё идёт
	closed.emit()


func _on_network_failed(reason: String) -> void:
	if is_visible_in_tree():
		_set_busy(false)
		_status.text = reason
		Network.last_reason = ""


func _set_busy(is_busy: bool) -> void:
	_join_button.disabled = is_busy
	_host_button.disabled = is_busy
	for row: Button in _list.get_children():
		row.disabled = is_busy
	if is_busy:
		_status.text = "Подключаемся…"


func _clear_list() -> void:
	for row: Node in _list.get_children():
		_list.remove_child(row)
		row.queue_free()
