extends Node
## Забег одного человека с тремя ботами до самого финала, на тестовой церкви с настоящими врагами.
## Днём команда собирает оружие и идёт в церковь, потом колокол и вся ночь.
## Человек за себя не воюет: ночь держат боты. Победа или поражение, здесь неважно.
## Аргумент verbose печатает ход ночи.

const CHURCH: PackedScene = preload("res://game/night/test/test_church.tscn")
const PLAYER_SCENE: PackedScene = preload("res://game/player/player.tscn")
const START: Vector3 = Vector3(0.0, 0.05, 30.0)
const HUMAN_PLACE: Vector3 = Vector3(0.0, 0.05, -4.0)
const DAY_ENEMIES: int = 14
const NIGHT_LIMIT: float = 370.0

var _failed: int = 0
var _church: Node3D
var _team: Array[Player] = []


func _ready() -> void:
	_church = CHURCH.instantiate()
	add_child(_church)
	await TestNavigation.bake(_church)
	RunState.start_run()
	for i in 4:
		var player: Player = PLAYER_SCENE.instantiate()
		player.name = str(1 if i == 0 else -i - 1)
		player.position = START + Vector3(i * 1.5, 0.0, 0.0)
		_church.get_node(^"Players").add_child(player)
		_team.append(player)
		if i > 0:
			Bots.add_brain(player)
	_drop_loot()
	_add_day_enemies()
	await _wait(12.0)
	for bot: Player in _team.slice(1):
		_check("бот %s вооружился" % bot.name, bot.inventory.gun != null and bot.inventory.melee != null, true)
	await _walk_to_church()
	_check("все живые в церкви", _team.all(NightPlayers.is_on_grounds), true)
	(_church.get_node(^"Night/Bell0") as Bell).interact(_team[0], false)
	_check("колокол начал ночь", RunState.phase, RunState.Phase.WAVE_1)

	var is_verbose: bool = "verbose" in OS.get_cmdline_user_args()
	while RunState.phase != RunState.Phase.RESULTS and RunState.night_time < NIGHT_LIMIT:
		await _wait(10.0)
		if is_verbose:
			_print_state()
	_check("забег дошёл до финала", RunState.phase, RunState.Phase.RESULTS)
	print("Забег с ботами: %s, итог %s на %d-й секунде ночи" % [
		"всё сошлось" if _failed == 0 else "ошибок %d" % _failed,
		RunState.Outcome.keys()[RunState.outcome], roundi(RunState.night_time)])
	get_tree().quit(mini(_failed, 1))


## У каждого бота под ногами своя кучка: сами они ничего не ищут.
func _drop_loot() -> void:
	var guns: Array[StringName] = [&"revolver", &"shotgun", &"revolver"]
	for i in guns.size():
		var at: Vector3 = _team[i + 1].position + Vector3(0.0, 0.0, 2.0)
		_drop(guns[i], at, 1)
		_drop(&"axe", at + Vector3(0.4, 0.0, 0.4), 1)
		var ammo: StringName = StringName("ammo_" + guns[i])
		for pile in 2:
			_drop(ammo, at + Vector3(-0.4 + 0.8 * pile, 0.0, -0.5), Items.get_data(ammo).stack_size)


## Столько врагов команда не успела убить днём: ночью они придут вместе с лесными.
func _add_day_enemies() -> void:
	for i in DAY_ENEMIES:
		var scene: PackedScene = EnemyArena.GHOUL if i % 3 == 0 else EnemyArena.ZOMBIE
		var enemy: Enemy = scene.instantiate()
		enemy.position = Vector3(-24.0 + i * 4.0, 0.0, 65.0)
		enemy.state = Enemy.State.SLEEPING
		_church.add_child(enemy, true)


func _drop(id: StringName, at: Vector3, count: int) -> void:
	WorldItemSpawner.drop(get_tree(), ItemStack.create(id, count), Vector3(at.x, 0.06, at.z))


## Человека ведут нажатия клавиш, прямо через ворота к алтарю.
func _walk_to_church() -> void:
	_team[0].rotation.y = 0.0
	Input.action_press(&"move_forward")
	while _team[0].global_position.z > HUMAN_PLACE.z:
		await get_tree().physics_frame
	Input.action_release(&"move_forward")
	await _wait(5.0)


func _print_state() -> void:
	var enemies: Array[Node] = get_tree().get_nodes_in_group(Enemy.GROUP).filter(
		func(node: Node) -> bool: return (node as Enemy).is_alive())
	var altar: Altar = get_tree().get_first_node_in_group(Altar.GROUP)
	var parts: PackedStringArray = []
	for player: Player in _team:
		var brain: BotBrain = player.get_node_or_null(^"BotBrain") as BotBrain
		var gun: ItemStack = player.inventory.gun
		parts.append("%s: %d%s %s %s" % [player.name, player.vitals.health,
			"†" if player.vitals.is_dead else ("↓" if player.vitals.is_downed else ""),
			"-" if brain == null else BotBrain.Job.keys()[brain.job],
			"" if gun == null else "%d+%d" % [gun.loaded, player.inventory.count_of(StringName("ammo_" + gun.id))]])
	print("%3d с, врагов %d, свечей %d | %s" % [
		RunState.night_time, enemies.size(), altar.get_lit_count(), " | ".join(parts)])


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds, true, true).timeout


func _check(name_of_check: String, actual: Variant, expected: Variant) -> void:
	if actual != expected:
		_failed += 1
		printerr("НЕ СОШЛОСЬ: %s: получили %s, ждали %s" % [name_of_check, actual, expected])
