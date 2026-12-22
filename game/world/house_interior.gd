class_name HouseInterior
extends Node3D
## Места в доме, куда можно что-то поставить. Их один раз записывает сборщик (game/world/build),
## а каждый забег по зерну заполняет InteriorFiller. Координаты — в осях дома.

## Как называют дом: по этому имени его находят по вывеске и по записке голема.
@export var title: String = ""
## Номер дома по расстоянию от старта, 0 — самый близкий. У большого дома -1.
@export var order: int = -1

@export_group("Записано сборщиком")
@export var slot_transforms: Array[Transform3D] = []
## bed, tall, low, small, center — размер места под мебель, см. InteriorFiller.
@export var slot_kinds: PackedStringArray = []
@export var slot_rooms: PackedInt32Array = []
@export var room_rects: Array[Rect2] = []
@export var room_floors: PackedFloat32Array = []
## Роли комнаты через запятую: bedroom, kitchen...
@export var room_roles: PackedStringArray = []
@export var sleep_points: PackedVector3Array = []
## Для каждой точки сна повороты, при которых лежащий зомби не задевает стен, мебели и дверей.
@export var sleep_yaws: Array[PackedFloat32Array] = []
@export var floor_points: PackedVector3Array = []
## Точки на стенах: Z смотрит в комнату.
@export var wall_points: Array[Transform3D] = []
## Пороги дверей: X вдоль проёма.
@export var thresholds: Array[Transform3D] = []
@export var front_threshold: int = 0
## Где над лестницей нет пола.
@export var stair_areas: Array[AABB] = []
## Перила: путь врагов идёт чуть в стороне от них, чтобы не цепляться за угол.
@export var rail_areas: Array[AABB] = []


func get_house() -> House:
	return get_parent() as House


func get_doors() -> Array[Door]:
	var doors: Array[Door] = []
	for node: Node in get_parent().get_node(^"Doors").get_children():
		doors.append(node as Door)
	return doors
