class_name TownNavigation
extends NavigationRegion3D
## Навигационная сетка города. Записана заранее в двух видах: с большим домом и без него.
## Места под мебель в ней всегда закрыты, поэтому от зерна она не зависит.

const CELL_SIZE: float = 0.15
const CELL_HEIGHT: float = 0.1

@export var with_big_house: NavigationMesh
@export var with_empty_lot: NavigationMesh


func _enter_tree() -> void:
	# Шаг карты должен совпадать с шагом сетки, иначе Godot сшивает края с ошибками.
	var map: RID = get_world_3d().navigation_map
	NavigationServer3D.map_set_cell_size(map, CELL_SIZE)
	NavigationServer3D.map_set_cell_height(map, CELL_HEIGHT)
	# Карту собираем сразу: при фоновой сборке Godot изредка теряет готовую сетку,
	# и враги шли бы к цели напрямик, упираясь в стены. Город меняет сетку только при загрузке.
	NavigationServer3D.map_set_use_async_iterations(map, false)
	NavigationServer3D.region_set_use_async_iterations(get_rid(), false)


func choose(has_big_house: bool) -> void:
	navigation_mesh = with_big_house if has_big_house else with_empty_lot
