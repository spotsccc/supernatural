class_name WorldItem
extends Interactable
## Предмет, лежащий в мире. Создаёт его только хост: WorldItemSpawner.drop(...).

var stack: ItemStack


func _get_prompt(_player: Node3D) -> String:
	if stack == null:
		return ""
	var title: String = Items.get_data(stack.id).title
	return title if stack.count == 1 else "%s ×%d" % [title, stack.count]


## Кладёт предмет в инвентарь. Что не поместилось, остаётся лежать.
func _interact(player: Node3D) -> void:
	var inventory: Inventory = player.get_node_or_null(^"Inventory") as Inventory
	if inventory == null:
		return
	var left: ItemStack = inventory.add(stack)
	if left == null:
		queue_free()
	else:
		_set_stack.rpc(left.to_array())


@rpc("authority", "call_local", "reliable")
func _set_stack(data: Array) -> void:
	stack = ItemStack.from_array(data)
