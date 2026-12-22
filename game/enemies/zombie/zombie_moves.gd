class_name ZombieMoves
extends RefCounted
## Движения зомби, которых нет в модели: сон, ворочается, подъём, крик, покой, погоня.
## Старые походки модели годятся только до 0,7 м/с, а бег спортивный, поэтому погоня тоже своя.

## Шаг погони: длина цикла и скорость, при которой стопы не скользят.
const HUNT_TIME: float = 0.74
const HUNT_SPEED: float = 2.5


static func build(player: AnimationPlayer, skeleton: Skeleton3D) -> Dictionary:
	var poses := EnemyPoses.new(player, skeleton)
	return {
		&"sleep": poses.bake(4.0, 12, true, _sleep),
		&"alert": poses.bake(2.6, 26, true, _alert),
		&"wake": poses.bake_keys(
			[0.0, 0.55, 0.95, 1.4, 2.0], [_lying(), _sitting(), _crouching(), _rising(), _idle(0.0)], false),
		&"scream": poses.bake(0.9, 18, false, _scream),
		&"idle": poses.bake(3.2, 12, true, _idle),
		&"move": poses.bake(HUNT_TIME, 18, true, _hunt),
	}


static func _lying() -> EnemyPoses.Pose:
	var pose := EnemyPoses.Pose.new()
	pose.hips = Vector3(0.0, 0.13, 0.1)
	pose.turn = Vector3(-90.0, 0.0, 0.0)
	pose.hands = [Vector3(0.42, 0.06, -0.05), Vector3(-0.3, 0.17, -0.2)]
	pose.elbows = Vector3(0.0, -0.2, -1.0)
	pose.feet = [Vector3(0.2, 0.08, 0.88), Vector3(-0.16, 0.08, 0.7)]
	pose.knees = Vector3(-0.35, 1.0, 0.0)
	pose.flat_feet = false
	pose.bends = {&"Head": Vector3(6.0, 25.0, 0.0)}
	return pose


static func _sleep(t: float) -> EnemyPoses.Pose:
	var pose: EnemyPoses.Pose = _lying()
	var breath: float = sin(t * TAU)
	pose.bends[&"Spine01"] = Vector3(-2.5 * breath, 0.0, 0.0)
	pose.bends[&"Spine"] = Vector3(-2.0 * breath, 0.0, 0.0)
	pose.bends[&"Head"] = Vector3(6.0 + 3.0 * breath, 25.0, 0.0)
	return pose


## Ворочается: перекатывается с боку на бок, выгибается, скребёт руками.
static func _alert(t: float) -> EnemyPoses.Pose:
	var pose: EnemyPoses.Pose = _lying()
	var roll: float = sin(t * TAU)
	var jerk: float = sin(t * TAU * 3.0)
	pose.hips.y += 0.05 * absf(roll)
	pose.turn = Vector3(-90.0, 0.0, 0.0)
	pose.bends = {
		&"Spine02": Vector3(8.0 * absf(roll), 18.0 * roll, 0.0),
		&"Spine01": Vector3(10.0 * absf(jerk), 14.0 * roll, 6.0 * jerk),
		&"Head": Vector3(12.0 + 10.0 * jerk, 45.0 * roll, 0.0),
	}
	pose.hands[0] += Vector3(-0.12 * roll, 0.2 + 0.16 * jerk, -0.2)
	pose.hands[1] += Vector3(-0.1 * roll, 0.16 - 0.14 * jerk, -0.1)
	pose.feet[0].z -= 0.18 + 0.16 * jerk
	pose.feet[1].z += 0.12 * jerk
	return pose


static func _sitting() -> EnemyPoses.Pose:
	var pose := EnemyPoses.Pose.new()
	pose.hips = Vector3(0.0, 0.14, 0.05)
	pose.turn = Vector3(-15.0, 0.0, 0.0)
	pose.hands = [Vector3(0.35, 0.05, -0.2), Vector3(-0.35, 0.05, -0.15)]
	pose.feet = [Vector3(0.18, 0.1, 0.75), Vector3(-0.16, 0.12, 0.45)]
	pose.knees = Vector3(0.0, 1.0, 0.2)
	pose.bends = {&"Spine01": Vector3(20.0, 0.0, 0.0), &"Head": Vector3(25.0, 0.0, 12.0)}
	return pose


static func _crouching() -> EnemyPoses.Pose:
	var pose := EnemyPoses.Pose.new()
	pose.hips = Vector3(0.0, 0.42, 0.0)
	pose.turn = Vector3(55.0, 0.0, 0.0)
	pose.hands = [Vector3(0.25, 0.1, 0.55), Vector3(-0.22, 0.1, 0.5)]
	pose.feet = [Vector3(0.15, 0.13, 0.12), Vector3(-0.15, 0.13, -0.12)]
	pose.bends = {&"Spine01": Vector3(15.0, 0.0, 0.0), &"Head": Vector3(-20.0, 10.0, 0.0)}
	return pose


static func _rising() -> EnemyPoses.Pose:
	var pose := EnemyPoses.Pose.new()
	pose.hips = Vector3(0.05, 0.72, -0.02)
	pose.turn = Vector3(35.0, 0.0, 6.0)
	pose.hands = [Vector3(0.3, 0.55, 0.35), Vector3(-0.25, 0.45, 0.35)]
	pose.feet = [Vector3(0.15, 0.13, 0.1), Vector3(-0.15, 0.13, -0.1)]
	pose.bends = {&"Spine01": Vector3(18.0, 0.0, 0.0), &"Head": Vector3(15.0, 0.0, -15.0)}
	return pose


## Стоит ссутулившись и покачивается.
static func _idle(t: float) -> EnemyPoses.Pose:
	var pose := EnemyPoses.Pose.new()
	var sway: float = sin(t * TAU)
	pose.hips = Vector3(0.02 * sway, 0.9, 0.0)
	pose.turn = Vector3(8.0, 0.0, 2.0 * sway)
	pose.feet = [Vector3(0.14, 0.13, 0.08), Vector3(-0.14, 0.13, -0.06)]
	pose.hands = [Vector3(0.27, 0.78 + 0.01 * sway, 0.24), Vector3(-0.26, 0.72, 0.18)]
	pose.bends = {
		&"Spine01": Vector3(12.0 + 2.0 * sway, 0.0, 0.0),
		&"Spine": Vector3(8.0, 0.0, 0.0),
		&"Head": Vector3(-8.0, 4.0 * sway, -10.0),
	}
	return pose


## Выгибается назад, голова запрокинута, руки в стороны, всё тело трясёт.
static func _scream(t: float) -> EnemyPoses.Pose:
	var pose: EnemyPoses.Pose = _idle(0.0)
	var power: float = smoothstep(0.0, 0.25, t) * (1.0 - smoothstep(0.8, 1.0, t))
	var shake: float = sin(t * TAU * 9.0) * power
	pose.turn = Vector3(8.0 - 10.0 * power, 0.0, 1.5 * shake)
	pose.bends = {
		&"Spine01": Vector3(12.0 - 26.0 * power, 2.0 * shake, 0.0),
		&"Spine": Vector3(8.0 - 14.0 * power, 0.0, 0.0),
		&"Head": Vector3(-8.0 - 22.0 * power, 5.0 * shake, -10.0 * (1.0 - power)),
	}
	pose.hands[0] = pose.hands[0].lerp(Vector3(0.55, 1.0 + 0.02 * shake, 0.2), power)
	pose.hands[1] = pose.hands[1].lerp(Vector3(-0.55, 0.96 - 0.02 * shake, 0.2), power)
	return pose


## Погоня: валится вперёд и еле успевает переставлять ноги, правую подволакивает,
## руки тянутся к жертве, голова болтается.
static func _hunt(t: float) -> EnemyPoses.Pose:
	var pose := EnemyPoses.Pose.new()
	var beat: float = t * TAU
	pose.hips = Vector3(0.05 * sin(beat + 0.6), 0.83 + 0.03 * sin(beat * 2.0 + 0.8), 0.0)
	pose.turn = Vector3(14.0, 9.0 * sin(beat + 1.2), -6.0 * sin(beat + 0.6))
	pose.feet = [_foot(t, 0.0, 0.13, 0.46, 0.16), _foot(t, 0.5, -0.13, 0.4, 0.05)]
	pose.hands = [
		Vector3(0.2, 1.3 + 0.05 * sin(beat), 0.62), Vector3(-0.24, 1.12 - 0.06 * sin(beat + 0.5), 0.55)]
	pose.elbows = Vector3(0.0, -1.0, 0.0)
	pose.bends = {
		&"Spine02": Vector3(6.0, -8.0 * sin(beat + 1.2), 3.0 * sin(beat)),
		&"Spine01": Vector3(8.0, 0.0, 5.0 * sin(beat + 0.6)),
		&"neck": Vector3(-14.0, 0.0, 0.0),
		&"Head": Vector3(-10.0 + 6.0 * sin(beat * 2.0), 5.0 * sin(beat), -12.0 + 7.0 * sin(beat + 2.0)),
	}
	return pose


## Стопа: пока стоит (доля stance), уезжает назад со скоростью ходьбы, потом переносится вперёд.
static func _foot(t: float, phase: float, x: float, stance: float, lift: float) -> Vector3:
	var stride: float = HUNT_SPEED * HUNT_TIME * stance
	var step: float = fposmod(t - phase, 1.0)
	if step < stance:
		return Vector3(x, 0.13, 0.04 + stride * (0.5 - step / stance))
	var swing: float = (step - stance) / (1.0 - stance)
	return Vector3(x, 0.13 + lift * sin(swing * PI), 0.04 + stride * (smoothstep(0.0, 1.0, swing) - 0.5))
