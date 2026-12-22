class_name NoiseTable
extends Resource
## Радиусы шума в метрах. Числа меняются в noise_table.tres, а не в коде.

@export var radius: Dictionary[NoiseEvent.Kind, float] = {}
## Во сколько раз стена или перекрытие уменьшает радиус.
@export var wall_factor: float = 0.5
## Выстрел и бензопила ближе этого расстояния будят сразу, в метрах.
@export var instant_wake_distance: float = 8.0
