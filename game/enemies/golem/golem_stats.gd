class_name GolemStats
extends EnemyStats
## Числа голема сверх общих.

@export_group("Урон по голему")
## Во сколько раз сильнее ранит освящённый патрон винтовки.
@export var blessed_multiplier: float = 1.5

@export_group("Удар по площади")
## Радиус удара и насколько его середина впереди голема, в метрах.
@export var strike_radius: float = 2.0
@export var strike_forward: float = 1.0

@export_group("Проход")
## Сколько места ему нужно, в метрах. По этим числам строится его своя навигационная сетка.
@export var body_radius: float = 1.0
@export var body_height: float = 2.8
## Входы в церковь, кроме главных ворот, для него закрыты: вокруг их меток столько метров без сетки.
@export var closed_entrance_radius: float = 1.6

@export_group("Тряска")
@export var step_length: float = 1.5
@export var step_shake: float = 0.012
@export var strike_shake: float = 0.07
@export var fall_shake: float = 0.12
## Дальше этого расстояния камера не трясётся.
@export var shake_distance: float = 18.0
