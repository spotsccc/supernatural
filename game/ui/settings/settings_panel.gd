class_name SettingsPanel
extends PanelContainer
## Экран настроек. Один и тот же в главном меню и в паузе.

signal closed

@onready var _sensitivity: HSlider = %Sensitivity
@onready var _sensitivity_value: Label = %SensitivityValue
@onready var _volume: HSlider = %Volume
@onready var _volume_value: Label = %VolumeValue
@onready var _fullscreen: Button = %Fullscreen


func _ready() -> void:
	_sensitivity.value_changed.connect(_on_sensitivity_changed)
	_volume.value_changed.connect(_on_volume_changed)
	_fullscreen.toggled.connect(_on_fullscreen_toggled)
	(%BackButton as Button).pressed.connect(close)
	visibility_changed.connect(_refresh)
	_refresh()


func close() -> void:
	Settings.save()
	closed.emit()


func _refresh() -> void:
	_sensitivity.set_value_no_signal(Settings.sensitivity)
	_volume.set_value_no_signal(Settings.volume)
	_fullscreen.set_pressed_no_signal(Settings.is_fullscreen)
	_show_values()


func _on_sensitivity_changed(value: float) -> void:
	Settings.sensitivity = value
	_show_values()


func _on_volume_changed(value: float) -> void:
	Settings.volume = value
	_show_values()


func _on_fullscreen_toggled(is_on: bool) -> void:
	Settings.is_fullscreen = is_on
	_show_values()


func _show_values() -> void:
	_fullscreen.text = "Вкл" if Settings.is_fullscreen else "Выкл"
	_sensitivity_value.text = "%.2f" % Settings.sensitivity
	_volume_value.text = "%d%%" % roundi(Settings.volume * 100.0)
