extends CanvasLayer
## Автозагрузка RunOverlay: экраны поверх забега. Живёт отдельно от сцен,
## поэтому не пропадает, пока меню сменяется городом и обратно.

const LOADING_FADE: float = 0.3

var _is_loading: bool = false
## Кто ещё готовится за экраном загрузки. Пока список не пуст, экран висит.
var _holders: Array[Node] = []
var _fade: Tween

@onready var _loading: Control = %LoadingScreen
@onready var _results: Control = %ResultsScreen
@onready var _pause: Control = %PauseMenu


func _ready() -> void:
	RunLoader.loading_started.connect(_set_loading.bind(true))
	RunLoader.run_started.connect(_set_loading.bind(false))
	RunLoader.menu_opened.connect(_hide_all)
	RunStats.finished.connect(_on_run_finished)


## _input, а не _unhandled_input: Esc в забеге первым должно получить меню, а не игрок.
func _input(event: InputEvent) -> void:
	if RunLoader.state != RunLoader.State.RUNNING or _loading.visible or _results.visible:
		return
	if event.is_action_pressed(&"ui_cancel"):
		if _pause.visible:
			_pause.call(&"close")
		else:
			_pause.call(&"open")
		get_viewport().set_input_as_handled()


## Не убирать экран загрузки, пока holder не отпустит его или не исчезнет вместе со сценой.
func hold_loading(holder: Node) -> void:
	if _holders.has(holder):
		return
	_holders.append(holder)
	holder.tree_exiting.connect(release_loading.bind(holder))
	_refresh_loading()


func release_loading(holder: Node) -> void:
	if not _holders.has(holder):
		return
	_holders.erase(holder)
	holder.tree_exiting.disconnect(release_loading.bind(holder))
	_refresh_loading()


func _set_loading(value: bool) -> void:
	_is_loading = value
	_refresh_loading()


## Гаснет плавно, а появляется сразу: за ним уже начинается работа.
func _refresh_loading() -> void:
	if _fade != null:
		_fade.kill()
		_fade = null
	if _is_loading or not _holders.is_empty():
		_loading.modulate.a = 1.0
		_loading.show()
	elif _loading.visible:
		_fade = create_tween()
		_fade.tween_property(_loading, ^"modulate:a", 0.0, LOADING_FADE)
		_fade.tween_callback(_loading.hide)


func _on_run_finished() -> void:
	await get_tree().create_timer(Network.SETTINGS.results_delay).timeout
	# За эти секунды хост мог выйти, и мы уже в меню.
	if RunState.phase != RunState.Phase.RESULTS:
		return
	get_tree().paused = true
	_pause.hide()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_results.call(&"open")


func _hide_all() -> void:
	_set_loading(false)
	_results.hide()
	_pause.hide()
