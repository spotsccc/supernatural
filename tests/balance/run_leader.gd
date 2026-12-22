class_name RunLeader
extends BotBrain
## Замена опытному игроку в прогонах баланса: мозг бота, который ещё и ведёт команду.
## Днём обходит дома, тихо убивает спящих, собирает вещи и делится с ботами. К концу дня готовится
## в церкви и бьёт в колокол. Ночью дерётся как бот, но бережёт освящённое для сильного врага.
## В игру не входит: настоящие боты сами дома не обыскивают.

const GUN_RANK: Array[StringName] = [&"", &"revolver", &"shotgun", &"rifle"]
## Топор достаёт до лежащего отсюда.
const EXECUTE_DISTANCE: float = 1.15
const LOOT_REACH: float = 1.7
## Не вышло за это время — цель недоступна, занимаемся другой.
const TARGET_TIME: float = 25.0
const EXECUTE_TIME: float = 45.0
const ESCORT_TIME: float = 7.0
const GIFT_TIME: float = 5.0
## Стоим и ждём, пока бот поднимет.
const TAKE_TIME: float = 3.5
const GIFT_BOT_DISTANCE: float = 4.5
## Столько секунд оставляем на подготовку в церкви.
const PREPARE_TIME: float = 45.0
const WALK_SPEED: float = 3.5
## Человек не знает, где что лежит: столько секунд в каждом доме уходит на поиски. Подобрано на глаз.
const SEARCH_TIME: float = 15.0
## За столько секунд до третьей волны освящаем патроны.
const BLESS_TIME: float = 20.0
## Перед ночью лечимся и с лёгкими ранами: потом будет некогда.
const HEAL_BEFORE_NIGHT: int = 75
const MAX_AMMO_POCKETS: int = 3
## Столько раз отдаём одному боту одно и то же: если не берёт, хватит.
const MAX_GIFTS: int = 6
const GUARD_ANGLE: float = 25.0

enum Aim { NONE, KILL, LOOT, ESCORT, GO }

## Для отчёта.
var houses_done: int = 0
var skipped: Array[String] = []
var day_note: String = ""

var _town: Town
var _houses_left: Array[House] = []
var _house: House
var _search_left: float = 0.0
var _aim: Aim = Aim.NONE
var _aim_target: Node3D
var _aim_time: float = 0.0
var _refused: Dictionary[int, bool] = {}
var _gift_slot: int = -1
var _gift_bot: Player
var _gift_time: float = 0.0
var _gift_wait: float = 0.0
var _gifts_given: Dictionary[String, int] = {}
var _is_at_church: bool = false


func _ready() -> void:
	super()
	# Для ботов это человек: они не знают, что он задумал, и не считают его своим.
	remove_from_group(GROUP)
	_hands.is_aiming_at_head = true


func start(town: Town) -> void:
	_town = town
	for interior: HouseInterior in town.get_interiors():
		# Большой дом опытная команда обходит стороной: десять спящих стоят дороже его патронов.
		if interior.order >= 0:
			_houses_left.append(interior.get_house())


func _physics_process(delta: float) -> void:
	_aim_time += delta
	_gift_time += delta
	_gift_wait = maxf(_gift_wait - delta, 0.0)
	super(delta)


# ---------- Решения ----------

func _choose_leader() -> void:
	_leader = null


func _update_post() -> void:
	_post_stop = 0.5
	if RunState.is_night():
		var altar: Altar = _get_altar()
		var side: Vector3 = altar.global_basis.z.rotated(Vector3.UP, deg_to_rad(GUARD_ANGLE))
		_post = _mover.snap_to_mesh(altar.global_position + side * STATS.guard_radius)
	else:
		_plan_day()


func _choose_threat() -> void:
	# Пока выбираем цель, винтовка не в запасе: иначе голема не увидели бы как цель для неё.
	_hands.is_gun_saved = false
	super()
	if RunState.is_night():
		_prefer_strong_enemy()
	elif threat == null and _aim == Aim.KILL and is_instance_valid(_aim_target):
		threat = _aim_target as Enemy


## Освящённые патроны ждут призрака или голема, а не уходят в первого зомби.
func _prefer_strong_enemy() -> void:
	for enemy: Enemy in _senses.get_visible_threats(STATS.sight_range * 2.0):
		if (enemy is Banshee or enemy is Golem) and _hands.can_shoot(enemy) \
				and (enemy is Golem or _player.inventory.gun.loaded_blessed > 0):
			if threat == null or _distance(threat) > STATS.danger_distance:
				threat = enemy
			return


func _choose_job() -> void:
	if threat != null and threat.state != Enemy.State.HUNTING:
		_take_job(Job.FIGHT)
		return
	super()
	if job != Job.POST:
		return
	if _is_at_church and not RunState.is_night() and _player.vitals.health <= HEAL_BEFORE_NIGHT \
			and _player.bandager.can_bandage():
		_take_job(Job.BANDAGE)
		return
	var target: Node3D = _find_prop() if _is_at_church or RunState.is_night() else null
	if target != null:
		_take_job(Job.TAKE, target)
	elif not RunState.is_night() and _gift_wait <= 0.0 and _aim == Aim.LOOT and is_instance_valid(_aim_target):
		_take_job(Job.TAKE, _aim_target)


## Вещи под ногами ночью берёт как бот, днём их выбирает план.
func _find_item() -> WorldItem:
	return super() if RunState.is_night() else null


## Святая вода нужна к третьей волне: раньше освящённые патроны ушли бы на обычных зомби.
func _find_prop() -> Interactable:
	if RunState.is_night():
		var is_time: bool = RunState.phase == RunState.Phase.WAVE_3 \
			or (RunState.phase == RunState.Phase.WAVE_2 and RunState.get_time_left() < BLESS_TIME)
		if is_time and threat == null:
			return _find_child_prop("HolyWater")
		return null
	var stone: Interactable = _find_child_prop("Whetstone")
	if stone != null:
		return stone
	var bell: Interactable = _find_child_prop("Bell")
	var living: Array[Node3D] = NightPlayers.get_living(get_tree())
	return bell if living.all(NightPlayers.is_on_grounds) else null


func _find_child_prop(prefix: String) -> Interactable:
	for node: Node in _town.get_node(^"Night").get_children():
		var prop: Interactable = node as Interactable
		if prop != null and prop.name.begins_with(prefix) and not prop.get_prompt(_player).is_empty() \
				and not _refused.has(prop.get_instance_id()):
			return prop
	return null


# ---------- День ----------

func _plan_day() -> void:
	_post = _player.global_position
	if _gift_slot >= 0 or _gift_wait > 0.0:
		_aim_time -= THINK_TIME
		return
	if _should_go_to_church():
		var altar: Altar = _get_altar()
		_aim = Aim.GO
		_post = _mover.snap_to_mesh(altar.global_position + altar.global_basis.z * 4.0)
		_is_at_church = _is_at_church or NightPlayers.is_on_grounds(_player)
		return
	if _pick_gift():
		return
	_check_aim()
	if _aim == Aim.NONE:
		_pick_aim()
	if is_instance_valid(_aim_target):
		_post = _aim_target.global_position
		_post_stop = 1.5 if _aim == Aim.ESCORT else 0.6


func _should_go_to_church() -> bool:
	if _is_at_church:
		return true
	var left: float = RunState.get_time_left()
	if RunState.phase == RunState.Phase.DAY:
		left += RunState.TIMINGS.dusk
	var altar: Altar = _get_altar()
	var is_done: bool = _houses_left.is_empty() and _house == null
	var is_late: bool = left < PREPARE_TIME + _path_length(altar.global_position) / WALK_SPEED
	if (is_done or is_late) and day_note.is_empty():
		day_note = "все дома" if is_done else "время"
	return is_done or is_late


## Цель достигнута, пропала или не даётся.
func _check_aim() -> void:
	if _aim == Aim.NONE:
		return
	var limit: float = EXECUTE_TIME if _aim == Aim.KILL else (ESCORT_TIME if _aim == Aim.ESCORT else TARGET_TIME)
	var is_lost: bool = not is_instance_valid(_aim_target) or _aim_target.is_queued_for_deletion()
	if not is_lost:
		match _aim:
			Aim.KILL:
				is_lost = not (_aim_target as Enemy).is_alive()
			Aim.LOOT:
				is_lost = (_aim_target as Interactable).get_prompt(_player).is_empty()
				if _aim_target is WorldItem and not is_lost:
					is_lost = not _wants((_aim_target as WorldItem).stack)
			Aim.ESCORT:
				# Сопровождаем, пока бот не дойдёт: время считаем с прихода.
				if _distance(_aim_target) > 3.0:
					limit = TARGET_TIME
				is_lost = not _is_for_bot((_aim_target as WorldItem).stack)
	if not is_lost and _aim_time > limit:
		_refuse(_aim_target)
		is_lost = true
	if is_lost:
		_aim = Aim.NONE
		_aim_target = null


func _refuse(target: Node3D) -> void:
	_refused[target.get_instance_id()] = true
	var title: String = String((target as WorldItem).stack.id) if target is WorldItem else String(target.name)
	skipped.append("%s@%s %s" % [Aim.keys()[_aim], _house.name if _house != null else "улица", title])


func _pick_aim() -> void:
	if _house == null:
		if _set_nearest(Aim.LOOT, _list_items(null)) or _set_nearest(Aim.ESCORT, _list_bot_items(null)):
			return
		_house = _pick_house()
		if _house == null:
			return
	# С кулаками на спящих не ходим, но взять рядом с ними вещи можно: в доме все крадутся.
	if _can_execute() and _set_nearest(Aim.KILL, _list_sleepers(_house)):
		return
	if _set_nearest(Aim.LOOT, _list_items(_house) + _list_chests(_house)) \
			or _set_nearest(Aim.ESCORT, _list_bot_items(_house)):
		return
	_search_left -= THINK_TIME
	if _search_left <= 0.0:
		houses_done += 1
		_house = null


func _set_nearest(aim: Aim, targets: Array[Node3D]) -> bool:
	var best: Node3D = null
	var best_length: float = INF
	for target: Node3D in targets:
		var length: float = _path_length(target.global_position)
		if not _refused.has(target.get_instance_id()) and length < best_length:
			best = target
			best_length = length
	if best == null:
		return false
	_aim = aim
	_aim_target = best
	_aim_time = -best_length / WALK_SPEED  # дорога в срок не входит
	return true


func _pick_house() -> House:
	var best: House = null
	for house: House in _houses_left:
		if best == null or _path_length(house.global_position) < _path_length(best.global_position):
			best = house
	_houses_left.erase(best)
	_search_left = SEARCH_TIME
	return best


func _list_sleepers(house: House) -> Array[Node3D]:
	var found: Array[Node3D] = []
	for node: Node in get_tree().get_nodes_in_group(Enemy.GROUP):
		var enemy: Enemy = node as Enemy
		if enemy != null and enemy.is_alive() and house.contains(enemy.global_position + Vector3.UP * 0.5):
			found.append(enemy)
	return found


func _list_chests(house: House) -> Array[Node3D]:
	var found: Array[Node3D] = []
	for node: Node in house.find_children("*", "Area3D", true, false):
		if node is Chest and not (node as Chest).is_open:
			found.append(node as Node3D)
	return found


func _list_items(house: House) -> Array[Node3D]:
	return _filter_items(house, _wants)


func _list_bot_items(house: House) -> Array[Node3D]:
	return _filter_items(house, _is_for_bot)


## Вещи в доме, а для house = null — под открытым небом у старта.
func _filter_items(house: House, is_wanted: Callable) -> Array[Node3D]:
	var found: Array[Node3D] = []
	for node: Node in get_tree().get_nodes_in_group(WorldItem.GROUP):
		var item: WorldItem = node as WorldItem
		if item == null or item.stack == null or item.is_queued_for_deletion() \
				or House.find_at(get_tree(), item.global_position + Vector3.UP * 0.3) != house:
			continue
		if is_wanted.call(item.stack):
			found.append(item)
	return found


# ---------- Кому что ----------

func _get_bots() -> Array[Player]:
	var bots: Array[Player] = []
	for node: Node in get_tree().get_nodes_in_group(Player.GROUP):
		var player: Player = node as Player
		if player != _player and player.vitals.is_active():
			bots.append(player)
	return bots


func _can_execute() -> bool:
	var melee: ItemStack = _player.inventory.melee
	return melee != null and melee.id == &"axe"


## Нужно мне или я передам боту, который сам такое не поднимает.
func _wants(stack: ItemStack) -> bool:
	var mine: Inventory = _player.inventory
	match Items.get_data(stack.id).slot:
		ItemData.Slot.MELEE:
			return mine.melee == null if stack.id == &"axe" else _find_bot_for(stack) != null
		ItemData.Slot.GUN:
			return GUN_RANK.find(stack.id) > _get_rank(mine) and (stack.id != &"shotgun" or mine.gun == null) \
				or _is_shotgun_for_team(stack)
	if not mine.pockets.has(null):
		return false
	if _is_my_ammo(stack) and mine.count_of(stack.id) < MAX_AMMO_POCKETS * Items.get_data(stack.id).stack_size:
		return true
	if (stack.id == &"bandage" or stack.id == &"salt") and mine.count_of(stack.id) == 0:
		return true
	return _find_bot_for(stack) != null


## Опытный игрок знает по уликам, что придёт голем, и держит винтовку для него.
func _is_saving_rifle() -> bool:
	var gun: ItemStack = _player.inventory.gun
	return gun != null and gun.id == &"rifle" and RunState.strong_enemy == RunState.StrongEnemy.GOLEM \
		and not (threat is Golem) and not _is_strong_dead()


func _is_strong_dead() -> bool:
	return RunState.phase == RunState.Phase.WAVE_3 and RunState.phase_time > 5.0 \
		and not get_tree().get_nodes_in_group(Enemy.GROUP).any(func(node: Node) -> bool:
			return (node is Golem or node is Banshee) and (node as Enemy).is_alive())


func _is_my_ammo(stack: ItemStack) -> bool:
	var gun: ItemStack = _player.inventory.gun
	return gun != null and stack.id == Arsenal.BY_ITEM[gun.id].ammo_id


func _get_rank(inventory: Inventory) -> int:
	return 0 if inventory.gun == null else GUN_RANK.find(inventory.gun.id)


## Патроны дробовика пропадут, если дробовика нет ни у кого, а револьверов хватает.
func _is_shotgun_for_team(stack: ItemStack) -> bool:
	return stack.id == &"shotgun" and _find_bot_for(stack) != null


## Бот подберёт это сам, если его подвести. Патроны носим сами, пока есть карман.
func _is_for_bot(stack: ItemStack) -> bool:
	if String(stack.id).begins_with("ammo_") and _player.inventory.pockets.has(null):
		return false
	return _get_bots().any(func(bot: Player) -> bool:
		return (bot.get_node(^"BotBrain") as BotBrain)._hands.needs(stack))


## Кому из ботов отдать то, что сам он не поднимет.
func _find_bot_for(stack: ItemStack) -> Player:
	if String(stack.id).begins_with("ammo_"):
		return _find_bot_for_ammo(stack)
	for bot: Player in _get_bots():
		var theirs: Inventory = bot.inventory
		if _is_fed_up(bot, stack.id):
			continue
		match stack.id:
			&"shotgun":
				var has_one: bool = _get_bots().any(func(other: Player) -> bool:
					return other.inventory.gun == null or other.inventory.gun.id == &"shotgun")
				if not has_one and theirs.gun.id == &"revolver":
					return bot
			&"chainsaw":
				var is_spare: bool = _get_bots().all(func(other: Player) -> bool:
					return other.inventory.melee != null and other.inventory.melee.id == &"axe")
				if is_spare:
					return bot
			&"bandage", &"salt":
				if theirs.count_of(stack.id) == 0 and theirs.pockets.has(null):
					return bot
	return null


## Патроны — тому, у кого их меньше всего.
func _find_bot_for_ammo(stack: ItemStack) -> Player:
	var best: Player = null
	for bot: Player in _get_bots():
		var gun: ItemStack = bot.inventory.gun
		if gun == null or Arsenal.BY_ITEM[gun.id].ammo_id != stack.id or _is_fed_up(bot, stack.id) \
				or not (bot.get_node(^"BotBrain") as BotBrain)._hands.can_accept(stack):
			continue
		if best == null or bot.inventory.count_of(stack.id) < best.inventory.count_of(stack.id):
			best = bot
	return best


func _is_fed_up(bot: Player, id: StringName) -> bool:
	return _gifts_given.get("%s %s" % [bot.name, id], 0) >= MAX_GIFTS


func _pick_gift() -> bool:
	var mine: Inventory = _player.inventory
	for slot: int in Inventory.SLOTS:
		var stack: ItemStack = mine.get_slot(slot)
		if stack == null:
			continue
		var is_spare: bool = stack.id == &"chainsaw" or stack.id == &"shotgun" \
			or (String(stack.id).begins_with("ammo_") and not _is_my_ammo(stack)) \
			or ((stack.id == &"bandage" or stack.id == &"salt") and mine.count_of(stack.id) > 1)
		var bot: Player = _find_bot_for(stack) if is_spare else null
		if bot != null and _distance(bot) < GIFT_BOT_DISTANCE and _senses.can_see(bot.get_eyes().origin):
			_gift_slot = slot
			_gift_bot = bot
			_gift_time = 0.0
			return true
	return false


# ---------- Выполняем ----------

func _act(delta: float) -> void:
	# Спящий подождёт, а от настоящей драки подарок отменяется: незаконченный остановил бы весь план.
	if _gift_slot >= 0 and threat != null and threat.state == Enemy.State.HUNTING and job == Job.FIGHT:
		_gift_slot = -1
	if _gift_slot >= 0:
		_give(delta)
		return
	super(delta)


## Повернуться к боту, бросить вещь и подождать, пока он её возьмёт.
func _give(delta: float) -> void:
	_mover.stop()
	var id: StringName = _player.inventory.get_slot(_gift_slot).id
	var key: String = "%s %s" % [_gift_bot.name, id]
	if _gift_time > GIFT_TIME:
		_gifts_given[key] = _gifts_given.get(key, 0) + 1
		_gift_slot = -1
		return
	var offset: Vector3 = BotMover.flat(_gift_bot.global_position - _player.global_position)
	_look_along(offset, delta)
	_hands._select(_gift_slot)
	if offset.angle_to(-_player.global_basis.z) > 0.15 or _gift_time < 0.6:
		return
	_player.dropper.drop_selected()
	_gifts_given[key] = _gifts_given.get(key, 0) + 1
	_gift_slot = -1
	_gift_wait = TAKE_TIME


func _use(target: Node3D, place: Vector3, delta: float) -> void:
	if job != Job.TAKE or target is ReviveArea:
		super(target, place, delta)
		return
	_look_at(target.global_position, delta)
	if _player.interactor.is_holding and _player.interactor.target == target:
		_mover.stop()
	elif _mover.go_to(_mover.snap_to_mesh(place), 0.5, delta) or _is_in_reach(target):
		_mover.stop()
		_player.interactor.start_hold(target as Interactable)


func _is_in_reach(target: Node3D) -> bool:
	return BotMover.flat(target.global_position - _player.global_position).length() < LOOT_REACH \
		and absf(target.global_position.y - _player.global_position.y) < 1.7 \
		and _senses.can_see(target.global_position + Vector3.UP * 0.35)


func _fight(delta: float) -> void:
	if threat == null or threat.state == Enemy.State.HUNTING:
		_hands.is_gun_saved = _is_saving_rifle()
		super(delta)
		return
	# Спящего бьём первыми, пока не бросился. Дальше он уже охотится, и это обычная драка.
	var head: Vector3 = BotSenses.get_head_point(threat)
	_hands._select(BotHands.MELEE_SLOT)
	_look_at(head, delta)
	var eyes: Transform3D = _player.get_eyes()
	var is_near: bool = BotMover.flat(head - _player.global_position).length() <= EXECUTE_DISTANCE
	if is_near:
		_mover.stop()
	else:
		_mover.go_to(head, 0.8, delta)
	if eyes.origin.distance_to(head) < 1.75 and (head - eyes.origin).angle_to(-eyes.basis.z) < 0.05 \
			and _player.vitals.stamina >= Arsenal.get_stats(_player.inventory.melee).stamina_cost and _hands._weapon.is_ready():
		_hands._weapon.try_fire(_hands._camera, _player)


func _path_length(goal: Vector3) -> float:
	var path: PackedVector3Array = NavigationServer3D.map_get_path(
		_player.get_world_3d().navigation_map, _player.global_position, goal, true)
	var length: float = 0.0
	for i in range(1, path.size()):
		length += path[i - 1].distance_to(path[i])
	return length if path.size() > 0 else _player.global_position.distance_to(goal)
