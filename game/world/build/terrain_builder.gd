class_name TerrainBuilder
extends RefCounted
## Земля, дороги, трава, лес и навигационная сетка. Места домов и дорог берёт из town.tscn,
## поэтому после перестановки дома достаточно собрать terrain заново.

const TOWN: String = "res://game/world/town.tscn"
const TERRAIN: String = "res://game/world/terrain/terrain.scn"
const NAV: Dictionary[bool, String] = {
	true: "res://game/world/terrain/nav_big_house.res", false: "res://game/world/terrain/nav_empty_lot.res",
}
## Половина стороны проходимой карты и видимой земли.
const EDGE: float = 98.0
const VISIBLE: float = 128.0
const CELL: float = 0.8
const CHUNK: float = 24.0
## Отсюда начинается сплошной лес.
const FOREST_X: float = 72.0
const FOREST_Z: float = 91.0
const GRASS_COUNT: int = 48000
const FOREST_COUNT: int = 1000

var rng := RandomNumberGenerator.new()
var noise := FastNoiseLite.new()
var town: Node3D
var roads: Array[Dictionary] = []
## Следы зданий на земле и ямы под погребами, в мировых координатах.
var footprints: Array[PackedVector2Array] = []
var holes: Array[PackedVector2Array] = []
var root: Node3D


func rebuild(host: Node) -> void:
	rng.seed = 11
	noise.seed = 4
	noise.frequency = 0.09
	town = _load_town()
	_collect()
	root = Node3D.new()
	root.name = "Terrain"
	_ground()
	_cobbles()
	_plants()
	_borders()
	for node: Node in root.find_children("*", "", true, false):
		node.owner = root
	var scene := PackedScene.new()
	scene.pack(root)
	ResourceSaver.save(scene, TERRAIN, ResourceSaver.FLAG_COMPRESS)
	var old: Node = town.get_node_or_null(^"Terrain")
	if old != null:
		town.remove_child(old)
		old.free()
	town.add_child(root)
	await _navigation(host)


## Город без игровых скриптов: запускать его при сборке нельзя.
func _load_town() -> Node3D:
	var node: Node3D = (load(TOWN) as PackedScene).instantiate()
	node.set_script(null)
	for id: String in ["Night", "DayNight", "Players", "PlayerSpawner", "Enemies", "EnemySpawner", "Items", "ItemSpawner", "Navigation"]:
		var child: Node = node.get_node_or_null(id)
		if child != null:
			node.remove_child(child)
			child.free()
	return node


func _collect() -> void:
	for path: Path3D in town.get_node(^"Roads").get_children():
		var points := PackedVector2Array()
		for point: Vector3 in path.curve.tessellate(4, 3.0):
			points.append(Vector2(point.x, point.z))
		roads.append({"points": points, "half": float(path.get_meta(&"width", 4.0)) * 0.5})
	var plans: Dictionary[String, Dictionary] = HousePlans.all()
	for house: Node3D in town.get_node(^"Houses").get_children():
		var plan: Dictionary = plans[house.scene_file_path.get_file().get_basename()]
		footprints.append(_polygon(house.transform, Rect2(-plan.size * 0.5, plan.size).grow(0.12)))
		if plan.has("basement"):
			holes.append(_polygon(house.transform, (plan.basement as Rect2).grow(0.02)))
	var church: Node3D = town.get_node(^"Church")
	footprints.append(_polygon(church.transform, Rect2(-6.3, -20.3, 12.6, 20.6)))
	footprints.append(_polygon(church.transform, Rect2(6.1, -5.1, 5.0, 5.0)))


static func _polygon(transform: Transform3D, rect: Rect2) -> PackedVector2Array:
	var result := PackedVector2Array()
	for corner: Vector2 in [rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)]:
		var point: Vector3 = transform * Vector3(corner.x, 0, corner.y)
		result.append(Vector2(point.x, point.z))
	return result


## Насколько точка на дороге: 1 — посередине, 0 — у края, меньше нуля — снаружи (в метрах от края).
func road_at(point: Vector2) -> float:
	var best: float = -100.0
	for road: Dictionary in roads:
		var points: PackedVector2Array = road.points
		for i in points.size() - 1:
			var near: Vector2 = Geometry2D.get_closest_point_to_segment(point, points[i], points[i + 1])
			best = maxf(best, float(road.half) - near.distance_to(point))
	return best


func _is_built(point: Vector2, margin: float = 0.0) -> bool:
	for polygon: PackedVector2Array in footprints:
		if Geometry2D.is_point_in_polygon(point, polygon):
			return true
		if margin > 0.0 and _distance_to(point, polygon) < margin:
			return true
	return false


static func _distance_to(point: Vector2, polygon: PackedVector2Array) -> float:
	var best: float = INF
	for i in polygon.size():
		best = minf(best, Geometry2D.get_closest_point_to_segment(point, polygon[i], polygon[(i + 1) % polygon.size()]).distance_to(point))
	return best


## В городе земля ровная, за лесом поднимаются холмы: край карты не виден.
func _height(point: Vector2) -> float:
	var out: float = maxf(absf(point.x), absf(point.y)) - EDGE - 1.0
	return maxf(out, 0.0) * 0.22 * (1.0 + noise.get_noise_2dv(point * 0.6))


func _color(point: Vector2) -> Color:
	var wave: float = noise.get_noise_2dv(point)
	var grass: Color = Color(0.40, 0.40, 0.21).lerp(Color(0.52, 0.47, 0.27), clampf(0.5 + wave * 0.9, 0.0, 1.0))
	var road: float = road_at(point) + wave * 0.9 + noise.get_noise_2dv(point * 5.0) * 0.5
	var dirt: Color = Color(0.52, 0.44, 0.33).lerp(Color(0.43, 0.37, 0.28), clampf(0.5 + noise.get_noise_2dv(point * 3.0), 0.0, 1.0))
	var color: Color = grass.lerp(dirt, smoothstep(-0.7, 0.5, road))
	var forest: float = maxf(absf(point.x) - FOREST_X + 4.0, absf(point.y) - FOREST_Z + 4.0)
	return color.lerp(Color(0.30, 0.29, 0.15), clampf(forest / 10.0, 0.0, 0.8))


func _ground() -> void:
	var body := StaticBody3D.new()
	body.name = "Ground"
	body.collision_mask = 0
	root.add_child(body)
	var vertices := PackedVector3Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	var ids: Dictionary[Vector2i, int] = {}
	var count: int = int(VISIBLE * 2.0 / CELL)
	var add := func(point: Vector2) -> int:
		vertices.append(Vector3(point.x, _height(point) - 0.01, point.y))
		var color: Color = _color(point)
		color.a = 0.0
		colors.append(color)
		return vertices.size() - 1
	var corner := func(x: int, y: int) -> int:
		var key := Vector2i(x, y)
		if not ids.has(key):
			ids[key] = add.call(Vector2(x, y) * CELL - Vector2.ONE * VISIBLE)
		return ids[key]
	for x in count:
		for y in count:
			var from: Vector2 = Vector2(x, y) * CELL - Vector2.ONE * VISIBLE
			var cell := PackedVector2Array([from, from + Vector2(CELL, 0), from + Vector2(CELL, CELL), from + Vector2(0, CELL)])
			var cut: bool = false
			for hole: PackedVector2Array in holes:
				if from.distance_to(hole[0].lerp(hole[2], 0.5)) > 12.0:
					continue
				if not Geometry2D.intersect_polygons(cell, hole).is_empty():
					cut = true
					for piece: PackedVector2Array in Geometry2D.clip_polygons(cell, hole):
						var triangles: PackedInt32Array = Geometry2D.triangulate_polygon(piece)
						for i in range(0, triangles.size(), 3):
							var tri: Array[int] = [add.call(piece[triangles[i]]), add.call(piece[triangles[i + 1]]), add.call(piece[triangles[i + 2]])]
							var a: Vector2 = piece[triangles[i + 1]] - piece[triangles[i]]
							var b: Vector2 = piece[triangles[i + 2]] - piece[triangles[i]]
							indices.append_array(tri if a.cross(b) > 0.0 else [tri[0], tri[2], tri[1]])
			if cut:
				continue
			var a: int = corner.call(x, y)
			var b: int = corner.call(x + 1, y)
			var c: int = corner.call(x + 1, y + 1)
			var d: int = corner.call(x, y + 1)
			indices.append_array([a, b, c, a, c, d])
	var normals := PackedVector3Array()
	normals.resize(vertices.size())
	normals.fill(Vector3.UP)
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, load(MeshKit.MATERIALS[&"ground"]))
	var instance := MeshInstance3D.new()
	instance.name = "Mesh"
	instance.mesh = mesh
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body.add_child(instance)
	_ground_shape(body)


## Столкновение земли: крупные плитки с дырами под погребами, снизу запасное дно.
func _ground_shape(body: StaticBody3D) -> void:
	var faces := PackedVector3Array()
	var size: float = 8.0
	var count: int = int(ceilf(EDGE * 2.0 / size)) + 1
	for x in count:
		for y in count:
			var from: Vector2 = Vector2(x, y) * size - Vector2.ONE * count * size * 0.5
			var pieces: Array[PackedVector2Array] = [PackedVector2Array([from, from + Vector2(size, 0), from + Vector2(size, size), from + Vector2(0, size)])]
			# Погреб шире плитки, поэтому дыра всегда выходит на край и не остаётся внутри куска.
			for hole: PackedVector2Array in holes:
				var next: Array[PackedVector2Array] = []
				for piece: PackedVector2Array in pieces:
					next.append_array(Geometry2D.clip_polygons(piece, hole))
				pieces = next
			for piece: PackedVector2Array in pieces:
				var triangles: PackedInt32Array = Geometry2D.triangulate_polygon(piece)
				for i in range(0, triangles.size(), 3):
					var p: Array[Vector2] = [piece[triangles[i]], piece[triangles[i + 1]], piece[triangles[i + 2]]]
					if (p[1] - p[0]).cross(p[2] - p[0]) < 0.0:
						p = [p[0], p[2], p[1]]
					for point: Vector2 in p:
						faces.append(Vector3(point.x, 0, point.y))
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(faces)
	shape.backface_collision = true
	var node := CollisionShape3D.new()
	node.name = "Shape"
	node.shape = shape
	body.add_child(node)


## Плоские камни мостовой: ближе к середине дороги гуще.
func _cobbles() -> void:
	var kits: Dictionary[Vector2i, MeshKit] = {}
	# Уже положенные камни по клеткам 1 м: x, y — центр, z — радиус. Камни не должны налезать друг на друга.
	var laid: Dictionary[Vector2i, Array] = {}
	for road: Dictionary in roads:
		var points: PackedVector2Array = road.points
		for i in points.size() - 1:
			var length: float = points[i].distance_to(points[i + 1])
			for k in int(length * float(road.half) * 15.0):
				var along: Vector2 = (points[i + 1] - points[i]).normalized()
				var side: float = clampf(rng.randfn(0.0, 0.5), -1.2, 1.2) * float(road.half)
				var spot: Vector2 = points[i].lerp(points[i + 1], rng.randf()) + along.orthogonal() * side
				if _is_built(spot, 0.4) or noise.get_noise_2dv(spot * 1.7) < -0.18:
					continue
				var key := Vector2i((spot / CHUNK).floor())
				if not kits.has(key):
					kits[key] = MeshKit.new(hash(key))
				var radius: float = rng.randf_range(0.1, 0.27)
				if _is_free(laid, spot, radius):
					_flag(kits[key], spot, radius)
	for key: Vector2i in kits:
		var instance := MeshInstance3D.new()
		instance.name = "Cobbles_%d_%d" % [key.x, key.y]
		instance.mesh = kits[key].build_mesh(&"stone")
		instance.visibility_range_end = 70.0
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(instance)


static func _is_free(laid: Dictionary[Vector2i, Array], spot: Vector2, radius: float) -> bool:
	var cell := Vector2i(spot.floor())
	for x: int in [-1, 0, 1]:
		for y: int in [-1, 0, 1]:
			for other: Vector3 in laid.get(cell + Vector2i(x, y), []):
				if Vector2(other.x, other.y).distance_to(spot) < (other.z + radius) * 1.02:
					return false
	if not laid.has(cell):
		laid[cell] = []
	laid[cell].append(Vector3(spot.x, spot.y, radius))
	return true


func _flag(kit: MeshKit, spot: Vector2, radius: float) -> void:
	var count: int = rng.randi_range(5, 7)
	var turn: float = rng.randf() * TAU
	var y: float = rng.randf_range(0.004, 0.018)
	var center := Vector3(spot.x, y, spot.y)
	var color: Color = kit.vary(Palette.COBBLE.lerp(Palette.STONE_DARK, rng.randf() * 0.45))
	var ring: Array[Vector3] = []
	for i in count:
		var a: float = turn + TAU * i / count
		ring.append(center + Vector3(cos(a), 0, -sin(a)) * radius * rng.randf_range(0.85, 1.05))
	for i in count:
		var p: Vector3 = ring[i]
		var q: Vector3 = ring[(i + 1) % count]
		kit.triangle(&"stone", center, p, q, color)
		var low := Vector3(0, -y - 0.01, 0)
		kit.quad(&"stone", p + low + (p - center) * 0.12, q + low + (q - center) * 0.12, q, p, color.darkened(0.2))


func _plants() -> void:
	var batches: Dictionary = {}
	var put := func(kind: String, point: Vector2, scale: float, y: float = 0.0) -> void:
		var key: Array = [kind, Vector2i((point / CHUNK).floor())]
		if not batches.has(key):
			batches[key] = []
		var basis := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * scale)
		batches[key].append(Transform3D(basis, Vector3(point.x, y, point.y)))
	var placed: int = 0
	while placed < GRASS_COUNT:
		var point := Vector2(rng.randf_range(-EDGE, EDGE), rng.randf_range(-EDGE, EDGE))
		var road: float = road_at(point)
		var bushy: float = noise.get_noise_2dv(point * 2.0)
		# Гуще всего у обочин и стен: там игроки и смотрят.
		var chance: float = 0.9 if road > -7.0 else 0.45
		if road > -0.15 - bushy or _is_built(point, 0.15) or rng.randf() > chance + bushy:
			continue
		placed += 1
		var tall: bool = bushy > 0.12
		put.call("grass_tall" if tall else "grass_short", point, rng.randf_range(0.8, 1.3))
		if rng.randf() < 0.05:
			put.call(["flower_yellow", "flower_white", "flower_red"][rng.randi() % 3], point + Vector2(0.2, 0.1), rng.randf_range(0.9, 1.3))
	var trunks: Array[Vector2] = []
	for marker: Node3D in town.get_node(^"Trees").get_children():
		var spot := Vector2(marker.position.x, marker.position.z)
		put.call("tree_%d" % (rng.randi() % 3), spot, marker.scale.x)
		trunks.append(spot)
	placed = 0
	while placed < FOREST_COUNT:
		var point := Vector2(rng.randf_range(-VISIBLE + 4.0, VISIBLE - 4.0), rng.randf_range(-VISIBLE + 4.0, VISIBLE - 4.0))
		var depth: float = maxf(absf(point.x) - FOREST_X, absf(point.y) - FOREST_Z)
		# Опушка редеет, а у границы лес стоит стеной.
		if depth < 0.0 or rng.randf() > 0.25 + depth / 22.0 or road_at(point) > -2.5 or _is_built(point, 3.0):
			continue
		var tight: bool = false
		for other: Vector2 in trunks:
			tight = tight or other.distance_to(point) < 2.3
		if tight:
			continue
		placed += 1
		trunks.append(point)
		var is_pine: bool = noise.get_noise_2dv(point * 0.5) + depth * 0.02 > 0.0
		put.call("pine_%d" % (rng.randi() % 2) if is_pine else "forest_%d" % (rng.randi() % 2), point, rng.randf_range(0.85, 1.4), _height(point) - 0.1)
		if rng.randf() < 0.5:
			put.call("bush", point + Vector2(rng.randf_range(-1.5, 1.5), rng.randf_range(-1.5, 1.5)), rng.randf_range(0.8, 1.5), _height(point))
	var meshes: Dictionary[String, ArrayMesh] = {
		"grass_tall": PlantBuilder.grass(1, 11, 0.62), "grass_short": PlantBuilder.grass(2, 9, 0.3),
		"flower_yellow": PlantBuilder.flowers(3, Color(0.92, 0.76, 0.22)), "flower_white": PlantBuilder.flowers(4, Color(0.92, 0.90, 0.82)),
		"flower_red": PlantBuilder.flowers(5, Color(0.78, 0.18, 0.10)), "bush": PlantBuilder.bush(6),
		"tree_0": PlantBuilder.leafy(7, 2300, 0.27), "tree_1": PlantBuilder.leafy(8, 2300, 0.27), "tree_2": PlantBuilder.leafy(9, 2300, 0.27),
		"forest_0": PlantBuilder.leafy(10, 420, 0.5), "forest_1": PlantBuilder.leafy(12, 420, 0.5),
		"pine_0": PlantBuilder.pine(13, 8.5), "pine_1": PlantBuilder.pine(14, 11.0),
	}
	for key: Array in batches:
		var instance := PlantField.new()
		instance.mesh = meshes[key[0]]
		instance.places = PlantField.pack(batches[key])
		instance.name = "%s_%d_%d" % [key[0], key[1].x, key[1].y]
		if (key[0] as String).begins_with("grass") or (key[0] as String).begins_with("flower"):
			instance.visibility_range_end = 62.0
			instance.visibility_range_end_margin = 8.0
			instance.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
			instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(instance)
	var wood := StaticBody3D.new()
	wood.name = "Trunks"
	wood.collision_mask = 0
	root.add_child(wood)
	var trunk := CylinderShape3D.new()
	trunk.radius = 0.32
	trunk.height = 4.0
	for i in trunks.size():
		if absf(trunks[i].x) > EDGE or absf(trunks[i].y) > EDGE:
			continue
		var shape := CollisionShape3D.new()
		shape.name = "Trunk%d" % i
		shape.shape = trunk
		shape.position = Vector3(trunks[i].x, 2.0, trunks[i].y)
		wood.add_child(shape)


## Невидимые стены по краю карты, уже в глубине леса.
func _borders() -> void:
	var body := StaticBody3D.new()
	body.name = "Borders"
	body.collision_mask = 0
	root.add_child(body)
	for i in 4:
		var shape := CollisionShape3D.new()
		shape.name = "Wall%d" % i
		var plane := BoxShape3D.new()
		plane.size = Vector3(EDGE * 2.0 + 2.0, 30.0, 1.0)
		shape.shape = plane
		shape.transform = Transform3D(Basis(Vector3.UP, i * PI * 0.5), Basis(Vector3.UP, i * PI * 0.5) * Vector3(0, 12, EDGE))
		body.add_child(shape)


func _navigation(host: Node) -> void:
	host.add_child(town)
	for interior: HouseInterior in town.find_children("*", "HouseInterior", true, false):
		NavBaker.prepare_house(interior)
	var altar: Node3D = town.get_node(^"Church/Altar")
	_block(altar, Vector3(2.0, 1.0, 0.9))
	_block(town.get_node(^"Church/Whetstone"), Vector3(0.9, 1.0, 0.5))
	_block(town.get_node(^"Church/Bell"), Vector3(1.4, 2.0, 0.6))
	var big: Node3D = town.get_node(^"Houses/BigHouse")
	var lot: Node3D = town.get_node(^"EmptyLot")
	await host.get_tree().physics_frame
	for with_big: bool in [true, false]:
		var gone: Node3D = lot if with_big else big
		town.remove_child(gone) if gone == lot else big.get_parent().remove_child(big)
		var mesh: NavigationMesh = NavBaker.bake(town, (town.get_node(^"PlayerSpawns").get_child(0) as Node3D).position)
		ResourceSaver.save(mesh, NAV[with_big], ResourceSaver.FLAG_COMPRESS)
		print("Навигация, большой дом %s: %d кусков" % [with_big, mesh.get_polygon_count()])
		if with_big:
			town.add_child(lot)
	big.free()
	town.free()


func _block(marker: Node3D, size: Vector3) -> void:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	shape.position.y = size.y * 0.5
	body.add_child(shape)
	marker.add_child(body)
