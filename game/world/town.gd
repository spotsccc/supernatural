class_name Town
extends Node3D
## Город. По зерну забега выбирает, стоит ли большой дом, и обставляет дома; хост раскладывает
## вещи и спящих. Игроков создаёт хост, PlayerSpawner копирует их клиентам.

const PLAYER_SCENE: PackedScene = preload("res://game/player/player.tscn")
const SPAWN_POINT: Vector3 = Vector3(3.0, 0.1, 86.0)
const STATS: TownStats = preload("res://game/world/town_stats.tres")
## Сцены врагов общие с ночью: днём спят те же, кто ночью приходит.
const NIGHT_STATS: NightStats = preload("res://game/night/night_stats.tres")
const NOTE_TEXT: String = "Записка: «Мясник услышал нас. Винтовка спрятана там, где висит вывеска „%s“»"
## Сколько вещей помещается в сундук.
const CHEST_SIZE: int = 3
const CHEST_SHARE: float = 0.4

## План текущего забега. Известен всем, но вещи и врагов по нему ставит хост.
var plan: TownPlan

var _built_seed: int = -1

@onready var _players: Node3D = $Players
@onready var _enemies: Node3D = $Enemies
@onready var _items: Node3D = $Items
@onready var _houses: Node3D = $Houses
@onready var _big_house: Node3D = $Houses/BigHouse
@onready var _empty_lot: Node3D = $EmptyLot
@onready var _navigation: TownNavigation = $Navigation


func _ready() -> void:
	for scene: PackedScene in [NIGHT_STATS.zombie_scene, NIGHT_STATS.ghoul_scene]:
		($EnemySpawner as MultiplayerSpawner).add_spawnable_scene(scene.resource_path)
	RunState.phase_changed.connect(_on_phase_changed)
	build(RunState.run_seed, RunState.strong_enemy)
	if multiplayer.is_server():
		multiplayer.peer_disconnected.connect(_remove_player)
		_add_player(1)  # сам хост
	else:
		# Клиент загрузил город и просит хост создать ему игрока.
		_request_spawn.rpc_id(1)


func _exit_tree() -> void:
	for node: Node3D in [_big_house, _empty_lot]:
		if not node.is_inside_tree():
			node.free()


## Зерно обычно известно до загрузки города. Если забег начали позже, обставляем заново.
func _on_phase_changed(phase: RunState.Phase) -> void:
	if phase == RunState.Phase.DAY and RunState.run_seed != _built_seed:
		build(RunState.run_seed, RunState.strong_enemy)


## Расставить всё по зерну. Повторный вызов убирает прежнюю расстановку.
func build(run_seed: int, enemy: RunState.StrongEnemy) -> void:
	_built_seed = run_seed
	plan = TownPlan.create(run_seed, enemy, STATS)
	_show(_big_house, _houses, plan.has_big_house)
	_show(_empty_lot, self, not plan.has_big_house)
	_navigation.choose(plan.has_big_house)
	if multiplayer.is_server():
		for node: Node in _items.get_children() + _enemies.get_children():
			node.get_parent().remove_child(node)
			node.queue_free()
		_place_yard_loot()
	for interior: HouseInterior in get_interiors():
		_fill(interior, run_seed)


## Дома этого забега по порядку от старта, большой дом последним.
func get_interiors() -> Array[HouseInterior]:
	var result: Array[HouseInterior] = []
	for house: Node in _houses.get_children():
		result.append(house.get_node(^"Interior") as HouseInterior)
	return result


func _show(node: Node3D, parent: Node, is_shown: bool) -> void:
	if is_shown and not node.is_inside_tree():
		parent.add_child(node)
	elif not is_shown and node.is_inside_tree():
		parent.remove_child(node)


func _fill(interior: HouseInterior, run_seed: int) -> void:
	var order: int = interior.order if interior.order >= 0 else TownPlan.BIG
	var rng: RandomNumberGenerator = TownPlan.house_rng(run_seed, order)
	for side: String in ["SignA", "SignB"]:
		(interior.get_parent().get_node(side) as Label3D).text = interior.title
	var filler := InteriorFiller.new()
	filler.fill(interior, rng)
	var clue: int = plan.clue_houses.find(order)
	if clue >= 0:
		filler.add_clues(plan.strong_enemy, clue == 0, NOTE_TEXT % _title_of(plan.note_target))
	if multiplayer.is_server():
		_place_loot(filler, plan.loot[order])
		_place_sleepers(filler, plan.sleepers[order])


func _title_of(order: int) -> String:
	for interior: HouseInterior in get_interiors():
		if interior.order == order:
			return interior.title
	return ""


func _place_loot(filler: InteriorFiller, stacks: Array) -> void:
	var spots: Array[Vector3] = filler.spots.duplicate()
	for stack: ItemStack in stacks:
		var free: Array[Chest] = filler.chests.filter(func(chest: Chest) -> bool: return chest.stacks.size() < CHEST_SIZE)
		if not free.is_empty() and (spots.is_empty() or filler.rng.randf() < CHEST_SHARE):
			free[filler.rng.randi() % free.size()].stacks.append(stack)
			continue
		var spot: Vector3 = spots.pop_at(filler.rng.randi() % spots.size())
		WorldItemSpawner.drop(get_tree(), stack, spot, filler.rng.randf() * TAU)


## Топоры во дворах у старта: лежат на колодах до первого дома.
func _place_yard_loot() -> void:
	var stumps: Array[Node] = $Yards/StartAxes.get_children()
	for i in plan.yard_loot.size():
		var spot: Marker3D = stumps[i % stumps.size()].find_children("Loot*", "Marker3D", false, false)[0]
		WorldItemSpawner.drop(get_tree(), plan.yard_loot[i], spot.global_position, i * 1.3)


func _place_sleepers(filler: InteriorFiller, counts: Vector2i) -> void:
	for i in counts.x + counts.y:
		var scene: PackedScene = NIGHT_STATS.zombie_scene if i < counts.x else NIGHT_STATS.ghoul_scene
		var enemy: Node3D = scene.instantiate()
		enemy.position = filler.sleep_points[i]
		enemy.rotation.y = filler.rng.randf() * TAU
		_enemies.add_child(enemy, true)
		if enemy is Enemy:
			(enemy as Enemy).state = Enemy.State.SLEEPING


@rpc("any_peer", "call_remote", "reliable")
func _request_spawn() -> void:
	_add_player(multiplayer.get_remote_sender_id())


func _add_player(id: int) -> void:
	var player: Node3D = PLAYER_SCENE.instantiate()
	player.name = str(id)
	player.position = SPAWN_POINT + Vector3(_players.get_child_count() * 1.5, 0.0, 0.0)
	_players.add_child(player, true)


func _remove_player(id: int) -> void:
	var player: Node = _players.get_node_or_null(str(id))
	if player != null:
		player.queue_free()
