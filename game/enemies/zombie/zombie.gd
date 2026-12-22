class_name Zombie
extends AnimatableBody3D
## Зомби: ходит туда-сюда между двумя точками и получает урон.
## Живёт на хосте: только хост двигает его и меняет HP.
## Клиенты получают положение и поворот через NetworkSync (с интерполяцией),
## а HP и вариант походки через StateSync. Анимацию каждый проигрывает у себя сам.
## От попаданий дёргается, после смерти падает тряпичной куклой (ragdoll) и остаётся трупом.
## Нового зомби создаёт город по сигналу died.

## Хост: зомби умер. Город по этому сигналу создаёт нового.
signal died

## Варианты походки (имена анимаций в zombie.glb) и скорость шага для каждой, м/с.
const WALKS: Dictionary = {
	&"walk_orc": 0.7,
	&"walk_mummy": 0.55,
	&"walk_frankenstein": 0.55,
	&"walk_injured": 0.45,
}
const STAGGER_TIME: float = 0.45  # сколько зомби запинается после попадания, с
const STAGGER_ANIM_SPEED: float = 0.1  # насколько замедляется походка во время запинки
const KNOCK_SPEED: float = 1.3  # с какой скоростью зомби отшатывается от пули, м/с
const KNOCK_DECAY: float = 8.0  # как быстро он тормозит, 1/с
const KNOCK_RETURN: float = 0.2  # как быстро возвращается на свою линию, м/с

@export var max_health: int = 100
## Насколько зомби уходит в каждую сторону от точки появления, по оси X, в метрах.
@export var move_distance: float = 4.0
## Как быстро разворачивается в конце пути, радиан в секунду.
@export var turn_speed: float = 3.0

## Меняет только хост, клиентам приходит через StateSync.
@export var health: int = 100:
	set = _set_health
## Номер походки из WALKS. Выбирает хост при появлении, клиентам приходит через StateSync.
@export var walk_index: int = 0:
	set = _set_walk_index

var _start_position: Vector3
var _direction: float = 1.0  # 1 — идём в +X, -1 — в -X
## Сколько прошли от точки появления по X. Каждый кадр задаём position целиком из этого числа.
## В сцене у корня выключен sync_to_physics: с ним AnimatableBody3D при движении из кода
## откатывал position обратно и зомби шагал на месте.
var _offset: float = 0.0
var _stagger_left: float = 0.0
## Насколько зомби отшатнулся от своей линии и с какой скоростью. Считает только хост.
var _knock: Vector3 = Vector3.ZERO
var _knock_velocity: Vector3 = Vector3.ZERO

@onready var _shape: CollisionShape3D = $Shape
@onready var _label: Label3D = $HealthLabel
@onready var _body: ZombieBody = $Body
@onready var _anim: AnimationPlayer = $Model.find_child("AnimationPlayer", true, false)
@onready var _skeleton: Skeleton3D = $Model.find_child("Skeleton3D", true, false)


func _ready() -> void:
	_start_position = position
	_body.setup(_skeleton, self)
	_prepare_animations()
	# Анимация обновляет кости в physics-кадре, как и физика. Иначе хитбоксы на костях
	# отстают от модели на кадр и пуля «проходит» сквозь руку.
	_anim.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_PHYSICS
	if multiplayer.is_server():
		walk_index = randi() % WALKS.size()
	# Двигает зомби только хост. У клиентов его двигает NetworkSync.
	set_physics_process(multiplayer.is_server())
	if health > 0:
		_play_walk()
	_update_visuals()


func _physics_process(delta: float) -> void:
	if health <= 0:
		return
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
	var target_yaw: float = PI / 2.0 * _direction
	rotation.y = rotate_toward(rotation.y, target_yaw, turn_speed * delta)


## Запинка идёт у всех игроков: походка почти замирает и плавно разгоняется обратно.
func _process(delta: float) -> void:
	if _stagger_left <= 0.0 or health <= 0:
		return
	_stagger_left = maxf(_stagger_left - delta, 0.0)
	var recovered: float = 1.0 - clampf(_stagger_left / (STAGGER_TIME * 0.5), 0.0, 1.0)
	_anim.speed_scale = lerpf(STAGGER_ANIM_SPEED, 1.0, recovered)


## Попадание пулей: урон, точка и направление выстрела (глобальные). Только на хосте.
func take_hit(amount: int, point: Vector3, direction: Vector3) -> void:
	if not multiplayer.is_server() or health <= 0:
		return
	take_damage(amount)
	# Рывок или падение всем, включая хост. Точку и направление шлём в координатах зомби:
	# у клиентов он стоит немного в другом месте (интерполяция), а дёрнуться должен там же.
	_show_hit.rpc(to_local(point), global_basis.inverse() * direction, health <= 0)


## Урон без точки попадания (взрыв, ловушка...). Только на хосте.
func take_damage(amount: int) -> void:
	if not multiplayer.is_server() or health <= 0:
		return
	health = maxi(health - amount, 0)
	if health == 0:
		died.emit()


func is_alive() -> bool:
	return health > 0


## Выполняется у всех. Вызвать может только хост (authority зомби).
@rpc("authority", "call_local", "reliable")
func _show_hit(local_point: Vector3, local_direction: Vector3, killed: bool) -> void:
	var point: Vector3 = to_global(local_point)
	var direction: Vector3 = (global_basis * local_direction).normalized()
	var hitbox: Hitbox = _body.nearest_hitbox(point)
	var is_head: bool = hitbox != null and hitbox.group == Hitbox.Group.HEAD
	if killed:
		_die(point, direction)
		HitEffects.kill(self, point, direction, hitbox)
		HitEffects.pool_later(self, _body.chest_position)
		if is_head and HitEffects.gore_enabled:
			_body.burst_head()
			HitEffects.burst(self, hitbox.global_position, direction)
		return
	var strength: float = 1.4 if is_head else 1.0
	HitEffects.hit(self, point, direction, hitbox, strength)
	if HitEffects.flinch_enabled:
		_body.flinch(point, direction, strength)
		_stagger_left = STAGGER_TIME * strength
		_anim.speed_scale = STAGGER_ANIM_SPEED
		_knock_velocity += Vector3(direction.x, 0.0, direction.z) * KNOCK_SPEED * strength


func _set_health(value: int) -> void:
	health = value
	if is_node_ready():
		_update_visuals()


func _set_walk_index(value: int) -> void:
	walk_index = clampi(value, 0, WALKS.size() - 1)
	if is_node_ready() and health > 0:
		_play_walk()


func _play_walk() -> void:
	_anim.play(WALKS.keys()[walk_index])
	# Чтобы толпа не шагала в ногу, начинаем с разного места анимации.
	_anim.seek(randf() * _anim.current_animation_length, true)


func _update_visuals() -> void:
	_label.text = "%d / %d" % [health, max_health]
	_label.visible = health > 0
	# Во время физического шага форму менять нельзя, поэтому через set_deferred.
	_shape.set_deferred(&"disabled", health <= 0)
	# HP и сообщение о попадании идут по сети разными путями и могут прийти в любом порядке.
	# Если HP уже 0, а толчка ещё не было, тело просто оседает; толчок добавится, когда придёт.
	# Так же видит труп и игрок, подключившийся позже.
	if health <= 0:
		_die(global_position + Vector3.UP, Vector3.ZERO)


func _die(point: Vector3, direction: Vector3) -> void:
	_anim.pause()  # замираем в текущей позе, дальше кости двигает физика
	_body.start_ragdoll(point, direction)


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
