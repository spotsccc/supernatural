extends WeaponModel
## Кулаки: бьют по очереди правым и левым.

const PUNCH_REACH: Vector3 = Vector3(-0.1, 0.06, -0.3)
const PULL_BACK: Vector3 = Vector3(0.03, -0.02, 0.07)

## В левой руке факел: бьёт только правая.
var is_left_busy: bool = false

var _is_left_next: bool = false
var _punch_tween: Tween

@onready var _hands: Array[Node3D] = [$RightHand, $LeftHand]
@onready var _rests: Array[Vector3] = [_hands[0].position, _hands[1].position]


func play_swing(stats: WeaponStats, _index: int) -> void:
	if _punch_tween != null:
		_punch_tween.kill()
	for i: int in _hands.size():
		_hands[i].position = _rests[i]
	var index: int = 1 if _is_left_next and not is_left_busy else 0
	_is_left_next = not _is_left_next
	var mirror: Vector3 = Vector3(-1.0, 1.0, 1.0) if index == 1 else Vector3.ONE
	var hand: Node3D = _hands[index]
	_punch_tween = create_tween()
	_punch_tween.tween_property(hand, ^"position", _rests[index] + PULL_BACK * mirror, stats.strike_delay * 0.4) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_punch_tween.tween_property(hand, ^"position", _rests[index] + PUNCH_REACH * mirror, stats.strike_delay * 0.6) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_punch_tween.tween_property(hand, ^"position", _rests[index], (stats.fire_interval - stats.strike_delay) * 0.75) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
