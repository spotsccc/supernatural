extends Control
## Лобби: создать игру или подключиться по IP.

const GAME_SCENE: String = "res://game/world/town.tscn"

@onready var _address: LineEdit = %Address
@onready var _host_button: Button = %HostButton
@onready var _join_button: Button = %JoinButton


func _ready() -> void:
	_host_button.pressed.connect(_on_host_pressed)
	_join_button.pressed.connect(_on_join_pressed)
	multiplayer.connected_to_server.connect(_on_connected)
	multiplayer.connection_failed.connect(_on_failed)


func _on_host_pressed() -> void:
	if Network.host_game() != OK:
		print("Не удалось создать сервер (порт занят?)")
		return
	get_tree().change_scene_to_file(GAME_SCENE)


func _on_join_pressed() -> void:
	var address: String = _address.text.strip_edges()
	if address.is_empty():
		address = "127.0.0.1"
	if Network.join_game(address) != OK:
		print("Не удалось начать подключение")
		return
	_join_button.disabled = true  # ждём ответа хоста


func _on_connected() -> void:
	get_tree().change_scene_to_file(GAME_SCENE)


func _on_failed() -> void:
	_join_button.disabled = false
