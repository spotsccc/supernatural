class_name ItemDropper
extends Node
## Выбрасывание: выбранный слот по кнопке, все вещи после смерти. Кладёт предметы хост.

const FORWARD_DISTANCE: float = 1.0
const DEATH_RADIUS: float = 0.7
const WALL_MARGIN: float = 0.2
const MAX_FALL: float = 20.0
## Насколько предмет приподнят над полом, чтобы не утонуть в нём.
const FLOOR_OFFSET: float = 0.06
const CHEST_HEIGHT: float = 0.5
const WALL_MASK: int = 1

@onready var _player: Player = get_parent() as Player


## Хозяин: выбросить то, что в выбранном слоте.
func drop_selected() -> void:
	var slot: int = _player.inventory.selected
	if multiplayer.is_server():
		_drop(slot)
	else:
		_drop.rpc_id(1, slot)


@rpc("authority", "call_remote", "reliable")
func _drop(slot: int) -> void:
	if not multiplayer.is_server() or not _player.can_act() or _player.inventory.get_slot(slot) == null:
		return
	_place(slot, -_player.global_basis.z * FORWARD_DISTANCE)


## Хост: выложить всё после смерти. Вещи ложатся кругом, чтобы каждую можно было поднять отдельно.
func drop_all() -> void:
	if not multiplayer.is_server():
		return
	for slot in Inventory.SLOTS:
		if _player.inventory.get_slot(slot) != null:
			_place(slot, Vector3.FORWARD.rotated(Vector3.UP, TAU * slot / Inventory.SLOTS) * DEATH_RADIUS)


func _place(slot: int, offset: Vector3) -> void:
	var point: Vector3 = _find_floor(offset)
	var stack: ItemStack = _player.inventory.get_slot(slot)
	# Сначала кладём, потом забираем: если положить некуда, вещь не пропадёт.
	if WorldItemSpawner.drop(get_tree(), stack, point, _player.rotation.y) != null:
		_player.inventory.take_index(slot)


## Точка на полу рядом с игроком, не за стеной.
func _find_floor(offset: Vector3) -> Vector3:
	var space: PhysicsDirectSpaceState3D = _player.get_world_3d().direct_space_state
	var players: Array[RID] = Player.get_all_rids(get_tree())
	var from: Vector3 = _player.global_position + Vector3.UP * CHEST_HEIGHT
	var to: Vector3 = from + offset
	var wall: Dictionary = space.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, WALL_MASK, players))
	if not wall.is_empty():
		to = (wall["position"] as Vector3) - offset.normalized() * WALL_MARGIN
	var ground: Dictionary = space.intersect_ray(
		PhysicsRayQueryParameters3D.create(to, to + Vector3.DOWN * MAX_FALL, WALL_MASK, players)
	)
	var floor_point: Vector3 = _player.global_position if ground.is_empty() else ground["position"]
	return floor_point + Vector3.UP * FLOOR_OFFSET
