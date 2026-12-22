class_name ZombieMoves
extends RefCounted
## Погоня зомби. Остальные движения есть в модели, а её походки годятся только до 0,7 м/с,
## и бег там спортивный.

## Шаг погони: длина цикла и скорость, при которой стопы не скользят.
const HUNT_TIME: float = 0.74
const HUNT_SPEED: float = 2.5


static func build(player: AnimationPlayer, skeleton: Skeleton3D) -> Dictionary:
	var poses := EnemyPoses.new(player, skeleton)
	return {&"move": poses.bake(HUNT_TIME, 18, true, _hunt)}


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
