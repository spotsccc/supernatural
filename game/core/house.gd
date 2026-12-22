class_name House
extends Node3D
## Дом как место: умеет ответить, находится ли точка внутри.
## Нужен шуму (слышно только в том же доме) и дневным врагам (не выходят за порог).
## Вешается на корень сцены дома, границы задаются в инспекторе.

const GROUP: StringName = &"houses"

## Внутренний объём дома в его координатах, вместе с подвалом и вторым этажом.
@export var bounds: AABB = AABB(Vector3(-4.0, -0.5, -4.0), Vector3(8.0, 4.0, 8.0))


func _enter_tree() -> void:
	add_to_group(GROUP)


func contains(point: Vector3) -> bool:
	return bounds.has_point(to_local(point))


## Дом, внутри которого лежит точка, или null.
static func find_at(tree: SceneTree, point: Vector3) -> House:
	for node: Node in tree.get_nodes_in_group(GROUP):
		var house: House = node as House
		if house != null and house.contains(point):
			return house
	return null
