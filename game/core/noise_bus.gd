extends Node
## Автозагрузка NoiseBus: единственный вход для любого шума в игре.
## Шумит хозяин игрока или хост: NoiseBus.report(вид, точка). Слушает только хост.
## Крадущийся игрок просто не вызывает report.

## Только на хосте.
signal noise_made(noise: NoiseEvent)

const TABLE: NoiseTable = preload("res://game/core/noise_table.tres")
## Насколько точка шума может отстоять от игрока, который его прислал, в метрах.
const MAX_REPORT_DISTANCE: float = 5.0


func report(kind: NoiseEvent.Kind, position: Vector3) -> void:
	if multiplayer.is_server():
		_emit(kind, position)
	else:
		_report_to_host.rpc_id(1, kind, position)


@rpc("any_peer", "call_remote", "reliable")
func _report_to_host(kind: int, position: Vector3) -> void:
	if not multiplayer.is_server() or not TABLE.radius.has(kind) or kind == NoiseEvent.Kind.SCREAM:
		return
	var sender: String = str(multiplayer.get_remote_sender_id())
	for player: Node in get_tree().get_nodes_in_group(&"players"):
		if player.name == sender:
			if (player as Node3D).global_position.distance_to(position) <= MAX_REPORT_DISTANCE:
				_emit(kind as NoiseEvent.Kind, position)
			return


func _emit(kind: NoiseEvent.Kind, position: Vector3) -> void:
	var noise := NoiseEvent.new()
	noise.kind = kind
	noise.position = position
	noise.radius = TABLE.radius[kind]
	noise.time = Time.get_ticks_msec() / 1000.0
	noise.house = House.find_at(get_tree(), position)
	noise_made.emit(noise)
