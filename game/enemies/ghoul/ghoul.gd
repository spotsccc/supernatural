class_name Ghoul
extends WalkingEnemy
## Вурдалак: слабый, но быстрый. Бегает на четвереньках и петляет (weave_angle в ghoul_stats.tres).
## Бег, удары и смерти лежат в модели ghoul.glb, а сон на корточках строит GhoulMoves:
## так он помещается и в углу, и на шкафу под потолком.

## Под какую скорость сделан галоп в модели, м/с.
const GALLOP_SPEED: float = 6.0


func _create_animator(player: AnimationPlayer, skeleton: Skeleton3D) -> EnemyAnimator:
	var animator := EnemyAnimator.new(player, skeleton)
	animator.move_speed = GALLOP_SPEED
	animator.use(&"leap", &"attack_leap")
	for role: StringName in [&"sleep", &"alert", &"wake"]:
		animator.use(role, StringName("%s/%s" % [EnemyAnimator.BUILT, role]))
	animator.add_built(&"ghoul", GhoulMoves.build.bind(player, skeleton))
	return animator
