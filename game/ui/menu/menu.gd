extends Control
## Меню: показывает один экран за раз. Если связь с лобби жива, открывается сразу на нём.

@onready var _main: MainScreen = %MainScreen
@onready var _search: SearchScreen = %SearchScreen
@onready var _lobby: LobbyScreen = %LobbyScreen
@onready var _settings: SettingsPanel = %SettingsPanel


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_main.create_pressed.connect(Network.host_lobby)
	_main.search_pressed.connect(_show_screen.bind(_search))
	_main.settings_pressed.connect(_show_screen.bind(_settings))
	_search.closed.connect(_show_screen.bind(_main))
	_settings.closed.connect(_show_screen.bind(_main))
	Lobby.entered.connect(_show_screen.bind(_lobby))
	Network.closed.connect(func(_reason: String) -> void: _show_screen(_main))
	Network.failed.connect(_on_network_failed)
	_show_screen(_lobby if Lobby.is_active() else _main as Control)


func _show_screen(screen: Control) -> void:
	for other: Control in [_main, _search, _lobby, _settings]:
		other.visible = other == screen


## Экран поиска сам показывает, почему не удалось войти. С остальных уходим на главный.
func _on_network_failed(_reason: String) -> void:
	if not _search.visible:
		_show_screen(_main)
