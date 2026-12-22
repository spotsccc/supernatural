class_name TestArena
extends Node3D
## Пустая площадка для проверок игрока: пол, игроки и предметы, как в городе, но без врагов и домов.

const PLAYER_SCENE: PackedScene = preload("res://game/player/player.tscn")
const SPACING: float = 6.0


func _ready() -> void:
	if multiplayer.is_server():
		add_player(1)
	else:
		_request_spawn.rpc_id(1)


func add_player(id: int) -> Player:
	var player: Player = PLAYER_SCENE.instantiate()
	player.name = str(id)
	player.position = Vector3($Players.get_child_count() * SPACING, 0.05, 0.0)
	$Players.add_child(player, true)
	return player


@rpc("any_peer", "call_remote", "reliable")
func _request_spawn() -> void:
	add_player(multiplayer.get_remote_sender_id())
