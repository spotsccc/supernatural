class_name Spectator
extends Node3D
## Наблюдение после смерти: камера за спиной живого напарника. Мышь крутит камеру, клик меняет напарника.
## Работает только у хозяина игрока. Если живых не осталось, камера остаётся на последнем месте.

const FOLLOW_SPEED: float = 12.0
const LOOK_HEIGHT: float = 1.5

## За кем наблюдаем, или null.
var target: Player

@onready var _arm: SpringArm3D = $Arm
@onready var _camera: Camera3D = $Arm/Camera3D


func _ready() -> void:
	set_process(false)


func start(from: Player) -> void:
	global_position = from.global_position + Vector3.UP * LOOK_HEIGHT
	rotation = Vector3(deg_to_rad(-15.0), from.rotation.y, 0.0)
	_camera.current = true
	set_process(true)
	next(1)


func turn(offset: Vector2) -> void:
	rotation.y -= offset.x
	rotation.x = clampf(rotation.x - offset.y, deg_to_rad(-80.0), deg_to_rad(60.0))


## Следующий живой по кругу. Лежачий тоже подходит: его ещё могут поднять.
func next(step: int) -> void:
	var living: Array[Player] = []
	for node: Node in get_tree().get_nodes_in_group(Player.GROUP):
		var player: Player = node as Player
		if player != null and not player.vitals.is_dead:
			living.append(player)
	if living.is_empty():
		target = null
		return
	var index: int = living.find(target)
	target = living[posmod(index + step, living.size())] if index >= 0 else living[0]
	_arm.clear_excluded_objects()
	for rid: RID in Player.get_all_rids(get_tree()):
		_arm.add_excluded_object(rid)


func _process(delta: float) -> void:
	if not is_instance_valid(target) or target.vitals.is_dead:
		next(1)
	if target != null:
		var goal: Vector3 = target.global_position + Vector3.UP * LOOK_HEIGHT
		global_position = global_position.lerp(goal, 1.0 - exp(-FOLLOW_SPEED * delta))
