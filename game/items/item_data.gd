class_name ItemData
extends Resource
## Описание вида предмета: файл game/items/data/<id>.tres.

enum Slot { MELEE, GUN, POCKET }

@export var id: StringName
@export var title: String
@export var slot: Slot = Slot.POCKET
## Сколько помещается в один карман.
@export var stack_size: int = 1
## Как предмет лежит в мире. Пусто, пока модель не готова.
@export var world_scene: PackedScene
