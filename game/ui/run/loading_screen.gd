extends ColorRect
## Экран загрузки. Висит, пока город не готов у всех, а видеокарта не собрала шейдеры.

## Дольше этого видно, что загрузка долгая. Идущие секунды показывают, что игра не зависла.
const LONG_WAIT: float = 3.0

var _began: int = 0

@onready var _bar: ProgressBar = %Bar
@onready var _status: Label = %Status


func _ready() -> void:
	visibility_changed.connect(_on_visibility_changed)


func _on_visibility_changed() -> void:
	if visible:
		_began = Time.get_ticks_msec()


func _process(_delta: float) -> void:
	if not visible:
		return
	_bar.value = SceneReveal.progress if RunLoader.state == RunLoader.State.RUNNING else RunLoader.get_progress()
	_status.text = _get_status()
	# По часам, а не по delta: долгий кадр движок засчитывает как короткий.
	var waited: float = (Time.get_ticks_msec() - _began) / 1000.0
	if waited > LONG_WAIT:
		_status.text += " %d с" % floori(waited)


func _get_status() -> String:
	match RunLoader.state:
		RunLoader.State.LOADING:
			return "Загружаем город…"
		RunLoader.State.WAITING when not SceneReveal.is_active:
			return "Ждём остальных…"
	return "Готовим картинку…"
