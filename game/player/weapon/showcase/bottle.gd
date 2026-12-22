extends StaticBody3D
## Бутылка-мишень: от пули разлетается на осколки. На первом этапе стрельбы просто исчезает.

var _is_broken: bool = false

@onready var _shards: GPUParticles3D = $Shards


## Оружие зовёт take_hit у всего, что умеет получать урон.
func take_hit(_amount: int, _point: Vector3, _direction: Vector3) -> void:
	take_damage(_amount)


func take_damage(_amount: int) -> void:
	if _is_broken:
		return
	_is_broken = true
	$Glass.hide()
	($Shape as CollisionShape3D).set_deferred(&"disabled", true)
	if Weapon.stage == Weapon.Stage.BARE:
		return
	_shards.amount = 40 if Weapon.stage == Weapon.Stage.JUICY else 10
	_shards.restart()


## Ставит целую бутылку обратно.
func restore() -> void:
	_is_broken = false
	$Glass.show()
	($Shape as CollisionShape3D).disabled = false
	_shards.emitting = false
	for child: Node in get_children():
		if child is Decal or child is BulletImpact:
			child.queue_free()
