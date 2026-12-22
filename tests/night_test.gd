extends Node3D
## Проверка ночи на тестовой церкви с врагами-заглушками.
## godot --headless --path . res://tests/night_test.tscn
## С аргументом host или client после «--» проверяет то же место по настоящей сети.
## Время идёт вручную через _run, поэтому три минуты ночи проходят за секунды.

const CHURCH: PackedScene = preload("res://game/night/test/test_church.tscn")
const STATS: NightStats = preload("res://game/night/night_stats.tres")
const ZOMBIE: PackedScene = preload("res://game/night/stub/stub_zombie.tscn")
const GHOUL: PackedScene = preload("res://game/night/stub/stub_ghoul.tscn")
const GHOST: PackedScene = preload("res://game/night/stub/stub_ghost.tscn")
const GOLEM: PackedScene = preload("res://game/night/stub/stub_golem.tscn")
const STEP: float = 0.05
const TIMEOUT: float = 60.0
const INSIDE: Vector3 = Vector3(0.0, 0.1, 5.0)
const OUTSIDE: Vector3 = Vector3(0.0, 0.1, 40.0)

var _failed: int = 0
var _church: Node3D
var _night: Night
var _killed: int = 0
var _max_alive: int = 0


func _ready() -> void:
	# Здесь проверяем правила ночи, а не бой: настоящие враги убили бы неподвижного игрока.
	var stats: NightStats = STATS  # свойства константы менять нельзя, а ресурс один и тот же
	stats.zombie_scene = ZOMBIE
	stats.ghoul_scene = GHOUL
	stats.ghost_scene = GHOST
	stats.golem_scene = GOLEM
	get_tree().create_timer(TIMEOUT).timeout.connect(func() -> void:
		printerr("НЕ СОШЛОСЬ: тест не уложился в %d с" % TIMEOUT)
		get_tree().quit(1))
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if "host" in args:
		await _run_host()
	elif "client" in args:
		await _run_client()
	else:
		RunState.set_process(false)
		_test_split()
		await _test_day_is_safe()
		await _test_waves()
		await _test_packs()
		await _test_wounded_enemy_returns()
		await _test_candles()
		await _test_darkness()
		await _test_outcomes()
		await _test_preparation()
	print("Ночь: ", "всё сошлось" if _failed == 0 else "ошибок %d" % _failed)
	get_tree().quit(mini(_failed, 1))


func _test_split() -> void:
	_check("14 пачек", WaveDirector.split(14, STATS.wave_shares), [4, 5, 5] as Array[int])
	for total in range(0, 80):
		var sum: int = 0
		for size: int in WaveDirector.split(total, STATS.wave_shares):
			sum += size
		_check("сумма волн для %d" % total, sum, total)


func _test_day_is_safe() -> void:
	await _open_church()
	_add_enemy(_night.altar.global_position + Vector3.RIGHT)
	_run(RunState.TIMINGS.day - 10.0)
	_check("днём пустая церковь не проигрывает", RunState.phase, RunState.Phase.DAY)
	_check("днём свечи не гаснут", _night.altar.get_lit_count(), 5)


func _test_waves() -> void:
	for strong: RunState.StrongEnemy in [RunState.StrongEnemy.GHOST, RunState.StrongEnemy.GOLEM]:
		await _open_church()
		RunState.strong_enemy = strong
		for i in 32:
			_add_enemy(Vector3(-60.0 + i * 3.0, 0.0, 50.0))
		RunState.ring_bell()
		var strong_seen_in: Array[RunState.Phase] = []
		var golem_entrances: Dictionary[Vector3, bool] = {}
		for phase: RunState.Phase in [RunState.Phase.WAVE_1, RunState.Phase.WAVE_2, RunState.Phase.WAVE_3]:
			_check("фаза волны", RunState.phase, phase)
			var used: Dictionary[Vector3, bool] = {}
			while RunState.phase == phase and RunState.phase_time < RunState.TIMINGS.wave - 1.0:
				_run(1.0, false)
				for led: WaveDirector.Led in _night.waves._led:
					if not is_instance_valid(led.enemy):
						continue
					if led.enemy.stats.max_health < 400:
						used[led.entrance] = true
					else:
						golem_entrances[led.entrance] = true
				for enemy: Enemy in _night.waves._get_alive():
					if enemy.stats.max_health >= 400 and phase not in strong_seen_in:
						strong_seen_in.append(phase)
				# Команда убивает по одному врагу в секунду, но свечи не даёт гасить никому.
				_kill_first()
				_night.altar._progress = 0.0
			var expected: int = phase - RunState.Phase.WAVE_1 + 1
			_check("волна %d не шире своих входов" % expected, used.size() <= expected and used.size() > 0, true)
			_run(2.0, false)
		_check("пришли 32 дневных, 24 лесных и сильный", _killed, 32 + 24 + 1)
		_check("сильный враг только в третьей волне", strong_seen_in, [RunState.Phase.WAVE_3] as Array[RunState.Phase])
		_check("на карте не больше 20", _max_alive <= STATS.max_alive, true)
		if strong == RunState.StrongEnemy.GOLEM:
			var gate: Vector3 = (_church.get_node(^"Marks/Gate") as Node3D).global_position
			_check("голем идёт в главные ворота", golem_entrances.keys(), [gate] as Array[Vector3])

	# Никто никого не убивает: предел держится, лишние ждут.
	await _open_church()
	for i in 42:
		_add_enemy(Vector3(-60.0 + i * 3.0, 0.0, 50.0))
	RunState.ring_bell()
	_max_alive = 0
	for i in 170:
		_run(1.0, false)
		for candle in 5:
			_night.altar.light(candle)
	_check("предел достигнут и не превышен", _max_alive > STATS.max_alive - STATS.pack_size and _max_alive <= STATS.max_alive, true)
	var left: int = 0
	for pack: Array in _night.waves._queue:
		left += pack.size()
	_check("остальные ждут за краем", left, 42 + 24 + 1 - _night.waves.get_alive_count())


## Каждая пачка выходит разом, из одного места и через один вход, а пауз длиннее 20 секунд нет.
func _test_packs() -> void:
	await _open_church()
	_add_player(1, INSIDE)
	for i in 14:
		_add_enemy(Vector3(-60.0 + i * 3.0, 0.0, 60.0))
	var near: Enemy = _add_enemy(OUTSIDE - Vector3(0.0, 0.0, 15.0))
	RunState.ring_bell()
	_check("ближний просыпается на месте", is_instance_valid(near) and not near.is_queued_for_deletion(), true)
	near.apply_damage(DamageInfo.create(999.0, DamageInfo.Source.OTHER, near.global_position, Vector3.ZERO))
	var sizes: Array[int] = []
	var last_time: float = 0.0
	var longest: float = 0.0
	while RunState.is_night() and RunState.night_time < 178.0:
		_run(STEP, false)
		_night.altar._progress = 0.0
		var pack: Array[Enemy] = _night.waves._get_alive().filter(
			func(enemy: Enemy) -> bool: return enemy.stats.max_health < 400)
		if not pack.is_empty():
			sizes.append(pack.size())
			longest = maxf(longest, RunState.night_time - last_time)
			last_time = RunState.night_time
			for enemy: Enemy in pack:
				_check("пачка стоит вместе", enemy.global_position.distance_to(pack[0].global_position) < 2.5, true)
		for enemy: Enemy in _night.waves._get_alive():
			enemy.apply_damage(DamageInfo.create(9999.0, DamageInfo.Source.OTHER, enemy.global_position, Vector3.ZERO))
	_check("38 врагов идут по четыре", sizes.count(4), 9)
	_check("до сильного врага все пачки полные", sizes.slice(0, 6), [4, 4, 4, 4, 4, 4] as Array[int])
	_check("и одна пачка неполная", sizes.size(), 10)
	_check("пауза между пачками не длиннее 20 с", longest <= 20.2, true)
	_check("последняя пачка за 30 с до рассвета", absf(last_time - 150.0) < 1.0, true)


func _test_wounded_enemy_returns() -> void:
	await _open_church()
	for i in 20:
		_add_enemy(Vector3(-30.0 + i * 3.0, 0.0, 50.0)).health = 37
	RunState.ring_bell()
	var wounded: int = 0
	for wave: Array in _night.waves._waves:
		for pack: Array in wave:
			for waiting: WaveDirector.Waiting in pack:
				wounded += int(waiting.health == 37)
	for enemy: Enemy in _night.waves._get_alive():
		wounded += int(enemy.health == 37)
	_check("раненые днём остались ранеными", wounded, 20)


func _test_candles() -> void:
	for count: int in [1, 6]:
		await _open_church()
		RunState.ring_bell()
		_night.waves.set_physics_process(false)
		for i in count:
			_add_enemy(_night.altar.global_position + Vector3(cos(i), 0.0, sin(i)) * 1.8)
		_night.altar.tick(3.9)
		_check("%d врагов: через 3,9 с горят все" % count, _night.altar.get_lit_count(), 5)
		_night.altar.tick(0.2)
		_check("%d врагов: через 4,1 с погасла одна" % count, _night.altar.get_lit_count(), 4)
		for i in 158:
			_night.altar.tick(0.1)
		_check("%d врагов: за 19,9 с горит последняя" % count, _night.altar.get_lit_count(), 1)
		_night.altar.tick(0.2)
		_check("%d врагов: за 20,1 с погасли все" % count, _night.altar.get_lit_count(), 0)

	await _open_church()
	RunState.ring_bell()
	var enemy: Enemy = _add_enemy(_night.altar.global_position + Vector3.RIGHT)
	_night.altar.tick(3.0)
	enemy.global_position.x += 10.0
	_night.altar.tick(60.0)
	_check("врага увели: таймер стоит", _night.altar.get_lit_count(), 5)
	enemy.global_position.x -= 10.0
	_night.altar.tick(1.1)
	_check("враг вернулся: таймер продолжился", _night.altar.get_lit_count(), 4)
	var candle: Candle = _night.altar.get_node(^"Candles/Candle0")
	_check("свечу зажигают 3 с", candle.hold_time, 3.0)
	var player: StubPlayer = _add_player(1, INSIDE)
	_check("погасшую можно зажечь", candle.get_prompt(player).is_empty(), false)
	candle.interact(player, false)
	_check("игрок зажёг свечу", _night.altar.get_lit_count(), 5)
	_check("горящую зажечь нельзя", candle.get_prompt(player), "")


func _test_darkness() -> void:
	await _open_church()
	var inside: StubPlayer = _add_player(1, INSIDE)
	var outside: StubPlayer = _add_player(2, OUTSIDE)
	await _settle()
	RunState.ring_bell()
	_run(7.0, true, false)
	_check("Тьма ещё не дошла", outside.health, 100.0)
	_run(3.5, true, false)
	_check("20 урона в секунду снаружи", outside.health >= 60.0 and outside.health <= 80.0, true)
	_check("в церкви Тьма не ранит", inside.health, 100.0)
	_run(5.0, true, false)
	_check("оставшийся в городе падает", outside.vitals.is_downed, true)
	_check("один на ногах: игра идёт", RunState.outcome, RunState.Outcome.NONE)


func _test_outcomes() -> void:
	await _open_church()
	RunState.ring_bell()
	_night.waves.set_physics_process(false)
	_add_enemy(_night.altar.global_position + Vector3.RIGHT)
	_run(21.0, true, false)
	_check("погасшие свечи дают поражение", RunState.outcome, RunState.Outcome.DEFEAT)

	await _open_church()
	var first: StubPlayer = _add_player(1, INSIDE)
	var second: StubPlayer = _add_player(-2, INSIDE + Vector3.RIGHT)
	first.vitals.is_downed = true
	_run(1.0)
	_check("один лежит: игра идёт", RunState.outcome, RunState.Outcome.NONE)
	second.vitals.is_dead = true
	_run(1.0)
	_check("все лежат или мертвы: поражение", RunState.outcome, RunState.Outcome.DEFEAT)

	await _open_church()
	_add_player(1, INSIDE)
	await _settle()
	RunState.ring_bell()
	for i in 181:
		_run(1.0)
		_night.altar.light(i % 5)
		if RunState.phase != RunState.Phase.RESULTS:
			_check("до рассвета победы нет", RunState.outcome, RunState.Outcome.NONE)
	_check("рассвет даёт победу", RunState.outcome, RunState.Outcome.VICTORY)

	await _open_church()
	_add_player(1, INSIDE)
	await _settle()
	RunState.ring_bell()
	while RunState.phase != RunState.Phase.RESULTS and RunState.night_time < 179.0:
		_run(0.5)
		_kill_first()
		if RunState.phase in [RunState.Phase.WAVE_1, RunState.Phase.WAVE_2]:
			_check("передышка между волнами не победа", RunState.outcome, RunState.Outcome.NONE)
	_check("все враги убиты: победа", RunState.outcome, RunState.Outcome.VICTORY)
	_check("рассвет наступил раньше", RunState.night_time < 160.0, true)


func _test_preparation() -> void:
	await _open_church()
	var player: StubPlayer = _add_player(1, INSIDE)
	var friend: StubPlayer = _add_player(2, OUTSIDE)
	await _settle()

	var flasks: Array[Node] = _night.get_children().filter(func(node: Node) -> bool: return node is HolyWater)
	_check("флаконов три", flasks.size(), 3)
	var flask: HolyWater = flasks[0]
	_check("без патронов освящать нечего", flask.get_prompt(player), "")
	player.inventory.add(ItemStack.create(&"ammo_rifle", 5))
	player.inventory.add(ItemStack.create(&"ammo_revolver", 4))
	var gun := ItemStack.create(&"revolver")
	gun.loaded = 6
	player.inventory.add(gun)
	flask.interact(player, false)
	_check("сначала карман, затем барабан", [player.inventory.pockets[1].blessed, gun.loaded_blessed], [4, 2])
	_check("чужие патроны не тронуты", player.inventory.pockets[0].blessed, 0)
	_check("флакон пуст", flask.get_prompt(player), "")
	player.inventory.take_slot(ItemData.Slot.GUN)
	(flasks[1] as HolyWater).interact(player, false)
	_check("два патрона винтовки", player.inventory.pockets[0].blessed, 2)

	var whetstone: Whetstone = _night.get_node(^"Whetstone0")
	_check("точить нечего", whetstone.get_prompt(player), "")
	player.inventory.add(ItemStack.create(&"axe"))
	_check("точат 15 с", whetstone.hold_time, 15.0)
	whetstone.interact(player, false)
	_check("десять острых ударов", player.inventory.melee.sharp_hits, 10)
	_check("второй раз нельзя", whetstone.get_prompt(player), "")
	friend.inventory.add(ItemStack.create(&"axe"))
	_check("напарник ещё может", whetstone.get_prompt(friend).is_empty(), false)

	var bell: Bell = _night.get_node(^"Bell0")
	bell.interact(player, false)
	_check("колокол ждёт напарника", RunState.phase, RunState.Phase.DAY)
	friend.vitals.is_dead = true
	bell.interact(player, false)
	_check("мёртвых колокол не ждёт", RunState.phase, RunState.Phase.WAVE_1)
	_check("ночью колокол молчит", bell.get_prompt(player), "")


func _run_host() -> void:
	_check("сервер запущен", Network.host_game(), OK)
	await multiplayer.peer_connected
	await _open_church(false)
	await get_tree().create_timer(1.5).timeout
	RunState.strong_enemy = RunState.StrongEnemy.GHOST
	_add_enemy(_night.altar.global_position + Vector3.RIGHT)
	RunState.ring_bell()
	_night.altar.tick(4.1)
	var player: StubPlayer = _add_player(1, INSIDE)
	player.inventory.set_multiplayer_authority(1)
	(_night.get_node(^"Bell0") as Bell).interact(player, false)
	(_night.get_node(^"HolyWater1") as HolyWater)._is_empty.share(true)
	await multiplayer.peer_disconnected


func _run_client() -> void:
	await get_tree().create_timer(1.0).timeout
	_check("клиент создан", Network.join_game("127.0.0.1"), OK)
	await multiplayer.connected_to_server
	await _open_church(false)
	while RunState.phase != RunState.Phase.WAVE_1:
		await get_tree().process_frame
	await get_tree().create_timer(3.0).timeout
	_check("клиент видит погасшую свечу", _night.altar.is_lit(0), false)
	_check("остальные горят", _night.altar.get_lit_count(), 4)
	_check("клиент видит пустой флакон", (_night.get_node(^"HolyWater1/Water") as Node3D).visible, false)
	_check("полный флакон полон", (_night.get_node(^"HolyWater0/Water") as Node3D).visible, true)
	_check("лесные враги появились у клиента", _night.get_node(^"Enemies").get_child_count() >= 4, true)


## Чистая церковь и новый забег. По сети забег начинает хост, а время идёт само.
func _open_church(is_manual: bool = true) -> void:
	if _church != null:
		_church.free()
	RunState.reset()
	_killed = 0
	_max_alive = 0
	_church = CHURCH.instantiate()
	add_child(_church)
	_night = _church.get_node(^"Night")
	await _settle()
	if is_manual:
		for node: Node in _church.find_children("*", "", true, false):
			node.set_physics_process(false)
	RunState.start_run()


## Два physics-кадра, чтобы области заметили игроков.
func _settle() -> void:
	for i in 3:
		await get_tree().physics_frame


func _add_player(id: int, at: Vector3) -> StubPlayer:
	var player: StubPlayer = StubPlayer.create(id, at)
	_church.get_node(^"Players").add_child(player)
	return player


func _add_enemy(at: Vector3) -> Enemy:
	var enemy: Enemy = ZOMBIE.instantiate()
	enemy.position = at
	_church.add_child(enemy, true)
	enemy.state = Enemy.State.SLEEPING
	enemy.set_physics_process(false)
	return enemy


func _run(seconds: float, checks_outcome: bool = true, moves_waves: bool = true) -> void:
	for i in roundi(seconds / STEP):
		if RunState.phase == RunState.Phase.RESULTS:
			return
		RunState._process(STEP)
		if RunState.is_night() and moves_waves:
			_night.waves.tick(STEP)
		_night.altar.tick(STEP)
		(_night.get_node(^"Darkness") as Darkness).tick(STEP)
		var alive: Array[Enemy] = _night.waves._get_alive()
		_max_alive = maxi(_max_alive, alive.size()) if RunState.is_night() else 0
		for enemy: Enemy in alive:
			enemy.set_physics_process(false)
			enemy._physics_process(STEP)
		if checks_outcome:
			_night.check_outcome()


func _kill_first() -> void:
	var alive: Array[Enemy] = _night.waves._get_alive()
	if not alive.is_empty():
		var info := DamageInfo.create(9999.0, DamageInfo.Source.OTHER, Vector3.ZERO, Vector3.DOWN)
		alive[0].apply_damage(info)
		_killed += 1


func _check(name_of_check: String, actual: Variant, expected: Variant) -> void:
	if actual != expected:
		_failed += 1
		printerr("НЕ СОШЛОСЬ: %s: получили %s, ждали %s" % [name_of_check, actual, expected])
