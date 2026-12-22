extends Node
## Сетевой менеджер: запускает хост или подключается к нему.

const PORT: int = 7777
const MAX_CLIENTS: int = 3  # хост + 3 клиента = 4 игрока


func _ready() -> void:
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.connection_failed.connect(_on_connection_failed)


func host_game() -> Error:
	var peer := ENetMultiplayerPeer.new()
	var err: Error = peer.create_server(PORT, MAX_CLIENTS)
	if err != OK:
		return err
	multiplayer.multiplayer_peer = peer
	print("Хост запущен, мой id: ", multiplayer.get_unique_id())
	return OK


func join_game(address: String) -> Error:
	var peer := ENetMultiplayerPeer.new()
	var err: Error = peer.create_client(address, PORT)
	if err != OK:
		return err
	multiplayer.multiplayer_peer = peer
	return OK


func _on_peer_connected(id: int) -> void:
	print("[", multiplayer.get_unique_id(), "] подключился игрок ", id)


func _on_peer_disconnected(id: int) -> void:
	print("[", multiplayer.get_unique_id(), "] отключился игрок ", id)


func _on_connected_to_server() -> void:
	print("Я подключился к хосту, мой id: ", multiplayer.get_unique_id())


func _on_connection_failed() -> void:
	print("Не удалось подключиться")
