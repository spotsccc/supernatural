class_name NavBaker
## Навигационная сетка: общие настройки, подготовка домов и отсечение недостижимого.


## Двери враги открывают сами, а место под мебель закрыто всегда.
static func prepare_house(interior: HouseInterior) -> void:
	for door: Door in interior.get_doors():
		door.get_node(^"Leaf").free()
	var blocks := StaticBody3D.new()
	interior.add_child(blocks)
	for i in interior.slot_transforms.size():
		var size: Vector2 = SlotPlanner.SIZES[interior.slot_kinds[i]]
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(size.x, 2.4, size.y)
		shape.shape = box
		shape.transform = interior.slot_transforms[i] * Transform3D(Basis.IDENTITY, Vector3(0, 1.2, 0))
		blocks.add_child(shape)
	for rail: AABB in interior.rail_areas:
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = rail.size + Vector3(0.3, 0, 0.3)
		shape.shape = box
		shape.position = rail.get_center()
		blocks.add_child(shape)


## root уже в дереве. start — точка, от которой всё должно быть достижимо.
static func bake(root: Node3D, start: Vector3, radius: float = 0.3) -> NavigationMesh:
	var mesh := NavigationMesh.new()
	mesh.cell_size = TownNavigation.CELL_SIZE
	mesh.cell_height = TownNavigation.CELL_HEIGHT
	mesh.agent_radius = radius
	mesh.agent_height = 1.8
	mesh.agent_max_climb = 0.3
	mesh.agent_max_slope = 45.0
	mesh.region_min_size = 4.0
	mesh.edge_max_error = 1.0
	# Без лишних точек на рёбрах: с ними соседние куски сетки не сходятся вершинами.
	mesh.detail_sample_distance = 1000.0
	mesh.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	mesh.geometry_collision_mask = 1
	var source := NavigationMeshSourceGeometryData3D.new()
	NavigationServer3D.parse_source_geometry_data(mesh, source, root)
	NavigationServer3D.bake_from_source_geometry_data(mesh, source)
	_keep_connected(mesh, start)
	return mesh


## Стоит ли точка на сетке.
static func has_point(mesh: NavigationMesh, point: Vector3) -> bool:
	var vertices: PackedVector3Array = mesh.get_vertices()
	for i in mesh.get_polygon_count():
		var flat := PackedVector2Array()
		var y: float = 0.0
		for index: int in mesh.get_polygon(i):
			flat.append(Vector2(vertices[index].x, vertices[index].z))
			y = vertices[index].y
		if absf(y - point.y) < 0.5 and Geometry2D.is_point_in_polygon(Vector2(point.x, point.z), flat):
			return true
	return false


## Оставляет только то, куда можно дойти от старта: без крыш, чердаков и шкафов.
static func _keep_connected(mesh: NavigationMesh, start: Vector3) -> void:
	var vertices: PackedVector3Array = mesh.get_vertices()
	var by_edge: Dictionary[Vector2i, PackedInt32Array] = {}
	var nearest: int = 0
	var best: float = INF
	for i in mesh.get_polygon_count():
		var polygon: PackedInt32Array = mesh.get_polygon(i)
		var center := Vector3.ZERO
		for k in polygon.size():
			center += vertices[polygon[k]] / polygon.size()
			var a: int = polygon[k]
			var b: int = polygon[(k + 1) % polygon.size()]
			var edge := Vector2i(mini(a, b), maxi(a, b))
			if not by_edge.has(edge):
				by_edge[edge] = PackedInt32Array()
			by_edge[edge].append(i)
		if center.distance_to(start) < best:
			best = center.distance_to(start)
			nearest = i
	var seen: Dictionary[int, bool] = {nearest: true}
	var queue: Array[int] = [nearest]
	while not queue.is_empty():
		var polygon: PackedInt32Array = mesh.get_polygon(queue.pop_back())
		for k in polygon.size():
			var a: int = polygon[k]
			var b: int = polygon[(k + 1) % polygon.size()]
			for other: int in by_edge[Vector2i(mini(a, b), maxi(a, b))]:
				if not seen.has(other):
					seen[other] = true
					queue.append(other)
	var kept: Array[PackedInt32Array] = []
	for i in mesh.get_polygon_count():
		if seen.has(i):
			kept.append(mesh.get_polygon(i))
	mesh.clear_polygons()
	for polygon: PackedInt32Array in kept:
		mesh.add_polygon(polygon)
