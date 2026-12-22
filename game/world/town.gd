extends Node3D
## Город. Хост создаёт игроков, PlayerSpawner копирует их клиентам.

const PLAYER_SCENE: PackedScene = preload("res://game/player/player.tscn")
const SPAWN_POINT: Vector3 = Vector3(0.0, 0.1, 52.0)
const ZOMBIE_SCENE: PackedScene = preload("res://game/enemies/zombie/zombie.tscn")
const ZOMBIE_POINT: Vector3 = Vector3(0.0, 0.0, 40.0)
const ZOMBIE_RESPAWN_TIME: float = 2.0

@onready var _players: Node3D = $Players
@onready var _enemies: Node3D = $Enemies


func _ready() -> void:
	if multiplayer.is_server():
		multiplayer.peer_disconnected.connect(_remove_player)
		_add_player(1)  # сам хост
		_add_zombie()
	else:
		# Клиент загрузил город и просит хост создать ему игрока.
		_request_spawn.rpc_id(1)


@rpc("any_peer", "call_remote", "reliable")
func _request_spawn() -> void:
	_add_player(multiplayer.get_remote_sender_id())


func _add_player(id: int) -> void:
	var player: Node3D = PLAYER_SCENE.instantiate()
	player.name = str(id)
	player.position = SPAWN_POINT + Vector3(_players.get_child_count() * 1.5, 0.0, 0.0)
	_players.add_child(player, true)


func _remove_player(id: int) -> void:
	var player: Node = _players.get_node_or_null(str(id))
	if player != null:
		player.queue_free()


## Врагов создаёт только хост, а EnemySpawner копирует их клиентам.
## Authority у них остаётся 1 (хост), поэтому двигает и бьёт их хост.
func _add_zombie() -> void:
	var zombie: Zombie = ZOMBIE_SCENE.instantiate()
	zombie.position = ZOMBIE_POINT
	# Труп остаётся лежать, а через пару секунд на старом месте появляется новый зомби.
	zombie.died.connect(func(_enemy: Enemy, _info: DamageInfo) -> void:
		get_tree().create_timer(ZOMBIE_RESPAWN_TIME).timeout.connect(_add_zombie))
	_enemies.add_child(zombie, true)
