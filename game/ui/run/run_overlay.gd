extends CanvasLayer
## Автозагрузка RunOverlay: экраны поверх забега. Живёт отдельно от сцен,
## поэтому не пропадает, пока меню сменяется городом и обратно.

@onready var _loading: Control = %LoadingScreen
@onready var _results: Control = %ResultsScreen
@onready var _pause: Control = %PauseMenu


func _ready() -> void:
	RunLoader.loading_started.connect(_loading.show)
	RunLoader.run_started.connect(_loading.hide)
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
	_loading.hide()
	_results.hide()
	_pause.hide()
