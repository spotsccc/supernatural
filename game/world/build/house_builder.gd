class_name HouseBuilder
extends RefCounted
## Собирает сцену дома из планировки HousePlans.

const P := preload("res://game/world/build/house_plans.gd")
const LEAF_THICKNESS: float = 0.07
## Насколько второй этаж нависает над улицей.
const JETTY: float = 0.32
## Пролом в потолке. В крыше над ним дыра шире, чтобы свет падал отвесно.
const HOLE := Vector2(1.15, 1.0)

var plan: Dictionary
var kit: MeshKit
var walls: WallKit
var root: House
var interior: HouseInterior
var doors: Node3D
## Отдельная случайность досок и обломков, см. WallKit.boards.
var ruin := RandomNumberGenerator.new()
var light: HouseLight


func build(id: String, p_plan: Dictionary) -> House:
	plan = p_plan
	kit = MeshKit.new(hash(id))
	walls = WallKit.new(kit)
	ruin.seed = hash(id) + 1
	light = HouseLight.new()
	light.name = "Light"
	root = House.new()
	root.name = id.to_pascal_case()
	interior = HouseInterior.new()
	interior.name = "Interior"
	doors = Node3D.new()
	doors.name = "Doors"
	root.add_child(doors)
	root.add_child(interior)
	root.add_child(light)
	var size: Vector2 = plan.size
	var bottom: float = P.FLOOR - P.STOREY - 0.3 if plan.has("basement") else -0.3
	var top: float = P.FLOOR + plan.storeys * P.STOREY
	# До внутренней стороны стен: отсюда враги отмеряют метр, на который достают за порог.
	root.bounds = AABB(Vector3((P.WALL - size.x) * 0.5, bottom, (P.WALL - size.y) * 0.5), Vector3(size.x - P.WALL, top - bottom, size.y - P.WALL))

	for level: int in plan.levels:
		_floor(level)
		_partitions(level)
		if level >= 0:
			_outer_walls(level)
	if plan.has("basement"):
		_basement()
	_ceiling()
	if plan.has("stairs"):
		for level: int in plan.stairs.levels:
			_stairs(level)
	_roof()
	for level: int in plan.levels:
		_slots(level)
		for hole: Rect2 in _holes(level) + _holes(level + 1):
			# С запасом на размер кляксы. Под маршем на первом этаже тоже ничего не кладём.
			var area: Rect2 = hole.grow(0.7)
			interior.stair_areas.append(AABB(Vector3(area.position.x, level_y(level) - 0.5, area.position.y), Vector3(area.size.x, 1.0, area.size.y)))
	_sign()
	_light()
	kit.build(root)
	return root


static func level_y(level: int) -> float:
	return P.FLOOR + level * P.STOREY


func _area(level: int) -> Rect2:
	if level < 0:
		return plan.basement
	return Rect2(-plan.size * 0.5, plan.size)


## Проёмы в полу уровня, через которые проходит лестница снизу.
func _holes(level: int) -> Array[Rect2]:
	if plan.has("stairs") and level - 1 in plan.stairs.levels:
		return [Rect2(plan.stairs.x + 0.7, plan.stairs.z - P.STAIR_WIDTH * 0.5, P.STAIR_RUN - 0.7, P.STAIR_WIDTH)]
	return []


static func cut(rect: Rect2, holes: Array[Rect2]) -> Array[Rect2]:
	var parts: Array[Rect2] = [rect]
	for hole: Rect2 in holes:
		var next: Array[Rect2] = []
		for part: Rect2 in parts:
			var h: Rect2 = part.intersection(hole)
			if h.get_area() < 0.001:
				next.append(part)
				continue
			next.append(Rect2(part.position, Vector2(part.size.x, h.position.y - part.position.y)))
			next.append(Rect2(Vector2(part.position.x, h.end.y), Vector2(part.size.x, part.end.y - h.end.y)))
			next.append(Rect2(Vector2(part.position.x, h.position.y), Vector2(h.position.x - part.position.x, h.size.y)))
			next.append(Rect2(Vector2(h.end.x, h.position.y), Vector2(part.end.x - h.end.x, h.size.y)))
		parts = next.filter(func(p: Rect2) -> bool: return p.size.x > 0.01 and p.size.y > 0.01)
	return parts


func _floor(level: int) -> void:
	var y: float = level_y(level)
	for part: Rect2 in cut(_area(level), _holes(level)):
		var center := Vector3(part.get_center().x, y - P.SLAB * 0.5 - 0.01, part.get_center().y)
		if level < 0:
			kit.solid(&"stone", center, Vector3(part.size.x, P.SLAB, part.size.y), Palette.MORTAR)
			_flagstones(part, y)
		else:
			kit.solid(&"wood", center, Vector3(part.size.x, P.SLAB, part.size.y), Palette.TIMBER, MeshKit.FIBRE)
			_planks(part, y)
			if level > 0 or plan.has("basement"):
				_joists(part, y - P.SLAB)


func _planks(rect: Rect2, y: float) -> void:
	var z: float = rect.position.y
	while z < rect.end.y - 0.01:
		var depth: float = minf(0.24, rect.end.y - z)
		var x: float = rect.position.x
		while x < rect.end.x - 0.01:
			var length: float = minf(kit.rng.randf_range(1.6, 3.4), rect.end.x - x)
			var h: float = y + kit.rng.randf_range(-0.004, 0.006)
			var color: Color = kit.vary(Palette.PLANK.lerp(Palette.TIMBER, kit.rng.randf() * 0.5))
			kit.quad(&"wood", Vector3(x + 0.006, h, z + depth - 0.006), Vector3(x + length - 0.006, h, z + depth - 0.006),
				Vector3(x + length - 0.006, h, z + 0.006), Vector3(x + 0.006, h, z + 0.006), color, MeshKit.FIBRE)
			x += length
		z += depth


func _flagstones(rect: Rect2, y: float) -> void:
	var saved: Transform3D = kit.frame
	kit.frame = saved * Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3(rect.position.x, y - 0.03, rect.end.y))
	var z: float = 0.0
	while z < rect.size.y - 0.05:
		var row: float = minf(kit.rng.randf_range(0.5, 0.8), rect.size.y - z)
		var x: float = 0.0
		while x < rect.size.x - 0.05:
			var width: float = minf(kit.rng.randf_range(0.5, 1.1), rect.size.x - x)
			kit.stone(x, x + width, z, z + row, 0.0, 0.03, Palette.STONE_DARK.lerp(Palette.STONE, kit.rng.randf() * 0.5))
			x += width
		z += row
	kit.frame = saved


func _joists(rect: Rect2, y: float) -> void:
	var count: int = int(rect.size.x / 1.3)
	for i in count:
		var x: float = rect.position.x + (i + 0.5) * rect.size.x / count
		kit.beam(&"wood", Vector3(x, y - 0.09, rect.position.y + 0.1), Vector3(x, y - 0.09, rect.end.y - 0.1), 0.16, 0.2, Palette.TIMBER)


func _ceiling() -> void:
	var y: float = level_y(plan.storeys)
	var rect: Rect2 = _area(0)
	for part: Rect2 in cut(rect, _roof_holes(HOLE)):
		kit.solid(&"wood", Vector3(part.get_center().x, y - 0.1, part.get_center().y), Vector3(part.size.x, 0.2, part.size.y), Palette.PLANK, MeshKit.FIBRE)
	_joists(rect, y - 0.2)


func _roof_holes(size: Vector2) -> Array[Rect2]:
	var holes: Array[Rect2] = []
	for center: Vector2 in plan.get("roof_holes", []):
		holes.append(Rect2(center - size * 0.5, size))
	return holes


## Темнота дома, щели для лучей и свет из проломов. Всё считает HouseLight уже в игре.
func _light() -> void:
	var probe := ReflectionProbe.new()
	probe.name = "Gloom"
	probe.position = root.bounds.get_center()
	# Край в толще стен: внутренняя сторона уже в темноте, уличная ещё нет.
	probe.size = root.bounds.size + Vector3(0.5, 0.0, 0.5)
	IndoorAir.setup(probe, &"house_air")
	light.add_child(probe)
	var y: float = level_y(plan.storeys) - 0.2
	for hole: Rect2 in _roof_holes(HOLE):
		var center := Vector3(hole.get_center().x, y, hole.get_center().y)
		light.roof_holes.append(Transform3D(Basis.from_scale(Vector3(HOLE.x, 1.0, HOLE.y)), center))
		_debris(center - Vector3(0, P.STOREY - 0.2, 0))


## Обломки крыши под проломом. Без коллизии: лежат низко, и сетка врагов от них не зависит.
func _debris(center: Vector3) -> void:
	var saved: int = kit.rng.state
	for i in 16:
		var spot: Vector3 = center + Vector3(ruin.randfn(0.0, 0.38), 0.03, ruin.randfn(0.0, 0.34))
		var turn := Basis.from_euler(Vector3(ruin.randf_range(-0.15, 0.15), ruin.randf() * TAU, ruin.randf_range(-0.15, 0.15)))
		if i % 4 == 0:
			kit.box(&"wood", spot, Vector3(ruin.randf_range(0.4, 0.8), 0.04, 0.12), Palette.PLANK, MeshKit.FIBRE, turn, 0.01)
		else:
			kit.box(&"stone", spot, Vector3(ruin.randf_range(0.14, 0.3), 0.035, ruin.randf_range(0.12, 0.24)), Palette.ROOF, MeshKit.SPOTS, turn, 0.015)
	kit.rng.state = saved


func _outer_walls(level: int) -> void:
	var rect: Rect2 = _area(level)
	var y: float = level_y(level)
	var height: float = P.STOREY - (0.0 if level + 1 < plan.storeys else 0.1)
	var corners: Array[Vector2] = [
		Vector2(rect.position.x, rect.end.y), rect.end, Vector2(rect.end.x, rect.position.y), rect.position,
	]
	for i in 4:
		var a: Vector2 = corners[i]
		var b: Vector2 = corners[(i + 1) % 4]
		var length: float = a.distance_to(b)
		var openings: Array = WallKit.pick(plan.levels[level].openings, a, b)
		var is_street_side: bool = i == 0 and level > 0
		kit.frame = WallKit.frame_of(a, b, y)
		var stone_part: bool = level == 0 and plan.style != "timber"
		var out: float = P.WALL * 0.5
		walls.core(length, height, P.WALL, openings, Palette.MORTAR if stone_part else Palette.PLASTER, Palette.PLASTER_IN, out)
		if level == 0:
			# Цоколь прикрывает щель между полом и землёй.
			var base: Array = []
			kit.solid(&"stone", Vector3(length * 0.5, -0.35, 0), Vector3(length + P.WALL, 0.7, P.WALL), Palette.MORTAR)
			walls.masonry(length, -0.5, 0.0, out, base, out + 0.05, Palette.STONE_DARK, 0.0)
		if stone_part:
			walls.masonry(length, 0.0, height, out, openings, out + 0.04)
		elif is_street_side:
			_jetty(length, height, openings)
		else:
			walls.timber(length, 0.0, height, out, openings, out)
		if level == 0 and not stone_part:
			walls.masonry(length, 0.0, 0.75, out, openings, out + 0.05)
		for opening: Dictionary in openings:
			if opening.kind == "window":
				var thickness: float = P.WALL + (JETTY * 2.0 if is_street_side else 0.0)
				walls.window_frame(opening, thickness)
				walls.boards(opening, thickness * 0.5 + 0.09, ruin, light.gaps)
			else:
				walls.door_frame(opening, P.WALL)
				_door(opening, P.WALL)
				_steps(opening)
		if kit.rng.randf() < 0.75:
			_ivy(length, height * (plan.storeys - level), openings, out)
		_inner_trim(length, height, openings, P.WALL)
	kit.frame = Transform3D.IDENTITY


## Второй этаж нависает над улицей: накладная стена на выпущенных балках.
func _jetty(length: float, height: float, openings: Array) -> void:
	var out: float = P.WALL * 0.5
	var saved: Transform3D = kit.frame
	kit.frame = saved * Transform3D(Basis.IDENTITY, Vector3(0, 0, out + JETTY * 0.5))
	walls.core(length, height, JETTY, openings, Palette.PLASTER, Palette.PLASTER, out)
	kit.frame = saved * Transform3D(Basis.IDENTITY, Vector3(0, 0, JETTY))
	walls.timber(length, 0.0, height, out, openings, out)
	kit.frame = saved
	var count: int = int(length / 1.2)
	for i in count + 1:
		var x: float = lerpf(0.0, length, float(i) / count)
		kit.beam(&"wood", Vector3(x, -0.13, 0), Vector3(x, -0.13, out + JETTY + 0.14), 0.2, 0.24, Palette.TIMBER)


func _ivy(length: float, height: float, openings: Array, out: float) -> void:
	for x: float in [0.3, length - 0.3, length * kit.rng.randf_range(0.3, 0.7)]:
		var free: bool = true
		for opening: Dictionary in openings:
			free = free and absf(opening.t - x) > opening.w * 0.5 + 0.5
		if free and kit.rng.randf() < 0.6:
			walls.ivy(x, -0.2, height * kit.rng.randf_range(0.5, 0.95), out, kit.rng.randf_range(0.6, 1.1))


## Плинтус и обвязка внутри, чтобы комнаты не были голыми коробками.
func _inner_trim(length: float, height: float, openings: Array, thickness: float) -> void:
	var z: float = -thickness * 0.5 - 0.02
	for span: Vector2 in WallKit.free_spans(length, 0.0, 0.2, openings, 0.05, 0.0):
		kit.beam(&"wood", Vector3(span.x, 0.09, z), Vector3(span.y, 0.09, z), 0.05, 0.18, Palette.TIMBER)
	for opening: Dictionary in openings:
		for side: int in [-1, 1]:
			var x: float = opening.t + side * (opening.w * 0.5 + 0.12)
			kit.beam(&"wood", Vector3(x, 0.0, z + 0.01), Vector3(x, height - 0.2, z + 0.01), 0.16, 0.05, Palette.TIMBER)


func _partitions(level: int) -> void:
	var y: float = level_y(level)
	for pair: Array in plan.levels[level].walls:
		var a: Vector2 = pair[0]
		var b: Vector2 = pair[1]
		var length: float = a.distance_to(b)
		var openings: Array = WallKit.pick(plan.levels[level].openings, a, b)
		kit.frame = WallKit.frame_of(a, b, y)
		var color: Color = Palette.STONE_DARK if level < 0 else Palette.PLASTER_IN
		walls.core(length, P.STOREY - P.SLAB, P.PARTITION, openings, color, color)
		_inner_trim(length, P.STOREY, openings, P.PARTITION)
		kit.frame = kit.frame * Transform3D(Basis(Vector3.UP, PI), Vector3(length, 0, 0))
		var mirrored: Array = []
		for opening: Dictionary in openings:
			var copy: Dictionary = opening.duplicate()
			copy.t = length - opening.t
			mirrored.append(copy)
		mirrored.reverse()
		_inner_trim(length, P.STOREY, mirrored, P.PARTITION)
		kit.frame = WallKit.frame_of(a, b, y)
		for opening: Dictionary in openings:
			walls.door_frame(opening, P.PARTITION, Palette.TIMBER_LIGHT)
			if opening.kind == "door":
				_door(opening, P.PARTITION)
	kit.frame = Transform3D.IDENTITY


func _door(opening: Dictionary, thickness: float) -> void:
	var is_front: bool = opening.kind == "front"
	# Широкий парадный вход закрывают две створки.
	var leaves: int = 2 if opening.w > 1.6 else 1
	for i in leaves:
		var width: float = (opening.w - 0.06) / leaves
		var node := Door.new()
		node.name = "%s%d" % ["Front" if is_front else "Door", doors.get_child_count()]
		node.width = width
		node.collision_layer = Interactable.LAYER
		node.collision_mask = 0
		node.has_quiet_way = true
		doors.add_child(node)
		var hinge := Transform3D(Basis.IDENTITY, Vector3(opening.t - opening.w * 0.5 + 0.03, 0, thickness * 0.1))
		if i == 1:
			hinge = Transform3D(Basis(Vector3.UP, PI), Vector3(opening.t + opening.w * 0.5 - 0.03, 0, thickness * 0.1))
		node.transform = kit.frame * hinge
		var reach := CollisionShape3D.new()
		reach.name = "Reach"
		var reach_shape := BoxShape3D.new()
		reach_shape.size = Vector3(width, opening.h, 0.5)
		reach.shape = reach_shape
		reach.position = Vector3(width * 0.5, opening.h * 0.5, 0)
		node.add_child(reach)
		var leaf := AnimatableBody3D.new()
		leaf.name = "Leaf"
		leaf.sync_to_physics = false
		leaf.collision_mask = 0
		node.add_child(leaf)
		var look := MeshKit.new(kit.rng.randi())
		var height: float = opening.h - 0.04
		var boards: int = 5
		for k in boards:
			look.box(&"wood", Vector3((k + 0.5) * width / boards, height * 0.5 + 0.01, 0), Vector3(width / boards - 0.01, height, LEAF_THICKNESS),
				Palette.TIMBER_LIGHT if is_front else Palette.PLANK, MeshKit.FIBRE, Basis.IDENTITY, 0.004)
		for y: float in [0.3, height * 0.5, height - 0.3]:
			for side: int in [-1, 1]:
				look.box(&"wood", Vector3(width * 0.5, y, side * 0.045), Vector3(width - 0.06, 0.14, 0.04), Palette.TIMBER, MeshKit.FIBRE)
		for side: int in [-1, 1]:
			look.box(&"wood", Vector3(width - 0.12, 1.02, side * 0.085), Vector3(0.05, 0.16, 0.05), Palette.IRON)
		var mesh := MeshInstance3D.new()
		mesh.name = "Mesh"
		mesh.mesh = look.build_mesh(&"wood")
		leaf.add_child(mesh)
		var shape := CollisionShape3D.new()
		shape.name = "Shape"
		var box := BoxShape3D.new()
		box.size = Vector3(width, height, LEAF_THICKNESS)
		shape.shape = box
		shape.position = Vector3(width * 0.5, height * 0.5, 0)
		leaf.add_child(shape)
	if opening.p == plan.levels[0].openings[0].p and is_front:
		interior.front_threshold = interior.thresholds.size()
	interior.thresholds.append(kit.frame * Transform3D(Basis.IDENTITY, Vector3(opening.t, 0, 0)))


## Крыльцо: на вид ступени, на деле пологий скат, чтобы игроки и враги не спотыкались.
func _steps(opening: Dictionary) -> void:
	var out: float = P.WALL * 0.5
	var half: float = opening.w * 0.5 + 0.35
	for i in 3:
		var depth: float = 0.4 * (3 - i)
		kit.box(&"stone", Vector3(opening.t, -P.FLOOR + 0.067 + i * 0.133, out + depth * 0.5), Vector3(half * 2.0, 0.133, depth),
			Palette.STONE, MeshKit.SPOTS, Basis.IDENTITY, 0.015)
	kit.collide_points(&"stone", PackedVector3Array([
		Vector3(opening.t - half, -0.01, out - 0.05), Vector3(opening.t + half, -0.01, out - 0.05),
		Vector3(opening.t - half, -0.01, out + 0.3), Vector3(opening.t + half, -0.01, out + 0.3),
		Vector3(opening.t - half, -P.FLOOR - 0.05, out + 1.35), Vector3(opening.t + half, -P.FLOOR - 0.05, out + 1.35),
		Vector3(opening.t - half, -P.FLOOR - 0.05, out - 0.05), Vector3(opening.t + half, -P.FLOOR - 0.05, out - 0.05),
	]))


	# Щёки крыльца: без них сетка врагов срезает угол через боковой край ступеней.
	for side: int in [-1, 1]:
		kit.solid(&"stone", Vector3(opening.t + side * (half + 0.12), -P.FLOOR + 0.2, out + 0.68), Vector3(0.24, 0.62, 1.36),
			Palette.STONE_DARK, MeshKit.SPOTS, Basis.IDENTITY, 0.012)


func _basement() -> void:
	var rect: Rect2 = plan.basement
	var y: float = level_y(-1)
	var corners: Array[Vector2] = [
		rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y),
	]
	for i in 4:
		# Обход в обратную сторону: лицевая сторона кладки смотрит внутрь погреба.
		var a: Vector2 = corners[i]
		var b: Vector2 = corners[(i + 1) % 4]
		kit.frame = WallKit.frame_of(a, b, y)
		walls.core(a.distance_to(b), P.STOREY - P.SLAB, 0.24, [], Palette.MORTAR, Palette.MORTAR, 0.12)
		walls.masonry(a.distance_to(b), 0.0, P.STOREY - P.SLAB, 0.12, [], 0.0, Palette.STONE_DARK, 0.02, 1.3)
	kit.frame = Transform3D.IDENTITY


func _stairs(level: int) -> void:
	var y: float = level_y(level)
	var x: float = plan.stairs.x
	var z: float = plan.stairs.z
	var half: float = P.STAIR_WIDTH * 0.5
	var count: int = 14
	for i in count:
		var step := Vector3(x + (i + 0.5) * P.STAIR_RUN / count, y + (i + 1) * P.STOREY / count - 0.03, z)
		kit.box(&"wood", step, Vector3(P.STAIR_RUN / count + 0.05, 0.06, P.STAIR_WIDTH - 0.06), Palette.PLANK, MeshKit.FIBRE, Basis.IDENTITY, 0.005)
		kit.box(&"wood", step + Vector3(-P.STAIR_RUN / count * 0.5 + 0.03, -0.12, 0), Vector3(0.03, 0.2, P.STAIR_WIDTH - 0.08), Palette.TIMBER, MeshKit.FIBRE)
	var foot := Vector3(x - 0.12, y - 0.05, z)
	var head := Vector3(x + P.STAIR_RUN, y + P.STOREY, z)
	var side := Vector3(0, 0, half)
	for s: int in [-1, 1]:
		kit.beam(&"wood", foot + side * s * 0.98, head + side * s * 0.98 - Vector3(0, 0.12, 0), 0.07, 0.3, Palette.TIMBER)
	var has_flight_below: bool = level - 1 in plan.stairs.levels
	var under: float = 0.22
	var points := PackedVector3Array()
	for s: int in [-1, 1]:
		points.append_array([foot + side * s, head + side * s])
		if has_flight_below:
			points.append_array([foot + side * s - Vector3(0, under, 0), head + side * s - Vector3(0, under, 0)])
		else:
			points.append(Vector3(head.x, y - 0.05, z) + side * s)
	kit.collide_points(&"wood", points)
	if not has_flight_below:
		# Под нижним маршем чулан: зашит досками, чтобы туда никто не забрёл.
		for i in 14:
			var bx: float = x + (i + 0.5) * P.STAIR_RUN / 14.0
			var h: float = (i + 0.4) * P.STOREY / 14.0
			kit.box(&"wood", Vector3(bx, y + h * 0.5, z + half - 0.05), Vector3(P.STAIR_RUN / 14.0 - 0.01, h, 0.05), Palette.PLANK, MeshKit.FIBRE)
		kit.box(&"wood", Vector3(head.x - 0.03, y + P.STOREY * 0.5 - 0.1, z), Vector3(0.06, P.STOREY - 0.2, P.STAIR_WIDTH), Palette.PLANK, MeshKit.FIBRE)
	# Низкий бортик у первых ступеней: на лестницу заходят с торца, а не сбоку.
	for s: int in [-1, 1]:
		var post: Vector3 = Vector3(x + 0.02, y, z) + side * s * 0.95
		var end: Vector3 = Vector3(x + 1.0, y + 0.75, z) + side * s * 0.95
		kit.beam(&"wood", post, post + Vector3(0, 0.95, 0), 0.1, 0.1, Palette.TIMBER)
		kit.beam(&"wood", post + Vector3(0, 0.88, 0), end + Vector3(0, 0.88, 0), 0.07, 0.08, Palette.TIMBER_LIGHT)
		kit.beam(&"wood", end, end + Vector3(0, 0.95, 0), 0.08, 0.08, Palette.TIMBER)
		kit.collide_box(&"wood", (post + end) * 0.5 + Vector3(0, 0.3, 0), Vector3(1.06, 1.3, 0.07))
	_railing(level + 1)


## Перила вокруг лестничного проёма наверху. Со стороны схода открыто.
func _railing(level: int) -> void:
	var hole: Rect2 = _holes(level)[0]
	var y: float = level_y(level)
	var line: Array[Vector3] = [
		Vector3(hole.position.x - 0.05, y, hole.position.y), Vector3(hole.position.x - 0.05, y, hole.end.y + 0.05), Vector3(hole.end.x - 0.1, y, hole.end.y + 0.05),
	]
	# Если над проёмом идёт марш наверх, торец закрывает он сам, а перила перегородили бы ступени.
	for i in range(1 if level in plan.stairs.levels else 0, 2):
		var a: Vector3 = line[i]
		var b: Vector3 = line[i + 1]
		var up := Vector3(0, 0.95, 0)
		kit.beam(&"wood", a + up, b + up, 0.09, 0.07, Palette.TIMBER_LIGHT)
		var count: int = int(a.distance_to(b) / 0.32)
		for k in count + 1:
			var p: Vector3 = a.lerp(b, float(k) / count)
			var is_post: bool = k == 0 or k == count
			kit.beam(&"wood", p, p + up, 0.1 if is_post else 0.045, 0.1 if is_post else 0.045, Palette.TIMBER)
		kit.collide_box(&"wood", (a + b) * 0.5 + up * 0.5, Vector3(absf(a.x - b.x) + 0.08, 1.0, absf(a.z - b.z) + 0.08))
		interior.rail_areas.append(AABB((a + b) * 0.5 - (b - a).abs() * 0.5, (b - a).abs() + up))


func _roof() -> void:
	var size: Vector2 = plan.size
	var y: float = level_y(plan.storeys)
	var pitch: float = deg_to_rad(47.0 if size.y < 11.0 else 40.0)
	var front: float = JETTY if plan.storeys > 1 and plan.style != "timber" else 0.0
	var depth: float = size.y + P.WALL + front
	var roof := RoofKit.new(kit)
	kit.frame = Transform3D(Basis.IDENTITY, Vector3(0, 0, front * 0.5))
	var broken: Array[Rect2] = []
	for hole: Rect2 in _roof_holes(HOLE + Vector2(0.7, 0.7)):
		hole.position.y -= front * 0.5
		broken.append(hole)
	var top: float = roof.gable(y - 0.02, size.x + P.WALL, depth, pitch, 0.55, 0.02, broken)
	kit.frame = Transform3D.IDENTITY
	var x: float = size.x * 0.5
	var back: float = -size.y * 0.5 - P.WALL * 0.5
	kit.frame = WallKit.frame_of(Vector2(x, back + depth), Vector2(x, back), y)
	roof.gable_wall(depth, pitch, P.WALL * 0.5, P.WALL, -0.1)
	kit.frame = WallKit.frame_of(Vector2(-x, back), Vector2(-x, back + depth), y)
	roof.gable_wall(depth, pitch, P.WALL * 0.5, P.WALL, -0.1)
	kit.frame = Transform3D.IDENTITY
	for spot: Vector2 in [Vector2(size.x * 0.28, -size.y * 0.16)] + ([Vector2(-size.x * 0.3, size.y * 0.12)] if size.x > 12.5 else []):
		var foot: float = top - absf(spot.y - front * 0.5) * tan(pitch) - 0.6
		var y1: float = foot
		while y1 < top + 0.9:
			kit.box(&"stone", Vector3(spot.x, y1 + 0.15, spot.y), Vector3(0.75, 0.29, 0.75), Palette.STONE.lerp(Palette.STONE_DARK, kit.rng.randf() * 0.6), MeshKit.SPOTS, Basis.IDENTITY, 0.03)
			y1 += 0.29
		kit.box(&"stone", Vector3(spot.x, y1 + 0.05, spot.y), Vector3(0.95, 0.14, 0.95), Palette.STONE_DARK, MeshKit.SPOTS, Basis.IDENTITY, 0.02)


func _slots(level: int) -> void:
	var planner := SlotPlanner.new()
	var keep: Array[Rect2] = []
	if plan.has("stairs"):
		var s: Dictionary = plan.stairs
		var half: float = P.STAIR_WIDTH * 0.5 + 0.1
		var going_up: bool = level in s.levels
		var from_below: bool = level - 1 in s.levels
		if going_up or from_below:
			keep.append(Rect2(s.x - (1.5 if going_up else 0.0), s.z - half, P.STAIR_RUN + 1.5 + (1.5 if going_up else 0.0), half * 2.0))
		if going_up:
			keep.append(Rect2(s.x - 1.6, s.z - half, 1.9, half * 2.0 + 1.3))
		if from_below:
			keep.append(Rect2(s.x + P.STAIR_RUN, s.z - half, 1.5, half * 2.0 + 1.0))
	for room: Dictionary in plan.levels[level].rooms:
		planner.plan(interior, room, level_y(level), plan.levels[level].openings, keep, _area(level))


## Вывеска над входом: по ней находят дом, названный в записке. Текст ставит город.
func _sign() -> void:
	var front: Dictionary = plan.levels[0].openings[0]
	var z: float = plan.size.y * 0.5 + P.WALL * 0.5
	var origin := Vector3(front.p.x + front.w * 0.5 + 0.55, P.FLOOR + 2.45, z)
	kit.beam(&"wood", origin, origin + Vector3(0, 0, 1.45), 0.08, 0.1, Palette.TIMBER)
	for dz: float in [0.35, 1.2]:
		kit.beam(&"wood", origin + Vector3(0, -0.02, dz), origin + Vector3(0, -0.2, dz), 0.02, 0.02, Palette.IRON)
	kit.box(&"wood", origin + Vector3(0, -0.45, 0.78), Vector3(0.05, 0.5, 1.2), Palette.TIMBER_LIGHT, MeshKit.FIBRE, Basis.IDENTITY, 0.01)
	for side: int in [-1, 1]:
		var label := Label3D.new()
		label.name = "Sign%s" % ("A" if side < 0 else "B")
		label.position = origin + Vector3(side * 0.035, -0.45, 0.78)
		label.rotation.y = side * PI * 0.5
		label.pixel_size = 0.0022
		label.font_size = 80
		label.outline_size = 0
		label.modulate = Color(0.13, 0.08, 0.05)
		label.shaded = true
		label.double_sided = false
		root.add_child(label)
