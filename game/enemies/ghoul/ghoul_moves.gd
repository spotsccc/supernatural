class_name GhoulMoves
extends RefCounted
## Движения вурдалака: спит клубком на боку, бегает прыжками на четвереньках, бьёт когтями.

const GALLOP_TIME: float = 0.5
const GALLOP_SPEED: float = 6.0
## Какую долю цикла лапа стоит на полу.
const STANCE: float = 0.32


static func build(player: AnimationPlayer, skeleton: Skeleton3D) -> Dictionary:
	var poses := EnemyPoses.new(player, skeleton)
	return {
		&"sleep": poses.bake(3.0, 12, true, _sleep),
		&"alert": poses.bake(1.8, 24, true, _alert),
		&"wake": poses.bake_keys(
			[0.0, 0.5, 0.9, 1.3, 2.0], [_curled(), _propped(), _low(), _low(), _idle(0.0)], false),
		&"scream": poses.bake(0.8, 16, false, _scream),
		&"idle": poses.bake(1.6, 12, true, _idle),
		&"move": poses.bake(GALLOP_TIME, 16, true, _gallop),
		&"attack": poses.bake(0.5, 12, false, _attack),
	}


## Лежит на боку, колени и руки подтянуты к животу.
static func _curled() -> EnemyPoses.Pose:
	var pose := EnemyPoses.Pose.new()
	pose.hips = Vector3(0.0, 0.16, 0.0)
	pose.turn = Vector3(0.0, 0.0, 90.0)
	pose.bends = {
		&"Spine02": Vector3(18.0, 0.0, 0.0), &"Spine01": Vector3(22.0, 0.0, 0.0),
		&"Spine": Vector3(18.0, 0.0, 0.0), &"neck": Vector3(15.0, 0.0, 0.0), &"Head": Vector3(20.0, 0.0, 0.0),
	}
	pose.feet = [Vector3(0.28, 0.08, 0.22), Vector3(0.2, 0.2, 0.3)]
	pose.knees = Vector3(-0.8, 0.0, 1.0)
	pose.hands = [Vector3(-0.35, 0.16, 0.4), Vector3(-0.25, 0.07, 0.45)]
	pose.elbows = Vector3(0.6, -0.3, 0.3)
	pose.flat_feet = false
	return pose


static func _sleep(t: float) -> EnemyPoses.Pose:
	var pose: EnemyPoses.Pose = _curled()
	var breath: float = sin(t * TAU)
	pose.bends[&"Spine01"].x += 3.0 * breath
	pose.bends[&"Head"].x -= 3.0 * breath
	return pose


## Дёргается во сне, как собака: лапы скребут, голова вскидывается.
static func _alert(t: float) -> EnemyPoses.Pose:
	var pose: EnemyPoses.Pose = _curled()
	var slow: float = sin(t * TAU)
	var jerk: float = sin(t * TAU * 4.0)
	pose.turn.z += 14.0 * slow
	pose.hips.y += 0.03 * absf(slow)
	pose.bends[&"Spine01"].x += -14.0 * absf(slow)
	pose.bends[&"neck"] = Vector3(-5.0 * absf(slow), 18.0 * slow, 0.0)
	pose.bends[&"Head"] = Vector3(-10.0 + 12.0 * jerk, 20.0 * slow, 8.0 * jerk)
	pose.hands[0] += Vector3(0.0, 0.04 + 0.04 * jerk, 0.12 * jerk)
	pose.hands[1] += Vector3(-0.05, 0.06 - 0.05 * jerk, -0.12 * jerk)
	pose.feet[0] += Vector3(0.1 * jerk, 0.0, 0.08 * jerk)
	pose.feet[1] += Vector3(-0.1 * jerk, 0.03, -0.08 * jerk)
	return pose


static func _propped() -> EnemyPoses.Pose:
	var pose := EnemyPoses.Pose.new()
	pose.hips = Vector3(0.0, 0.24, -0.1)
	pose.turn = Vector3(35.0, 0.0, 40.0)
	pose.hands = [Vector3(0.1, 0.08, 0.45), Vector3(-0.45, 0.08, 0.35)]
	pose.elbows = Vector3(0.0, 0.5, -1.0)
	pose.flat_hands = true
	pose.feet = [Vector3(0.3, 0.12, -0.1), Vector3(-0.05, 0.12, -0.2)]
	pose.knees = Vector3(0.6, 0.6, 1.0)
	pose.bends = {&"Spine01": Vector3(10.0, 0.0, -15.0), &"Head": Vector3(-25.0, 0.0, -20.0)}
	return pose


## Стойка на четвереньках: таз и плечи на одной высоте, голова поднята.
static func _on_all_fours() -> EnemyPoses.Pose:
	var pose := EnemyPoses.Pose.new()
	pose.hips = Vector3(0.0, 0.55, -0.25)
	pose.turn = Vector3(72.0, 0.0, 0.0)
	pose.hands = [Vector3(0.24, 0.1, 0.35), Vector3(-0.24, 0.1, 0.3)]
	pose.elbows = Vector3(0.0, 0.3, -1.0)
	pose.flat_hands = true
	pose.feet = [Vector3(0.22, 0.13, -0.3), Vector3(-0.22, 0.13, -0.38)]
	pose.knees = Vector3(0.0, 0.3, 1.0)
	pose.bends = {
		&"Spine02": Vector3(8.0, 0.0, 0.0), &"Spine01": Vector3(6.0, 0.0, 0.0),
		&"neck": Vector3(-35.0, 0.0, 0.0), &"Head": Vector3(-38.0, 0.0, 0.0),
	}
	return pose


## Припал к полу перед прыжком.
static func _low() -> EnemyPoses.Pose:
	var pose: EnemyPoses.Pose = _on_all_fours()
	pose.hips.y = 0.4
	pose.hands = [Vector3(0.34, 0.1, 0.4), Vector3(-0.34, 0.1, 0.36)]
	return pose


static func _idle(t: float) -> EnemyPoses.Pose:
	var pose: EnemyPoses.Pose = _on_all_fours()
	var breath: float = sin(t * TAU)
	pose.hips.y += 0.015 * breath
	pose.bends[&"Spine01"].x += 3.0 * breath
	pose.bends[&"Head"] = Vector3(-38.0 + 2.0 * breath, 10.0 * sin(t * TAU + 1.0), 8.0)
	return pose


static func _scream(t: float) -> EnemyPoses.Pose:
	var pose: EnemyPoses.Pose = _on_all_fours()
	var power: float = smoothstep(0.0, 0.25, t) * (1.0 - smoothstep(0.75, 1.0, t))
	var shake: float = sin(t * TAU * 8.0) * power
	pose.hips.y -= 0.1 * power
	pose.turn.x -= 20.0 * power
	pose.bends[&"Spine01"] = Vector3(6.0 - 14.0 * power, 0.0, 2.0 * shake)
	pose.bends[&"Head"] = Vector3(-38.0 - 8.0 * power, 6.0 * shake, 0.0)
	return pose


static func _gallop(t: float) -> EnemyPoses.Pose:
	var pose: EnemyPoses.Pose = _on_all_fours()
	var beat: float = t * TAU
	pose.hips.y = 0.55 + 0.07 * sin(beat + 2.6)
	pose.turn.x = 72.0 + 10.0 * sin(beat)
	pose.bends[&"Spine02"].x = 8.0 + 16.0 * sin(beat + 0.6)
	pose.bends[&"Spine01"].x = 6.0 + 12.0 * sin(beat + 0.6)
	pose.bends[&"neck"].x = -35.0 - 8.0 * sin(beat)
	pose.hands = [_paw(t, 0.0, 0.2, 0.5, 0.08), _paw(t, 0.12, -0.2, 0.5, 0.08)]
	pose.feet = [_paw(t, 0.5, 0.2, -0.15, 0.13), _paw(t, 0.6, -0.2, -0.15, 0.13)]
	return pose


## Лапа: пока стоит, уезжает назад со скоростью бега, потом по дуге летит вперёд.
static func _paw(t: float, phase: float, x: float, center: float, ground: float) -> Vector3:
	var stride: float = GALLOP_SPEED * GALLOP_TIME * STANCE
	var step: float = fposmod(t - phase, 1.0)
	if step < STANCE:
		return Vector3(x, ground, center + stride * (0.5 - step / STANCE))
	var swing: float = (step - STANCE) / (1.0 - STANCE)
	return Vector3(x, ground + 0.24 * sin(swing * PI), center + stride * (smoothstep(0.0, 1.0, swing) - 0.5))


## Вскидывается на задние лапы и полосует когтями крест-накрест.
static func _attack(t: float) -> EnemyPoses.Pose:
	var pose: EnemyPoses.Pose = _on_all_fours()
	pose.flat_hands = false
	var rise: float = smoothstep(0.0, 0.3, t) * (1.0 - smoothstep(0.7, 1.0, t))
	var slash: float = smoothstep(0.3, 0.6, t)
	pose.hips = pose.hips.lerp(Vector3(0.0, 0.68, -0.1), rise)
	pose.turn = Vector3(lerpf(72.0, 25.0, rise), lerpf(-20.0, 25.0, slash) * rise, 0.0)
	pose.bends[&"neck"].x = lerpf(-35.0, -12.0, rise)
	pose.bends[&"Head"].x = lerpf(-38.0, -12.0, rise)
	var right: Vector3 = Vector3(-0.5, 1.45, 0.1).lerp(Vector3(0.2, 0.75, 0.75), slash)
	var left: Vector3 = Vector3(0.45, 1.2, 0.25).lerp(Vector3(-0.1, 0.95, 0.7), smoothstep(0.45, 0.75, t))
	pose.hands = [pose.hands[0].lerp(left, rise), pose.hands[1].lerp(right, rise)]
	return pose
