class_name WideNavigation
extends RefCounted
## Навигационная карта для огромного врага. Обычная сетка рассчитана на человека, и по ней голем
## лез бы в узкие двери. Здесь та же местность запекается с его радиусом и ростом,
## а боковая дверь и пролом в церкви закрыты: он входит только через главные ворота.
## Печётся в отдельном потоке, до готовности голем ходит по обычной сетке.

const MAIN_GATE: StringName = &"Gate"

var _map: RID
var _regions: Array[RID] = []
var _baking_left: int = 0


## parent_map — карта мира, по ней узнаём размер клетки и нужные области.
func bake(tree: SceneTree, parent_map: RID, stats: GolemStats) -> void:
	_map = NavigationServer3D.map_create()
	# Печём в фоне, а в карту сетку вставляем сразу: при фоновой сборке Godot изредка теряет её,
	# и голем навсегда остался бы на общей сетке с узкими входами.
	NavigationServer3D.map_set_use_async_iterations(_map, false)
	NavigationServer3D.map_set_cell_size(_map, NavigationServer3D.map_get_cell_size(parent_map))
	NavigationServer3D.map_set_cell_height(_map, NavigationServer3D.map_get_cell_height(parent_map))
	NavigationServer3D.map_set_active(_map, true)
	for node: Node in tree.root.find_children("*", "NavigationRegion3D", true, false):
		var region: NavigationRegion3D = node as NavigationRegion3D
		if region.navigation_mesh != null and region.enabled and region.get_navigation_map() == parent_map:
			_bake_region(tree, region, stats)


## Можно ли уже искать путь. Номер сборки не подходит: он растёт и у пустой карты, а сетка попадает
## в неё на несколько кадров позже, чем испеклась. Поэтому смотрим, есть ли на карте хоть одна точка.
func is_ready() -> bool:
	return _map.is_valid() and not _regions.is_empty() and _baking_left == 0 \
		and NavigationServer3D.map_get_closest_point_owner(_map, Vector3.ZERO).is_valid()


func get_map() -> RID:
	return _map


func free_map() -> void:
	for region: RID in _regions:
		NavigationServer3D.free_rid(region)
	_regions.clear()
	if _map.is_valid():
		NavigationServer3D.free_rid(_map)
		_map = RID()


func _bake_region(tree: SceneTree, source: NavigationRegion3D, stats: GolemStats) -> void:
	var mesh: NavigationMesh = source.navigation_mesh.duplicate()
	mesh.clear()
	# Радиус и рост кратны клетке, иначе запекание их молча округляет и предупреждает.
	mesh.agent_radius = snappedf(stats.body_radius, mesh.cell_size)
	mesh.agent_height = snappedf(stats.body_height, mesh.cell_height)
	var geometry := NavigationMeshSourceGeometryData3D.new()
	# Стены лежат либо внутри области, либо рядом с ней, как в городе.
	var walls: Node = source if source.get_child_count() > 0 else source.get_parent()
	NavigationServer3D.parse_source_geometry_data(mesh, geometry, walls)
	for entrance: Node in tree.get_nodes_in_group(&"church_entrance"):
		if entrance.name != MAIN_GATE:
			_close(geometry, source.to_local((entrance as Node3D).global_position), stats.closed_entrance_radius)
	var region: RID = NavigationServer3D.region_create()
	NavigationServer3D.region_set_use_async_iterations(region, false)
	NavigationServer3D.region_set_transform(region, source.global_transform)
	NavigationServer3D.region_set_map(region, _map)
	_regions.append(region)
	_baking_left += 1
	NavigationServer3D.bake_from_source_geometry_data_async(mesh, geometry, func() -> void:
		_baking_left -= 1
		if region in _regions:  # голема могли убрать раньше, чем сетка допеклась
			NavigationServer3D.region_set_navigation_mesh(region, mesh))


func _close(geometry: NavigationMeshSourceGeometryData3D, center: Vector3, radius: float) -> void:
	var outline := PackedVector3Array()
	for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		outline.append(center + Vector3(corner.x, 0.0, corner.y) * radius)
	geometry.add_projected_obstruction(outline, center.y - 1.0, 4.0, true)
