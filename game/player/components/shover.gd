class_name Shover
extends Node
## Толчок: отбрасывает всех, кто прямо перед игроком, и срывает им замах. Урона нет.
## Хозяин просит, а кого задело, решает хост по своим местам врагов.

## Насколько раньше срока хост примет просьбу, в долях паузы: пакеты приходят неровно.
const EARLY_SHARE: float = 0.5
## Кто стоит вплотную, того задевает, даже если он сбоку.
const TOUCH_DISTANCE: float = 0.6
const CHEST: Vector3 = Vector3.UP * 1.1

var charges: Charges
var _wait_left: float = 0.0
## Счёт хоста за чужого игрока. На один толчок щедрее, чтобы дрожание сети не съедало честный.
var _host_charges: Charges
var _host_wait_left: float = 0.0

@onready var _player: Player = get_parent() as Player
@onready var _weapon: Weapon = _player.get_node(^"Head/Camera3D/Weapon") as Weapon


func _ready() -> void:
	var stats: PlayerStats = _player.stats
	charges = Charges.new(stats.shove_charges, stats.shove_recovery)
	_host_charges = Charges.new(stats.shove_charges + 1, stats.shove_recovery)


func _physics_process(delta: float) -> void:
	_wait_left -= delta
	_host_wait_left -= delta
	charges.tick(delta)
	_host_charges.tick(delta)


## Хозяин. false — рано, руки заняты взмахом или игрок устал толкать.
func shove() -> bool:
	if _wait_left > 0.0 or not _player.can_act() or not _weapon.can_shove() or not charges.take():
		return false
	_wait_left = _player.stats.shove_interval
	_show.rpc(not _find_targets().is_empty())
	if multiplayer.is_server():
		_apply()
	else:
		_request.rpc_id(1)
	return true


@rpc("authority", "call_remote", "reliable")
func _request() -> void:
	if not multiplayer.is_server() or not _player.can_act():
		return
	if _host_wait_left > _player.stats.shove_interval * EARLY_SHARE or not _host_charges.take():
		return
	_host_wait_left = _player.stats.shove_interval
	_apply()


@rpc("authority", "call_local", "reliable")
func _show(has_hit: bool) -> void:
	_weapon.play_shove(has_hit)


func _apply() -> void:
	var stats: PlayerStats = _player.stats
	NoiseBus.report(NoiseEvent.Kind.MELEE, _player.global_position + CHEST)
	var ahead: Vector3 = _get_ahead()
	for enemy: Enemy in _find_targets():
		var away: Vector3 = _flat(enemy.global_position - _player.global_position).normalized()
		enemy.shove((away + ahead).normalized(), stats.shove_speed, stats.shove_stun)


func _find_targets() -> Array[Enemy]:
	var found: Array[Enemy] = []
	var stats: PlayerStats = _player.stats
	var from: Vector3 = _player.global_position
	var rids: Array[RID] = Player.get_all_rids(get_tree())
	for node: Node in get_tree().get_nodes_in_group(Enemy.GROUP):
		var enemy: Enemy = node as Enemy
		if enemy == null or not enemy.is_alive():
			continue
		var offset: Vector3 = enemy.global_position - from
		var distance: float = _flat(offset).length()
		if distance > stats.shove_range or absf(offset.y) > 1.2:
			continue
		if distance > TOUCH_DISTANCE and rad_to_deg(_get_ahead().angle_to(_flat(offset))) > stats.shove_half_angle:
			continue
		if WeaponBallistics.find_wall(
				_player.get_world_3d().direct_space_state, from + CHEST, enemy.global_position + CHEST, rids).is_empty():
			found.append(enemy)
	return found


func _get_ahead() -> Vector3:
	return _flat(-_player.global_basis.z).normalized()


static func _flat(vector: Vector3) -> Vector3:
	return Vector3(vector.x, 0.0, vector.z)
