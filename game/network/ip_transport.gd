class_name IpTransport
extends NetTransport
## Прямое подключение по IP. Списка лобби у него нет: адрес хоста вводят руками.

## Предел доли пакетов, которую пропускает ENet, в его единицах: 32 из 32.
const FULL_THROTTLE: int = 32
const THROTTLE_INTERVAL_MS: int = 5000

var _port: int


func _init(port: int) -> void:
	_port = port


func host(max_players: int) -> void:
	var peer := ENetMultiplayerPeer.new()
	if peer.create_server(_port, max_players - 1) != OK:
		failed.emit("Не удалось открыть лобби: порт %d занят." % _port)
		return
	# Пока грузится город, ответы запаздывают, и ENet принимает это за забитую сеть: ещё секунд пять
	# выбрасывает почти все положения, и персонажи у других стоят на месте. Запрещаем ему это.
	# Клиенту настройку пересылает сам ENet. Ссылка слабая, иначе peer держал бы сам себя и не закрылся.
	var weak_peer: WeakRef = weakref(peer)
	peer.peer_connected.connect(func(id: int) -> void:
		(weak_peer.get_ref() as ENetMultiplayerPeer).get_peer(id).throttle_configure(THROTTLE_INTERVAL_MS, FULL_THROTTLE, 0))
	hosted.emit(peer)


func join(address: String) -> void:
	var peer := ENetMultiplayerPeer.new()
	if peer.create_client(address, _port) != OK:
		failed.emit("Неверный адрес: %s." % address)
		return
	joined.emit(peer)
