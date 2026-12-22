class_name IpTransport
extends NetTransport
## Прямое подключение по IP. Списка лобби у него нет: адрес хоста вводят руками.

var _port: int


func _init(port: int) -> void:
	_port = port


func host(max_players: int) -> void:
	var peer := ENetMultiplayerPeer.new()
	if peer.create_server(_port, max_players - 1) != OK:
		failed.emit("Не удалось открыть лобби: порт %d занят." % _port)
		return
	hosted.emit(peer)


func join(address: String) -> void:
	var peer := ENetMultiplayerPeer.new()
	if peer.create_client(address, _port) != OK:
		failed.emit("Неверный адрес: %s." % address)
		return
	joined.emit(peer)
