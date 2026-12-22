class_name RecoilSpring
extends RefCounted
## Затухающая пружина для отдачи: толкнули через kick(), дальше она сама возвращается к нулю
## и немного проскакивает его. Из-за этого проскока отдача выглядит «живой».

const MAX_STEP: float = 1.0 / 120.0

var value: Vector3 = Vector3.ZERO
var velocity: Vector3 = Vector3.ZERO
var stiffness: float
var damping: float


func _init(p_stiffness: float, p_damping: float) -> void:
	stiffness = p_stiffness
	damping = p_damping


func kick(impulse: Vector3) -> void:
	velocity += impulse


func reset() -> void:
	value = Vector3.ZERO
	velocity = Vector3.ZERO


## Длинный кадр режем на короткие шаги, иначе на низком FPS пружина «взрывается».
func step(delta: float) -> void:
	while delta > 0.0:
		var dt: float = minf(delta, MAX_STEP)
		velocity += (-stiffness * value - damping * velocity) * dt
		value += velocity * dt
		delta -= dt
