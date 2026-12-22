class_name LobbyScreen
extends PanelContainer
## Лобби: название, четыре слота и запуск. Хост управляет, остальные смотрят.

const ROW_SCENE: PackedScene = preload("res://game/ui/menu/lobby_slot_row.tscn")

@onready var _title: Label = %Title
@onready var _title_edit: LineEdit = %TitleEdit
@onready var _hint: Label = %Hint
@onready var _slots: VBoxContainer = %Slots
@onready var _start_button: Button = %StartButton
@onready var _wait: Label = %Wait


func _ready() -> void:
	for slot: LobbySlot in Lobby.slots:
		_slots.add_child(ROW_SCENE.instantiate())
	_title_edit.text_submitted.connect(func(_text: String) -> void: _title_edit.release_focus())
	_title_edit.focus_exited.connect(_on_title_edited)
	(%LeaveButton as Button).pressed.connect(Network.leave)
	_start_button.pressed.connect(RunLoader.start_run)
	Lobby.changed.connect(_refresh)
	visibility_changed.connect(_refresh)


func _on_title_edited() -> void:
	Lobby.set_title(_title_edit.text)
	_title_edit.text = Lobby.title  # пустое название не принимаем


func _refresh() -> void:
	if not is_visible_in_tree() or not Lobby.is_active():
		return
	var is_host: bool = multiplayer.is_server()
	_title.visible = not is_host
	_title.text = Lobby.title
	_title_edit.visible = is_host
	if not _title_edit.has_focus():
		_title_edit.text = Lobby.title
	_start_button.visible = is_host
	_wait.visible = not is_host
	_hint.text = _get_hint(is_host)
	for i in Lobby.slots.size():
		(_slots.get_child(i) as LobbySlotRow).show_slot(Lobby.slots[i], is_host)


func _get_hint(is_host: bool) -> String:
	if not is_host:
		return "Пустые места при запуске займут боты."
	var where: String = "Лобби видно в поиске."
	if not Network.is_using_steam():
		where = "Лобби по IP, адрес для друзей в вашей сети: %s." % _get_local_address()
	return where + " Пустые места при запуске займут боты."


## Адрес компьютера в домашней сети. У игр через интернет адрес другой, его знает роутер.
func _get_local_address() -> String:
	for address: String in IP.get_local_addresses():
		if address.begins_with("192.168.") or address.begins_with("10."):
			return address
	return "127.0.0.1"
