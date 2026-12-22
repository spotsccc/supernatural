class_name WorldItemSpawner
extends MultiplayerSpawner
## Создаёт предметы в мире у всех игроков. Лежит в сцене города один раз.

const WORLD_ITEM_SCENE: PackedScene = preload("res://game/items/world_item.tscn")
const GROUP: StringName = &"world_item_spawner"
const PLACEHOLDER_SIZE: Vector3 = Vector3(0.25, 0.12, 0.12)


func _init() -> void:
	spawn_function = _create


func _enter_tree() -> void:
	add_to_group(GROUP)


## Хост: положить предмет в мир. position — в мировых координатах.
static func drop(tree: SceneTree, stack: ItemStack, position: Vector3, yaw: float = 0.0) -> WorldItem:
	var spawner: WorldItemSpawner = tree.get_first_node_in_group(GROUP) as WorldItemSpawner
	if spawner == null or not spawner.is_multiplayer_authority():
		return null
	return spawner.spawn([stack.to_array(), position, yaw]) as WorldItem


func _create(data: Array) -> Node:
	var item: WorldItem = WORLD_ITEM_SCENE.instantiate()
	item.stack = ItemStack.from_array(data[0])
	item.position = data[1]
	item.rotation.y = data[2]
	var model_scene: PackedScene = Items.get_data(item.stack.id).world_scene
	item.add_child(model_scene.instantiate() if model_scene != null else _create_placeholder())
	return item


## Коробка вместо модели, которой ещё нет.
func _create_placeholder() -> Node3D:
	var box := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = PLACEHOLDER_SIZE
	box.mesh = mesh
	return box
