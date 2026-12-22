extends ColorRect
## Меню по Esc. Игру не останавливает: остальные продолжают играть.

@onready var _buttons: PanelContainer = %Buttons
@onready var _settings: SettingsPanel = %SettingsPanel
@onready var _warning: Label = %Warning


func _ready() -> void:
	(%ResumeButton as Button).pressed.connect(close)
	(%SettingsButton as Button).pressed.connect(_show_settings.bind(true))
	(%LeaveButton as Button).pressed.connect(_leave)
	_settings.closed.connect(_show_settings.bind(false))


func open() -> void:
	_warning.text = "Вы хост: без вас игра закончится у всех." if multiplayer.is_server() \
		else "Вернуться в эту игру будет нельзя."
	if RunLoader.is_playtest:
		_warning.text = ""
		(%LeaveButton as Button).text = "Начать заново"
	_show_settings(false)
	visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func close() -> void:
	if _settings.visible:
		Settings.save()
	visible = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _leave() -> void:
	if RunLoader.is_playtest:
		RunLoader.restart_playtest()
	else:
		Network.leave()


func _show_settings(is_open: bool) -> void:
	_settings.visible = is_open
	_buttons.visible = not is_open
