class_name GhoulMoves
## Сон вурдалака: сидит на корточках, сжавшись, голова между коленями. В высоту меньше 0,7 м,
## иначе на шкафу он упрётся в потолок.

const SLEEP_TIME: float = 3.6
const WAKE_TIME: float = 0.3


static func build(player: AnimationPlayer, skeleton: Skeleton3D) -> Dictionary:
	var poses := EnemyPoses.new(player, skeleton)
	return {
		&"sleep": poses.bake(SLEEP_TIME, 12, true, _sleep),
		&"stir": poses.bake(EnemyAnimator.STIR_TIME, 24, false, _stir),
		&"alert": poses.bake(EnemyGaze.RULES.look_period, 30, true, _alert),
		&"wake": poses.bake(WAKE_TIME, 4, false, _wake),
	}


## breath — от -1 до 1. lift — насколько поднял голову: 0 спит, 1 смотрит вперёд.
static func _crouch(breath: float, lift: float, yaw: float) -> EnemyPoses.Pose:
	var pose := EnemyPoses.Pose.new()
	pose.hips = Vector3(0.0, 0.33 + 0.006 * breath, -0.2)
	pose.turn = Vector3(50.0, 0.0, 0.0)
	pose.feet = [Vector3(0.17, 0.13, 0.08), Vector3(-0.17, 0.13, 0.08)]
	pose.knees = Vector3(0.0, 1.0, 0.7)
	pose.hands = [Vector3(0.12, 0.09, 0.3), Vector3(-0.12, 0.09, 0.26)]
	pose.elbows = Vector3(0.0, 0.2, -1.0)
	pose.bends = {
		&"Spine02": Vector3(14.0 + 2.0 * breath, yaw * 0.12, 0.0),
		&"Spine01": Vector3(20.0 - 4.0 * lift, yaw * 0.12, 0.0),
		&"neck": Vector3(lerpf(12.0, -30.0, lift), yaw * 0.3, 0.0),
		&"Head": Vector3(lerpf(16.0, -40.0, lift), yaw * 0.46, 0.0),
	}
	return pose


static func _sleep(t: float) -> EnemyPoses.Pose:
	return _crouch(sin(t * TAU), 0.0, 0.0)


## Свет в лицо: голова поднимается рывками, тело дрожит.
static func _stir(t: float) -> EnemyPoses.Pose:
	var shake: float = sin(t * TAU * 6.0) * t
	return _crouch(shake * 2.0, smoothstep(0.0, 1.0, t) * 0.8, 24.0 * sin(t * TAU * 1.5) * (1.0 - t) + 5.0 * shake)


static func _alert(t: float) -> EnemyPoses.Pose:
	return _crouch(sin(t * TAU * 2.0) * 0.6, 1.0, EnemyGaze.get_yaw(t * EnemyGaze.RULES.look_period))


## Сжимается перед броском.
static func _wake(t: float) -> EnemyPoses.Pose:
	var pose: EnemyPoses.Pose = _crouch(0.0, minf(t * 2.0, 1.0), 0.0)
	pose.hips.y += 0.04 * t
	return pose
