class_name Bell
extends Interactable
## Колокол: сразу начинает ночь, если все живые собрались в церкви.
## Качается у всех, когда ночь началась, даже если её начал таймер.

const SWING_ANGLE: float = 0.6
const SWING_TIME: float = 4.0
const SWING_SPEED: float = 6.0

@export var stats: NightStats

var _swing_left: float = 0.0

@onready var _sound: AudioStreamPlayer3D = $Sound
@onready var _pivot: Node3D = $Pivot


func _ready() -> void:
	hold_time = stats.bell_time
	RunState.phase_changed.connect(_on_phase_changed)
	set_process(false)


func _process(delta: float) -> void:
	_swing_left = maxf(_swing_left - delta, 0.0)
	var fade: float = _swing_left / SWING_TIME
	_pivot.rotation.x = sin((SWING_TIME - _swing_left) * SWING_SPEED) * SWING_ANGLE * fade
	set_process(_swing_left > 0.0)


## Когда кого-то не хватает, подпись остаётся, чтобы было понятно, чего ждёт колокол.
func _get_prompt(_player: Node3D) -> String:
	if RunState.phase != RunState.Phase.DAY and RunState.phase != RunState.Phase.DUSK:
		return ""
	var living: Array[Node3D] = NightPlayers.get_living(get_tree())
	var gathered: int = living.filter(NightPlayers.is_on_grounds).size()
	if gathered < living.size():
		return "Колокол ждёт всех: в церкви %d из %d" % [gathered, living.size()]
	return "Ударить в колокол и начать ночь"


func _interact(_player: Node3D) -> void:
	if NightPlayers.get_living(get_tree()).all(NightPlayers.is_on_grounds):
		RunState.ring_bell()


func _on_phase_changed(phase: RunState.Phase) -> void:
	if phase == RunState.Phase.WAVE_1:
		_swing_left = SWING_TIME
		_sound.play()
		set_process(true)
