class_name NightStats
extends Resource
## Числа ночи и подготовки. Меняются в night_stats.tres, а не в коде.

@export_group("Волны")
@export var forest_zombies: int = 16
@export var forest_ghouls: int = 8
## Доли обычных врагов по волнам. Последняя волна забирает весь остаток.
@export var wave_shares: Array[float] = [0.25, 0.35, 0.4]
## Больше стольких живых врагов на карте не бывает, вместе с сильным.
@export var max_alive: int = 20
## Сколько врагов забегает вместе, одной пачкой через один вход.
@export var pack_size: int = 4
## Радиус, на котором пачка стоит вокруг точки появления, в метрах.
@export var pack_spread: float = 0.9
## За сколько секунд до рассвета выходит последняя пачка, чтобы она успела добежать и подраться.
@export var last_pack_lead: float = 30.0
## Ближе этого к игроку враг не появляется, если есть точка подальше, в метрах.
@export var min_spawn_distance: float = 25.0
## С какого расстояния враг считается прошедшим через свой вход, в метрах.
@export var entrance_radius: float = 2.0
@export var zombie_scene: PackedScene
@export var ghoul_scene: PackedScene
@export var ghost_scene: PackedScene
@export var golem_scene: PackedScene

@export_group("Алтарь")
## Враг ближе этого к центру алтаря гасит свечи, в метрах.
@export var altar_radius: float = 2.2
@export var extinguish_time: float = 4.0
@export var light_time: float = 3.0

@export_group("Тьма")
## Урон одного удара Тьмы и пауза между ударами, в секундах.
@export var darkness_damage: float = 20.0
@export var darkness_interval: float = 1.0

@export_group("Подготовка")
## Сколько патронов каждого вида освящает один флакон.
@export var blessed_rounds: Dictionary[StringName, int] = {}
@export var bless_time: float = 1.0
@export var sharpen_time: float = 15.0
@export var sharp_hits: int = 10
@export var bell_time: float = 1.0
