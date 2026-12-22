extends Node
## Автозагрузка RunLoader: переход из лобби в забег и обратно, одинаковый для всех.
##
## Старт. Все грузят город на паузе. Хост входит в него последним, когда город уже есть у всех
## клиентов: созданные хостом игроки и враги сразу находят у клиента своё место. Потом хост
## одной командой снимает паузу у всех, и таймер дня идёт одновременно.
## Перед этим каждый за своим экраном загрузки показывает город по частям (SceneReveal).
##
## Возврат. Хост выходит первым: движок сам удаляет у клиентов всё, что создал хост,
## и только после этого клиенты закрывают город.

signal loading_started
## Город загружен у всех, пауза снята.
signal run_started
## Забег позади, открыто меню: лобби, если связь жива, иначе главный экран.
## Приходит и когда пробная сцена началась заново.
signal menu_opened

const TOWN_SCENE: String = "res://game/world/town.tscn"
const MENU_SCENE: String = "res://game/ui/menu/menu.tscn"

enum State { IDLE, LOADING, WAITING, RUNNING }

var state: State = State.IDLE
## Вместо забега открыта пробная сцена (game/playtest): выходим из неё не в меню, а к её началу.
var is_playtest: bool = false
var _town: PackedScene
## Хост: кто из клиентов уже стоит в городе.
var _loaded_peers: Dictionary[int, bool] = {}
var _wait_time: float = 0.0
var _is_playtest_revealed: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	Network.closed.connect(_on_network_closed)


func _process(delta: float) -> void:
	if state == State.LOADING:
		_poll_loading()
	elif state == State.WAITING and multiplayer.is_server():
		_wait_time += delta
		if _wait_time > Network.SETTINGS.load_timeout:
			_drop_missing_players()
		if _get_missing_players().is_empty():
			_enter_town_as_host()


## От 0 до 1, для полосы загрузки.
func get_progress() -> float:
	if state != State.LOADING:
		return 1.0
	var progress: Array = []
	ResourceLoader.load_threaded_get_status(TOWN_SCENE, progress)
	return progress[0]


## Хост: начать забег для всех, кто в лобби.
func start_run() -> void:
	if not multiplayer.is_server() or not Lobby.is_active() or state != State.IDLE:
		return
	_loaded_peers.clear()
	_wait_time = 0.0
	Lobby.begin_run()
	# Зерно уходит раньше команды на загрузку: город при загрузке уже знает, что в нём где.
	RunState.start_run()
	_begin_loading.rpc()


## Пробная сцена запущена прямо из редактора.
func begin_playtest() -> void:
	is_playtest = true
	state = State.RUNNING


## Пробная сцена собрана. При повторном запуске всё уже готово, и ждать нечего.
func reveal_playtest(scene: Node) -> void:
	if _is_playtest_revealed:
		return
	_is_playtest_revealed = true
	get_tree().paused = true
	await _reveal(scene)
	get_tree().paused = false


func _reveal(scene: Node) -> void:
	RunOverlay.hold_loading(scene)
	await SceneReveal.run(scene)
	RunOverlay.release_loading(scene)


func restart_playtest() -> void:
	RunState.reset()
	get_tree().reload_current_scene()
	await get_tree().scene_changed
	get_tree().paused = false
	menu_opened.emit()


## Хост: закончить показ итогов и вернуть всех в лобби.
func return_to_lobby() -> void:
	if not multiplayer.is_server() or state != State.RUNNING:
		return
	if is_playtest:
		restart_playtest()
		return
	await _open_menu()
	# Пока меню открывалось, хост мог нажать «Выйти».
	if Network.is_active():
		_leave_town.rpc()


@rpc("authority", "call_local", "reliable")
func _begin_loading() -> void:
	state = State.LOADING
	get_tree().paused = true
	loading_started.emit()
	ResourceLoader.load_threaded_request(TOWN_SCENE)


func _poll_loading() -> void:
	match ResourceLoader.load_threaded_get_status(TOWN_SCENE):
		ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			return
		ResourceLoader.THREAD_LOAD_LOADED:
			_town = ResourceLoader.load_threaded_get(TOWN_SCENE)
			state = State.WAITING
			if not multiplayer.is_server():
				_enter_town_as_client()
		_:
			Network.leave("Не удалось загрузить город.")


func _enter_town_as_client() -> void:
	get_tree().change_scene_to_packed(_town)
	await get_tree().scene_changed
	# Пока город собирался, хост мог пропасть.
	if state == State.WAITING:
		_report_loaded.rpc_id(1)
		_reveal(get_tree().current_scene)


@rpc("any_peer", "call_remote", "reliable")
func _report_loaded() -> void:
	_loaded_peers[multiplayer.get_remote_sender_id()] = true


func _get_missing_players() -> Array[int]:
	var missing: Array[int] = []
	for slot: LobbySlot in Lobby.slots:
		if slot.kind == LobbySlot.Kind.HUMAN and not slot.is_host() and not _loaded_peers.has(slot.id):
			missing.append(slot.id)
	return missing


func _drop_missing_players() -> void:
	_wait_time = 0.0
	for id: int in _get_missing_players():
		multiplayer.multiplayer_peer.disconnect_peer(id)


func _enter_town_as_host() -> void:
	state = State.RUNNING
	get_tree().change_scene_to_packed(_town)
	await get_tree().scene_changed
	await _reveal(get_tree().current_scene)
	# Пока город показывался, хост мог выйти.
	if Network.is_active() and state == State.RUNNING:
		_start.rpc()


@rpc("authority", "call_local", "reliable")
func _start() -> void:
	state = State.RUNNING
	_town = null
	get_tree().paused = false
	run_started.emit()


@rpc("authority", "call_remote", "reliable")
func _leave_town() -> void:
	_open_menu()


func _open_menu() -> void:
	state = State.IDLE
	_town = null
	RunState.reset()
	get_tree().change_scene_to_file(MENU_SCENE)
	await get_tree().scene_changed
	get_tree().paused = false
	if Network.is_active() and multiplayer.is_server():
		Lobby.end_run()
	menu_opened.emit()


## Хост пропал или мы вышли сами: из любого места возвращаемся в главное меню.
func _on_network_closed(_reason: String) -> void:
	if state == State.IDLE:
		return
	_open_menu()

