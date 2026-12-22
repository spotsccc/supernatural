class_name Ghoul
extends WalkingEnemy
## Вурдалак: слабый, но быстрый. Бегает на четвереньках и петляет (weave_angle в ghoul_stats.tres).


func _create_animator(player: AnimationPlayer, skeleton: Skeleton3D) -> EnemyAnimator:
	var animator := EnemyAnimator.new(player, skeleton)
	animator.move_speed = GhoulMoves.GALLOP_SPEED
	animator.add_built(&"ghoul", GhoulMoves.build.bind(player, skeleton))
	return animator
