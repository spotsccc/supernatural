class_name ItemStack
extends RefCounted
## Содержимое одного слота инвентаря или предмета на земле.
## Состояние оружия (патроны в магазине, бензин) едет вместе с ним, когда его передают.

var id: StringName
var count: int = 1
## Сколько патронов в кармане освящено. Освящённые тратятся первыми.
var blessed: int = 0
## Только у огнестрельного: патроны в магазине и сколько из них освящено.
var loaded: int = 0
var loaded_blessed: int = 0
## Только у бензопилы: секунды работы в баке.
var fuel: float = 0.0
## Только у топора: сколько заточенных ударов осталось.
var sharp_hits: int = 0


static func create(p_id: StringName, p_count: int = 1) -> ItemStack:
	var stack := ItemStack.new()
	stack.id = p_id
	stack.count = p_count
	return stack


func to_array() -> Array:
	return [id, count, blessed, loaded, loaded_blessed, fuel, sharp_hits]


static func from_array(data: Array) -> ItemStack:
	if data.is_empty():
		return null
	var stack := ItemStack.create(data[0], data[1])
	stack.blessed = data[2]
	stack.loaded = data[3]
	stack.loaded_blessed = data[4]
	stack.fuel = data[5]
	stack.sharp_hits = data[6]
	return stack
