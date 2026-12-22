class_name BotStats
extends Resource
## Числа бота. Меняются в bot_stats.tres, а не в коде.

@export_group("Строй")
## Ближе этого к ведущему бот останавливается, дальше follow_start трогается с места, в метрах.
@export var follow_stop: float = 2.5
@export var follow_start: float = 3.5
## Отстал сильнее — бежит, если рядом никто не спит.
@export var sprint_distance: float = 8.0
## Ведущего меняем, только если другой игрок ближе на столько метров: иначе бот метался бы между двумя.
@export var leader_margin: float = 5.0
## Человек подошёл ближе — бот отступает, чтобы не запирать его в дверях.
@export var yield_distance: float = 1.2
## Радиус круга у алтаря, на котором боты стоят ночью.
@export var guard_radius: float = 3.2

@export_group("Тишина")
## На сколько метров дальше слышимости шума бот начинает осторожничать.
@export var noise_margin: float = 1.5

## Бот гасит факел, если до спящего осталось на столько метров больше, чем нужно, чтобы его разбудить.
@export var torch_margin: float = 1.0

@export_group("Бой")
@export var sight_range: float = 25.0
## Днём бот не отходит от своего места ради драки дальше этого.
@export var chase_distance: float = 6.0
## То же для голема: против него нужны все.
@export var golem_chase_distance: float = 10.0
## Враг ближе этого важнее любого другого дела.
@export var danger_distance: float = 3.0
## Сколько секунд бот соображает, прежде чем напасть на нового врага.
@export var reaction_time: float = 0.35
## Радиан в секунду.
@export var turn_speed: float = 7.0
## Ошибка прицела в градусах. Меняется каждые aim_drift_time секунд.
@export var aim_error: float = 1.6
@export var aim_drift_time: float = 0.6
## Лишняя пауза между выстрелами: быстрее человека бот не стреляет.
@export var shot_pause: float = 0.25

@export_group("Помощь и вещи")
@export var revive_range: float = 40.0
## Боту сказали стоять: дальше этого он с места не уйдёт даже к раненому.
@export var stay_leash: float = 12.0
@export var bandage_health: int = 50
## Перевязка и вещи только если враг не ближе этого.
@export var calm_distance: float = 8.0
## Оружие и патроны бот берёт, если они на виду и не дальше этого. По домам за ними не ходит.
@export var pickup_range: float = 4.0
## Сколько карманов бот сам занимает патронами. Остальное ему отдают игроки.
@export var ammo_pockets: int = 2
