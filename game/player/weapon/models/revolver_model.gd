extends WeaponModel
## Револьвер. На первых двух этапах стрельбы вместо него старый пистолет, рука общая.

const CYLINDER_STEP: float = TAU / 6.0
const HAMMER_COCKED: float = 0.4  # радианы
const COCK_DELAY: float = 0.09
const COCK_TIME: float = 0.13
const PISTOL_HAND_SHIFT: float = -0.012  # рукоять пистолета чуть впереди рукояти револьвера
const PISTOL_MUZZLE: Vector3 = Vector3(0.0, 0.045, -0.2)
const RELOAD_SPINS: float = 2.0

var _cylinder_angle: float = 0.0
var _cock_tween: Tween

@onready var _revolver: Node3D = $Revolver
@onready var _pistol: Node3D = $Pistol
@onready var _hand: Node3D = $Hand
@onready var _cylinder: Node3D = _revolver.find_child("Cylinder")
@onready var _hammer: Node3D = _revolver.find_child("Hammer")


func _ready() -> void:
	super()
	_hammer.rotation.x = HAMMER_COCKED
	on_stage_changed()


func on_stage_changed() -> void:
	var is_revolver: bool = Weapon.stage == Weapon.Stage.JUICY
	_revolver.visible = is_revolver
	_pistol.visible = not is_revolver
	_hand.position.z = 0.0 if is_revolver else PISTOL_HAND_SHIFT


## Курок бьёт сразу, потом большой палец взводит его, а барабан поворачивается на одну камору.
func play_shot(_interval: float) -> void:
	_drop_hammer()
	_cock_tween.tween_property(_cylinder, ^"rotation:z", CYLINDER_STEP, COCK_TIME).as_relative() \
		.set_delay(COCK_DELAY).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_cylinder_angle = fmod(_cylinder_angle + CYLINDER_STEP, TAU)


func play_dry_click() -> void:
	_drop_hammer()


## Ствол вверх, барабан раскручивается, рывок обратно.
func play_reload(time: float, _is_one_by_one: bool) -> void:
	_start_tween()
	_pose(Vector3(-0.03, -0.07, 0.05), Vector3(38.0, 12.0, 28.0), time * 0.16, Tween.TRANS_BACK, Tween.EASE_OUT)
	_tween.tween_property(_cylinder, ^"rotation:z", TAU * RELOAD_SPINS, time * 0.58) \
		.as_relative().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_pose(Vector3(-0.02, -0.03, 0.02), Vector3(20.0, 6.0, -14.0), time * 0.1, Tween.TRANS_QUAD, Tween.EASE_IN)
	_pose(Vector3.ZERO, Vector3.ZERO, time * 0.16, Tween.TRANS_BACK, Tween.EASE_OUT)


func _drop_hammer() -> void:
	if _cock_tween != null:
		_cock_tween.kill()
	_cylinder.rotation.z = _cylinder_angle
	_hammer.rotation.x = 0.0
	_cock_tween = create_tween().set_parallel()
	_cock_tween.tween_property(_hammer, ^"rotation:x", HAMMER_COCKED, COCK_TIME) \
		.set_delay(COCK_DELAY).set_trans(Tween.TRANS_QUAD)
