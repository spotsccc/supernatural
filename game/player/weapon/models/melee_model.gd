class_name MeleeModel
extends WeaponModel
## Топор и пила-дубинка: замах, удар наискось и возврат. Попали — лезвие на миг застревает.

## Куда уходит оружие в конце замаха и в конце удара. Поворот в градусах.
@export var windup_pose: Vector3 = Vector3(0.1, 0.16, 0.08)
@export var windup_tilt: Vector3 = Vector3(48.0, -12.0, -22.0)
@export var strike_pose: Vector3 = Vector3(-0.2, -0.08, -0.16)
@export var strike_tilt: Vector3 = Vector3(-58.0, 24.0, 26.0)
## Какую долю времени до удара занимает замах. Остальное — сам удар, он резкий.
@export_range(0.1, 0.95) var windup_share: float = 0.7
## Сколько лезвие торчит в цели, в секундах.
@export var stuck_time: float = 0.09

const WRIST_SHARE: float = 0.6  # какую часть наклона гасит кисть

var _recover_time: float = 0.4

@onready var _hand: Node3D = $Rig/Hand
@onready var _hand_tilt: float = _hand.rotation.x


## Предплечье остаётся внизу, а не взлетает вместе с топорищем: наклон гасит кисть.
func _process(_delta: float) -> void:
	_hand.rotation.x = _hand_tilt - rotation.x * WRIST_SHARE


func play_swing(stats: WeaponStats) -> void:
	_recover_time = (stats.fire_interval - stats.strike_delay) * 0.6
	_start_tween()
	_pose(windup_pose, windup_tilt, stats.strike_delay * windup_share, Tween.TRANS_CUBIC, Tween.EASE_OUT)
	_pose(strike_pose, strike_tilt, stats.strike_delay * (1.0 - windup_share) * 1.5, Tween.TRANS_QUAD, Tween.EASE_IN)
	_pose(Vector3.ZERO, Vector3.ZERO, _recover_time, Tween.TRANS_CUBIC, Tween.EASE_IN_OUT)


## Удар обрывается там, где лезвие встретило цель.
func play_strike() -> void:
	_start_tween()
	_tween.tween_interval(stuck_time)
	_pose(Vector3.ZERO, Vector3.ZERO, _recover_time, Tween.TRANS_BACK, Tween.EASE_OUT)
