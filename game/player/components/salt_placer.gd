class_name SaltPlacer
extends Node3D
## Соль в руке: пока выбран карман с солью, показывает мешочек, а по кнопке атаки сыплет круг.
## Место считает хост по взгляду игрока, соль он же и тратит.

const SALT: StringName = &"salt"
const WALL_MASK: int = 1
const CHEST_HEIGHT: float = 0.9
const MAX_FALL: float = 3.0
## Насколько круг отступает от стены, в которую упёрся взгляд.
const WALL_MARGIN: float = 0.3

@onready var _player: Player = owner as Player


## Дети готовы раньше игрока, поэтому за инвентарём и здоровьем идём, когда готов он сам.
func _ready() -> void:
	_player.ready.connect(_setup)


func _setup() -> void:
	_player.inventory.changed.connect(_update_view)
	_player.inventory.selected_changed.connect(_update_view)
	for signal_of_state: Signal in [_player.vitals.downed, _player.vitals.revived, _player.vitals.died]:
		signal_of_state.connect(_update_view)
	_update_view()


## Верно у всех: в выбранном слоте лежит соль.
func is_held() -> bool:
	var stack: ItemStack = _player.inventory.get_selected()
	return stack != null and stack.id == SALT


## Хозяин игрока: насыпать круг перед собой.
func place() -> void:
	if multiplayer.is_server():
		_place()
	else:
		_place.rpc_id(1)


@rpc("authority", "call_remote", "reliable")
func _place() -> void:
	if not multiplayer.is_server() or not _player.can_act() or not is_held():
		return
	var point: Vector3 = _find_ground()
	# Сначала круг, потом трата: если сыпать некуда, соль остаётся.
	if point != Vector3.INF and SaltCircle.place(get_tree(), point) != null:
		_player.inventory.take_index(_player.inventory.selected)


## Середина круга на полу перед игроком. INF, если под ногами пусто.
func _find_ground() -> Vector3:
	var space: PhysicsDirectSpaceState3D = _player.get_world_3d().direct_space_state
	var players: Array[RID] = Player.get_all_rids(get_tree())
	var forward: Vector3 = -_player.global_basis.z
	var from: Vector3 = _player.global_position + Vector3.UP * CHEST_HEIGHT
	var to: Vector3 = from + forward * SaltCircle.RULES.place_distance
	var wall: Dictionary = space.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, WALL_MASK, players))
	if not wall.is_empty():
		to = (wall["position"] as Vector3) - forward * WALL_MARGIN
	var ground: Dictionary = space.intersect_ray(
		PhysicsRayQueryParameters3D.create(to, to + Vector3.DOWN * MAX_FALL, WALL_MASK, players))
	return Vector3.INF if ground.is_empty() else ground["position"]


func _update_view() -> void:
	visible = is_held() and _player.vitals.is_active()
