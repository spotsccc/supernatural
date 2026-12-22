class_name SleepPlanner
## Оставляет точки сна, где стоящий зомби и сидящий вурдалак помещаются при любом повороте.
## Считается при выпечке: место под мебель занято всегда, поэтому от зерна ответ не зависит.

## Замерено по костям, с запасом на толщину тела.
const BODY_RADIUS: float = 0.5
const BODY_HEIGHT: float = 1.7


## Для каждой точки copy — годится ли она. copy уже стоит в физике, в начале координат.
static func check(copy: HouseInterior) -> Array[bool]:
	_block_doors(copy)
	await copy.get_tree().physics_frame
	await copy.get_tree().physics_frame
	var space: PhysicsDirectSpaceState3D = copy.get_world_3d().direct_space_state
	var result: Array[bool] = []
	for point: Vector3 in copy.sleep_points:
		result.append(_fits(space, point))
	return result


## Полотно двери распахивается в любую сторону и дальше прямого угла, поэтому закрываем обе с запасом.
static func _block_doors(interior: HouseInterior) -> void:
	var body := StaticBody3D.new()
	interior.add_child(body)
	for door: Door in interior.get_doors():
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(door.width + 0.9, 2.0, door.width * 2.0 + 0.2)
		shape.shape = box
		body.add_child(shape)
		shape.global_transform = Transform3D(door.global_basis, door.get_center() + Vector3(0, 1.0, 0))


static func _fits(space: PhysicsDirectSpaceState3D, point: Vector3) -> bool:
	var query := PhysicsShapeQueryParameters3D.new()
	var body := CylinderShape3D.new()
	body.radius = BODY_RADIUS
	body.height = BODY_HEIGHT
	query.shape = body
	query.transform.origin = point + Vector3.UP * (0.12 + BODY_HEIGHT * 0.5)
	query.collision_mask = 1
	if not space.intersect_shape(query, 1).is_empty():
		return false
	# Над лестничным проёмом стен нет, но и пола тоже.
	for i in 8:
		var edge: Vector3 = point + Vector3(BODY_RADIUS, 0.2, 0.0).rotated(Vector3.UP, TAU * i / 8)
		var ray := PhysicsRayQueryParameters3D.create(edge, edge + Vector3(0, -0.4, 0), 1)
		if space.intersect_ray(ray).is_empty():
			return false
	return true
