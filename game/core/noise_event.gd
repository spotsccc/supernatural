class_name NoiseEvent
extends RefCounted
## Один шум. Живёт только на хосте, врагам приходит через NoiseBus.noise_made.

enum Kind {
	INTERACT_SLOW,  ## взять предмет, открыть дверь или сундук удержанием
	STEP,
	INTERACT_FAST,
	MELEE,          ## удар кулаком или топором
	JUMP,
	RUN,
	CHAINSAW,
	REVOLVER,
	SHOTGUN,
	RIFLE,
	SCREAM,         ## крик проснувшегося врага
}

const LOUD: Array[Kind] = [Kind.CHAINSAW, Kind.REVOLVER, Kind.SHOTGUN, Kind.RIFLE]
## Стены лежат на слое 1. На нём же стоят игроки, их луч пропускает.
const WALL_MASK: int = 1

var kind: Kind
var position: Vector3
var radius: float
## Время хоста в секундах. Шумы в пределах одной секунды слушатель считает одним.
var time: float
## Дом, в котором шумели. null, если шумели на улице.
var house: House


## Слышно ли шум в этой точке. ear — точка на высоте головы слушателя.
func is_heard_at(ear: Vector3, listener_house: House, table: NoiseTable) -> bool:
	if house == null or house != listener_house:
		return false
	var distance: float = position.distance_to(ear)
	if distance > radius:
		return false
	return distance <= radius * table.wall_factor or not _is_blocked(ear)


## Будит ли шум сразу, без стадии «насторожен». Вызывать, если шум слышно.
func wakes_instantly(ear: Vector3, table: NoiseTable) -> bool:
	return kind in LOUD and position.distance_to(ear) <= table.instant_wake_distance


func _is_blocked(ear: Vector3) -> bool:
	var query := PhysicsRayQueryParameters3D.create(position, ear, WALL_MASK)
	var excluded: Array[RID] = []
	for player: Node in house.get_tree().get_nodes_in_group(&"players"):
		if player is CollisionObject3D:
			excluded.append((player as CollisionObject3D).get_rid())
	query.exclude = excluded
	return not house.get_world_3d().direct_space_state.intersect_ray(query).is_empty()
