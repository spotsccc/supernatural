class_name WeaponStats
extends Resource
## Параметры оружия. Меняются в .tres-файлах папки stats, а не в коде.

enum Kind {
	GUN,    ## стреляет по нажатию, тратит патроны из магазина
	MELEE,  ## бьёт взмахом
	SAW,    ## режет, пока держат кнопку и есть бензин
}

@export var kind: Kind = Kind.GUN
## Предмет из Items.ALL. У кулаков пусто.
@export var item_id: StringName
@export var source: DamageInfo.Source = DamageInfo.Source.REVOLVER
@export var noise: NoiseEvent.Kind = NoiseEvent.Kind.REVOLVER

@export_group("Урон")
## Урон одного попадания (у дробовика одной дробины, у пилы за секунду).
@export var damage: float = 25.0
## Умножать ли урон на множитель части тела.
@export var uses_multipliers: bool = true
## Минимальная пауза между выстрелами или ударами, в секундах. У пилы это шаг, с которым она режет.
@export var fire_interval: float = 0.16
@export var max_range: float = 120.0
## Толщина пули или удара, в метрах: насколько можно промахнуться мимо хитбокса и всё равно попасть.
@export var hit_radius: float = 0.0
## Скорость, с которой цель отбрасывает, м/с.
@export var knockback: float = 0.0

@export_group("Дробь")
## Сетка дробин: сколько по горизонтали и по вертикали.
@export var pellet_grid: Vector2i = Vector2i.ONE
## На сколько градусов крайние дробины отклоняются от центра.
@export var pellet_spread: Vector2 = Vector2.ZERO
## Дальше этого расстояния урон вдвое меньше. 0 — не падает.
@export var half_damage_distance: float = 0.0

@export_group("Магазин")
## Что достаём из карманов при перезарядке: патроны, а для пилы канистру.
@export var ammo_id: StringName
@export var magazine_size: int = 0
## Сколько длится перезарядка, а если патроны вставляют по одному, то один патрон.
@export var reload_time: float = 2.0
## По одному: перезарядку можно прервать выстрелом.
@export var reloads_one_by_one: bool = false

@export_group("Ближний бой")
## Через сколько после начала взмаха удар достаёт до цели, в секундах.
@export var strike_delay: float = 0.0
@export var stamina_cost: float = 0.0
## Сколько разных взмахов идут по очереди. Последний из них сильнее отбрасывает врага.
@export var swing_count: int = 1
@export var finisher_knockback: float = 0.0
## После такой паузы снова первый взмах. Должна быть заметно длиннее, чем копятся силы на удар с нуля
## (3 с), иначе в долгом бою счёт сбрасывался бы каждый раз и второго взмаха никто не увидел.
@export var combo_time: float = 5.0
## Урон заточенным топором. На сколько ударов хватает заточки, решает точило в церкви.
@export var sharp_damage: float = 0.0

@export_group("Бензопила")
## Бак, в секундах работы. Канистра заливает столько же.
@export var fuel_capacity: float = 0.0
## Чем становится пила без бензина.
@export var empty_stats: WeaponStats

@export_group("Отдача")
## Насколько оружие отъезжает назад при выстреле, в метрах.
@export var kick_distance: float = 0.05
## Насколько ствол подбрасывает вверх, в градусах.
@export var kick_angle: float = 7.0
## Во сколько раз быстрее обычного оружие и камера возвращаются на место. Тяжёлое — меньше 1.
@export var recoil_tempo: float = 1.0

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

@export_group("Вид")
@export var model_scene: PackedScene
## Размер вспышки, искр и дыма.
@export var blast_scale: float = 1.0
@export var blast_light: float = 4.5
@export var blast_sparks: int = 14
@export var blast_smoke: int = 5

@export_group("Звуки")
@export var shot_sounds: Array[AudioStream] = []
@export var dry_sounds: Array[AudioStream] = []
## Перезарядка, а если патроны вставляют по одному, то один патрон.
@export var reload_sounds: Array[AudioStream] = []
@export var swing_sounds: Array[AudioStream] = []
## Удар во что-то твёрдое.
@export var strike_sounds: Array[AudioStream] = []
## Попадание по врагу. Звучит чуть позже выстрела, иначе выстрел его заглушает.
@export var body_hit_sound: AudioStream
@export var head_hit_sound: AudioStream
@export var hit_sound_delay: float = 0.045
## Пила: холостой ход и под нагрузкой, оба зациклены.
@export var idle_loop: AudioStream
@export var cut_loop: AudioStream


## Множитель урона дробины на этом расстоянии.
func get_falloff(distance: float) -> float:
	if distance > max_range:
		return 0.0
	return 0.5 if half_damage_distance > 0.0 and distance > half_damage_distance else 1.0
