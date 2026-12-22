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
const SAW_REACTION_TIME: float = 0.25  # пила режет 10 раз в секунду, а дёргаемся реже

## Надпись с числом здоровья над головой. Для отладки.
static var show_health: bool = false

@export var sounds: EnemySounds

## Хост: ночь началась, порог дома и сон больше не действуют.
var is_night_hunter: bool = false

var _home: House
var _hearing: EnemyHearing
var _mover: EnemyMover
var _hunter: EnemyHunter
var _animator: EnemyAnimator
var _voice: EnemyVoice
var _stagger_left: float = 0.0
var _rise_left: float = 0.0  # встаёт или кричит, с места не сходит
var _saw_reaction_left: float = 0.0
var _knock_velocity: Vector3 = Vector3.ZERO
var _last_state: State = State.HUNTING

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
	_apply_knock(delta)
	if _stagger_left > 0.0:
		return  # запинка от попадания: не идёт, только отшатывается
	_rise_left -= delta
	if state == State.HUNTING and _rise_left <= 0.0:
		_hunter.tick(delta)


## Запинка и анимация идут у всех игроков: походка почти замирает и плавно разгоняется обратно.
func _process(delta: float) -> void:
	if not is_alive():
		return
	_animator.tick(delta, global_position)
	if _stagger_left > 0.0:
		_stagger_left = maxf(_stagger_left - delta, 0.0)
		var recovered: float = 1.0 - clampf(_stagger_left / (STAGGER_TIME * 0.5), 0.0, 1.0)
		_animator.set_speed(lerpf(STAGGER_ANIM_SPEED, 1.0, recovered))


## Дом, где враг живёт. null, если он на улице.
func get_home() -> House:
	if _home == null and is_inside_tree():
		_home = House.find_at(get_tree(), global_position + Vector3.UP * 0.5)
	return _home


## Хост: рядом живая цель, засыпать рано.
func disturb() -> void:
	_hearing.disturb()


## Хост: показать всем удар.
func show_attack() -> void:
	_show_attack.rpc()


## Карта, по которой враг ищет путь. У огромного голема своя, без узких проходов.
func get_navigation_map() -> RID:
	return get_world_3d().navigation_map


## Хост: замах закончился. target — на кого замахивались, он мог уже отойти.
func strike(target: Node3D) -> void:
	if EnemyHunter.is_active(target) and _hunter.can_reach(target):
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
	_show_hit.rpc(to_local(info.point), global_basis.inverse() * info.direction, killed, _knock_of(info))


## Силу толчка задаёт оружие. Если не задало, враг отшатывается как от обычной пули.
func _knock_of(info: DamageInfo) -> float:
	var knockback: Variant = info.get(&"knockback")
	if knockback == null or info.source == DamageInfo.Source.OTHER:
		return KNOCK_SPEED
	return knockback


## Выполняется у всех. Вызвать может только хост (authority врага).
@rpc("authority", "call_local", "reliable")
func _show_hit(local_point: Vector3, local_direction: Vector3, killed: bool, knock: float) -> void:
	var point: Vector3 = to_global(local_point)
	var direction: Vector3 = (global_basis * local_direction).normalized()
	var hitbox: Hitbox = _body.nearest_hitbox(point)
	var is_head: bool = hitbox != null and hitbox.group == Hitbox.Group.HEAD
	if killed:
		_die(point, direction)
		_play_death_wound(point, direction, hitbox, is_head)
	else:
		_play_wound(point, direction, hitbox, 1.4 if is_head else 1.0, knock)


## Как у каждого игрока выглядит смертельное попадание. Само падение тела — в _die.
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
func _show_attack() -> void:
	if is_alive():
		_animator.play_attack()
		_voice.play_attack()
		_on_attack_shown()


## У всех: замах начался.
func _on_attack_shown() -> void:
	pass


func _apply_knock(delta: float) -> void:
	_knock_velocity *= exp(-KNOCK_DECAY * delta)
	if _knock_velocity.length() > 0.05:
		_mover.shift(_knock_velocity * delta, delta)


func _die(point: Vector3, direction: Vector3) -> void:
	_animator.stop()  # замираем в текущей позе, дальше кости двигает физика
	_body.start_ragdoll(point, direction)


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
		_voice.on_state(previous, value)
		return
	_animator.show_state(previous, value)
	_voice.on_state(previous, value)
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
	# HP и сообщение о попадании идут по сети разными путями и могут прийти в любом порядке.
	# Если HP уже 0, а толчка ещё не было, тело просто оседает; толчок добавится, когда придёт.
	# Так же видит труп и игрок, подключившийся позже.
	if health <= 0:
		_die(global_position + Vector3.UP, Vector3.ZERO)
