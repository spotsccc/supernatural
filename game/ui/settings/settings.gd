extends Node
## Автозагрузка Settings: личные настройки игрока. Хранятся на его компьютере, по сети не ходят.

const FILE_PATH: String = "user://settings.cfg"
const SECTION: String = "settings"
const MASTER_BUS: int = 0

## Множитель к обычной скорости мыши.
var sensitivity: float = 1.0:
	set(value):
		sensitivity = value
		get_tree().call_group(&"players", &"set", &"mouse_sensitivity", _get_radians_per_pixel())
var volume: float = 0.8:
	set(value):
		volume = value
		AudioServer.set_bus_volume_linear(MASTER_BUS, value)
var is_fullscreen: bool = false:
	set(value):
		is_fullscreen = value
		get_window().mode = Window.MODE_FULLSCREEN if value else Window.MODE_WINDOWED

## Скорость мыши при множителе 1, как в сцене игрока.
var _base_sensitivity: float = 0.0022


func _ready() -> void:
	get_tree().node_added.connect(_on_node_added)
	var file := ConfigFile.new()
	file.load(FILE_PATH)  # файла может не быть, тогда остаются значения по умолчанию
	sensitivity = file.get_value(SECTION, "sensitivity", sensitivity)
	volume = file.get_value(SECTION, "volume", volume)
	# Окно трогаем, только если игрок сам включал полный экран: иначе сбили бы ключи запуска.
	if file.get_value(SECTION, "fullscreen", false):
		is_fullscreen = true


func save() -> void:
	var file := ConfigFile.new()
	file.set_value(SECTION, "sensitivity", sensitivity)
	file.set_value(SECTION, "volume", volume)
	file.set_value(SECTION, "fullscreen", is_fullscreen)
	file.save(FILE_PATH)


func _get_radians_per_pixel() -> float:
	return _base_sensitivity * sensitivity


func _on_node_added(node: Node) -> void:
	var player: Player = node as Player
	if player != null:
		player.mouse_sensitivity = _get_radians_per_pixel()
