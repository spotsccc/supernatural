class_name FlameLight
extends OmniLight3D
## Живой огонь: свет дрожит и чуть гуляет, вместе с ним пляшет само пламя, если оно вложено.

@export var flicker: float = 0.12
@export var speed: float = 1.0

## Доля обычной яркости. Её убавляет HandTorch, когда игрок упёрся в стену.
var dimming: float = 1.0

var _time: float = 0.0

@onready var _energy: float = light_energy
@onready var _flame: Node3D = get_node_or_null(^"Flame")


func _ready() -> void:
	# Соседние огни не должны дрожать в такт.
	_time = global_position.x * 3.1 + global_position.z * 1.7


## Насколько огонь сейчас выше обычного, от -1 до 1.
func get_wave() -> float:
	return sin(_time * 7.3) * 0.4 + sin(_time * 12.7 + 1.0) * 0.35 + sin(_time * 23.0) * 0.25


func _process(delta: float) -> void:
	_time += delta * speed
	var wave: float = get_wave()
	light_energy = _energy * dimming * (1.0 + wave * flicker)
	if _flame != null:
		_flame.scale = Vector3(1.0 - wave * 0.08, 1.0 + wave * 0.18, 1.0 - wave * 0.08)
