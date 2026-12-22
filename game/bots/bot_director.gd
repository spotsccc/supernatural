class_name BotDirector
extends CanvasLayer
## Автозагрузка Bots: даёт персонажам мозги и передаёт им приказы игроков.
## Ботов ведёт хост. Клиенты видят их как обычных игроков, а нажатие кнопки присылают хосту.
## Одна кнопка (bot_order) по очереди говорит всем ботам «за мной» и «стой здесь».

enum Order { NONE, FOLLOW, STAY }

const TOAST_TIME: float = 2.0
const TOAST_FADE: float = 0.4
## Предмет считаем подарком, если игрок бросил его, глядя на бота, а бот рядом.
const GIFT_DROP_DISTANCE: float = 1.8
const GIFT_BOT_DISTANCE: float = 5.0
const GIFT_ANGLE: float = 40.0
## Снятое оружие ложится точно на место поднятого. Это обмен, а не подарок.
const SAME_PLACE: float = 0.05

## Хост: кто последним сказал «за мной». null — каждый бот идёт за ближайшим.
var caller: Player

## Хост.
var _order: Order = Order.NONE
var _stay_points: Dictionary[int, Vector3] = {}
## Хост: номер объекта предмета и имя бота, которому его дали.
var _gifts: Dictionary[int, StringName] = {}
var _toast_tween: Tween

@onready var _toast: Label = $Toast


func _ready() -> void:
	_toast.modulate.a = 0.0
	Lobby.bot_needed.connect(_on_bot_needed)
	RunState.phase_changed.connect(_on_phase_changed)
	get_tree().node_added.connect(_on_node_added)


func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed(&"bot_order") or event.is_echo() or not _is_local_player_living():
		return
	if multiplayer.is_server():
		_toggle_order()
	else:
		_toggle_order.rpc_id(1)


## Хост: дать персонажу мозг. Для тестов и сцен без лобби.
func add_brain(player: Player) -> BotBrain:
	var brain := BotBrain.new()
	brain.setup(self)
	player.add_child(brain)
	return brain


## Где боту велели стоять, или null.
func get_stay_point(player: Player) -> Variant:
	return _stay_points.get(player.name.to_int()) if _order == Order.STAY else null


func is_gift_for(item: WorldItem, player: Player) -> bool:
	return _gifts.get(item.get_instance_id(), &"") == player.name


# ---------- Хост ----------

func _on_bot_needed(slot: LobbySlot, character: Node3D) -> void:
	if character == null:
		var spawner: PlayerSpawner = get_tree().current_scene.get_node(^"PlayerSpawner")
		add_brain(spawner.spawn_player(slot.id, slot.index))
		return
	var player: Player = character as Player
	if caller == player:
		caller = null
	_hand_over.rpc(player.get_path(), str(slot.id), slot.display_name)
	add_brain(player)


## Имя персонажа — это id его хозяина, поэтому оно меняется у всех сразу.
@rpc("authority", "call_local", "reliable")
func _hand_over(path: NodePath, new_name: String, new_display_name: String) -> void:
	var player: Player = get_node_or_null(path) as Player
	if player != null:
		player.hand_over_to_bot(new_name, new_display_name)


@rpc("any_peer", "call_remote", "reliable")
func _toggle_order() -> void:
	if not multiplayer.is_server():
		return
	var id: int = multiplayer.get_remote_sender_id()
	give_order(_find_player(1 if id == 0 else id), Order.FOLLOW if _order == Order.STAY else Order.STAY)


## Хост: приказ всем ботам от этого игрока.
func give_order(from: Player, order: Order) -> void:
	if from == null or from.vitals.is_dead:
		return
	_order = order
	_stay_points.clear()
	caller = from if order == Order.FOLLOW else null
	if order == Order.STAY:
		for node: Node in get_tree().get_nodes_in_group(BotBrain.GROUP):
			var bot: Player = node.get_parent() as Player
			_stay_points[bot.name.to_int()] = bot.global_position
	_show_order.rpc(order)


## Ночь отменяет приказ, данный днём: бота, забытого в городе, убила бы Тьма.
func _on_phase_changed(phase: RunState.Phase) -> void:
	if phase in [RunState.Phase.LOBBY, RunState.Phase.DAY, RunState.Phase.WAVE_1]:
		_order = Order.NONE
		_stay_points.clear()
		_gifts.clear()
		caller = null


## Игрок отдаёт вещь боту обычной кнопкой «выбросить»: бросает её, глядя на бота.
func _on_node_added(node: Node) -> void:
	var item: WorldItem = node as WorldItem
	if item == null or not multiplayer.is_server() or get_tree().get_nodes_in_group(BotBrain.GROUP).is_empty():
		return
	for lying: Node in get_tree().get_nodes_in_group(WorldItem.GROUP):
		if lying != item and (lying as Node3D).global_position.distance_to(item.global_position) < SAME_PLACE:
			return
	for other: Node in get_tree().get_nodes_in_group(Player.GROUP):
		var giver: Player = other as Player
		if giver == null or giver.name.to_int() < 0 or not giver.vitals.is_active() \
				or giver.global_position.distance_to(item.global_position) > GIFT_DROP_DISTANCE:
			continue
		var bot: Player = _find_bot_in_view(giver)
		if bot != null:
			_gifts[item.get_instance_id()] = bot.name
			return


func _find_bot_in_view(giver: Player) -> Player:
	var best: Player = null
	var best_angle: float = GIFT_ANGLE
	for node: Node in get_tree().get_nodes_in_group(BotBrain.GROUP):
		var bot: Player = node.get_parent() as Player
		var offset: Vector3 = BotMover.flat(bot.global_position - giver.global_position)
		var angle: float = rad_to_deg(offset.angle_to(-giver.global_basis.z))
		if bot.vitals.is_active() and offset.length() <= GIFT_BOT_DISTANCE and angle < best_angle:
			best = bot
			best_angle = angle
	return best


func _find_player(id: int) -> Player:
	for node: Node in get_tree().get_nodes_in_group(Player.GROUP):
		if node.name == str(id):
			return node as Player
	return null


# ---------- Показ у всех ----------

@rpc("authority", "call_local", "reliable")
func _show_order(order: Order) -> void:
	if order == Order.STAY:
		_toast.text = "Боты: стоим здесь"
	else:
		_toast.text = "Боты: к алтарю" if RunState.is_night() else "Боты: идём за тобой"
	if _toast_tween != null:
		_toast_tween.kill()
	_toast.modulate.a = 1.0
	_toast_tween = create_tween()
	_toast_tween.tween_interval(TOAST_TIME)
	_toast_tween.tween_property(_toast, ^"modulate:a", 0.0, TOAST_FADE)


func _is_local_player_living() -> bool:
	if RunState.phase == RunState.Phase.LOBBY or RunState.phase == RunState.Phase.RESULTS:
		return false
	var me: Player = _find_player(multiplayer.get_unique_id())
	return me != null and not me.vitals.is_dead
