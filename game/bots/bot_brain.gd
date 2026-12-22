class_name BotBrain
extends Node
## Мозг бота. Лежит ребёнком у обычного Player и живёт только на хосте.
## Несколько раз в секунду выбирает одно дело, а каждый кадр выполняет его через ноги и руки.
## Порядок дел: враг вплотную, раненый, враг вдали, бинт, вещи, свеча, своё место.

enum Job { POST, FIGHT, REVIVE, BANDAGE, TAKE, CANDLE }

const STATS: BotStats = preload("res://game/bots/bot_stats.tres")
const GROUP: StringName = &"bot_brains"
const THINK_TIME: float = 0.15
## С этого расстояния руки достают до лежачего, предмета и свечи.
const REACH: float = 1.3
## Начатое дело бросаем, только если враг уже бьёт.
const INTERRUPT_DISTANCE: float = 2.0
## Кто гасит свечи, важнее того, кто просто бежит рядом. На столько метров он «ближе».
const ALTAR_PRIORITY: float = 6.0
## Каждый следующий бот держится чуть дальше от ведущего, чтобы не толпиться в дверях.
const FILE_GAP: float = 0.9
## Ведущий рядом, но за стеной или закрытой дверью: идём, пока не окажемся с ним в одной комнате.
const WALLED_STOP: float = 0.8
## Углы мест у алтаря, считая от его лицевой стороны.
const GUARD_ANGLES: Array[float] = [-65.0, 65.0, 0.0]
## Напарник мог сдвинуть бота, которому сказали стоять. На столько метров не возвращаемся.
const STAY_RADIUS: float = 0.6
## Достаточно, чтобы вещь в открытом сундуке не заслоняла его стенка.
const ITEM_VISIBLE_HEIGHT: float = 0.35
## Насколько дальше удара голема отходим.
const DODGE_MARGIN: float = 0.5
## Ближе к месту удара во время замаха не подходим: бежать и отскакивать уже поздно.
const WAIT_MARGIN: float = 1.2
## Лежачего ближе этого к голему не поднимаем.
const GOLEM_REACH: float = 4.0
## Погасив факел, зажигаем его снова на столько метров дальше от спящего, чтобы не мигать.
const TORCH_GAP: float = 0.8
## Не взял вещь за столько секунд — значит, не дотянуться. Иначе бот остался бы у неё до ночи один.
const TAKE_LIMIT: float = 8.0

var job: Job = Job.POST
## Чем занят: лежачий, предмет или свеча. Другие боты за это не возьмутся.
var claimed: Node3D
var threat: Enemy

var _director: BotDirector
var _senses: BotSenses
var _mover: BotMover
var _hands: BotHands
var _think_left: float = randf() * THINK_TIME
var _threat_time: float = 0.0
## Сколько секунд видим замах, под которым стоим.
var _danger_time: float = 0.0
## Сколько секунд занят одной и той же вещью и какие вещи уже не дались, по id.
var _claim_time: float = 0.0
var _given_up: Dictionary[int, bool] = {}
var _leader: Player
var _is_moving_to_post: bool = false
## Где стоять. Меняется в _update_post.
var _post: Vector3
var _post_stop: float = 0.3

@onready var _player: Player = get_parent() as Player


func setup(director: BotDirector) -> void:
	_director = director
	name = "BotBrain"


func _ready() -> void:
	add_to_group(GROUP)
	_senses = BotSenses.new(_player)
	_mover = BotMover.new(_player)
	_hands = BotHands.new(_player, _senses, STATS)
	_post = _player.global_position


func _physics_process(delta: float) -> void:
	if not _player.vitals.is_active():
		_mover.is_sneaking = false
		_mover.stop()
		_hands.release()
		_drop_job()
		threat = null
		return
	if not is_instance_valid(threat) or not threat.is_alive():
		threat = null
	_think_left -= delta
	if _think_left <= 0.0:
		_think_left = THINK_TIME
		_think()
	_threat_time += delta
	_claim_time += delta
	_act(delta)
	_hands.tick(delta)


func get_leader() -> Player:
	return _leader


## Бот занимает это место по порядку: 0, 1 или 2.
func get_order_index() -> int:
	var names: Array[int] = []
	for node: Node in get_tree().get_nodes_in_group(GROUP):
		names.append(node.get_parent().name.to_int())
	names.sort()
	return maxi(names.find(_player.name.to_int()), 0)


# ---------- Решаем ----------

func _think() -> void:
	_choose_leader()
	_update_post()
	_choose_threat()
	_update_pace()
	_update_torch()
	_choose_job()


## Ведёт тот, кто позвал кнопкой, иначе ближайший живой человек. За другим ботом бот не ходит.
func _choose_leader() -> void:
	if is_instance_valid(_director.caller) and not _director.caller.vitals.is_dead:
		_leader = _director.caller
		return
	if not is_instance_valid(_leader) or _leader.vitals.is_dead or _leader.name.to_int() < 0:
		_leader = null
	for node: Node in get_tree().get_nodes_in_group(Player.GROUP):
		var human: Player = node as Player
		if human == null or human.name.to_int() < 0 or human.vitals.is_dead:
			continue
		if _leader == null or _distance(human) < _distance(_leader) - STATS.leader_margin:
			_leader = human


func _update_post() -> void:
	var stay: Variant = _director.get_stay_point(_player)
	var altar: Altar = _get_altar()
	_post_stop = 0.3
	if stay != null:
		_post = stay
		_post_stop = STAY_RADIUS
	elif altar != null and (RunState.is_night() or _leader == null):
		# Днём без живых людей боты тоже ждут ночи у алтаря: одни они в городе ничего не решат.
		var angle: float = deg_to_rad(GUARD_ANGLES[get_order_index() % GUARD_ANGLES.size()])
		var side: Vector3 = altar.global_basis.z.rotated(Vector3.UP, angle)
		_post = _mover.snap_to_mesh(altar.global_position + side * STATS.guard_radius)
	elif _leader != null:
		_post = _leader.global_position
		if _senses.can_see(_leader.get_eyes().origin):
			_post_stop = STATS.follow_stop + FILE_GAP * get_order_index()
		else:
			_post_stop = WALLED_STOP
	else:
		_post = _player.global_position


func _choose_threat() -> void:
	var altar: Altar = _get_altar()
	var best: Enemy = null
	var best_score: float = INF
	for enemy: Enemy in _senses.get_visible_threats(STATS.sight_range):
		if not _hands.can_hurt(enemy):
			continue
		var score: float = _distance(enemy)
		if altar != null and RunState.is_night() \
				and altar.global_position.distance_to(enemy.global_position) <= altar.stats.altar_radius + 1.0:
			score -= ALTAR_PRIORITY
		if enemy == threat:
			score -= 1.0  # не мечемся между двумя одинаково близкими
		if score < best_score:
			best = enemy
			best_score = score
	if best != threat:
		_threat_time = 0.0
	threat = best


func _update_pace() -> void:
	var here: Vector3 = _player.global_position
	var ahead: Vector3 = _mover.get_point_ahead()
	var margin: float = STATS.noise_margin
	_mover.is_sneaking = _is_leader_sneaking() \
		or _senses.would_wake(NoiseEvent.Kind.STEP, here, margin) \
		or _senses.would_wake(NoiseEvent.Kind.STEP, ahead, margin)
	_mover.can_sprint = not _senses.would_wake(NoiseEvent.Kind.RUN, here, margin) \
		and not _senses.would_wake(NoiseEvent.Kind.RUN, ahead, margin)


## Факел жжёт вместе с ведущим, но рядом со спящими гасит: будить дом решает человек.
func _update_torch() -> void:
	var margin: float = STATS.torch_margin + (0.0 if _player.is_torch_lit else TORCH_GAP)
	_player.is_torch_lit = _leader != null and _leader.is_torch_lit \
		and not _senses.would_light_up(EnemyHearing.RULES.torch_distance + margin)


func _is_leader_sneaking() -> bool:
	return _leader != null and _leader.is_crouching and not RunState.is_night() \
		and _director.get_stay_point(_player) == null


func _choose_job() -> void:
	var threat_distance: float = INF if threat == null else _distance(threat)
	# Проверяем и посреди удержания: отказ хоста бот не замечает и тут же жмёт кнопку снова.
	if job == Job.TAKE and _claim_time > TAKE_LIMIT and is_instance_valid(claimed) and claimed is WorldItem:
		_given_up[claimed.get_instance_id()] = true
		_drop_job()
	if _is_busy() and threat_distance > INTERRUPT_DISTANCE:
		return
	if threat_distance <= STATS.danger_distance:
		_take_job(Job.FIGHT)
		return
	var downed: Player = _find_downed()
	if downed != null:
		_take_job(Job.REVIVE, downed.get_node(^"ReviveArea"))
		return
	if threat != null and (_hands.can_shoot(threat) or _is_worth_chasing(threat)):
		_take_job(Job.FIGHT)
		return
	if threat_distance > STATS.calm_distance:
		if _player.vitals.health <= STATS.bandage_health and _player.bandager.can_bandage():
			_take_job(Job.BANDAGE)
			return
		var item: WorldItem = _find_item()
		if item != null:
			_take_job(Job.TAKE, item)
			return
		var candle: Candle = _find_candle()
		if candle != null:
			_take_job(Job.CANDLE, candle)
			return
	_take_job(Job.POST)


## Держит кнопку на нужной цели или перевязывается.
func _is_busy() -> bool:
	if job == Job.BANDAGE:
		return _player.bandager.is_bandaging
	return job in [Job.REVIVE, Job.TAKE, Job.CANDLE] and _player.interactor.is_holding \
		and is_instance_valid(claimed) and _player.interactor.target == claimed


func _take_job(new_job: Job, target: Node3D = null) -> void:
	var old: Node3D = claimed if is_instance_valid(claimed) else null
	if new_job != job or target != old:
		_drop_job()
		_claim_time = 0.0
	job = new_job
	claimed = target


func _drop_job() -> void:
	_player.interactor.stop_hold(false)
	_player.bandager.stop()
	job = Job.POST
	claimed = null


func _find_downed() -> Player:
	var best: Player = null
	for node: Node in get_tree().get_nodes_in_group(Player.GROUP):
		var other: Player = node as Player
		if other == null or other == _player or not other.vitals.is_downed:
			continue
		if other.vitals.reviver_id != 0 and other.vitals.reviver_id != _player.name.to_int():
			continue
		if _is_golem_over(other) or _is_claimed_inside(other) or not _can_go_to(other, STATS.revive_range):
			continue
		if best == null or _distance(other) < _distance(best):
			best = other
	return best


## Поднимать под ногами голема — лечь рядом. Сначала его убивают или уводят.
func _is_golem_over(downed: Player) -> bool:
	return get_tree().get_nodes_in_group(Enemy.GROUP).any(func(node: Node) -> bool:
		return node is Golem and (node as Golem).is_alive() \
			and (node as Golem).global_position.distance_to(downed.global_position) < GOLEM_REACH)


## Спецификация: бот берёт оружие, если его нет, и патроны к нему. Остальное — только подарки игроков.
func _find_item() -> WorldItem:
	var best: WorldItem = null
	for node: Node in get_tree().get_nodes_in_group(WorldItem.GROUP):
		var item: WorldItem = node as WorldItem
		if item == null or item.stack == null or item.is_queued_for_deletion() or _is_claimed(item) \
				or _given_up.has(item.get_instance_id()):
			continue
		var is_gift: bool = _director.is_gift_for(item, _player)
		if not (_hands.can_accept(item.stack) if is_gift else _hands.needs(item.stack)):
			continue
		if _distance(item) > STATS.pickup_range or absf(item.global_position.y - _player.global_position.y) > 1.5:
			continue
		if not is_gift and not _is_allowed_house(item.global_position):
			continue
		if not _senses.can_see(item.global_position + Vector3.UP * ITEM_VISIBLE_HEIGHT) \
				or _senses.would_wake(NoiseEvent.Kind.INTERACT_SLOW, item.global_position):
			continue
		if best == null or _distance(item) < _distance(best):
			best = item
	return best


## Ради находки бот не заходит в дом, где нет ни его самого, ни ведущего.
func _is_allowed_house(point: Vector3) -> bool:
	var up: Vector3 = Vector3.UP * 0.5
	var house: House = House.find_at(get_tree(), point + up)
	return house == null or house == House.find_at(get_tree(), _player.global_position + up) \
		or (_leader != null and house == House.find_at(get_tree(), _leader.global_position + up))


func _find_candle() -> Candle:
	var altar: Altar = _get_altar()
	if altar == null or not RunState.is_night() or altar.is_threatened() \
			or not _can_go_to(altar, STATS.chase_distance):
		return null
	for node: Node in altar.get_node(^"Candles").get_children():
		var candle: Candle = node as Candle
		if candle != null and not candle.get_prompt(_player).is_empty() and not _is_claimed(candle):
			return candle
	return null


## Боту сказали стоять — далеко не уходит. Во Тьму за территорию церкви не ходит ни за кем.
func _can_go_to(target: Node3D, max_distance: float) -> bool:
	if _director.get_stay_point(_player) != null \
			and _post.distance_to(target.global_position) > STATS.stay_leash:
		return false
	if RunState.is_darkness_active() and target is Player and not NightPlayers.is_on_grounds(target):
		return false
	return _distance(target) <= max_distance


func _is_claimed(target: Node3D) -> bool:
	return _get_other_claims().has(target)


func _is_claimed_inside(player: Player) -> bool:
	return _get_other_claims().any(func(target: Node3D) -> bool: return player.is_ancestor_of(target))


func _get_other_claims() -> Array[Node3D]:
	var claims: Array[Node3D] = []
	for node: Node in get_tree().get_nodes_in_group(GROUP):
		var brain: BotBrain = node as BotBrain
		if brain != self and is_instance_valid(brain.claimed):
			claims.append(brain.claimed)
	return claims


## Врукопашную бот идёт, только если враг недалеко от места, где боту положено быть.
## На голема выходят все: в одиночку его рубят полминуты, и каждый удар роняет.
func _is_worth_chasing(enemy: Enemy) -> bool:
	var reach: float = STATS.golem_chase_distance if enemy is Golem else STATS.chase_distance
	return _post.distance_to(enemy.global_position) <= reach \
		and _is_allowed_house(enemy.global_position)


# ---------- Выполняем ----------

func _act(delta: float) -> void:
	if _dodge(delta):
		return
	match job:
		Job.FIGHT:
			_fight(delta)
			return
		Job.BANDAGE:
			_mover.stop()
			_player.bandager.start()
		Job.REVIVE, Job.TAKE:
			if is_instance_valid(claimed):
				_use(claimed, claimed.global_position, delta)
		Job.CANDLE:
			# Свеча стоит на камне, поэтому встаём перед алтарём напротив неё.
			if is_instance_valid(claimed):
				var altar: Altar = _get_altar()
				var place: Vector3 = claimed.global_position + altar.global_basis.z * REACH
				place.y = altar.global_position.y
				_use(claimed, _mover.snap_to_mesh(place), delta)
		_:
			_hold_post(delta)
	_hands.release()
	_hands.prepare()


## Удар голема роняет с полного здоровья, зато замах длится секунду: бросаем всё и отходим.
func _dodge(delta: float) -> bool:
	for node: Node in get_tree().get_nodes_in_group(Enemy.GROUP):
		var golem: Golem = node as Golem
		if golem == null or not golem.threatens(_player.global_position, DODGE_MARGIN):
			continue
		_danger_time += delta
		if _danger_time < STATS.reaction_time:
			return false
		_drop_job()
		_hands.release()
		_look_at(BotSenses.get_aim_point(golem), delta)
		# От самого голема, а не от места удара: иначе бот бежал бы прямо в него.
		_mover.step(BotMover.flat(_player.global_position - golem.global_position))
		return true
	_danger_time = 0.0
	return false


func _use(target: Node3D, place: Vector3, delta: float) -> void:
	_look_at(target.global_position, delta)
	var stop_distance: float = 0.4 if job == Job.CANDLE else REACH
	if _player.interactor.is_holding and _player.interactor.target == target:
		_mover.stop()
	elif _mover.go_to(place, stop_distance, delta, job == Job.REVIVE):
		_player.interactor.start_hold(target as Interactable)


func _hold_post(delta: float) -> void:
	var left: float = BotMover.flat(_post - _player.global_position).length()
	if _is_following_leader():
		# Ведущий движется каждый кадр, а не только когда мы думаем.
		_post = _leader.global_position
		left = BotMover.flat(_post - _player.global_position).length()
		if _yield_way():
			return
	# Трогаемся с запасом, чтобы не дёргаться на границе.
	var gap: float = STATS.follow_start - STATS.follow_stop
	if absf(_post.y - _player.global_position.y) > 1.5 or left > _post_stop + gap:
		_is_moving_to_post = true
	if not _is_moving_to_post:
		_mover.stop()
		_look_around(delta)
		return
	var is_hurrying: bool = left > STATS.sprint_distance or RunState.is_night()
	_is_moving_to_post = not _mover.go_to(_post, _post_stop, delta, is_hurrying)
	_look_along(_mover.get_direction(), delta)


func _is_following_leader() -> bool:
	return _leader != null and _director.get_stay_point(_player) == null \
		and not (RunState.is_night() and _get_altar() != null)


## Человек идёт прямо на бота, например выходит из дома: отступаем, а не держим дверь.
func _yield_way() -> bool:
	var away: Vector3 = BotMover.flat(_player.global_position - _leader.global_position)
	if away.length() >= STATS.yield_distance or away.is_zero_approx():
		return false
	_mover.step(away)
	return true


func _fight(delta: float) -> void:
	if threat == null:
		_mover.stop()
		_hands.release()
		return
	var offset: Vector3 = BotMover.flat(threat.global_position - _player.global_position)
	_hands.choose_weapon(threat, offset.length())
	_look_at(_hands.get_aim(threat, delta), delta)
	if _hands.try_salt(threat):
		return
	if _threat_time >= STATS.reaction_time:
		_hands.attack(threat)
	else:
		_hands.release()
	if _hands.is_shooting_mode():
		if offset.length() < INTERRUPT_DISTANCE:
			_mover.step(-offset)  # отступаем лицом к врагу
		else:
			_hold_ground(delta)
	elif _is_worth_chasing(threat) or offset.length() <= STATS.danger_distance:
		var golem: Golem = threat as Golem
		if golem != null and golem.threatens(_player.global_position, WAIT_MARGIN):
			_mover.stop()  # подойдём, когда кулаки опустятся
			return
		var stop: float = BotHands.GOLEM_STOP if golem != null else BotHands.MELEE_STOP
		_mover.go_to(threat.global_position, stop, delta)
	else:
		_hold_ground(delta)


## Стрелять можно и на ходу, поэтому от ведущего не отстаём. Лицо остаётся к врагу.
func _hold_ground(delta: float) -> void:
	var left: float = BotMover.flat(_post - _player.global_position).length()
	if left > _post_stop + STATS.follow_start - STATS.follow_stop:
		_mover.go_to(_post, _post_stop, delta)
	else:
		_mover.stop()


# ---------- Взгляд ----------

func _look_at(point: Vector3, delta: float) -> void:
	var offset: Vector3 = point - _player.get_eyes().origin
	_turn(offset, delta)


func _look_along(direction: Vector3, delta: float) -> void:
	if not direction.is_zero_approx():
		_turn(direction, delta)


## Ночью смотрим от алтаря наружу, днём туда же, куда ведущий.
func _look_around(delta: float) -> void:
	var altar: Altar = _get_altar()
	if RunState.is_night() and altar != null:
		_look_along(BotMover.flat(_player.global_position - altar.global_position), delta)
	elif _leader != null:
		_look_along(-_leader.global_basis.z, delta)


func _turn(direction: Vector3, delta: float) -> void:
	var step: float = STATS.turn_speed * delta
	var yaw: float = atan2(-direction.x, -direction.z)
	var pitch: float = atan2(direction.y, BotMover.flat(direction).length())
	_player.turn_to(
		rotate_toward(_player.rotation.y, yaw, step),
		move_toward(_player.get_eyes().basis.get_euler().x, pitch, step))


func _get_altar() -> Altar:
	return get_tree().get_first_node_in_group(Altar.GROUP) as Altar


func _distance(node: Node3D) -> float:
	return _player.global_position.distance_to(node.global_position)
