extends ColorRect
## Итоги забега: чем закончилось, сколько длилось, кто сколько убил и кто кого поднял.
## В лобби всех возвращает хост кнопкой или сам таймер, чтобы команда не застряла без хоста.

@onready var _title: Label = %Title
@onready var _subtitle: Label = %Subtitle
@onready var _table: GridContainer = %Table
@onready var _revives: Label = %Revives
@onready var _return_button: Button = %ReturnButton
@onready var _countdown: Label = %Countdown

var _time_left: float = 0.0


func _ready() -> void:
	_return_button.pressed.connect(_return)


func _process(delta: float) -> void:
	if not visible or _time_left <= 0.0:
		return
	_time_left -= delta
	_countdown.text = "%s через %d с" % [
		"Возврат в лобби" if multiplayer.is_server() else "Хост вернёт всех в лобби, самое позднее",
		ceili(maxf(_time_left, 0.0)),
	]
	if _time_left <= 0.0:
		_return()


func open() -> void:
	_time_left = Network.SETTINGS.results_timeout
	_return_button.visible = multiplayer.is_server()
	_return_button.disabled = false
	if RunLoader.is_playtest:
		# Пробу разглядывают сколько нужно, поэтому сама она не перезапускается.
		_time_left = 0.0
		_countdown.text = ""
		_return_button.text = "Начать заново"
	var is_victory: bool = RunState.outcome == RunState.Outcome.VICTORY
	_title.text = "Рассвет" if is_victory else "Город забрал вас"
	_subtitle.text = "%s · %s" % ["Победа" if is_victory else "Поражение", _format_time(RunStats.duration)]
	_fill_table()
	_fill_revives()
	visible = true


func _return() -> void:
	if multiplayer.is_server():
		_return_button.disabled = true
		RunLoader.return_to_lobby()


func _fill_table() -> void:
	for cell: Node in _table.get_children():
		_table.remove_child(cell)
		cell.queue_free()
	_add_row(["", "Убийства", "Поднял"], &"Hint")
	for i in RunStats.names.size():
		var saved: int = RunStats.revives.filter(func(pair: Vector2i) -> bool: return pair.x == i).size()
		_add_row([RunStats.names[i], str(RunStats.kills[i]), str(saved)], &"")


func _add_row(texts: Array[String], variation: StringName) -> void:
	for i in texts.size():
		var label := Label.new()
		label.text = texts[i]
		label.theme_type_variation = variation
		if i == 0:
			label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		else:
			label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		_table.add_child(label)


## «Анна → Пётр ×2»: кто кого поднял и сколько раз.
func _fill_revives() -> void:
	var counts: Dictionary[Vector2i, int] = {}
	for pair: Vector2i in RunStats.revives:
		counts[pair] = counts.get(pair, 0) + 1
	var lines: PackedStringArray = []
	for pair: Vector2i in counts:
		var times: String = " ×%d" % counts[pair] if counts[pair] > 1 else ""
		lines.append("%s → %s%s" % [RunStats.names[pair.x], RunStats.names[pair.y], times])
	_revives.text = "Никого не пришлось поднимать." if lines.is_empty() else "Кто кого поднял: " + ", ".join(lines)


func _format_time(seconds: float) -> String:
	var total: int = floori(seconds)
	return "%d мин %02d с" % [floori(total / 60.0), total % 60]
