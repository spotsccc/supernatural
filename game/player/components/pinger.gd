class_name Pinger
extends Node
## Метка для команды на предмет или врага. Рисует её HUD каждого игрока (PingLayer).
## У игрока одна метка: новая заменяет старую.

const MAX_DISTANCE: float = 60.0
## В маленький предмет издалека точно не попасть, поэтому берём ближайший к прицелу в этом угле.
const AIM_ANGLE: float = 4.0
const LIFETIME: float = 6.0
const WALL_MASK: int = 1
const ENEMY_HEIGHT: float = 1.0
## Насколько преграда может быть ближе цели: предмет лежит на полу и сам в него упирается.
const WALL_TOLERANCE: float = 0.4

## Что отмечено. null, если метки нет.
var target: Node3D
var time_left: float = 0.0

@onready var _player: Player = get_parent() as Player


func _process(delta: float) -> void:
	time_left = maxf(time_left - delta, 0.0)
	if time_left == 0.0 or not is_instance_valid(target) or not _is_worth_marking(target):
		target = null


## Хозяин: поставить метку туда, куда смотрит.
func ping() -> void:
	var found: Node3D = _find_target()
	if found != null:
		_show.rpc(found.get_path())


func get_point() -> Vector3:
	return _get_aim_point(target)


@rpc("authority", "call_local", "reliable")
func _show(path: NodePath) -> void:
	var node: Node3D = get_node_or_null(path) as Node3D
	if node is Enemy or node is WorldItem:
		target = node
		time_left = LIFETIME


func _find_target() -> Node3D:
	var eyes: Transform3D = _player.get_eyes()
	var candidates: Array[Node] = get_tree().get_nodes_in_group(Enemy.GROUP)
	candidates.append_array(get_tree().get_nodes_in_group(WorldItem.GROUP))
	var best: Node3D = null
	var best_score: float = INF
	for node: Node in candidates:
		var candidate: Node3D = node as Node3D
		var offset: Vector3 = _get_aim_point(candidate) - eyes.origin
		var distance: float = offset.length()
		if distance > MAX_DISTANCE or not _is_worth_marking(candidate):
			continue
		var angle: float = rad_to_deg(offset.angle_to(-eyes.basis.z))
		# Враг большой, вблизи прицел может быть далеко от его середины.
		var size: float = ENEMY_HEIGHT if candidate is Enemy else 0.0
		var allowed: float = AIM_ANGLE + rad_to_deg(atan2(size, distance))
		if angle / allowed < minf(best_score, 1.0) and _is_visible(eyes.origin, candidate):
			best = candidate
			best_score = angle / allowed
	return best


func _is_worth_marking(node: Node3D) -> bool:
	return not node is Enemy or (node as Enemy).is_alive()


func _get_aim_point(node: Node3D) -> Vector3:
	return node.global_position + (Vector3.UP * ENEMY_HEIGHT if node is Enemy else Vector3.ZERO)


func _is_visible(from: Vector3, node: Node3D) -> bool:
	var to: Vector3 = _get_aim_point(node)
	var query := PhysicsRayQueryParameters3D.create(from, to, WALL_MASK, Player.get_all_rids(get_tree()))
	var hit: Dictionary = _player.get_world_3d().direct_space_state.intersect_ray(query)
	return hit.is_empty() or (hit["position"] as Vector3).distance_to(to) <= WALL_TOLERANCE
