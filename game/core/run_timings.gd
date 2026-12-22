class_name RunTimings
extends Resource
## Длительность фаз забега в секундах. Числа меняются в run_timings.tres.

@export var day: float = 720.0
@export var dusk: float = 120.0
@export var wave: float = 120.0
## Через сколько секунд после начала ночи Тьма начинает наносить урон. За это время она
## доходит до церкви, даже если ночь начал колокол, см. DayNight.NIGHTFALL.
@export var darkness_delay: float = 8.0
