class_name EnemyRules
extends Resource
## Общие правила сна, погони и ночи. Одни на всех врагов, числа меняются в enemy_rules.tres.

@export_group("Сон")
## Шумы внутри этого окна считаются одним, в секундах.
@export var noise_merge_time: float = 1.0
## Насторожённый засыпает после стольких секунд тишины.
@export var alerted_calm_time: float = 20.0
## От второго шума до крика. Пока время не вышло, врага можно убить тихо.
@export var waking_time: float = 2.0
## Погоня днём кончается после стольких секунд тишины.
@export var hunting_calm_time: float = 60.0

@export_group("Порог дома")
## На сколько метров за дверь враг достаёт ударом.
@export var door_reach: float = 1.0
## Цель снаружи дольше этого времени — враг прячется вглубь дома.
@export var hide_delay: float = 5.0
## Дальше этого расстояния цель на улице врага не интересует.
@export var outside_sight: float = 15.0

@export_group("Ночь")
## Игрок ближе этого расстояния отвлекает от алтаря.
@export var night_aggro_distance: float = 5.0
## Без контакта с игроком столько секунд — враг возвращается к алтарю.
@export var night_calm_time: float = 6.0
## На каком расстоянии от алтаря враг останавливается.
@export var altar_stop_distance: float = 1.6
