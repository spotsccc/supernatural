class_name EnemyGaze
## Куда смотрит проснувшийся от шума враг. По одной формуле хост решает, кого тот увидел,
## а анимация alert поворачивает голову, поэтому игрок видит опасный взгляд ровно там, где он есть.

const RULES: EnemyRules = preload("res://game/enemies/enemy_rules.tres")


## Поворот головы от направления тела, в градусах. Положительный — влево, как у костей.
static func get_yaw(time: float) -> float:
	return RULES.look_angle * sin(time / RULES.look_period * TAU)


## Видит ли враг игрока через time секунд после того, как открыл глаза.
static func sees(enemy: WalkingEnemy, eye: Vector3, player: Node3D, time: float) -> bool:
	if time < RULES.look_delay:
		return false
	var chest: Vector3 = player.global_position + Vector3.UP * 0.9
	var offset: Vector3 = chest - eye
	if offset.length() > RULES.look_distance:
		return false
	var flat := Vector3(offset.x, 0.0, offset.z)
	var gaze: Vector3 = enemy.global_basis.z.rotated(Vector3.UP, deg_to_rad(get_yaw(time)))
	if flat.length() > 0.3 and rad_to_deg(gaze.angle_to(flat)) > RULES.look_half_width:
		return false
	return not enemy.is_wall_between(eye, chest)
