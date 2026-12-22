class_name HandTorch
extends Node3D
## Факел игрока: светит во все стороны на пару метров и будит спящих, если задержаться рядом.
## Свет висит у груди и не зависит от наклона головы, поэтому не уходит в пол и в стены.
## Горит ли факел, рассылает Player. Кого факел разбудил, решает у хоста TorchSense врага.

const GROUP: StringName = &"torches"
## Расстояние до спящего меряем от груди: так неважно, куда игрок повёрнут и куда смотрит.
const CHEST_HEIGHT: float = 1.2
## Свет держим чуть ниже глаз.
const BELOW_EYES: float = 0.12
const EQUIP_TIME: float = 0.22
## Руки заняты оружием: факел висит на лямке, ниже и левее.
const STRAPPED_POSE := Vector3(-0.1, -0.05, 0.02)
## У напарника тот же факел за левым плечом, иначе он висел бы в воздухе.
const STRAPPED_POSE_MATE := Vector3(0.28, 0.06, 0.62)
const POSE_SPEED: float = 1.2
## Сколько секунд после последнего сигнала ещё считаем, что свет кого-то будит.
const WARNING_TIME: float = 0.2
## Вплотную к стене огонь выжигал бы её добела, поэтому свет убавляется, как если бы глаза привыкли.
## Ближе WALL_NEAR метров остаётся доля WALL_DIMMING, дальше WALL_FAR свет обычный.
const WALL_NEAR: float = 0.35
const WALL_FAR: float = 1.0
const WALL_DIMMING: float = 0.5
const DIMMING_SPEED: float = 2.5
const WALL_LAYER: int = 1
## Каждый огонь считается на всех точках внутри своего радиуса, и четыре факела рядом роняли частоту кадров.
## У чужих радиусы меньше: слабому свету хватает самого напарника, основному — круга под ногами.
const MATE_RANGE: float = 2.8
const MATE_HAND_RANGE: float = 1.7
## Малый радиус темнит края тела, поэтому сам свет ярче.
const MATE_HAND_ENERGY: float = 1.0

var is_lit: bool = false:
	set = _set_lit
## Обе руки держат ружьё или пилу, факел в руку не взять.
var is_strapped: bool = false

var _warning_left: float = 0.0
var _head: Node3D
var _view: WeaponModel
var _view_rest: Vector3
var _flame: Node3D
var _hand: Node3D
var _is_mine: bool = false

@onready var _light: FlameLight = $Light
## Руки, оружие и тела игроков у самого огня выгорали бы добела, поэтому их освещает отдельный слабый свет.
@onready var _hand_light: OmniLight3D = $HandLight


func _ready() -> void:
	add_to_group(GROUP)
	# Свет не упирается в тело и оружие того, кто несёт факел.
	_light.shadow_caster_mask &= ~(PlayerBody.BODY_LAYER | WeaponModel.VIEW_LAYER)
	_light.visible = is_lit
	_hand_light.visible = is_lit


## view — сам факел в руке: он ребёнок камеры и смотрит вместе с ней.
func setup(head: Node3D, view: WeaponModel, is_mine: bool) -> void:
	_head = head
	_is_mine = is_mine
	_view = view
	_view_rest = view.get_parent_node_3d().position
	_flame = view.get_node(^"Flame")
	_hand = view.get_node(^"LeftHand")
	if not is_mine:
		_light.omni_range = MATE_RANGE
		_hand_light.omni_range = MATE_HAND_RANGE
		_hand_light.light_energy = MATE_HAND_ENERGY
		view.make_remote()
		var fire: MeshInstance3D = _flame.get_node(^"Mesh")
		(fire.mesh.surface_get_material(0) as ShaderMaterial).set_shader_parameter(&"z_clip", 1.0)
		_hand.visible = false  # на это место встаёт рука тела, см. PlayerBody
	_view.visible = is_lit


## Рукоять, на которую ложится левая рука. null, если факел погашен или висит на лямке.
func get_grip() -> Node3D:
	return _hand if is_lit and not is_strapped else null


func get_chest() -> Vector3:
	return get_parent_node_3d().global_position + Vector3.UP * CHEST_HEIGHT


## Спящий шевелится от этого света. Зовёт TorchSense, у каждого игрока свой.
func warn() -> void:
	_warning_left = WARNING_TIME


func is_waking_someone() -> bool:
	return is_lit and _warning_left > 0.0


## Насколько ниже и ближе к телу держит факел напарник: от первого лица он висит у глаз.
func set_hold_shift(shift: Vector3) -> void:
	_view_rest += shift


func _process(delta: float) -> void:
	if not is_lit or _view == null:
		return
	_warning_left -= delta
	position.y = _head.position.y - BELOW_EYES
	if _is_mine:
		_light.dimming = move_toward(_light.dimming, _get_wall_dimming(), DIMMING_SPEED * delta)
	else:
		_light.shadow_enabled = not _is_in_hall_with_viewer()
	var holder: Node3D = _view.get_parent_node_3d()
	var strapped: Vector3 = STRAPPED_POSE if _is_mine else STRAPPED_POSE_MATE
	var goal: Vector3 = _view_rest + (strapped if is_strapped else Vector3.ZERO)
	holder.position = holder.position.move_toward(goal, POSE_SPEED * delta)
	_hand.visible = _is_mine and not is_strapped
	# Пламя пляшет вместе со светом.
	var wave: float = _light.get_wave()
	_flame.scale = Vector3(1.0 - wave * 0.1, 1.0 + wave * 0.22, 1.0 - wave * 0.1)


func _get_wall_dimming() -> float:
	var from: Vector3 = global_position
	var ahead: Vector3 = -global_basis.z * WALL_FAR
	var ray := PhysicsRayQueryParameters3D.create(from, from + ahead, WALL_LAYER)
	var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(ray)
	if hit.is_empty():
		return 1.0
	var share: float = inverse_lerp(WALL_NEAR, WALL_FAR, from.distance_to(hit.position))
	return lerpf(WALL_DIMMING, 1.0, clampf(share, 0.0, 1.0))


## Тени четырёх факелов в церкви заметно роняли частоту кадров. Зал открытый, и чужие тени там почти не видны.
## В домах и для тех, кто смотрит снаружи, тени остаются: без них свет проходил бы сквозь стены.
func _is_in_hall_with_viewer() -> bool:
	var camera: Camera3D = get_viewport().get_camera_3d()
	return camera != null and IndoorAir.is_in_church(get_tree(), global_position) \
			and IndoorAir.is_in_church(get_tree(), camera.global_position)


func _set_lit(value: bool) -> void:
	if is_lit == value:
		return
	is_lit = value
	_warning_left = 0.0
	if not is_node_ready():
		return
	_light.visible = value
	_hand_light.visible = value
	if _view != null:
		_view.visible = value
		if value:
			_view.play_equip(EQUIP_TIME)
