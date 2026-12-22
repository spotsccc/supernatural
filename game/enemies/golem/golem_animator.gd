class_name GolemAnimator
extends EnemyAnimator
## Движения голема. Он приходит ночью, поэтому сна у него нет, вместо подъёма — появление.

enum ImpactKind {
	TEAR,      ## отрывается рука
	DROP,      ## рука или колени падают на землю
	COLLAPSE,  ## рушится вся туша
}

const MOVE_SPEED: float = 3.0
const DEATHS: Array[StringName] = [&"death_a", &"death_b"]
const LOOPS: Array[StringName] = [&"idle", &"move", &"snuff"]


## Момент анимации смерти, к которому привязаны куски мяса и тряска.
class Impact:
	var time: float
	var kind: ImpactKind
	var bone: StringName

	func _init(at_time: float, impact_kind: ImpactKind, at_bone: StringName) -> void:
		time = at_time
		kind = impact_kind
		bone = at_bone


var is_snuffing: bool = false
var _skeleton: Skeleton3D


func _init(player: AnimationPlayer, skeleton: Skeleton3D) -> void:
	super(player, skeleton)
	_skeleton = skeleton
	move_speed = MOVE_SPEED
	for loop: StringName in LOOPS:
		player.get_animation(loop).loop_mode = Animation.LOOP_LINEAR


## Когда что падает. Времена измерены по самим анимациям, поэтому лежат рядом с ними, а не в числах игры.
static func get_impacts(variant: int) -> Array[Impact]:
	if variant == 0:
		return [
			Impact.new(0.95, ImpactKind.TEAR, &"RightArmB"), Impact.new(1.25, ImpactKind.DROP, &"Hips"),
			Impact.new(1.6, ImpactKind.DROP, &"RightHand"), Impact.new(2.85, ImpactKind.COLLAPSE, &"Spine01"),
		]
	return [
		Impact.new(0.75, ImpactKind.TEAR, &"LeftArmB"), Impact.new(1.5, ImpactKind.DROP, &"LeftHand"),
		Impact.new(2.15, ImpactKind.COLLAPSE, &"Spine01"),
	]


func get_bone_position(bone: StringName) -> Vector3:
	return _skeleton.to_global(_skeleton.get_bone_global_pose(_skeleton.find_bone(bone)).origin)


func show_state(_previous: Enemy.State, state: Enemy.State) -> void:
	_state = state
	if state == Enemy.State.HUNTING:
		_play_once(&"appear", 1.0)


func play_death(variant: int) -> void:
	_player.speed_scale = 1.0
	_play_once(DEATHS[variant], 1.0)


func tick(delta: float, position: Vector3) -> void:
	is_manual = is_snuffing
	super(delta, position)
	if is_snuffing and _busy_left <= 0.0:
		_play(&"snuff", 0.4)
