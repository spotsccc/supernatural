class_name InteriorFiller
extends RefCounted
## Обставляет один дом по зерну: мебель, ковры, следы нечисти и улики.
## Работает у всех игроков одинаково, поэтому по сети обстановка не передаётся.

const PROPS: String = "res://game/world/props/%s.scn"
## Чем занять место: вид места, затем роль комнаты.
const FURNITURE: Dictionary = {
	"bed": {
		"bedroom": ["bed", "bed_red"], "living": ["bench"], "study": ["bench"], "kitchen": ["stove"],
		"workshop": ["crates"], "cellar": ["crates"],
	},
	"tall": {
		"bedroom": ["wardrobe", "wardrobe", "clock"], "living": ["bookshelf", "cupboard", "clock"], "study": ["bookshelf"],
		"kitchen": ["cupboard", "rack"], "workshop": ["rack"], "cellar": ["rack"],
	},
	"low": {
		"bedroom": ["dresser", "side_table"], "living": ["dresser", "side_table"], "study": ["desk", "dresser"],
		"kitchen": ["side_table"], "workshop": ["side_table", "desk"], "cellar": ["side_table"], "hall": ["side_table", "dresser"],
	},
	"small": {
		"bedroom": ["stool", "basket"], "living": ["stool", "basket", "crate"], "study": ["stool", "basket"],
		"kitchen": ["barrel", "basket", "sack"], "workshop": ["crate", "barrel", "sack"], "cellar": ["barrel", "crate", "sack"],
		"hall": ["stool", "basket"],
	},
	"center": {
		"bedroom": ["table_round"], "living": ["table", "table_round"], "study": ["table_round", "table"], "kitchen": ["table"],
		"workshop": ["workbench"], "cellar": ["workbench"],
	},
}
const EMPTY_CHANCE: float = 0.12
const CHEST_CHANCE: float = 0.22
const CEILING: float = 2.8
## Дальше этого соседи спящему не мешают, и место выбирает зерно.
const BED_SPACE: float = 1.2
const ITEM_GAIN: float = 0.75
## Где на мебели помещается сидящий вурдалак, в осях предмета. Между шкафом и потолком 0,7 м.
const PERCHES: Dictionary[String, Vector3] = {
	"res://game/world/props/wardrobe.scn": Vector3(0.0, 2.06, 0.02),
	"res://game/world/props/bookshelf.scn": Vector3(0.0, 2.07, 0.02),
}
## Не на каждом шкафу кто-то есть, иначе шкаф сам предупреждал бы об опасности.
const PERCH_CHANCE: float = 0.75

var interior: HouseInterior
var rng: RandomNumberGenerator
## Корень всего, что расставлено: при новом зерне удаляется целиком.
var root: Node3D
## Открытые места для вещей, в мировых координатах.
var spots: Array[Vector3] = []
var chests: Array[Chest] = []
## Номера точек сна в interior, перемешанные по зерну.
var sleep_order: Array[int] = []

var _roles: PackedStringArray = []


func fill(p_interior: HouseInterior, p_rng: RandomNumberGenerator) -> void:
	interior = p_interior
	rng = p_rng
	var old: Node = interior.get_node_or_null(^"Filling")
	if old != null:
		interior.remove_child(old)
		old.free()
	root = Node3D.new()
	root.name = "Filling"
	interior.add_child(root)
	for roles: String in interior.room_roles:
		var options: PackedStringArray = roles.split(",")
		_roles.append(options[rng.randi() % options.size()])
	_furniture()
	_floors()
	_walls()
	for point: Vector3 in interior.floor_points:
		spots.append(interior.to_global(point + Vector3(0, 0.08, 0)))
	for index: int in _shuffled(range(interior.sleep_points.size())):
		sleep_order.append(index)
	for door: Door in interior.get_doors():
		door.reset(rng.randf() < 0.35, false)


func _furniture() -> void:
	var low: Array[int] = []
	for i in interior.slot_kinds.size():
		if interior.slot_kinds[i] == "low":
			low.append(i)
	# Хотя бы один сундук есть в каждом доме.
	var sure: int = low[rng.randi() % low.size()]
	for i in interior.slot_kinds.size():
		var kind: String = interior.slot_kinds[i]
		var role: String = _roles[interior.slot_rooms[i]]
		var options: Array = (FURNITURE[kind] as Dictionary).get(role, [])
		var is_chest: bool = i == sure or (kind == "low" and rng.randf() < CHEST_CHANCE)
		if options.is_empty() or (not is_chest and rng.randf() < EMPTY_CHANCE):
			continue
		var id: String = "chest" if is_chest else options[rng.randi() % options.size()]
		var prop: Node3D = place(id, interior.slot_transforms[i])
		if prop is Chest:
			chests.append(prop as Chest)
		for marker: Node in prop.find_children("Loot*", "Marker3D", false, false):
			spots.append((marker as Node3D).global_position)


## id предмета из game/world/props, transform в осях дома. Имена одинаковы у всех: по ним ходят RPC.
func place(id: String, transform: Transform3D) -> Node3D:
	var prop: Node3D = (load(PROPS % id) as PackedScene).instantiate()
	prop.name = "%s%d" % [id.to_pascal_case(), root.get_child_count()]
	prop.transform = transform
	root.add_child(prop)
	return prop


func _floors() -> void:
	for i in interior.room_rects.size():
		var rect: Rect2 = interior.room_rects[i]
		var y: float = interior.room_floors[i]
		var center: Vector2 = rect.get_center()
		if _roles[i] in ["bedroom", "living", "study"] and rng.randf() < 0.75 and minf(rect.size.x, rect.size.y) > 2.8:
			var yaw: float = (PI * 0.5 if rect.size.y > rect.size.x else 0.0) + rng.randf_range(-0.12, 0.12)
			place("rug_red" if rng.randf() < 0.5 else "rug_blue", Transform3D(Basis(Vector3.UP, yaw), Vector3(center.x, y, center.y)))
		var litter: Array[String] = ["blood", "slime", "books", "hay"]
		for k in rng.randi_range(1, 2):
			var inner: Rect2 = rect.grow(-0.8)
			var spot := Vector3(rng.randf_range(inner.position.x, inner.end.x), y, rng.randf_range(inner.position.y, inner.end.y))
			if _is_over_stairs(spot):
				continue
			# Слои не должны мерцать друг в друге: каждый чуть выше.
			spot.y += 0.035 + 0.004 * k
			place(litter[rng.randi() % litter.size()], Transform3D(Basis(Vector3.UP, rng.randf() * TAU), spot))


## Над лестничным проёмом пола нет, кляксы там висели бы в воздухе.
func _is_over_stairs(spot: Vector3) -> bool:
	for area: AABB in interior.stair_areas:
		if area.has_point(spot):
			return true
	return false


func _walls() -> void:
	for transform: Transform3D in interior.wall_points:
		var roll: float = rng.randf()
		if roll < 0.35:
			place("picture", transform)
		elif roll < 0.5:
			place("mirror", transform)
		elif roll < 0.68:
			place("blood_wall", transform.translated_local(Vector3(0, -0.2, 0)))


## Улики. Кровь и слизь бывают в любом доме, поэтому у каждого врага свои особые предметы.
func add_clues(enemy: RunState.StrongEnemy, has_note: bool, note_text: String) -> void:
	for node: Node in root.get_children():
		# Обычные зеркала и картины уступают стены уликам.
		if node.name.begins_with("Mirror") or node.name.begins_with("Picture") or node.name.begins_with("BloodWall"):
			root.remove_child(node)
			node.free()
	if enemy == RunState.StrongEnemy.GHOST:
		_ghost_clues()
	else:
		_golem_clues()
		if has_note:
			_note(note_text)


func _ghost_clues() -> void:
	for i in interior.wall_points.size():
		place("mirror_covered" if i % 2 == 1 else "frost", interior.wall_points[i])
	for threshold: Transform3D in interior.thresholds:
		place("salt_line", threshold.translated_local(Vector3(0, 0.005, 0)))


func _golem_clues() -> void:
	for i in interior.floor_points.size():
		if i % 2 == 0 or interior.floor_points.size() < 4:
			var point: Vector3 = interior.floor_points[i]
			place("hook", Transform3D(Basis(Vector3.UP, rng.randf() * TAU), point + Vector3(0, CEILING - 0.05, 0)))
	var front: Transform3D = interior.thresholds[interior.front_threshold]
	for door: Door in interior.get_doors():
		if door.name.begins_with("Front") and door.position.distance_to(front.origin) < 1.5:
			door.reset(false, true)
	place("splinters", front)
	# След тянется с улицы через порог в глубину первой комнаты.
	var floor_y: float = front.origin.y
	for i in 5:
		var z: float = 5.6 - i * 1.9
		var y: float = 0.045
		var tilt: float = 0.0
		if z > 1.6:
			y = -floor_y + 0.03
		elif z > 0.2:
			continue
		place("blood_trail", front * Transform3D(Basis(Vector3.UP, rng.randf_range(-0.12, 0.12)) * Basis(Vector3.RIGHT, tilt), Vector3(rng.randf_range(-0.15, 0.15), y + i * 0.001, z)))


func _note(text: String) -> void:
	var spot: Vector3 = spots.pop_at(rng.randi() % spots.size())
	var prop: Node3D = place("note", Transform3D(Basis.IDENTITY, interior.to_local(spot) - Vector3(0, 0.03, 0)))
	var note := TownNote.new()
	note.name = "Text"
	note.text = text
	note.collision_layer = Interactable.LAYER
	note.collision_mask = 0
	prop.add_child(note)
	var shape := CollisionShape3D.new()
	var ball := SphereShape3D.new()
	ball.radius = 0.25
	shape.shape = ball
	note.add_child(shape)


func _shuffled(list: Array) -> Array:
	for i in list.size():
		var swap: int = rng.randi_range(i, list.size() - 1)
		var held: Variant = list[i]
		list[i] = list[swap]
		list[swap] = held
	return list


## Места для спящих: сначала зомби, потом вурдалаки, в мировых координатах.
## Зомби стоят где угодно. Вурдалаки сидят на шкафах, а кому шкафа не хватило, забиваются в углы.
func get_beds(zombies: int, ghouls: int) -> Array[Transform3D]:
	var beds: Array[Transform3D] = []
	var taken: Array[Vector3] = []
	var perches: Array[Transform3D] = _find_perches()
	var perched: Array[Transform3D] = []
	for i in mini(ghouls, perches.size()):
		if rng.randf() < PERCH_CHANCE:
			perched.append(perches[i])
	var corners: Array[int] = sleep_order.duplicate()
	corners.sort_custom(func(a: int, b: int) -> bool:
		return _corner_offset(interior.sleep_points[a]).length() < _corner_offset(interior.sleep_points[b]).length())
	var cornered: Array[Transform3D] = []
	for i in ghouls - perched.size():
		var place: Vector3 = _take_place(corners, taken)
		var away: Vector3 = -_corner_offset(place)
		cornered.append(Transform3D(Basis(Vector3.UP, atan2(away.x, away.z)), place))
	for i in zombies:
		var place: Vector3 = _take_place(sleep_order, taken)
		beds.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU), place))
	beds.append_array(perched + cornered)
	for i in beds.size():
		beds[i] = interior.global_transform * beds[i]
	return beds


## Первое по порядку место, где до соседей не меньше BED_SPACE. В тесном доме — самое свободное.
func _take_place(order: Array[int], taken: Array[Vector3]) -> Vector3:
	var best: Vector3 = interior.sleep_points[order[0]]
	var best_space: float = -1.0
	for index: int in order:
		var point: Vector3 = interior.sleep_points[index]
		var space: float = BED_SPACE
		for other: Vector3 in taken:
			space = minf(space, point.distance_to(other))
		for item: Vector3 in interior.floor_points:
			space = minf(space, point.distance_to(item) + ITEM_GAIN)
		if space > best_space:
			best_space = space
			best = point
		if best_space >= BED_SPACE:
			break
	taken.append(best)
	return best


## Верх шкафов этого дома, по порядку зерна. Z смотрит в комнату.
func _find_perches() -> Array[Transform3D]:
	var perches: Array[Transform3D] = []
	for prop: Node3D in root.get_children():
		if prop.scene_file_path in PERCHES:
			perches.append(prop.transform.translated_local(PERCHES[prop.scene_file_path]))
	perches.assign(_shuffled(perches))
	return perches


## Насколько точка не дотянула до ближайшего угла своей комнаты.
func _corner_offset(point: Vector3) -> Vector3:
	var best := Vector3(100.0, 0.0, 100.0)
	for i in interior.room_rects.size():
		var rect: Rect2 = interior.room_rects[i]
		if absf(interior.room_floors[i] - point.y) > 1.0 or not rect.grow(0.1).has_point(Vector2(point.x, point.z)):
			continue
		for corner: Vector2 in [rect.position, rect.end, Vector2(rect.position.x, rect.end.y), Vector2(rect.end.x, rect.position.y)]:
			var offset := Vector3(corner.x - point.x, 0.0, corner.y - point.z)
			if offset.length() < best.length():
				best = offset
	return best
