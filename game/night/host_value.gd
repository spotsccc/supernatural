class_name HostValue
extends Node
## Одно значение, которое меняет хост, а видят все: какие свечи горят, пуст ли флакон.
## Опоздавший с загрузкой клиент сам спрашивает текущее значение, поэтому ничего не теряет.

## У всех, когда пришло новое значение.
signal changed

var value: Variant


func _ready() -> void:
	if multiplayer.is_server():
		return
	# Город грузится на паузе, и хост входит в него последним: до снятия паузы отвечать некому.
	if get_tree().paused:
		RunLoader.run_started.connect(_ask, CONNECT_ONE_SHOT)
	else:
		_ask()


func _ask() -> void:
	_request.rpc_id(1)


## Хост: записать и разослать. Одинаковое значение второй раз не шлём.
func share(new_value: Variant) -> void:
	if multiplayer.is_server() and new_value != value:
		_receive.rpc(new_value)


@rpc("any_peer", "call_remote", "reliable")
func _request() -> void:
	if multiplayer.is_server():
		_receive.rpc_id(multiplayer.get_remote_sender_id(), value)


@rpc("authority", "call_local", "reliable")
func _receive(new_value: Variant) -> void:
	value = new_value
	changed.emit()
