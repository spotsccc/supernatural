class_name PlayerStats
extends Resource
## Числа игрока. Меняются в player_stats.tres, а не в коде.

@export_group("Здоровье")
@export var max_health: int = 100
@export var bandage_heal: int = 50
@export var bandage_time: float = 4.0

@export_group("Падение")
## Со сколькими очками здоровья встаёт поднятый игрок.
@export var revive_health: int = 30
@export var revive_time: float = 5.0
## Через сколько секунд лежачий умирает без помощи.
@export var bleedout_time: float = 45.0
## Какое по счёту падение за забег убивает сразу.
@export var fatal_down: int = 3

@export_group("Скорость")
@export var crawl_speed: float = 0.8
@export var crouch_speed: float = 2.0
@export var walk_speed: float = 4.0
@export var sprint_speed: float = 6.5
@export var jump_velocity: float = 4.2
@export var acceleration: float = 30.0
@export var air_acceleration: float = 8.0

@export_group("Выносливость")
@export var max_stamina: float = 100.0
@export var sprint_cost: float = 30.0
@export var stamina_regen: float = 20.0
## Сколько секунд покоя нужно, чтобы выносливость начала возвращаться.
@export var stamina_regen_delay: float = 1.0
## После полной усталости бег снова доступен с этого запаса. Иначе игрок дёргался бы на нуле.
@export var sprint_resume_stamina: float = 20.0

@export_group("Толчок")
## Кого задевает: не дальше стольких метров и не больше стольких градусов в сторону от взгляда.
@export var shove_range: float = 1.9
@export var shove_half_angle: float = 50.0
## С какой скоростью отлетает враг, м/с. Пролетит он примерно восьмую часть этого числа в метрах.
@export var shove_speed: float = 9.0
## Сколько секунд враг после этого не бьёт и не идёт.
@export var shove_stun: float = 0.9
@export var shove_interval: float = 0.6
## Сколько толчков можно сделать подряд и за сколько секунд возвращается один.
@export var shove_charges: int = 3
@export var shove_recovery: float = 2.0

@export_group("Рывок")
## На сколько метров вбок и за сколько секунд.
@export var dodge_distance: float = 2.0
@export var dodge_time: float = 0.22
@export var dodge_charges: int = 2
@export var dodge_recovery: float = 1.5

@export_group("Шум")
## Через сколько метров пути слышен очередной шаг.
@export var walk_step_length: float = 1.6
@export var run_step_length: float = 2.2

@export_group("Поза")
## Высота капсулы и глаз: стоя, крадучись, лёжа.
@export var stand_height: float = 1.8
@export var stand_eyes: float = 1.62
@export var crouch_height: float = 1.2
@export var crouch_eyes: float = 1.05
@export var downed_height: float = 0.7
@export var downed_eyes: float = 0.45
