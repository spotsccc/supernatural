class_name AnimatedBody
extends ZombieBody
## Тело врага, который умирает по анимации, а не тряпичной куклой (банши, голем).
## Хитбоксы работают как у всех. Вздрагивание есть, только если кости названы как в Meshy.


func flinch(point: Vector3, direction: Vector3, strength: float = 1.0) -> void:
	if _has_bones():
		super(point, direction, strength)


## Вместо физики только выключаем хитбоксы: тело дальше ведёт анимация смерти.
func start_ragdoll(_point: Vector3, _direction: Vector3, _knock: float = 0.0) -> void:
	_flinch.active = false
	set_hitboxes_enabled(false)


## Куда бы ни упало тело, голову ему не отрывает.
func burst_head() -> void:
	pass


func chest_position() -> Vector3:
	return super() if _has_bones() else _skeleton.global_position + Vector3.UP


func _has_bones() -> bool:
	return _skeleton.find_bone(&"Spine01") != -1
