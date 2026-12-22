class_name Candle
extends Interactable
## Одна свеча алтаря. Горит она или нет, решает алтарь, здесь только вид и зажигание.

const LIGHT_ENERGY: float = 1.1
## Насколько сильно дрожит пламя в покое и когда свечу гасят.
const CALM_FLICKER: float = 0.08
const THREAT_FLICKER: float = 0.55
const OUT_SOUNDS: Array[AudioStream] = [
	preload("res://game/night/sounds/candle_out_1.wav"), preload("res://game/night/sounds/candle_out_2.wav"),
	preload("res://game/night/sounds/candle_out_3.wav"),
]

var _altar: Altar
var _index: int = 0
var _is_lit: bool = false
var _is_threatened: bool = false
var _time: float = 0.0

@onready var _sound: AudioStreamPlayer3D = $OutSound
@onready var _flame: Node3D = $Flame
@onready var _light: OmniLight3D = $Flame/Light


func setup(altar: Altar, index: int, light_time: float) -> void:
	_altar = altar
	_index = index
	hold_time = light_time
	_time = index * 1.7  # чтобы свечи не дрожали в такт
	_flame.visible = false


## Возвращает true, если свеча погасла или зажглась.
func show_state(is_lit: bool, is_threatened: bool) -> bool:
	var has_changed: bool = is_lit != _is_lit
	_is_lit = is_lit
	_is_threatened = is_threatened
	_flame.visible = is_lit
	if has_changed and not is_lit:
		_sound.stream = OUT_SOUNDS.pick_random()
		_sound.play()
	return has_changed


func _process(delta: float) -> void:
	if not _is_lit:
		return
	_time += delta * (2.5 if _is_threatened else 1.0)
	var wave: float = 0.5 + 0.25 * (sin(_time * 7.3) + sin(_time * 11.9 + 1.0))
	var power: float = 1.0 - wave * (THREAT_FLICKER if _is_threatened else CALM_FLICKER)
	_flame.scale = Vector3(1.0, power, 1.0)
	_light.light_energy = LIGHT_ENERGY * power


func _get_prompt(_player: Node3D) -> String:
	return "" if _altar.is_lit(_index) else "Зажечь свечу"


func _interact(_player: Node3D) -> void:
	_altar.light(_index)
