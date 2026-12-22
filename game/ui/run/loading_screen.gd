extends ColorRect
## Экран загрузки. Висит, пока город не готов у всех.

@onready var _bar: ProgressBar = %Bar
@onready var _status: Label = %Status


func _process(_delta: float) -> void:
	if not visible:
		return
	_bar.value = RunLoader.get_progress()
	_status.text = "Загружаем город…" if RunLoader.state == RunLoader.State.LOADING else "Ждём остальных…"
