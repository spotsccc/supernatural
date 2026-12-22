class_name EnemyStats
extends Resource
## Числа врага. Меняются в .tres-файле, а не в коде.

@export var max_health: int = 100
@export var move_speed: float = 2.5
@export var attack_damage: float = 20.0
@export var attack_interval: float = 1.5
@export var attack_range: float = 1.6
## Через сколько секунд после начала замаха удар достаёт цель. За это время можно отскочить.
@export var attack_windup: float = 0.45
## Сколько секунд враг стоит на месте, пока бьёт. Не больше attack_interval.
@export var attack_time: float = 0.9
## Как быстро поворачивается к цели, радиан в секунду.
@export var turn_speed: float = 6.0
## С этой скорости убитый падает вперёд (анимация death_a), м/с.
@export var fall_forward_speed: float = 1.0
## Какая доля убитых падает готовой анимацией, если она подходит. Остальных роняет физика, чтобы
## смерти не повторялись.
@export_range(0.0, 1.0) var animated_death_share: float = 1.0
## Петляние: на сколько градусов отклоняется от прямой. 0 — идёт прямо.
@export var weave_angle: float = 0.0
## Сколько секунд занимает полный зигзаг влево-вправо.
@export var weave_period: float = 1.2
