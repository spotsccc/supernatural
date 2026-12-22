class_name WorldItem
extends Interactable
## Предмет, лежащий в мире. Создаёт его только хост: WorldItemSpawner.drop(...).

const GROUP: StringName = &"world_items"

var stack: ItemStack


func _enter_tree() -> void:
	add_to_group(GROUP)


func _get_prompt(_player: Node3D) -> String:
	if stack == null:
		return ""
	var title: String = Items.get_data(stack.id).title
	return title if stack.count == 1 else "%s ×%d" % [title, stack.count]


## Кладёт предмет в инвентарь. Оружие из занятого слота ложится на место поднятого.
## Патроны и бинты, которые не поместились, остаются лежать.
func _interact(player: Node3D) -> void:
	var inventory: Inventory = player.get_node_or_null(^"Inventory") as Inventory
	# Двое могли взять предмет в одном кадре: он уже отдан первому, но ещё не удалён.
	if inventory == null or is_queued_for_deletion():
		return
	var slot: ItemData.Slot = Items.get_data(stack.id).slot
	if slot != ItemData.Slot.POCKET:
		var old: ItemStack = inventory.take_slot(slot)
		if old != null:
			WorldItemSpawner.drop(get_tree(), old, global_position, rotation.y)
	var left: ItemStack = inventory.add(stack)
	if left == null:
		queue_free()
	else:
		_set_stack.rpc(left.to_array())


@rpc("authority", "call_local", "reliable")
func _set_stack(data: Array) -> void:
	stack = ItemStack.from_array(data)
