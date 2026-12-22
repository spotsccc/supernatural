class_name SleepPlanner
## Подбирает для каждой точки сна повороты, при которых тело лежит на полу целиком.
## Считается при выпечке: место под мебель занято всегда, поэтому от зерна ответ не зависит.

const TURNS: int = 24
## Лежащий зомби в своих осях: голова сзади. Замерено по костям, с запасом на толщину тела.
const ZOMBIE := AABB(Vector3(-0.4, 0.12, -1.35), Vector3(1.02, 0.35, 1.87))
## Вурдалак свернулся клубком: квадрата хватает при любом повороте.
const GHOUL := AABB(Vector3(-0.7, 0.12, -0.7), Vector3(1.4, 0.35, 1.4))


## real получает повороты, а проверяем на копии, которая уже стоит в физике. Копия — в начале координат.
static func plan(real: HouseInterior, copy: HouseInterior) -> void:
	_block_doors(copy)
	await copy.get_tree().physics_frame
	await copy.get_tree().physics_frame
	var space: PhysicsDirectSpaceState3D = copy.get_world_3d().direct_space_state
	real.sleep_yaws.clear()
	for point: Vector3 in real.sleep_points:
		var yaws := PackedFloat32Array()
		if _fits(space, point, 0.0, GHOUL):
			for i in TURNS:
				var yaw: float = TAU * i / TURNS
				if _fits(space, point, yaw, ZOMBIE):
					yaws.append(yaw)
		real.sleep_yaws.append(yaws)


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


static func _fits(space: PhysicsDirectSpaceState3D, point: Vector3, yaw: float, body: AABB) -> bool:
	var place := Transform3D(Basis(Vector3.UP, yaw), point)
	var query := PhysicsShapeQueryParameters3D.new()
	var box := BoxShape3D.new()
	box.size = body.size
	query.shape = box
	query.transform = place * Transform3D(Basis.IDENTITY, body.get_center())
	query.collision_mask = 1
	if not space.intersect_shape(query, 1).is_empty():
		return false
	# Над лестничным проёмом стен нет, но и пола тоже.
	for i in 8:
		var corner: Vector3 = place * (body.get_endpoint(i) * Vector3(1, 0, 1) + Vector3(0, 0.2, 0))
		var ray := PhysicsRayQueryParameters3D.create(corner, corner + Vector3(0, -0.4, 0), 1)
		if space.intersect_ray(ray).is_empty():
			return false
	return true
