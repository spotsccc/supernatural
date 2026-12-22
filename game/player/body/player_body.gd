class_name PlayerBody
extends Node3D
## Тело игрока, каким его видят напарники. Своё тело скрыто, от него остаётся только тень.
## По сети ничего не шлёт: движение выбирает по тому, что и так приходит всем (Vitals, is_crouching,
## положение), а руки ставит на то самое оружие, которое показывает Weapon, вместе с отдачей и вспышкой.

const IDLE: StringName = &"idle"
const WALK: StringName = &"walk"
const RUN: StringName = &"run"
const CROUCH_IDLE: StringName = &"crouch_idle"
const CROUCH_WALK: StringName = &"crouch_walk"
const DOWNED_IDLE: StringName = &"downed_idle"
const CRAWL: StringName = &"crawl"
const REVIVE: StringName = &"revive"
const DEATH: StringName = &"death"
## Умер, пока лежал раненым: иначе тело вскочило бы, чтобы упасть.
const DEATH_DOWNED: StringName = &"death_downed"

## Слой тел. Факел не отбрасывает от них тень: он висит у самой груди и упирался бы в своё же тело.
const BODY_LAYER: int = 1 << 2
const BLEND: float = 0.2
const SMOOTHING: float = 12.0
## Быстрее этого тело не ходит само, а переставлено: появление, подмена на бота.
const TELEPORT_SPEED: float = 20.0
const MOVE_START: float = 0.3
const CRAWL_START: float = 0.12
## Между шагом 4 м/с и бегом 6,5 м/с.
const RUN_START: float = 5.2
const MIN_RATE: float = 0.4
const MAX_RATE: float = 1.6
const MAX_LEG_TURN: float = 1.1
const HAND_SPEED: float = 9.0
## Кулаки подняты, пока бьют, и ещё немного после.
const FIST_TIME: float = 1.2
## Насколько подкрашиваем тело, если в модели нет отдельного материала команды.
const FALLBACK_TINT: float = 0.55

@export var stats: PlayerBodyStats

var _player: Player
var _weapon: Weapon
var _head: Node3D
var _animation: AnimationPlayer
var _aim: PlayerAim
var _model: Node3D
var _role: StringName = &""
var _velocity: Vector3 = Vector3.ZERO
var _last_position: Vector3 = Vector3.INF
var _weapon_model: WeaponModel
var _fist_rests: Array[Vector3] = []
var _fists_left: float = 0.0
var _is_mine: bool = false
var _own_left: Node3D  # левая рука самого оружия, если оно двуручное


## Зовёт игрок, когда готов сам. is_mine — тело скрыто от хозяина, видна только тень.
func setup(player: Player, weapon: Weapon, head: Node3D, is_mine: bool) -> void:
	_player = player
	_weapon = weapon
	_head = head
	_is_mine = is_mine
	_model = stats.model.instantiate() as Node3D
	_model.rotation.y = PI  # модель смотрит в +Z, а игрок в -Z
	add_child(_model)
	_animation = _model.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer
	for role: StringName in stats.clips:
		if role != DEATH and role != DEATH_DOWNED:
			_animation.get_animation(stats.clips[role]).loop_mode = Animation.LOOP_LINEAR
	_aim = PlayerAim.new()
	_aim.torso_share = stats.torso_share
	(_model.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D).add_child(_aim)
	_paint(stats.team_colors[_get_slot() % stats.team_colors.size()])
	_set_shadow_only(is_mine)
	if not is_mine:
		player.torch.set_hold_shift(stats.torch_shift)
	_show(IDLE)


## Своё тело показываем только после смерти: камера уже снаружи.
func reveal() -> void:
	_set_shadow_only(false)


## Какое движение сейчас показано. Для проверок.
func get_role() -> StringName:
	return _role


func _process(delta: float) -> void:
	if _player == null:
		return
	_measure_velocity(delta)
	var local: Vector3 = _player.global_basis.inverse() * _velocity
	var speed: float = Vector2(local.x, local.z).length()
	_show(_choose_role(speed))
	_step_legs(local, speed, delta)
	_follow_look(delta)
	_hold_weapon(delta)


## Скорость берём из того, как тело сдвинулось: чужому игроку её никто не присылает.
func _measure_velocity(delta: float) -> void:
	var now: Vector3 = _player.global_position
	if _last_position.is_finite() and delta > 0.0:
		var fresh: Vector3 = (now - _last_position) / delta
		if fresh.length() < TELEPORT_SPEED:
			_velocity = _velocity.lerp(fresh, 1.0 - exp(-SMOOTHING * delta))
	_last_position = now


func _choose_role(speed: float) -> StringName:
	var vitals: Vitals = _player.vitals
	if vitals.is_dead:
		if _role == DEATH or _role == DEATH_DOWNED:
			return _role
		return DEATH_DOWNED if _role == DOWNED_IDLE or _role == CRAWL else DEATH
	if vitals.is_downed:
		return CRAWL if speed > CRAWL_START else DOWNED_IDLE
	if _is_reviving():
		return REVIVE
	if _player.is_crouching:
		return CROUCH_WALK if speed > MOVE_START else CROUCH_IDLE
	if speed > RUN_START:
		return RUN
	return WALK if speed > MOVE_START else IDLE


## Кто кого поднимает, знает Vitals лежачего.
func _is_reviving() -> bool:
	var id: int = _player.name.to_int()
	for node: Node in get_tree().get_nodes_in_group(Player.GROUP):
		var other: Player = node as Player
		if other != null and other != _player and other.vitals.is_downed and other.vitals.reviver_id == id:
			return true
	return false


func _show(role: StringName) -> void:
	if role == _role:
		return
	_role = role
	_animation.play(stats.clips[role], BLEND)


## Ноги идут туда, куда движется тело. Назад — то же движение задом наперёд.
func _step_legs(local: Vector3, speed: float, delta: float) -> void:
	var turn: float = 0.0
	var rate: float = 1.0
	if stats.clip_speeds.has(_role):
		rate = clampf(speed / stats.clip_speeds[_role], MIN_RATE, MAX_RATE)
		var is_backward: bool = local.z > absf(local.x) * 0.5
		var forward: Vector3 = -local if is_backward else local
		if is_backward:
			rate = -rate
		if speed > MOVE_START and not _player.vitals.is_downed:
			turn = clampf(atan2(-forward.x, -forward.z), -MAX_LEG_TURN, MAX_LEG_TURN)
	_animation.speed_scale = rate
	_aim.leg_turn = lerp_angle(_aim.leg_turn, turn, 1.0 - exp(-SMOOTHING * delta))


func _follow_look(delta: float) -> void:
	var is_upright: bool = _player.vitals.is_active() and _role != REVIVE
	var pitch: float = _head.rotation.x if is_upright else 0.0
	_aim.pitch = lerpf(_aim.pitch, pitch, 1.0 - exp(-SMOOTHING * 2.0 * delta))


# ---------- Оружие ----------

func _hold_weapon(delta: float) -> void:
	if _weapon_model != _weapon.get_model():
		_take(_weapon.get_model())
	var torch_grip: Node3D = _hold_torch()
	var is_ready: bool = _player.vitals.is_active() and _role != REVIVE
	var hands: float = 1.0 if is_ready else 0.0
	if not _fist_rests.is_empty():
		_fists_left = maxf(_fists_left - delta, 0.0)
		if _is_punching():
			_fists_left = FIST_TIME
		hands = hands if _fists_left > 0.0 else 0.0
	_aim.right_weight = _move_hand(_aim.right_weight, hands, _aim.right_grip, delta)
	var left: float = hands if torch_grip == null else float(is_ready)
	_aim.left_weight = _move_hand(_aim.left_weight, left, _aim.left_grip, delta)
	var is_two_handed: bool = _own_left != null and _fist_rests.is_empty()
	var turn: float = -deg_to_rad(stats.two_handed_turn) * _aim.left_weight if is_two_handed else 0.0
	_aim.torso_turn = lerpf(_aim.torso_turn, turn, 1.0 - exp(-SMOOTHING * delta))
	# Пока поднимает напарника, руки заняты им. У своего игрока оружие от первого лица не трогаем.
	if not _is_mine:
		_weapon.visible = is_ready


## Свободная левая рука держит факел, а с двуручным оружием он висит на лямке.
## Кулакам левая рука нужна только для удара, поэтому бьёт одна правая.
func _hold_torch() -> Node3D:
	var torch: HandTorch = _player.torch
	torch.is_strapped = _own_left != null and _fist_rests.is_empty()
	var grip: Node3D = torch.get_grip()
	var goal: Node3D = grip if grip != null else _own_left
	if _aim.left_grip != goal:
		_aim.left_grip = goal
		_aim.left_weight = 0.0
	if not _fist_rests.is_empty():
		_weapon_model.set(&"is_left_busy", grip != null)
		_own_left.visible = _is_mine and grip == null
	return grip


func _move_hand(weight: float, goal: float, grip: Node3D, delta: float) -> float:
	return 0.0 if grip == null else move_toward(weight, goal, HAND_SPEED * delta)


## Взяли другое оружие. Руки от первого лица у напарников прячем: на их место встают руки тела.
func _take(model: WeaponModel) -> void:
	_weapon_model = model
	_fist_rests.clear()
	_fists_left = 0.0
	_aim.right_grip = _find_hand(["Hand", "Rig/Hand", "RightHand"])
	_own_left = _find_hand(["LeftHand", "Rig/LeftHand"])
	_aim.left_grip = _own_left
	for grip: Node3D in [_aim.right_grip, _own_left]:
		if grip != null and not _is_mine:
			grip.visible = false
	if not _is_mine:
		_weapon.set_hold_shift(stats.one_handed_shift if _own_left == null else stats.two_handed_shift)
	if model != null and model.has_node(^"RightHand"):
		_fist_rests = [_aim.right_grip.position, _own_left.position]


func _find_hand(paths: Array[String]) -> Node3D:
	if _weapon_model == null:
		return null
	for path: String in paths:
		if _weapon_model.has_node(path):
			return _weapon_model.get_node(path) as Node3D
	return null


func _is_punching() -> bool:
	return not _aim.right_grip.position.is_equal_approx(_fist_rests[0]) \
		or not _own_left.position.is_equal_approx(_fist_rests[1])


# ---------- Вид ----------

## Место в лобби. Без лобби (сцены съёмки и проверки) — порядок появления.
func _get_slot() -> int:
	var slot: LobbySlot = Lobby.find_slot(_player.name.to_int())
	return slot.index if slot != null else _player.get_index()


func _paint(color: Color) -> void:
	var surfaces: Array[Array] = []
	var has_team_material: bool = false
	for mesh: MeshInstance3D in _get_meshes():
		mesh.layers = BODY_LAYER
		for surface: int in mesh.mesh.get_surface_count():
			var is_team: bool = mesh.mesh.surface_get_material(surface).resource_name == stats.team_material
			has_team_material = has_team_material or is_team
			surfaces.append([mesh, surface, is_team])
	for entry: Array in surfaces:
		if has_team_material and not entry[2]:
			continue
		var mesh: MeshInstance3D = entry[0]
		var material: BaseMaterial3D = mesh.mesh.surface_get_material(entry[1]).duplicate() as BaseMaterial3D
		material.albedo_color *= color if entry[2] else Color.WHITE.lerp(color, FALLBACK_TINT)
		mesh.set_surface_override_material(entry[1], material)


func _set_shadow_only(is_on: bool) -> void:
	for mesh: MeshInstance3D in _get_meshes():
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY if is_on \
			else GeometryInstance3D.SHADOW_CASTING_SETTING_ON


func _get_meshes() -> Array[MeshInstance3D]:
	var meshes: Array[MeshInstance3D] = []
	for node: Node in _model.find_children("*", "MeshInstance3D", true, false):
		meshes.append(node as MeshInstance3D)
	return meshes
