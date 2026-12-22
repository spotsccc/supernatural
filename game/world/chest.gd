class_name Chest
extends Interactable
## Сундук. Открывается один раз. Что внутри, знает только хост: он выкладывает вещи при открытии.

## Сундук стоит у стены: сильнее крышку не откинуть, она уйдёт в стену.
const OPEN_ANGLE: float = deg_to_rad(-62.0)
const OPEN_TIME: float = 0.5
## Где лежат вещи внутри, в осях сундука.
const INSIDE: Vector3 = Vector3(0.0, 0.42, 0.05)
const SPREAD: float = 0.32

## Только у хоста: кладёт Town.
var stacks: Array[ItemStack] = []
var is_open: bool = false

@onready var _lid: Node3D = $Lid


func _get_prompt(_player: Node3D) -> String:
	return "" if is_open else "Открыть сундук"


func _interact(_player: Node3D) -> void:
	_open.rpc()
	for i in stacks.size():
		var offset := Vector3((i - (stacks.size() - 1) * 0.5) * SPREAD, 0.0, 0.0)
		WorldItemSpawner.drop(get_tree(), stacks[i], to_global(INSIDE + offset), global_rotation.y)
	stacks.clear()


@rpc("authority", "call_local", "reliable")
func _open() -> void:
	is_open = true
	# Луч игрока должен проходить сквозь открытый сундук к вещам внутри.
	collision_layer = 0
	create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT) \
		.tween_property(_lid, ^"rotation:x", OPEN_ANGLE, OPEN_TIME)
