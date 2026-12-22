class_name FloorCreaks
extends AudioStreamPlayer3D
## Половица скрипит под ногами, когда игрок ходит по дому. Врагов скрип не будит, только пугает игрока.

## Скрипит в среднем каждый восьмой шаг.
const CHANCE: float = 0.12
const SOUNDS: Array[AudioStream] = [
	preload("res://game/world/sounds/floor_creak_1.wav"), preload("res://game/world/sounds/floor_creak_2.wav"),
	preload("res://game/world/sounds/floor_creak_3.wav"), preload("res://game/world/sounds/floor_creak_4.wav"),
]


func _ready() -> void:
	(get_parent() as Player).stepped.connect(_on_stepped)


func _on_stepped(_kind: NoiseEvent.Kind) -> void:
	if playing or randf() > CHANCE or House.find_at(get_tree(), global_position + Vector3.UP * 0.5) == null:
		return
	stream = SOUNDS.pick_random()
	pitch_scale = randf_range(0.9, 1.1)
	play()
