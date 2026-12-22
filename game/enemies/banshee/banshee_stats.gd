class_name BansheeStats
extends EnemyStats
## Числа банши сверх общих.

## Сколько секунд она не двигается после попадания освящённой пули.
@export var hit_pause: float = 0.35
## Увидев игрока, кричит и искажается в лице, но не чаще, чем раз в столько секунд.
@export var scream_interval: float = 15.0
## Скорость анимации крика. Пока кричит, она стоит, и у игрока есть время отойти.
@export var scream_speed: float = 1.3
## Как быстро круг из соли стягивает её к середине, м/с.
@export var trap_pull: float = 1.5
## Как быстро меняет высоту, когда гонится за игроком на другой этаж, м/с.
@export var rise_speed: float = 3.0
