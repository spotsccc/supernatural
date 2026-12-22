class_name WeaponBallistics
## Куда попали пуля, дробь и удар. Считает только геометрию, ничего не меняет.

## Во что попадает пуля: мир (слой 1) и хитбоксы врагов (слой 3).
## Капсулы движения врагов (слой 4) пули не ловят: по ним только ходят и толкаются.
const WORLD_MASK: int = 1
const HIT_MASK: int = WORLD_MASK | Hitbox.LAYER
## Насколько хитбокс может быть «утоплен» в стену, чтобы её край не съел попадание, в метрах.
const WALL_TOLERANCE: float = 0.05


## Направления всех дробин. Для пули одно, прямо вперёд.
static func get_directions(view: Basis, stats: WeaponStats) -> Array[Vector3]:
	var directions: Array[Vector3] = []
	for row: int in stats.pellet_grid.y:
		for column: int in stats.pellet_grid.x:
			var yaw: float = _grid_angle(column, stats.pellet_grid.x, stats.pellet_spread.x)
			var pitch: float = _grid_angle(row, stats.pellet_grid.y, stats.pellet_spread.y)
			directions.append((view * Vector3(tan(yaw), tan(pitch), -1.0)).normalized())
	return directions


## Попадание по лучу: collider, position, normal. Пусто, если промах.
## Точный луч важнее. Если он прошёл мимо врага, пробуем «толстый» радиусом radius.
static func cast(
	space: PhysicsDirectSpaceState3D, from: Vector3, direction: Vector3, distance: float,
	radius: float, exclude: Array[RID]
) -> Dictionary:
	var to: Vector3 = from + direction * distance
	var hit: Dictionary = space.intersect_ray(
		PhysicsRayQueryParameters3D.create(from, to, HIT_MASK, exclude))
	if radius <= 0.0 or (not hit.is_empty() and is_target(hit["collider"])):
		return hit
	if not hit.is_empty():
		to = hit["position"]
	var thick: Dictionary = _cast_thick(space, from, to, radius, exclude)
	return hit if thick.is_empty() else thick


## Ближайшая стена между двумя точками или пусто. Враги не считаются.
static func find_wall(
	space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3, exclude: Array[RID]
) -> Dictionary:
	return space.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, WORLD_MASK, exclude))


static func is_target(node: Object) -> bool:
	return node != null and node.has_method(&"apply_damage")


## Урона по своим нет, поэтому пули пролетают сквозь игроков, а не застревают в спине напарника.
static func get_player_rids(tree: SceneTree) -> Array[RID]:
	var rids: Array[RID] = []
	for player: Node in tree.get_nodes_in_group(&"players"):
		if player is CollisionObject3D:
			rids.append((player as CollisionObject3D).get_rid())
	return rids


static func _grid_angle(index: int, count: int, spread: float) -> float:
	return 0.0 if count < 2 else deg_to_rad(lerpf(-spread, spread, index / (count - 1.0)))


static func _cast_thick(
	space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3, radius: float, exclude: Array[RID]
) -> Dictionary:
	var sphere := SphereShape3D.new()
	sphere.radius = radius
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = sphere
	query.collision_mask = Hitbox.LAYER
	query.exclude = exclude
	query.transform.origin = from
	query.motion = to - from
	var travel: PackedFloat32Array = space.cast_motion(query)
	if travel.is_empty() or travel[1] >= 1.0:
		return {}
	query.transform.origin = from + query.motion * travel[1]
	query.motion = Vector3.ZERO
	query.margin = 0.02
	var contact: Dictionary = space.get_rest_info(query)
	if contact.is_empty():
		return {}
	var point: Vector3 = contact["point"]
	var wall: Dictionary = find_wall(space, from, point, exclude)
	if not wall.is_empty() and from.distance_to(wall["position"]) < from.distance_to(point) - WALL_TOLERANCE:
		return {}
	return {
		"collider": instance_from_id(contact["collider_id"]),
		"position": point,
		"normal": contact["normal"],
	}
