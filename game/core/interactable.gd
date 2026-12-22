class_name Interactable
extends Area3D
## То, с чем игрок взаимодействует взглядом: предмет, дверь, сундук, свеча, упавший напарник.
## Игрок ищет эту область лучом по слою LAYER, держит кнопку нужное время и просит хост.
## Хост проверяет дистанцию и can_interact, затем зовёт interact. Потомки переопределяют методы с _.

## Слой 6. В сцене у области стоит collision_layer = 32, collision_mask = 0.
const LAYER: int = 1 << 5
const MAX_DISTANCE: float = 2.2

## Сколько держать кнопку, в секундах. 0 — достаточно нажать.
@export var hold_time: float = 0.0
## Можно ли сделать это тихо, удержав кнопку дольше (предметы, двери, сундуки).
@export var has_quiet_way: bool = false
@export var quiet_hold_time: float = 1.0


## Подпись у прицела. Пусто — взаимодействовать нельзя. Зовётся у каждого игрока.
func get_prompt(player: Node3D) -> String:
	return _get_prompt(player)


## Хост: выполнить действие. Шум издаёт сам, если у действия есть тихий способ.
func interact(player: Node3D, is_quiet: bool) -> void:
	if not multiplayer.is_server() or get_prompt(player).is_empty():
		return
	if has_quiet_way:
		var kind := NoiseEvent.Kind.INTERACT_SLOW if is_quiet else NoiseEvent.Kind.INTERACT_FAST
		NoiseBus.report(kind, global_position)
	_interact(player)


func _get_prompt(_player: Node3D) -> String:
	return ""


func _interact(_player: Node3D) -> void:
	pass
