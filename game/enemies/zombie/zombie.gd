class_name Zombie
extends WalkingEnemy
## Зомби: медленный, идёт прямо. Сон, погоня и урон — в WalkingEnemy.
## Режим съёмки: если задан move_distance, зомби ни на кого не нападает, а бродит туда-сюда
## вдоль своей оси X одной из старых походок. Так работают сцены *_showcase и zombie_hit_test.

## Варианты походки (имена анимаций в zombie.glb) и скорость шага для каждой, м/с.
const WALKS: Dictionary = {
	&"walk_orc": 0.7,
	&"walk_mummy": 0.55,
	&"walk_frankenstein": 0.55,
	&"walk_injured": 0.45,
}
## На какой секунде анимации wake зомби уже стоит. Дальше в ней безумный крик на месте, его не показываем:
## Ivan решил, что зомби растерянно приходит в себя, а кричать может только на бегу.
const RISEN_AT: float = 2.2
const KNOCK_RETURN: float = 0.2  # как быстро в режиме съёмки возвращается на свою линию, м/с

## Режим съёмки: насколько уходит в каждую сторону от точки появления, в метрах. 0 — обычный враг.
@export var move_distance: float = 0.0
## Номер походки из WALKS для режима съёмки. Выбирает хост, клиентам приходит через StateSync.
@export var walk_index: int = 0:
	set = _set_walk_index

## Своё здоровье вместо числа из stats. Нужно сценам съёмки.
var max_health: int:
	get: return stats.max_health
	set(value):
		stats = stats.duplicate()
		stats.max_health = value

var _start_position: Vector3
var _direction: float = 1.0  # 1 — идём в +X, -1 — в -X
## Сколько прошли от точки появления по X. Каждый кадр задаём position целиком из этого числа.
## В сцене у корня выключен sync_to_physics: с ним AnimatableBody3D при движении из кода
## откатывал position обратно и зомби шагал на месте.
var _offset: float = 0.0
var _knock: Vector3 = Vector3.ZERO  # насколько отшатнулся от своей линии
var _anim: AnimationPlayer


func _ready() -> void:
	_start_position = position
	_anim = $Model.find_child("AnimationPlayer", true, false)
	_prepare_animations()
	super()
	if multiplayer.is_server():
		walk_index = randi() % WALKS.size()
	_play_walk()


func _physics_process(delta: float) -> void:
	if not _is_patrolling():
		super(delta)
	elif is_alive():
		_patrol(delta)


func _create_animator(player: AnimationPlayer, skeleton: Skeleton3D) -> EnemyAnimator:
	var animator := EnemyAnimator.new(player, skeleton)
	animator.move_speed = ZombieMoves.HUNT_SPEED
	animator.scream_at = RISEN_AT
	animator.is_scream_in_place = false
	animator.use(&"attack", &"attack_hook")
	animator.add_built(&"zombie", ZombieMoves.build.bind(player, skeleton))
	return animator


## Сцены съёмки показывают падение от физики, поэтому готовые смерти там не нужны.
func _choose_death(direction: Vector3, knock: float) -> StringName:
	return &"" if _is_patrolling() else super(direction, knock)


func _is_patrolling() -> bool:
	return move_distance > 0.0


func _patrol(delta: float) -> void:
	_knock_velocity *= exp(-KNOCK_DECAY * delta)
	_knock += _knock_velocity * delta
	if _stagger_left > 0.0:
		position = _start_position + Vector3(_offset, 0.0, 0.0) + _knock
		return  # запинка от попадания: не идёт, только отшатывается
	_knock = _knock.move_toward(Vector3.ZERO, KNOCK_RETURN * delta)
	var speed: float = WALKS.values()[walk_index]
	_offset += _direction * speed * delta
	if _offset * _direction >= move_distance:
		_offset = move_distance * _direction
		_direction = -_direction  # дошли до края — идём обратно
	position = _start_position + Vector3(_offset, 0.0, 0.0) + _knock
	# Модель смотрит в +Z, поэтому для движения вдоль X поворачиваем на ±90°.
	rotation.y = rotate_toward(rotation.y, PI / 2.0 * _direction, 3.0 * delta)


func _set_walk_index(value: int) -> void:
	walk_index = clampi(value, 0, WALKS.size() - 1)
	if is_node_ready():
		_play_walk()


func _play_walk() -> void:
	if not _is_patrolling() or not is_alive():
		return
	_animator.is_manual = true
	_anim.play(WALKS.keys()[walk_index])
	# Чтобы толпа не шагала в ногу, начинаем с разного места анимации.
	_anim.seek(randf() * _anim.current_animation_length, true)


## Анимации из Meshy записаны «на месте», но некоторые медленно уплывают вбок.
## Убираем этот снос у кости Hips, чтобы зомби не дёргался в начале каждого цикла,
## и включаем зацикливание. Анимации общие для всех зомби, поэтому делаем это один раз.
func _prepare_animations() -> void:
	for anim_name: StringName in WALKS:
		var anim: Animation = _anim.get_animation(anim_name)
		anim.loop_mode = Animation.LOOP_LINEAR
		if anim.has_meta(&"drift_removed"):
			continue
		anim.set_meta(&"drift_removed", true)
		for track in anim.get_track_count():
			if anim.track_get_type(track) != Animation.TYPE_POSITION_3D:
				continue
			if not String(anim.track_get_path(track)).ends_with(":Hips"):
				continue
			var keys: int = anim.track_get_key_count(track)
			if keys < 2:
				continue
			var first: Vector3 = anim.track_get_key_value(track, 0)
			var last: Vector3 = anim.track_get_key_value(track, keys - 1)
			var drift := Vector3(last.x - first.x, 0.0, last.z - first.z)
			for k in keys:
				var t: float = anim.track_get_key_time(track, k) / anim.length
				anim.track_set_key_value(track, k, anim.track_get_key_value(track, k) - drift * t)
