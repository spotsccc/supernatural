class_name Playtest
extends CanvasLayer
## Превращает город в пробную сцену: сразу ставит команду на место с нужным снаряжением.
## Лежит в сцене, унаследованной от town.tscn. Работает без лобби и сети.
## Места команды — узлы PlayerSpawns в сцене: куда смотрит метка, туда смотрит и персонаж.

## Что открыть, если запустили сам playtest.tscn: он лишь заготовка, без города и условий.
const DEFAULT_SCENE: String = "res://game/playtest/loot_house.tscn"
const TASK_TIME: float = 15.0
const LEFTOVER_DISTANCE: float = 1.6
const LEFTOVER_GAP: float = 0.45
const LEFTOVERS_IN_ROW: int = 5
const INSIDE_HEIGHT: float = 0.5

@export var setup: PlaytestSetup
## Дом пробы. В церкви не нужен.
@export var house: House

var team: Array[Player] = []

## Обыск дома: сколько было вещей и спящих, сколько секунд команда внутри.
var _items_total: int = 0
var _sleepers: Array[Enemy] = []
var _visit_time: float = 0.0
var _was_inside: bool = false
## Сколько врагов хоть раз поднялось.
var _woken: Dictionary[Enemy, bool] = {}

@onready var _town: Town = get_parent() as Town
@onready var _label: Label = $Label


## Зерно и состав команды нужны городу к его _ready, а он выполняется после нашего.
## Раньше, в _enter_tree, нельзя: при запуске прямо из редактора автозагрузки ещё не готовы.
func _ready() -> void:
	if _town == null:
		set_process(false)
		get_tree().change_scene_to_file.call_deferred(DEFAULT_SCENE)
		return
	RunLoader.begin_playtest()
	for slot: LobbySlot in Lobby.slots:
		slot.clear()
		if slot.index == 0:
			slot.set_human(MultiplayerPeer.TARGET_PEER_SERVER, "Игрок")
		elif slot.index <= setup.bots:
			slot.set_bot(true)
	RunStats.clear()
	RunState.start_run(_pick_seed(), _pick_enemy())
	if setup.place == PlaytestSetup.Place.HOUSE:
		RunState.set_process(false)
	else:
		RunState.skip_to(RunState.Phase.DUSK)
	RunState.phase_changed.connect(_on_phase_changed)
	_show_text("%s\n%s" % [setup.title, setup.task])
	# Человека PlayerSpawner создаёт по этому же сигналу и раньше нас.
	_town.ready.connect(_start, CONNECT_ONE_SHOT)


func _exit_tree() -> void:
	RunState.set_process(true)


func _start() -> void:
	for slot: LobbySlot in Lobby.slots:
		if slot.kind == LobbySlot.Kind.BOT:
			Lobby.bot_needed.emit(slot, null)
	var places: Array[Node] = _town.get_node(^"PlayerSpawns").get_children()
	for node: Node in _town.get_node(^"Players").get_children():
		var player: Player = node as Player
		player.turn_to((places[team.size()] as Node3D).global_rotation.y, 0.0)
		team.append(player)
	_lay_out(PlaytestKit.hand_out(setup.get_loot(Town.STATS), team))
	if setup.place == PlaytestSetup.Place.HOUSE:
		_empty_other_houses()
	else:
		_kill_day_enemies()
	get_tree().create_timer(TASK_TIME, false).timeout.connect(_hide_task)
	RunLoader.reveal_playtest(_town)


func _process(delta: float) -> void:
	if setup.place == PlaytestSetup.Place.HOUSE and not team.is_empty():
		_follow_visit(delta)


func _pick_seed() -> int:
	var picked: int = setup.run_seed if setup.run_seed != 0 else randi()
	# Большой дом есть не при каждом зерне, а без него проба не имеет смысла.
	while house != null and house.name == &"BigHouse" \
			and not TownPlan.create(picked, RunState.StrongEnemy.GHOST, Town.STATS).has_big_house:
		picked += 1
	return picked


func _pick_enemy() -> int:
	match setup.strong_enemy:
		PlaytestSetup.Foe.GHOST:
			return RunState.StrongEnemy.GHOST
		PlaytestSetup.Foe.GOLEM:
			return RunState.StrongEnemy.GOLEM
	return randi() % RunState.StrongEnemy.size()


## Лишнее кладём перед человеком: он решит, что взять и что отдать ботам.
func _lay_out(stacks: Array[ItemStack]) -> void:
	var from: Transform3D = team[0].global_transform
	for i in stacks.size():
		var column: float = i % LEFTOVERS_IN_ROW - (LEFTOVERS_IN_ROW - 1) * 0.5
		var row: float = floorf(float(i) / LEFTOVERS_IN_ROW)
		var offset := Vector3(column * LEFTOVER_GAP, 0.0, -LEFTOVER_DISTANCE - row * LEFTOVER_GAP)
		WorldItemSpawner.drop(get_tree(), stacks[i], from * offset, from.basis.get_euler().y)


## Чужие дома не должны просыпаться от выстрелов и сбивать счёт.
func _empty_other_houses() -> void:
	for node: Node in _town.get_node(^"Enemies").get_children():
		if _is_in_house(node as Node3D):
			_sleepers.append(node as Enemy)
		else:
			node.free()
	for node: Node in _town.get_node(^"Items").get_children():
		if not _is_in_house(node as Node3D) and house.global_position.distance_to((node as Node3D).global_position) > house.bounds.size.length():
			node.free()
	_items_total = _count_items()


func _kill_day_enemies() -> void:
	var enemies: Array[Node] = _town.get_node(^"Enemies").get_children()
	enemies.shuffle()
	var killed: int = enemies.size() if setup.only_strong_enemy else roundi(enemies.size() * setup.day_kills_share)
	for enemy: Node in enemies.slice(0, killed):
		enemy.free()
	if setup.only_strong_enemy:
		var waves: WaveDirector = _town.get_node(^"Night/WaveDirector")
		# Ресурс общий на всю игру, поэтому правим копию.
		waves.stats = waves.stats.duplicate()
		waves.stats.forest_zombies = 0
		waves.stats.forest_ghouls = 0


func _on_phase_changed(phase: RunState.Phase) -> void:
	if setup.only_strong_enemy and phase == RunState.Phase.WAVE_1:
		# Ночь сначала должна составить план волн, она слушает тот же сигнал.
		RunState.skip_to.call_deferred(RunState.Phase.WAVE_3)


## Подложка у надписи по размеру текста, а сама надпись уменьшаться не умеет.
func _show_text(text: String) -> void:
	_label.text = text
	_label.reset_size()


func _hide_task() -> void:
	_show_text(setup.title)


# ---------- Обыск дома ----------

## Итог показываем, только когда человек вышел: счёт перед глазами подсказывал бы, что ещё искать.
func _follow_visit(delta: float) -> void:
	for enemy: Enemy in _sleepers:
		if is_instance_valid(enemy) and enemy.state == Enemy.State.HUNTING:
			_woken[enemy] = true
	var is_inside: bool = _is_in_house(team[0])
	if is_inside:
		_visit_time += delta
	if is_inside != _was_inside:
		_was_inside = is_inside
		_show_text(setup.title if is_inside else "%s\n%s" % [setup.title, get_report()])


func get_report() -> String:
	return "В доме %s · вынесли %d из %d вещей · разбудили %d из %d" % [
		Hud.format_time(_visit_time), _items_total - _count_items(), _items_total, _woken.size(), _sleepers.size()]


## Кучки в доме: на виду и в закрытых сундуках.
func _count_items() -> int:
	var count: int = 0
	for item: Node in get_tree().get_nodes_in_group(WorldItem.GROUP):
		if not item.is_queued_for_deletion() and _is_in_house(item as Node3D):
			count += 1
	for chest: Node in house.find_children("Chest*", "Chest", true, false):
		count += (chest as Chest).stacks.size()
	return count


func _is_in_house(node: Node3D) -> bool:
	return house.contains(node.global_position + Vector3.UP * INSIDE_HEIGHT)
