class_name Inventory
extends Node
## Инвентарь игрока: ближний бой, огнестрельное и четыре кармана.
## Меняет только хост, остальные видят копию. Чтобы изменить, клиент просит хост через своё действие
## (подобрать, выбросить, перезарядить), а не правит инвентарь сам.

## У всех, после любого изменения.
signal changed

const POCKETS: int = 4

var melee: ItemStack
var gun: ItemStack
var pockets: Array[ItemStack] = [null, null, null, null]


func _enter_tree() -> void:
	# Игрок отдаёт права хозяину вместе с детьми, а инвентарём распоряжается хост.
	set_multiplayer_authority(1)


## Хост: положить предмет. Возвращает то, что не поместилось, или null.
## Занятый слот оружия не заменяется: старое сначала снимают через take_slot.
func add(stack: ItemStack) -> ItemStack:
	var data: ItemData = Items.get_data(stack.id)
	match data.slot:
		ItemData.Slot.MELEE:
			if melee != null:
				return stack
			melee = stack
		ItemData.Slot.GUN:
			if gun != null:
				return stack
			gun = stack
		ItemData.Slot.POCKET:
			_fill_pockets(stack, data.stack_size)
	sync()
	return stack if data.slot == ItemData.Slot.POCKET and stack.count > 0 else null


## Хост: забрать count предметов из карманов. Возвращает забранное, освящённые идут первыми.
func take(id: StringName, count: int) -> ItemStack:
	var taken := ItemStack.create(id, 0)
	for blessed_only: bool in [true, false]:
		for i in POCKETS:
			var pocket: ItemStack = pockets[i]
			if pocket == null or pocket.id != id:
				continue
			var available: int = pocket.blessed if blessed_only else pocket.count
			var amount: int = mini(available, count - taken.count)
			var blessed: int = mini(amount, pocket.blessed)
			pocket.count -= amount
			pocket.blessed -= blessed
			taken.count += amount
			taken.blessed += blessed
			if pocket.count == 0:
				pockets[i] = null
	sync()
	return taken


## Хост: освободить слот целиком, например чтобы выбросить. pocket нужен только для карманов.
func take_slot(slot: ItemData.Slot, pocket: int = 0) -> ItemStack:
	var stack: ItemStack
	match slot:
		ItemData.Slot.MELEE:
			stack = melee
			melee = null
		ItemData.Slot.GUN:
			stack = gun
			gun = null
		ItemData.Slot.POCKET:
			stack = pockets[pocket]
			pockets[pocket] = null
	sync()
	return stack


func count_of(id: StringName) -> int:
	var total: int = 0
	for pocket: ItemStack in pockets:
		if pocket != null and pocket.id == id:
			total += pocket.count
	return total


## Хост: разослать копию. Звать и после правки полей самого ItemStack (выстрел, заточка).
func sync() -> void:
	var data: Array = []
	for stack: ItemStack in [melee, gun] + pockets:
		data.append([] if stack == null else stack.to_array())
	_receive.rpc(data)
	changed.emit()


@rpc("authority", "call_remote", "reliable")
func _receive(data: Array) -> void:
	melee = ItemStack.from_array(data[0])
	gun = ItemStack.from_array(data[1])
	for i in POCKETS:
		pockets[i] = ItemStack.from_array(data[2 + i])
	changed.emit()


func _fill_pockets(stack: ItemStack, stack_size: int) -> void:
	# Сначала доливаем начатые карманы, потом занимаем пустые.
	for fill_empty: bool in [false, true]:
		for i in POCKETS:
			if stack.count == 0:
				return
			if (pockets[i] == null) != fill_empty or (not fill_empty and pockets[i].id != stack.id):
				continue
			if fill_empty:
				pockets[i] = ItemStack.create(stack.id, 0)
			var amount: int = mini(stack_size - pockets[i].count, stack.count)
			var blessed: int = mini(amount, stack.blessed)
			pockets[i].count += amount
			pockets[i].blessed += blessed
			stack.count -= amount
			stack.blessed -= blessed
