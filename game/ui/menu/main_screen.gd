class_name MainScreen
extends VBoxContainer
## Главный экран. Над кнопками пишет, почему мы сюда вернулись, если вернулись не сами.

signal create_pressed
signal search_pressed
signal settings_pressed

@onready var _notice: Label = %Notice
@onready var _create_button: Button = %CreateButton


func _ready() -> void:
	_create_button.pressed.connect(_on_create_pressed)
	(%SearchButton as Button).pressed.connect(search_pressed.emit)
	(%SettingsButton as Button).pressed.connect(settings_pressed.emit)
	(%QuitButton as Button).pressed.connect(get_tree().quit)
	Network.failed.connect(func(_reason: String) -> void: _refresh())
	visibility_changed.connect(_refresh)
	_refresh()


func _on_create_pressed() -> void:
	# Steam отвечает не сразу, второй щелчок создал бы второе лобби.
	_create_button.disabled = true
	_notice.visible = false
	create_pressed.emit()


func _refresh() -> void:
	if not is_visible_in_tree():
		return
	_create_button.disabled = false
	_notice.text = Network.last_reason
	_notice.visible = not Network.last_reason.is_empty()
	Network.last_reason = ""
