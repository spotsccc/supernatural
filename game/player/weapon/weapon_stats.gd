class_name WeaponStats
extends Resource
## Параметры оружия. Меняются в .tres-файле, а не в коде.

@export var damage: int = 25
## Минимальная пауза между выстрелами, в секундах.
@export var fire_interval: float = 0.16
@export var max_range: float = 120.0
## Насколько оружие отъезжает назад при выстреле, в метрах.
@export var kick_distance: float = 0.05
## Насколько ствол подбрасывает вверх, в градусах.
@export var kick_angle: float = 7.0

@export_group("Камера")
## Насколько выстрел подбрасывает взгляд, в градусах. Возвращается сам.
@export var camera_kick: float = 0.0
## Случайный увод взгляда вбок, в градусах.
@export var camera_kick_side: float = 0.0
## Сила тряски от одного выстрела, от 0 до 1.
@export_range(0.0, 1.0) var shake: float = 0.0

@export_group("Разброс")
## Разброс первого выстрела, в градусах от центра прицела.
@export var spread_min: float = 0.0
## Сколько градусов добавляет каждый следующий выстрел подряд.
@export var spread_per_shot: float = 0.0
@export var spread_max: float = 0.0
## На сколько градусов в секунду разброс уменьшается, пока не стреляешь.
@export var spread_recovery: float = 0.0
