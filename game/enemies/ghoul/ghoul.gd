class_name Ghoul
extends WalkingEnemy
## Вурдалак: слабый, но быстрый. Бегает на четвереньках и петляет (weave_angle в ghoul_stats.tres).
## Все движения лежат в модели ghoul.glb.

## Под какую скорость сделан галоп в модели, м/с.
const GALLOP_SPEED: float = 6.0
## На какой секунде анимации wake вурдалак открывает рот.
const SCREAM_AT: float = 1.45


func _create_animator(player: AnimationPlayer, skeleton: Skeleton3D) -> EnemyAnimator:
	var animator := EnemyAnimator.new(player, skeleton)
	animator.move_speed = GALLOP_SPEED
	animator.scream_at = SCREAM_AT
	return animator
