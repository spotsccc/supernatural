class_name DamageInfo
extends RefCounted
## Один удар или одно попадание: кто, чем, куда и сколько.
## Цель принимает его методом apply_damage(info). Урон наносит только хост.
## По сети сам объект не ходит: клиент шлёт хосту заявку, а DamageInfo хост собирает сам.

enum Source {
	OTHER,
	FISTS,
	AXE,
	CHAINSAW,
	CHAINSAW_EMPTY,  ## пила без бензина, бьёт как дубинка
	REVOLVER,
	SHOTGUN,
	RIFLE,
	ENEMY,
	DARKNESS,
}

const NO_ATTACKER: int = 0

## Урон до множителя части тела.
var amount: float = 0.0
var source: Source = Source.OTHER
## Освящённый патрон.
var is_blessed: bool = false
## Умножать ли урон на множитель хитбокса. У кулаков и пилы множителей нет.
var uses_multipliers: bool = true
## Множитель части тела. Заполняет Hitbox, стрелку его ставить не нужно.
var multiplier: float = 1.0
## Точка попадания и направление удара, в мировых координатах.
var point: Vector3 = Vector3.ZERO
var direction: Vector3 = Vector3.ZERO
## Скорость, с которой цель отбрасывает вдоль direction, м/с. Как именно отлететь, решает сама цель.
var knockback: float = 0.0
## Имя ноды игрока в Players (у бота оно отрицательное). NO_ATTACKER, если ударил не игрок.
var attacker_id: int = NO_ATTACKER


static func create(p_amount: float, p_source: Source, p_point: Vector3, p_direction: Vector3) -> DamageInfo:
	var info := DamageInfo.new()
	info.amount = p_amount
	info.source = p_source
	info.point = p_point
	info.direction = p_direction
	return info


## Итоговый урон в очках здоровья.
func get_total() -> int:
	return roundi(amount * (multiplier if uses_multipliers else 1.0))


func is_firearm() -> bool:
	return source in [Source.REVOLVER, Source.SHOTGUN, Source.RIFLE]


func is_melee() -> bool:
	return source in [Source.FISTS, Source.AXE, Source.CHAINSAW, Source.CHAINSAW_EMPTY]
