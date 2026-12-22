extends Node
## Один забег для подбора чисел: настоящий город, RunLeader вместо человека и три бота.
## Аргументы: seed=7 enemy=ghost|golem verbose. Последняя строка вывода — «ИТОГ {json}».
## Много забегов сразу запускает run_balance.py.

const RUN_LIMIT: float = 1300.0
const GUNS: Dictionary[int, String] = {
	NoiseEvent.Kind.REVOLVER: "revolver", NoiseEvent.Kind.SHOTGUN: "shotgun", NoiseEvent.Kind.RIFLE: "rifle",
}
const STUCK_TIME: float = 5.0
const HALL_DISTANCE: float = 8.0


## Ночной враг: когда вышел и когда дошёл до зала.
class Walker:
	var kind: String
	var wave: int
	var spawned: float
	var arrived: float = -1.0


var _town: Town
var _leader: RunLeader
var _altar: Altar
var _is_verbose: bool = "verbose" in OS.get_cmdline_user_args()
var _time: float = 0.0
var _is_finished: bool = false
var _next_print: float = 0.0
var _walkers: Dictionary[Enemy, Walker] = {}
## Где игрок топчется и сколько секунд.
var _spots: Dictionary[Player, Vector4] = {}
var _report: Dictionary = {
	"day_kills": 0, "night_kills": 0, "kills_by": {}, "strong_killed": false, "downs": [], "deaths": [], "revives": 0, "stuck": 0,
	"day_shots": {}, "night_shots": {}, "candles": [], "ammo_by_time": [], "last_shot": 0.0, "out_of_ammo": -1.0,
}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().current_scene = null
	await get_tree().process_frame
	if Network.host_game() != OK:
		get_tree().quit(1)
		return
	var enemy: RunState.StrongEnemy = RunState.StrongEnemy.GOLEM if _get_arg("enemy", "ghost") == "golem" \
		else RunState.StrongEnemy.GHOST
	_choose_seed(int(_get_arg("seed", "1")), enemy)
	RunLoader.start_run()
	await RunLoader.run_started
	_town = get_tree().current_scene as Town
	_report["seed"] = int(_get_arg("seed", "1"))
	_report["enemy"] = RunState.StrongEnemy.keys()[RunState.strong_enemy]
	_report["big_house"] = _town.plan.has_big_house
	NoiseBus.noise_made.connect(_on_noise)
	RunState.phase_changed.connect(_on_phase_changed)
	RunState.run_finished.connect(_on_finished)
	for node: Node in get_tree().get_nodes_in_group(Enemy.GROUP):
		_watch_enemy(node)
	get_tree().node_added.connect(_watch_enemy)
	for node: Node in get_tree().get_nodes_in_group(Player.GROUP):
		_watch_player(node as Player)
	await get_tree().create_timer(1.0, false, true).timeout
	_altar = get_tree().get_first_node_in_group(Altar.GROUP)
	var human: Player = _town.get_node(^"Players/1")
	human.is_driven = true
	_leader = RunLeader.new()
	_leader.setup(Bots)
	human.add_child(_leader)
	_leader.start(_town)


func _physics_process(delta: float) -> void:
	if _leader == null or _is_finished:
		return
	_time += delta
	if RunState.is_night():
		_watch_night()
	_watch_stuck(delta)
	if _is_verbose and _time >= _next_print:
		_next_print += 10.0
		_print_state()
	if _time > RUN_LIMIT:
		_report["outcome"] = "НЕ ЗАКОНЧИЛСЯ"
		_finish()


## Забег сам выбирает зерно и врага случайно. Подбираем генератор так, чтобы вышел нужный враг.
func _choose_seed(number: int, enemy: RunState.StrongEnemy) -> void:
	for i in 100:
		seed(number * 1000 + i)
		randi()
		if randi() % RunState.StrongEnemy.size() == enemy:
			seed(number * 1000 + i)
			return


func _get_arg(key: String, default: String) -> String:
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with(key + "="):
			return argument.get_slice("=", 1)
	return default


# ---------- Наблюдаем ----------

func _watch_enemy(node: Node) -> void:
	var enemy: Enemy = node as Enemy
	if enemy != null and not enemy.died.is_connected(_on_enemy_died):
		enemy.died.connect(_on_enemy_died)
		if RunState.is_night():
			_add_walker(enemy)


func _add_walker(enemy: Enemy) -> void:
	var walker := Walker.new()
	walker.kind = String(enemy.scene_file_path.get_file().get_basename())
	walker.wave = RunState.phase - RunState.Phase.WAVE_1 + 1
	walker.spawned = RunState.night_time
	_walkers[enemy] = walker


func _watch_player(player: Player) -> void:
	player.vitals.downed.connect(func() -> void: _report["downs"].append(_stamp(player)))
	player.vitals.died.connect(func() -> void: _report["deaths"].append(_stamp(player)))
	player.vitals.revived.connect(func() -> void: _report["revives"] += 1)


func _stamp(player: Player) -> String:
	return "%s %s" % ["вед" if player.name == &"1" else "бот%s" % player.name,
		("ночь %d" % RunState.night_time) if RunState.is_night() else ("день %d" % _time)]


func _on_enemy_died(enemy: Enemy, info: DamageInfo) -> void:
	_report["night_kills" if RunState.is_night() else "day_kills"] += 1
	var source: String = DamageInfo.Source.keys()[info.source] if info != null else "?"
	_report["kills_by"][source] = _report["kills_by"].get(source, 0) + 1
	if enemy is Banshee or enemy is Golem:
		_report["strong_killed"] = true


func _on_noise(noise: NoiseEvent) -> void:
	if GUNS.has(noise.kind):
		var shots: Dictionary = _report["night_shots" if RunState.is_night() else "day_shots"]
		shots[GUNS[noise.kind]] = shots.get(GUNS[noise.kind], 0) + 1
		_report["last_shot"] = snappedf(RunState.night_time, 0.1)


func _on_phase_changed(phase: RunState.Phase) -> void:
	if phase == RunState.Phase.WAVE_1:
		_report["day_length"] = roundi(_time)
		_report["day_end"] = _leader.day_note
		_report["houses"] = _leader.houses_done
		_report["skipped"] = _leader.skipped
		_report["ammo_at_night"] = _count_ammo(false)
		_report["team"] = _describe_team()
		# Волну режиссёр собирает на этом же сигнале, поэтому дневных врагов считаем кадром позже.
		await get_tree().physics_frame
		await get_tree().physics_frame
		for node: Node in get_tree().get_nodes_in_group(Enemy.GROUP):
			if not _walkers.has(node as Enemy):
				_add_walker(node as Enemy)
	elif phase in [RunState.Phase.WAVE_2, RunState.Phase.WAVE_3]:
		_report["candles"].append(_altar.get_lit_count())


## Бот перебирает ногами, но уже STUCK_TIME топчется на месте. Так видно ошибки поведения, а не чисел.
func _watch_stuck(delta: float) -> void:
	for node: Node in get_tree().get_nodes_in_group(Player.GROUP):
		var player: Player = node as Player
		var spot: Vector4 = _spots.get(player, Vector4.ZERO)
		var here: Vector3 = player.global_position
		if player.move_input.is_zero_approx() or here.distance_to(Vector3(spot.x, spot.y, spot.z)) > 1.5:
			_spots[player] = Vector4(here.x, here.y, here.z, 0.0)
			continue
		spot.w += delta
		_spots[player] = spot
		if spot.w >= STUCK_TIME and spot.w - delta < STUCK_TIME:
			_report["stuck"] += 1
			if _is_verbose:
				_print_stuck(player)


func _print_stuck(player: Player) -> void:
	var brain: BotBrain = player.get_node(^"BotBrain") as BotBrain
	var mover: BotMover = brain._mover
	var walls: PackedStringArray = []
	for i in player.get_slide_collision_count():
		var hit: KinematicCollision3D = player.get_slide_collision(i)
		walls.append("%s %s" % [String((hit.get_collider() as Node).get_path()).right(40), hit.get_normal().snappedf(0.1)])
	print("ЗАСТРЯЛ %s в %s, дело %s, место %s, цель %s, точка пути %s из %d, идёт в %s, держит %s, мешает %s" % [
		player.name, player.global_position.snappedf(0.01), BotBrain.Job.keys()[brain.job], brain._post.snappedf(0.1),
		"-" if not is_instance_valid(brain.claimed) else String(brain.claimed.name),
		mover._path[mover._path_index].snappedf(0.01) if mover._path_index < mover._path.size() else "нет",
		mover._path.size(), mover.get_direction().snappedf(0.01), player.interactor.is_holding, walls])


func _watch_night() -> void:
	for enemy: Enemy in _walkers:
		if is_instance_valid(enemy) and _walkers[enemy].arrived < 0.0 \
				and Vector2(enemy.global_position.x - _altar.global_position.x,
					enemy.global_position.z - _altar.global_position.z).length() < HALL_DISTANCE:
			_walkers[enemy].arrived = RunState.night_time
	var usable: Dictionary = _count_ammo(true)
	var total: int = usable.values().reduce(func(sum: int, count: int) -> int: return sum + count, 0)
	if total == 0 and _report["out_of_ammo"] < 0.0:
		_report["out_of_ammo"] = snappedf(RunState.night_time, 0.1)
	elif total > 0:
		_report["out_of_ammo"] = -1.0
	if _report["ammo_by_time"].size() <= int(RunState.night_time / 30.0):
		_report["ammo_by_time"].append(total)
		_report["candles_now"] = _altar.get_lit_count()
	_report["candles_now"] = _altar.get_lit_count()
	_report["night_time"] = snappedf(RunState.night_time, 0.1)


## Патроны у живых. usable — только к своему оружию.
func _count_ammo(is_usable: bool) -> Dictionary:
	var ammo: Dictionary = {}
	for node: Node in get_tree().get_nodes_in_group(Player.GROUP):
		var player: Player = node as Player
		if player.vitals.is_dead:
			continue
		var gun: ItemStack = player.inventory.gun
		if gun != null:
			ammo[String(gun.id)] = ammo.get(String(gun.id), 0) + gun.loaded
		for pocket: ItemStack in player.inventory.pockets:
			if pocket == null or not String(pocket.id).begins_with("ammo_"):
				continue
			var kind: String = String(pocket.id).trim_prefix("ammo_")
			if not is_usable or (gun != null and String(gun.id) == kind):
				ammo[kind] = ammo.get(kind, 0) + pocket.count
	return ammo


func _describe_team() -> Array[String]:
	var team: Array[String] = []
	for node: Node in get_tree().get_nodes_in_group(Player.GROUP):
		var player: Player = node as Player
		var items: PackedStringArray = []
		for slot: int in Inventory.SLOTS:
			var stack: ItemStack = player.inventory.get_slot(slot)
			if stack != null:
				items.append(String(stack.id) + ("×%d" % stack.count if stack.count > 1 else "") \
					+ ("(%d)" % stack.loaded if stack.loaded > 0 else ""))
		team.append("%s hp%d: %s" % [player.name, player.vitals.health, ", ".join(items)])
	return team


# ---------- Итог ----------

func _on_finished(outcome: RunState.Outcome) -> void:
	_report["outcome"] = RunState.Outcome.keys()[outcome]
	var standing: Array[Node3D] = NightPlayers.get_all(get_tree()).filter(NightPlayers.is_standing)
	_report["standing"] = standing.size()
	_report["left_alive"] = _town.get_node(^"Night/WaveDirector").get_alive_count()
	if outcome == RunState.Outcome.DEFEAT:
		_report["reason"] = "свечи" if _altar.get_lit_count() == 0 else "все упали"
	_finish()


func _finish() -> void:
	_is_finished = true
	var walkers: Array = []
	for walker: Walker in _walkers.values():
		walkers.append([walker.kind, walker.wave, snappedf(walker.spawned, 0.1), snappedf(walker.arrived, 0.1)])
	_report["walkers"] = walkers
	print("ИТОГ ", JSON.stringify(_report))
	get_tree().quit()


func _print_state() -> void:
	var parts: PackedStringArray = []
	for line: String in _describe_team():
		parts.append(line)
	for node: Node in get_tree().get_nodes_in_group(BotBrain.GROUP):
		var brain: BotBrain = node as BotBrain
		parts.append("%s %s %s" % [brain._player.name, BotBrain.Job.keys()[brain.job], brain._player.global_position.snappedf(0.1)])
	var target: String = "-" if not is_instance_valid(_leader._aim_target) else String(_leader._aim_target.name)
	print("%d с, %s, ночь %d, свечи %d, врагов %d | %s %s %s %s дом %s, прошли %d | %s" % [
		_time, RunState.Phase.keys()[RunState.phase], RunState.night_time, _altar.get_lit_count(),
		_town.get_node(^"Night/WaveDirector").get_alive_count(), BotBrain.Job.keys()[_leader.job],
		RunLeader.Aim.keys()[_leader._aim], target, _leader._player.global_position.snappedf(0.1),
		"-" if _leader._house == null else String(_leader._house.name), _leader.houses_done, " | ".join(parts)])
