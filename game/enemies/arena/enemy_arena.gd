class_name EnemyArena
extends Node3D
## Учебный дом для проверки врагов: две комнаты, входная дверь на юг (+Z), улица вокруг.
## Навигационную сетку печёт сам при запуске. Им пользуются tests/enemy_test.gd и сцена съёмки.

signal ready_to_play

const ZOMBIE: PackedScene = preload("res://game/enemies/zombie/zombie.tscn")
const GHOUL: PackedScene = preload("res://game/enemies/ghoul/ghoul.tscn")
const WALL_HEIGHT: float = 2.8
const CELL: float = 0.1
## Середина входной двери.
const DOOR := Vector3(-2.5, 0.0, 4.0)

var house := House.new()
var _region := NavigationRegion3D.new()


func _ready() -> void:
	NavigationServer3D.map_set_cell_size(get_world_3d().navigation_map, CELL)
	NavigationServer3D.map_set_cell_height(get_world_3d().navigation_map, CELL)
	# Как в TownNavigation: при фоновой сборке сетка опаздывала на секунды, и враг бежал прямо в стену.
	NavigationServer3D.map_set_use_async_iterations(get_world_3d().navigation_map, false)
	NavigationServer3D.region_set_use_async_iterations(_region.get_rid(), false)
	add_child(_region)
	_box(Vector3(0.0, -0.1, 4.0), Vector3(30.0, 0.2, 30.0), Color(0.2, 0.23, 0.15))
	_build_house()
	_region.navigation_mesh = make_navigation_mesh()
	_region.bake_navigation_mesh(false)
	while NavigationServer3D.map_get_iteration_id(get_world_3d().navigation_map) == 0:
		await get_tree().physics_frame
	await get_tree().physics_frame
	await get_tree().physics_frame
	ready_to_play.emit()


## Сетка для врага обычного роста.
static func make_navigation_mesh() -> NavigationMesh:
	var mesh := NavigationMesh.new()
	mesh.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	mesh.geometry_collision_mask = 1
	mesh.agent_radius = 0.3
	mesh.agent_height = 1.7
	mesh.agent_max_climb = 0.3
	mesh.cell_size = CELL
	mesh.cell_height = CELL
	return mesh


func spawn(scene: PackedScene, at: Vector3, state: Enemy.State, yaw: float = 0.0) -> WalkingEnemy:
	var enemy: WalkingEnemy = scene.instantiate()
	enemy.position = at
	enemy.rotation.y = yaw
	enemy.state = state
	add_child(enemy, true)
	return enemy


func _build_house() -> void:
	house.bounds = AABB(Vector3(-5.0, -0.5, -4.0), Vector3(10.0, 3.5, 8.0))
	_region.add_child(house)
	var wall := Color(0.42, 0.36, 0.29)
	_box(Vector3(0.0, 0.01, 0.0), Vector3(10.4, 0.02, 8.4), Color(0.3, 0.2, 0.13))
	_wall(Vector3(0.0, 0.0, -4.1), Vector3(10.4, WALL_HEIGHT, 0.2), wall)
	_wall(Vector3(-5.1, 0.0, 0.0), Vector3(0.2, WALL_HEIGHT, 8.0), wall)
	_wall(Vector3(5.1, 0.0, 0.0), Vector3(0.2, WALL_HEIGHT, 8.0), wall)
	# Южная стена с дверью шириной 1,3 м.
	_wall(Vector3(-4.175, 0.0, 4.1), Vector3(2.05, WALL_HEIGHT, 0.2), wall)
	_wall(Vector3(1.675, 0.0, 4.1), Vector3(7.05, WALL_HEIGHT, 0.2), wall)
	# Перегородка с проёмом между комнатами.
	_wall(Vector3(0.5, 0.0, -1.75), Vector3(0.2, WALL_HEIGHT, 4.5), wall)
	_wall(Vector3(0.5, 0.0, 2.95), Vector3(0.2, WALL_HEIGHT, 2.1), wall)
	_wall(Vector3(-4.3, 0.0, -1.0), Vector3(0.9, 0.8, 1.8), Color(0.35, 0.24, 0.15))


func _wall(base: Vector3, size: Vector3, color: Color) -> void:
	_box(base + Vector3.UP * size.y * 0.5, size, color)


func _box(center: Vector3, size: Vector3, color: Color) -> void:
	var body := StaticBody3D.new()
	body.position = center
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	var mesh := MeshInstance3D.new()
	mesh.mesh = BoxMesh.new()
	(mesh.mesh as BoxMesh).size = size
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.95
	mesh.material_override = material
	body.add_child(mesh)
	_region.add_child(body)
