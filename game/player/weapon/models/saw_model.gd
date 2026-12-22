extends MeleeModel
## Бензопила: дрожит, пока работает, и подаётся вперёд, когда режет.

const IDLE_SHAKE: float = 0.0016  # метры
const CUT_SHAKE: float = 0.006
const CUT_TILT: float = 1.6  # градусы
const PUSH: Vector3 = Vector3(-0.05, 0.03, -0.09)
const PUSH_SPEED: float = 12.0

var _is_running: bool = false
var _push: Vector3 = Vector3.ZERO

@onready var _rig: Node3D = $Rig
@onready var _rig_rest: Vector3 = _rig.position
@onready var _animation: AnimationPlayer = $Rig/Saw.find_child("AnimationPlayer", true, false)


func _ready() -> void:
	super()
	_animation.get_animation(&"chain_run").loop_mode = Animation.LOOP_LINEAR


func _process(delta: float) -> void:
	super(delta)
	_push = _push.lerp(PUSH if _is_running else Vector3.ZERO, 1.0 - exp(-PUSH_SPEED * delta))
	var shake: float = 0.0
	if _is_running:
		shake = CUT_SHAKE if is_cutting else IDLE_SHAKE
	_rig.position = _rig_rest + _push + Vector3(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)) * shake
	_rig.rotation_degrees.z = randf_range(-CUT_TILT, CUT_TILT) * shake / CUT_SHAKE


func set_running(is_on: bool) -> void:
	_is_running = is_on
	if is_on:
		_animation.play(&"chain_run")
	else:
		_animation.stop(true)
