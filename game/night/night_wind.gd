class_name NightWind
extends AudioStreamPlayer
## Ветер всю ночь, у каждого игрока свой. Нарастает и стихает плавно.

const FADE_TIME: float = 4.0

@export var loudness_db: float = -6.0

var _power: float = 0.0


func _process(delta: float) -> void:
	_power = move_toward(_power, 1.0 if RunState.is_night() else 0.0, delta / FADE_TIME)
	volume_db = loudness_db + linear_to_db(maxf(_power, 0.001))
	if (_power > 0.0) != playing:
		playing = _power > 0.0
