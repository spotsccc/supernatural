class_name NightPlayers
## Вопросы ночи об игроках: кто жив, кто на ногах, кто на территории церкви.

const GROUP: StringName = &"players"
const GROUNDS_GROUP: StringName = &"church_grounds"


static func get_all(tree: SceneTree) -> Array[Node3D]:
	var players: Array[Node3D] = []
	for node: Node in tree.get_nodes_in_group(GROUP):
		if node is Node3D and not node.is_queued_for_deletion():
			players.append(node as Node3D)
	return players


## Живые, в том числе лежащие.
static func get_living(tree: SceneTree) -> Array[Node3D]:
	return get_all(tree).filter(func(player: Node3D) -> bool: return not _has_flag(player, &"is_dead"))


static func is_standing(player: Node3D) -> bool:
	return not _has_flag(player, &"is_dead") and not _has_flag(player, &"is_downed")


## Если территории на карте нет, снаружи не бывает никого: Тьма не должна убивать из-за пустой карты.
static func is_on_grounds(player: Node3D) -> bool:
	var areas: Array[Node] = player.get_tree().get_nodes_in_group(GROUNDS_GROUP)
	return areas.is_empty() or areas.any(func(area: Node) -> bool:
		return (area as Area3D).overlaps_body(player))


## Расстояние до ближайшего живого игрока. INF, если живых нет.
static func distance_to_nearest(tree: SceneTree, point: Vector3) -> float:
	var nearest: float = INF
	for player: Node3D in get_living(tree):
		nearest = minf(nearest, player.global_position.distance_to(point))
	return nearest


static func _has_flag(player: Node3D, flag: StringName) -> bool:
	var vitals: Node = player.get_node_or_null(^"Vitals")
	return vitals != null and vitals.get(flag) == true
