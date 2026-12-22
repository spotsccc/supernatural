class_name LobbySlotRow
extends PanelContainer
## Один слот лобби. Хосту показывает кнопку «Добавить бота» или «Убрать бота».

const EMPTY_ALPHA: float = 0.5

@onready var _number: Label = %Number
@onready var _name: Label = %Name
@onready var _tag: Label = %Tag
@onready var _bot_button: Button = %BotButton

var _slot: LobbySlot


func _ready() -> void:
	_bot_button.pressed.connect(_on_bot_pressed)


func show_slot(slot: LobbySlot, can_edit: bool) -> void:
	_slot = slot
	var is_empty: bool = slot.kind == LobbySlot.Kind.EMPTY
	_number.text = str(slot.index + 1)
	_name.text = "Свободно" if is_empty else slot.display_name
	_name.modulate.a = EMPTY_ALPHA if is_empty else 1.0
	_tag.text = _get_tag(slot)
	_bot_button.visible = can_edit and slot.kind != LobbySlot.Kind.HUMAN
	_bot_button.text = "Добавить бота" if is_empty else "Убрать бота"


func _get_tag(slot: LobbySlot) -> String:
	var tags: PackedStringArray = []
	if slot.is_host():
		tags.append("Хост")
	if slot.kind == LobbySlot.Kind.HUMAN and slot.id == multiplayer.get_unique_id():
		tags.append("Вы")
	return " · ".join(tags)


func _on_bot_pressed() -> void:
	if _slot.kind == LobbySlot.Kind.EMPTY:
		Lobby.add_bot(_slot.index)
	else:
		Lobby.remove_bot(_slot.index)
