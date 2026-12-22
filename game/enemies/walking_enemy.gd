class_name WalkingEnemy
extends Enemy
## Враг с телом из костей: ходит, слышит, охотится, дёргается от попаданий и падает тряпичной куклой.
## Общий для зомби и вурдалака. Решает всё хост (EnemyHearing, EnemyHunter, EnemyMover),
## клиенты получают положение через NetworkSync, а health и state через StateSync.
## Анимацию и эффекты каждый проигрывает у себя сам.
##
## Чтобы враг спал, до add_child поставь ему state = Enemy.State.SLEEPING.
## В сцене потомка нужны: Model (glb со скелетом), Body (ZombieBody), Shape, HealthLabel,
## NetworkSync, StateSync.

const STAGGER_TIME: float = 0.45  # сколько враг запинается после попадания, с
const STAGGER_ANIM_SPEED: float = 0.1  # насколько замедляется анимация во время запинки
const KNOCK_SPEED: float = 1.3  # с какой скоростью враг отшатывается от пули, м/с
const KNOCK_MAX: float = 7.0  # быстрее не отлетит, сколько бы попаданий ни сложилось
const KNOCK_DECAY: float = 8.0  # как быстро он тормозит, 1/с
## Сильнее этого толчка (дробовик) труп отлетает по физике, а не по анимации.
const RAGDOLL_KNOCK: float = 4.0
## Сколько места нужно телу, чтобы упасть по анимации, м.
const DEATH_ROOM: float = 1.6
## Сколько ждать от хоста, как именно враг умер. Не дождались — тело просто оседает.
const DEATH_WAIT: float = 0.25
const SHOVE_FLINCH: float = 1.5
const FAST_RUN: float = 3.0  # м/с
const ALTAR_GROUP: StringName = &"altar"
const ALTAR_DISTANCE: float = 2.2
const SAW_REACTION_TIME: float = 0.25  # пила режет 10 раз в секунду, а дёргаемся реже

## Надпись с числом здоровья над головой. Для отладки.
static var show_health: bool = false

@export var sounds: EnemySounds

## Хост: ночь началась, порог дома и сон больше не действуют.
var is_night_hunter: bool = false

var _home: House
var _hearing: EnemyHearing
var _torch_sense: TorchSense
var _mover: EnemyMover
var _hunter: EnemyHunter
var _animator: EnemyAnimator
var _voice: EnemyVoice
var _stagger_left: float = 0.0
var _reel_left: float = 0.0  # пятится от толчка: не идёт и не бьёт
var _rise_left: float = 0.0  # ночью просыпается, с места не сходит
var _saw_reaction_left: float = 0.0
var _knock_velocity: Vector3 = Vector3.ZERO
var _last_state: State = State.HUNTING
var _state_before_death: State = State.HUNTING
var _was_asleep: bool = false  # хост: только что проснулся и, может быть, ещё сидит на шкафу
var _is_fallen: bool = false  # труп уже падает: анимацией или куклой

@onready var _shape: CollisionShape3D = $Shape
@onready var _label: Label3D = $HealthLabel
@onready var _body: ZombieBody = $Body


func _ready() -> void:
	var skeleton: Skeleton3D = $Model.find_child("Skeleton3D", true, false)
	_body.setup(skeleton, self)
	_animator = _create_animator($Model.find_child("AnimationPlayer", true, false), skeleton)
	_voice = EnemyVoice.new()
	_voice.sounds = sounds
	_voice.position.y = 1.2
	add_child(_voice)
	_torch_sense = TorchSense.new(self)
	if multiplayer.is_server():
		_hearing = EnemyHearing.new(self)
		_mover = _create_mover()
		_hunter = EnemyHunter.new(self, _mover)
	# Двигает врага только хост. У клиентов его двигает NetworkSync.
	set_physics_process(multiplayer.is_server())
	_last_state = state
	if is_alive():
		_animator.show_state(state, state)
		_voice.on_state(state, state)
	_update_visuals()


func _physics_process(delta: float) -> void:
	if not is_alive():
		return
	_saw_reaction_left -= delta
	_hearing.tick(delta)
	if _mover.is_leaping():
		_mover.leap(delta)
		return
	_apply_knock(delta)
	if _stagger_left > 0.0 or _reel_left > 0.0:
		return  # запинка от попадания: не идёт, только отшатывается
	_rise_left -= delta
	if state != State.HUNTING or _rise_left > 0.0:
		return
	if _was_asleep:
		_was_asleep = false
		if _mover.try_leap(_hunter.get_nearest_player()):
			_show_leap.rpc()
			return
	_hunter.tick(delta)


## Запинка и анимация идут у всех игроков: походка почти замирает и плавно разгоняется обратно.
func _process(delta: float) -> void:
	# У клиента сообщение о смерти может обогнать здоровье: тело уже падает, а числа ещё живые.
	if not is_alive() or _is_fallen:
		return
	_feel_torch(delta)
	_reel_left = maxf(_reel_left - delta, 0.0)
	_animator.is_snuffing = state == State.HUNTING and _is_at_altar()
	_animator.tick(delta, global_position)
	if _stagger_left > 0.0:
		_stagger_left = maxf(_stagger_left - delta, 0.0)
		var recovered: float = 1.0 - clampf(_stagger_left / (STAGGER_TIME * 0.5), 0.0, 1.0)
		_animator.set_speed(lerpf(STAGGER_ANIM_SPEED, 1.0, recovered))


## Свет факела: все видят, как спящий шевелится, а поднимает его хост.
func _feel_torch(delta: float) -> void:
	_torch_sense.tick(delta)
	if state == State.SLEEPING:
		if _animator.stir(_torch_sense.get_share()):
			_voice.play_stir()
	if _torch_sense.get_share() >= 1.0 and _hearing != null:
		_hearing.wake()


## Дом, где враг живёт. null, если он на улице.
func get_home() -> House:
	if _home == null and is_inside_tree():
		_home = House.find_at(get_tree(), global_position + Vector3.UP * 0.5)
	return _home


## Хост: рядом живая цель, засыпать рано.
func disturb() -> void:
	_hearing.disturb()


## Хост: показать всем удар. since — сколько секунд замах уже идёт, если враг сорвался в бег посреди него.
func show_attack(is_running: bool = false, since: float = 0.0) -> void:
	_show_attack.rpc(is_running, since)


## Карта, по которой враг ищет путь. У огромного голема своя, без узких проходов.
func get_navigation_map() -> RID:
	return get_world_3d().navigation_map


## Хост: замах закончился. target — на кого замахивались, он мог уже отойти.
func strike(target: Node3D) -> void:
	if EnemyHunter.is_active(target) and _hunter.can_reach(target) and _hunter.is_facing(target):
		_hunter.hit(target)


## Луч по стенам и полу. Игроки лежат на том же слое, что и стены, поэтому их пропускаем.
func cast_to_world(from: Vector3, to: Vector3) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(from, to, NoiseEvent.WALL_MASK)
	var excluded: Array[RID] = []
	for player: Node in get_tree().get_nodes_in_group(&"players"):
		if player is CollisionObject3D:
			excluded.append((player as CollisionObject3D).get_rid())
	query.exclude = excluded
	return get_world_3d().direct_space_state.intersect_ray(query)


func is_wall_between(from: Vector3, to: Vector3) -> bool:
	return not cast_to_world(from, to).is_empty()


## Толчок срывает замах и будит спящего. Прыжок со шкафа в воздухе не остановить.
func shove(direction: Vector3, speed: float, stun: float) -> void:
	if not multiplayer.is_server() or not is_alive() or _mover.is_leaping():
		return
	_hearing.wake()
	_hunter.interrupt()
	_show_shoved.rpc(global_basis.inverse() * direction, speed, stun)


## Старый вход для сцен съёмки и прежнего оружия. Новый код зовёт apply_damage.
func take_hit(amount: int, point: Vector3, direction: Vector3) -> void:
	var info := DamageInfo.create(amount, DamageInfo.Source.OTHER, point, direction)
	info.uses_multipliers = false
	apply_damage(info)


## Урон без точки попадания: тело не дёргается, а при смерти просто оседает.
func take_damage(amount: int) -> void:
	take_hit(amount, global_position, Vector3.ZERO)


## Потомок собирает свой набор движений.
func _create_animator(player: AnimationPlayer, skeleton: Skeleton3D) -> EnemyAnimator:
	return EnemyAnimator.new(player, skeleton)


func _create_mover() -> EnemyMover:
	return EnemyMover.new(self)


# --- Урон ---

func _on_damaged(info: DamageInfo, _damage: int) -> void:
	_hearing.disturb()
	_hearing.wake()
	_hunter.on_damaged(info)
	if info.source == DamageInfo.Source.CHAINSAW:
		if _saw_reaction_left > 0.0:
			return
		_saw_reaction_left = SAW_REACTION_TIME
	_send_hit(info, false)


func _on_killed(info: DamageInfo) -> void:
	_send_hit(info, true)


## Рывок или падение всем, включая хост. Точку и направление шлём в координатах врага:
## у клиентов он стоит немного в другом месте (интерполяция), а дёрнуться должен там же.
func _send_hit(info: DamageInfo, killed: bool) -> void:
	if info.direction == Vector3.ZERO:
		return
	var knock: float = _knock_of(info)
	var death: StringName = _choose_death(info.direction, knock) if killed else &""
	_show_hit.rpc(to_local(info.point), global_basis.inverse() * info.direction, killed, knock, death)


## Как упасть: выбирает хост, чтобы труп у всех лежал в одном месте. Пусто — тряпичной куклой.
## Готовые смерти сняты для идущего вперёд и для стоящего лицом к стрелку, остальное честнее покажет физика.
func _choose_death(direction: Vector3, knock: float) -> StringName:
	if _state_before_death != State.HUNTING or knock >= RAGDOLL_KNOCK or randf() >= stats.animated_death_share:
		return &""
	var forward: Vector3 = global_basis.z.normalized()
	var speed: float = _animator.get_speed()
	var fitting: Array[StringName] = []
	if speed >= stats.fall_forward_speed and _animator.has_own(&"death_a") and _has_room(forward):
		fitting.append(&"death_a")
	# Кто бежит во весь опор, на спину от пули не опрокинется.
	if speed < FAST_RUN and forward.dot(direction) < -0.5 and _animator.has_own(&"death_b") and _has_room(-forward):
		fitting.append(&"death_b")
	return &"" if fitting.is_empty() else fitting.pick_random()


## Ровный пол и нет стены: анимация про дом ничего не знает и уронила бы тело сквозь стену.
func _has_room(direction: Vector3) -> bool:
	var chest: Vector3 = global_position + Vector3.UP * 0.4
	var end: Vector3 = chest + direction * DEATH_ROOM
	if is_wall_between(chest, end):
		return false
	var floor_hit: Dictionary = cast_to_world(end, end + Vector3.DOWN * 0.8)
	return not floor_hit.is_empty() and absf((floor_hit["position"] as Vector3).y - global_position.y) < 0.1


## Силу толчка задаёт оружие. Сцены съёмки оружия не знают, там враг отшатывается как от обычной пули.
func _knock_of(info: DamageInfo) -> float:
	return KNOCK_SPEED if info.source == DamageInfo.Source.OTHER else info.knockback


## Выполняется у всех. Вызвать может только хост (authority врага).
@rpc("authority", "call_local", "reliable")
func _show_hit(local_point: Vector3, local_direction: Vector3, killed: bool, knock: float, death: StringName) -> void:
	var point: Vector3 = to_global(local_point)
	var direction: Vector3 = (global_basis * local_direction).normalized()
	var hitbox: Hitbox = _body.nearest_hitbox(point)
	var is_head: bool = hitbox != null and hitbox.group == Hitbox.Group.HEAD
	if killed:
		_fall(point, direction, knock, death)
		_play_death_wound(point, direction, hitbox, is_head)
	else:
		_play_wound(point, direction, hitbox, 1.4 if is_head else 1.0, knock)


## Как у каждого игрока выглядит смертельное попадание. Само падение тела — в _fall.
func _play_death_wound(point: Vector3, direction: Vector3, hitbox: Hitbox, is_head: bool) -> void:
	HitEffects.kill(self, point, direction, hitbox)
	HitEffects.pool_later(self, _body.chest_position)
	if is_head and HitEffects.gore_enabled:
		_body.burst_head()
		HitEffects.burst(self, hitbox.global_position, direction)


## Как у каждого игрока выглядит обычное попадание.
func _play_wound(point: Vector3, direction: Vector3, hitbox: Hitbox, strength: float, knock: float) -> void:
	HitEffects.hit(self, point, direction, hitbox, strength)
	_voice.play_pain()
	if HitEffects.flinch_enabled:
		_body.flinch(point, direction, strength)
		_stagger_left = STAGGER_TIME * strength
		_animator.set_speed(STAGGER_ANIM_SPEED)
		_knock_velocity += Vector3(direction.x, 0.0, direction.z) * knock * strength
		_knock_velocity = _knock_velocity.limit_length(KNOCK_MAX)


@rpc("authority", "call_local", "unreliable_ordered")
func _show_attack(is_running: bool, since: float) -> void:
	if not is_alive():
		return
	if is_running:
		_animator.play_lunge(since)
	else:
		_animator.play_attack()
	if since == 0.0:
		_voice.play_attack()
		_on_attack_shown()


@rpc("authority", "call_local", "reliable")
func _show_leap() -> void:
	if is_alive():
		_animator.play_leap(EnemyMover.LEAP_TIME)


@rpc("authority", "call_local", "reliable")
func _show_shoved(local_direction: Vector3, speed: float, stun: float) -> void:
	if not is_alive() or _is_fallen:
		return
	var direction: Vector3 = (global_basis * local_direction).normalized()
	_reel_left = stun
	_stagger_left = 0.0
	_knock_velocity = direction * speed
	_body.flinch(_body.chest_position(), direction, SHOVE_FLINCH)
	_animator.play_reel(stun)


## У всех: замах начался.
func _on_attack_shown() -> void:
	pass


func _apply_knock(delta: float) -> void:
	_knock_velocity *= exp(-KNOCK_DECAY * delta)
	if _knock_velocity.length() > 0.05:
		_mover.shift(_knock_velocity * delta, delta)


## Здоровье кончилось. Замираем в текущей позе и ждём от хоста, как падать.
func _die() -> void:
	_animator.stop()
	_body.set_hitboxes_enabled(false)
	await get_tree().create_timer(DEATH_WAIT, false, true).timeout
	if not _is_fallen:
		_fall(global_position + Vector3.UP, Vector3.ZERO, 0.0, &"")


## Падаем готовой анимацией, если её выбрал хост, иначе кости двигает физика.
func _fall(point: Vector3, direction: Vector3, knock: float, death: StringName) -> void:
	_body.set_hitboxes_enabled(false)
	if not death.is_empty() and not _is_fallen:
		_animator.play_death(death)
	else:
		_animator.stop()
		_body.start_ragdoll(point, direction, knock)
	_is_fallen = true


func _is_at_altar() -> bool:
	for node: Node in get_tree().get_nodes_in_group(ALTAR_GROUP):
		var offset: Vector3 = (node as Node3D).global_position - global_position
		if Vector2(offset.x, offset.z).length() <= ALTAR_DISTANCE:
			return true
	return false


# --- Состояние ---

## Повторный вызов только меняет точку маршрута.
func _on_night_started(altar_position: Vector3) -> void:
	_hunter.set_night_goal(altar_position)
	if not is_night_hunter:
		is_night_hunter = true
		_hunter.start()


func _set_state(value: State) -> void:
	super(value)
	if not is_node_ready() or value == _last_state:
		return
	var previous: State = _last_state
	_last_state = value
	if value == State.DEAD:
		_state_before_death = previous
		_voice.on_state(previous, value)
		return
	_animator.show_state(previous, value)
	if _reel_left > 0.0:
		_animator.play_reel(_reel_left)
	_voice.on_state(previous, value)
	_was_asleep = previous != State.HUNTING
	if value == State.HUNTING:
		_rise_left = _animator.get_busy_time()
		if _hunter != null:
			_hunter.start()


func _set_health(value: int) -> void:
	super(value)
	if is_node_ready():
		_update_visuals()


func _update_visuals() -> void:
	_label.text = "%d / %d" % [health, stats.max_health]
	_label.visible = show_health and health > 0
	# Во время физического шага форму менять нельзя, поэтому через set_deferred.
	_shape.set_deferred(&"disabled", health <= 0)
	# HP и сообщение о попадании идут по сети разными путями и могут прийти в любом порядке,
	# поэтому _die немного ждёт сообщения. Игрок, подключившийся позже, увидит осевшее тело.
	if health <= 0 and not _is_fallen:
		_die()
