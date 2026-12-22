class_name SleepBreath
extends RefCounted
## Насколько слышно спящего тому, кто сейчас слушает. В одной комнате тихо, но слышно,
## через стену — только вплотную и пока сам не шумишь шагами. Считается у каждого игрока.

const RULES: EnemyRules = preload("res://game/enemies/enemy_rules.tres")
const WALL_MASK: int = 1
const CHECK_TIME: float = 0.2
const SILENCE_DB: float = -80.0
## Как быстро громкость догоняет нужную, дБ в секунду: иначе угол стены щёлкает.
const FADE_SPEED: float = 60.0
## Стена съедает верхние частоты.
const CLEAR_CUTOFF: float = 5000.0
const WALL_CUTOFF: float = 900.0
## Рывок камеры больше этого — не шаг, а подмена камеры или появление.
const JUMP_DISTANCE: float = 3.0

var _voice: AudioStreamPlayer3D
var _left: float = 0.0
var _goal: float = SILENCE_DB
var _ear := Vector3.INF


func _init(voice: AudioStreamPlayer3D) -> void:
	_voice = voice


func start() -> void:
	_voice.unit_size = RULES.breath_unit_size
	_voice.max_distance = RULES.breath_room_distance
	_voice.volume_db = SILENCE_DB
	_left = 0.0


func tick(delta: float) -> void:
	_left -= delta
	if _left <= 0.0:
		_listen(CHECK_TIME - _left)
		_left = CHECK_TIME
	_voice.volume_db = move_toward(_voice.volume_db, _goal, FADE_SPEED * delta)


static func get_volume(distance: float, is_blocked: bool, listener_speed: float) -> float:
	var is_noisy: bool = listener_speed > RULES.breath_quiet_speed
	if is_blocked:
		return SILENCE_DB if is_noisy or distance > RULES.breath_wall_distance else RULES.breath_wall_db
	if distance > RULES.breath_room_distance:
		return SILENCE_DB
	return RULES.breath_steps_db if is_noisy else 0.0


func _listen(passed: float) -> void:
	var camera: Camera3D = _voice.get_viewport().get_camera_3d()
	if camera == null:
		_goal = SILENCE_DB
		return
	var ear: Vector3 = camera.global_position
	var moved: float = ear.distance_to(_ear) if _ear.is_finite() else 0.0
	_ear = ear
	var speed: float = moved / passed if moved < JUMP_DISTANCE else 0.0
	var distance: float = ear.distance_to(_voice.global_position)
	var is_blocked: bool = distance <= RULES.breath_room_distance and _is_blocked(ear)
	_voice.attenuation_filter_cutoff_hz = WALL_CUTOFF if is_blocked else CLEAR_CUTOFF
	_goal = get_volume(distance, is_blocked, speed)


func _is_blocked(ear: Vector3) -> bool:
	var query := PhysicsRayQueryParameters3D.create(ear, _voice.global_position, WALL_MASK)
	query.exclude = Player.get_all_rids(_voice.get_tree())
	return not _voice.get_world_3d().direct_space_state.intersect_ray(query).is_empty()
