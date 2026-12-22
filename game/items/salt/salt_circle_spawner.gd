class_name SaltCircleSpawner
extends MultiplayerSpawner
## Создаёт круги из соли у всех игроков. Лежит в сцене ночи один раз.


func _init() -> void:
	spawn_function = _create


func _enter_tree() -> void:
	add_to_group(SaltCircle.SPAWNER_GROUP)


func _create(at: Vector3) -> Node:
	var circle: SaltCircle = (load(SaltCircle.SCENE_PATH) as PackedScene).instantiate()
	circle.position = at
	return circle
