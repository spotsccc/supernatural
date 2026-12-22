extends Node
## Автозагрузка RunStats: итоги забега. Считает хост, в конце рассылает всем.
## Убийства записывает сам по сигналу врага. Подъём напарника сообщает игрок: add_revive().

## Приходит у всех: итоги готовы.
signal finished

## Имена и убийства по номеру слота. Если игрока сменил бот, счёт слота продолжается.
var names: PackedStringArray = []
var kills: PackedInt32Array = []
## Кто кого поднял: пары номеров слотов [спасатель, поднятый].
var revives: Array[Vector2i] = []
## Сколько секунд длился забег.
var duration: float = 0.0


func _ready() -> void:
	get_tree().node_added.connect(_on_node_added)
	RunLoader.loading_started.connect(clear)
	RunState.run_finished.connect(_on_run_finished)


func _process(delta: float) -> void:
	if RunState.phase != RunState.Phase.LOBBY and RunState.phase != RunState.Phase.RESULTS:
		duration += delta


## Хост: id — имена нод игроков в Players.
func add_kill(attacker_id: int) -> void:
	var slot: LobbySlot = Lobby.find_slot(attacker_id)
	if multiplayer.is_server() and slot != null:
		kills[slot.index] += 1


## Хост: rescuer_id поднял rescued_id.
func add_revive(rescuer_id: int, rescued_id: int) -> void:
	var rescuer: LobbySlot = Lobby.find_slot(rescuer_id)
	var rescued: LobbySlot = Lobby.find_slot(rescued_id)
	if multiplayer.is_server() and rescuer != null and rescued != null:
		revives.append(Vector2i(rescuer.index, rescued.index))


## Начать счёт заново для тех, кто сейчас в слотах.
func clear() -> void:
	names.clear()
	for slot: LobbySlot in Lobby.slots:
		names.append(slot.display_name)
	kills.resize(Lobby.slots.size())
	kills.fill(0)
	revives.clear()
	duration = 0.0


func _on_node_added(node: Node) -> void:
	var enemy: Enemy = node as Enemy
	if enemy != null and multiplayer.is_server() and not enemy.died.is_connected(_on_enemy_died):
		enemy.died.connect(_on_enemy_died)


func _on_enemy_died(_enemy: Enemy, info: DamageInfo) -> void:
	if info != null:
		add_kill(info.attacker_id)


func _on_run_finished(_outcome: RunState.Outcome) -> void:
	if multiplayer.is_server():
		_receive.rpc(names, kills, revives, duration)


@rpc("authority", "call_local", "reliable")
func _receive(p_names: PackedStringArray, p_kills: PackedInt32Array, p_revives: Array, p_duration: float) -> void:
	names = p_names
	kills = p_kills
	revives.assign(p_revives)
	duration = p_duration
	finished.emit()
