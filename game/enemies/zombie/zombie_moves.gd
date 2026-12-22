class_name ZombieMoves
extends RefCounted
## Сон стоя, пробуждение и погоня зомби. Остальные движения есть в модели, но спит она лёжа,
## её походки годятся только до 0,7 м/с, а бег там спортивный.

## Шаг погони: длина цикла и скорость, при которой стопы не скользят.
const HUNT_TIME: float = 0.56
const HUNT_SPEED: float = 4.5
const SLEEP_TIME: float = 4.4
const WAKE_TIME: float = 0.3
## Удар на бегу. Когда рука долетает, решает attack_windup в zombie_stats.tres, здесь то же число.
const LUNGE_TIME: float = 0.9
const LUNGE_HIT: float = 0.45


static func build(player: AnimationPlayer, skeleton: Skeleton3D) -> Dictionary:
	var poses := EnemyPoses.new(player, skeleton)
	return {
		&"move": poses.bake(HUNT_TIME, 18, true, _hunt),
		&"sleep": poses.bake(SLEEP_TIME, 14, true, _sleep),
		&"stir": poses.bake(EnemyAnimator.STIR_TIME, 24, false, _stir),
		&"alert": poses.bake(EnemyGaze.RULES.look_period, 30, true, _alert),
		&"wake": poses.bake(WAKE_TIME, 4, false, _wake),
		&"lunge": poses.bake(LUNGE_TIME, 36, false, _lunge),
		&"leap": poses.bake(0.4, 4, false, _wake),
	}


## Стоит, обмякнув. lift — насколько выпрямился: 0 спит, 1 смотрит вперёд. sway — качание, от -1 до 1.
static func _stand(sway: float, breath: float, lift: float, yaw: float) -> EnemyPoses.Pose:
	var pose := EnemyPoses.Pose.new()
	pose.hips = Vector3(0.025 * sway, 0.87 + 0.008 * breath, -0.03)
	pose.turn = Vector3(6.0, yaw * 0.1, 2.0 * sway)
	pose.feet = [Vector3(0.15, 0.13, 0.05), Vector3(-0.17, 0.13, -0.08)]
	pose.hands = [
		Vector3(0.27 + 0.02 * sway, 0.66, 0.2 - 0.06 * lift), Vector3(-0.3 + 0.02 * sway, 0.62, 0.16 - 0.06 * lift)]
	pose.bends = {
		&"Spine02": Vector3(lerpf(12.0, 3.0, lift) + 1.5 * breath, yaw * 0.12, -4.0),
		&"Spine01": Vector3(lerpf(16.0, 4.0, lift), yaw * 0.12, -5.0 + 2.0 * sway),
		&"neck": Vector3(lerpf(24.0, -4.0, lift), yaw * 0.26, 0.0),
		&"Head": Vector3(lerpf(26.0, -6.0, lift), yaw * 0.4, lerpf(10.0, -8.0, lift)),
	}
	return pose


static func _sleep(t: float) -> EnemyPoses.Pose:
	return _stand(sin(t * TAU), sin(t * TAU * 2.0), 0.0, 0.0)


## Свет в лицо: голова ползёт вверх рывками, дрожь растёт к самому пробуждению.
static func _stir(t: float) -> EnemyPoses.Pose:
	var shake: float = sin(t * TAU * 6.0) * t
	var pose: EnemyPoses.Pose = _stand(shake * 1.5, shake, smoothstep(0.0, 1.0, t) * 0.8, 24.0 * sin(t * TAU * 1.5) * (1.0 - t))
	pose.hands[0].y += 0.12 * t + 0.03 * shake
	pose.hands[1].y += 0.05 * t - 0.03 * shake
	return pose


static func _alert(t: float) -> EnemyPoses.Pose:
	return _stand(0.0, sin(t * TAU * 2.0), 1.0, EnemyGaze.get_yaw(t * EnemyGaze.RULES.look_period))


## Вскидывает голову и подаётся вперёд, руки тянутся к жертве.
static func _wake(t: float) -> EnemyPoses.Pose:
	var pose: EnemyPoses.Pose = _stand(0.0, 0.0, 1.0, 0.0)
	pose.turn.x += 10.0 * t
	pose.hips.y -= 0.05 * t
	pose.hands[0] = pose.hands[0].lerp(Vector3(0.2, 1.3, 0.6), t)
	pose.hands[1] = pose.hands[1].lerp(Vector3(-0.24, 1.12, 0.53), t)
	return pose


## Погоня: валится вперёд и бежит, еле успевая за собственным весом, правую подволакивает,
## руки тянутся к жертве, голова болтается.
static func _hunt(t: float) -> EnemyPoses.Pose:
	var pose := EnemyPoses.Pose.new()
	var beat: float = t * TAU
	pose.hips = Vector3(0.05 * sin(beat + 0.6), 0.82 + 0.045 * sin(beat * 2.0 + 0.8), 0.0)
	pose.turn = Vector3(22.0, 13.0 * sin(beat + 1.2), -7.0 * sin(beat + 0.6))
	pose.feet = [_foot(t, 0.0, 0.12, 0.33, 0.34), _foot(t, 0.5, -0.12, 0.29, 0.22)]
	pose.hands = [
		Vector3(0.2, 1.26 + 0.08 * sin(beat), 0.7), Vector3(-0.24, 1.06 - 0.1 * sin(beat + 0.5), 0.6)]
	pose.elbows = Vector3(0.0, -1.0, 0.0)
	pose.bends = {
		&"Spine02": Vector3(6.0, -11.0 * sin(beat + 1.2), 3.0 * sin(beat)),
		&"Spine01": Vector3(8.0, 0.0, 5.0 * sin(beat + 0.6)),
		&"neck": Vector3(-18.0, 0.0, 0.0),
		&"Head": Vector3(-14.0 + 8.0 * sin(beat * 2.0), 6.0 * sin(beat), -12.0 + 9.0 * sin(beat + 2.0)),
	}
	return pose


## Удар на бегу: ноги бегут до самого попадания, рука заносится за плечо и бьёт сверху наискосок,
## потом зомби проваливается за своей рукой и встаёт.
static func _lunge(t: float) -> EnemyPoses.Pose:
	var time: float = t * LUNGE_TIME
	var pose: EnemyPoses.Pose = _hunt(fposmod(time / HUNT_TIME, 1.0))
	var back: float = smoothstep(0.0, 0.26, time) * (1.0 - smoothstep(0.3, LUNGE_HIT, time))
	var through: float = smoothstep(0.32, LUNGE_HIT + 0.06, time) * (1.0 - smoothstep(0.66, LUNGE_TIME, time))
	var stop: float = smoothstep(LUNGE_HIT, LUNGE_HIT + 0.13, time)
	pose.feet[0] = pose.feet[0].lerp(Vector3(0.16, 0.13, 0.3), stop)
	pose.feet[1] = pose.feet[1].lerp(Vector3(-0.17, 0.13, -0.24), stop)
	pose.hips = pose.hips.lerp(Vector3(0.0, 0.78, 0.04), stop)
	pose.turn = pose.turn.lerp(Vector3(14.0, 0.0, 0.0), stop) + Vector3(2.0 * through - 8.0 * back, 22.0 * through - 26.0 * back, 0.0)
	pose.hands[1] = pose.hands[1].lerp(Vector3(-0.42, 1.62, -0.12), back).lerp(Vector3(0.22, 1.16, 0.74), through)
	pose.hands[0] = pose.hands[0].lerp(Vector3(0.34, 1.12, 0.42), maxf(back, through))
	pose.bends[&"Spine02"] += Vector3(4.0 * through, 16.0 * through - 14.0 * back, 0.0)
	pose.bends[&"neck"] += Vector3(0.0, 14.0 * back - 14.0 * through, 0.0)
	return pose


## Стопа: пока стоит (доля stance), уезжает назад со скоростью ходьбы, потом переносится вперёд.
static func _foot(t: float, phase: float, x: float, stance: float, lift: float) -> Vector3:
	var stride: float = HUNT_SPEED * HUNT_TIME * stance
	var step: float = fposmod(t - phase, 1.0)
	if step < stance:
		return Vector3(x, 0.13, 0.04 + stride * (0.5 - step / stance))
	var swing: float = (step - stance) / (1.0 - stance)
	return Vector3(x, 0.13 + lift * sin(swing * PI), 0.04 + stride * (smoothstep(0.0, 1.0, swing) - 0.5))
