extends Node3D
## Город. Хост создаёт врагов, EnemySpawner копирует их клиентам. Игроков создаёт PlayerSpawner.

const ZOMBIE_SCENE: PackedScene = preload("res://game/enemies/zombie/zombie.tscn")
const ZOMBIE_POINT: Vector3 = Vector3(0.0, 0.0, 40.0)
const ZOMBIE_RESPAWN_TIME: float = 2.0

@onready var _enemies: Node3D = $Enemies


func _ready() -> void:
	if multiplayer.is_server():
		_add_zombie()


## Врагов создаёт только хост, а EnemySpawner копирует их клиентам.
## Authority у них остаётся 1 (хост), поэтому двигает и бьёт их хост.
func _add_zombie() -> void:
	var zombie: Zombie = ZOMBIE_SCENE.instantiate()
	zombie.position = ZOMBIE_POINT
	# Труп остаётся лежать, а через пару секунд на старом месте появляется новый зомби.
	zombie.died.connect(func(_enemy: Enemy, _info: DamageInfo) -> void:
		get_tree().create_timer(ZOMBIE_RESPAWN_TIME).timeout.connect(_add_zombie))
	_enemies.add_child(zombie, true)
