class_name TestNavigation
## Навигационная сетка для тестовых сцен, у которых её нет. Город печёт свою сам.

const CELL: float = 0.1


## Печёт сетку по всем статичным телам и ждёт, пока сервер её примет.
static func bake(world: Node3D) -> void:
	var tree: SceneTree = world.get_tree()
	var map: RID = world.get_world_3d().navigation_map
	NavigationServer3D.map_set_cell_size(map, CELL)
	NavigationServer3D.map_set_cell_height(map, CELL)
	# Как в TownNavigation: при фоновой сборке сетка опаздывает, и проверка начинается без неё.
	NavigationServer3D.map_set_use_async_iterations(map, false)
	var mesh := NavigationMesh.new()
	mesh.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	mesh.geometry_collision_mask = 1
	mesh.agent_radius = 0.3
	mesh.agent_height = 1.7
	mesh.agent_max_climb = 0.3
	mesh.cell_size = CELL
	mesh.cell_height = CELL
	# CSG собирает свои коллизии в конце кадра.
	for i in 3:
		await tree.physics_frame
	var source := NavigationMeshSourceGeometryData3D.new()
	NavigationServer3D.parse_source_geometry_data(mesh, source, world)
	NavigationServer3D.bake_from_source_geometry_data(mesh, source)
	var region := NavigationRegion3D.new()
	NavigationServer3D.region_set_use_async_iterations(region.get_rid(), false)
	region.navigation_mesh = mesh
	world.add_child(region)
	for i in 5:
		await tree.physics_frame
