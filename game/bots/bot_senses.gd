class_name BotSenses
extends RefCounted
## Что бот видит и слышит: проснувшиеся враги, спящие, кого разбудит шум.
## Живёт на хосте, где состояние врагов настоящее.

const WALL_MASK: int = 1
const BODY_HEIGHT: float = 1.0
const AIM_META: StringName = &"bot_aim"
const HEAD_META: StringName = &"bot_aim_head"
## Спит или осматривается, для тишины неважно: оба ещё никого не заметили.
const NOT_AWAKE: Array[Enemy.State] = [Enemy.State.SLEEPING, Enemy.State.ALERTED]

var _player: Player


func _init(player: Player) -> void:
	_player = player


## Проснувшиеся враги, которых бот видит. Просыпающийся ещё не в счёт: он не кричал.
func get_visible_threats(max_distance: float) -> Array[Enemy]:
	var threats: Array[Enemy] = []
	for enemy: Enemy in _get_enemies():
		if enemy.state == Enemy.State.HUNTING \
				and _player.global_position.distance_to(enemy.global_position) <= max_distance \
				and _is_lit(get_aim_point(enemy)) and can_see(get_aim_point(enemy)):
			threats.append(enemy)
	return threats


## Разбудит ли шум кого-нибудь. margin — запас в метрах сверх настоящей слышимости.
func would_wake(kind: NoiseEvent.Kind, point: Vector3, margin: float = 0.0) -> bool:
	var noise := NoiseEvent.new()
	noise.kind = kind
	noise.position = point + Vector3.UP * Player.NOISE_HEIGHT
	noise.radius = NoiseBus.TABLE.radius[kind] + margin
	noise.house = House.find_at(_player.get_tree(), noise.position)
	if noise.house == null:
		return false
	for enemy: Enemy in _get_enemies():
		if enemy.state not in NOT_AWAKE or enemy is not WalkingEnemy:
			continue
		var ear: Vector3 = EnemyHearing.ear_of(enemy as WalkingEnemy)
		if noise.is_heard_at(ear, House.find_at(_player.get_tree(), ear), NoiseBus.TABLE):
			return true
	return false


## Есть ли спящий, на которого факел светил бы с этого расстояния.
func would_light_up(distance: float) -> bool:
	var chest: Vector3 = _player.torch.get_chest()
	for enemy: Enemy in _get_enemies():
		if enemy.state not in NOT_AWAKE or enemy is not WalkingEnemy \
				or enemy.global_position.distance_to(chest) > distance + 2.0:
			continue
		var walker: WalkingEnemy = enemy as WalkingEnemy
		if TorchSense.lights(walker, EnemyHearing.ear_of(walker), chest, distance):
			return true
	return false


## Не дальше ли враг, чем человек различает сквозь Тьму. Воздух в церковном зале чистый и не считается.
func _is_lit(point: Vector3) -> bool:
	if DayNight.shown == null:
		return true
	var eyes: Vector3 = _player.get_eyes().origin
	var dark: float = eyes.distance_to(point)
	if dark <= DayNight.shown.sight_distance:
		return true
	for node: Node in _player.get_tree().get_nodes_in_group(IndoorAir.CHURCH_GROUP):
		dark -= _length_inside(node as ReflectionProbe, eyes, point)
	return dark <= DayNight.shown.sight_distance


static func _length_inside(hall: ReflectionProbe, from: Vector3, to: Vector3) -> float:
	var start: Vector3 = hall.to_local(from)
	var way: Vector3 = hall.to_local(to) - start
	var enter: float = 0.0
	var leave: float = 1.0
	for axis: int in 3:
		var half: float = hall.size[axis] / 2.0
		if is_zero_approx(way[axis]):
			if absf(start[axis]) > half:
				return 0.0
			continue
		var first: float = (-half - start[axis]) / way[axis]
		var second: float = (half - start[axis]) / way[axis]
		enter = maxf(enter, minf(first, second))
		leave = minf(leave, maxf(first, second))
	return maxf(leave - enter, 0.0) * from.distance_to(to)


## Нет ли между глазами бота и точкой стены. Игроки не мешают: пули пролетают сквозь своих.
func can_see(point: Vector3) -> bool:
	var query := PhysicsRayQueryParameters3D.create(
		_player.get_eyes().origin, point, WALL_MASK, Player.get_all_rids(_player.get_tree()))
	return _player.get_world_3d().direct_space_state.intersect_ray(query).is_empty()


## Куда целиться: в грудь, если у врага есть такой хитбокс.
static func get_aim_point(enemy: Enemy) -> Vector3:
	return _get_hitbox_point(enemy, Hitbox.Group.CHEST, AIM_META)


static func get_head_point(enemy: Enemy) -> Vector3:
	return _get_hitbox_point(enemy, Hitbox.Group.HEAD, HEAD_META)


## Найденный хитбокс запоминаем на враге: спрашивают о нём часто, а перебирать всё тело дорого.
static func _get_hitbox_point(enemy: Enemy, group: Hitbox.Group, meta: StringName) -> Vector3:
	if not enemy.has_meta(meta):
		var found: Node3D = _find_hitbox(enemy, group)
		# Пустое значение в meta не хранится, поэтому без хитбокса запоминаем самого врага.
		enemy.set_meta(meta, found if found != null else enemy as Node3D)
	var target: Node3D = enemy.get_meta(meta)
	return target.global_position if target != enemy else enemy.global_position + Vector3.UP * BODY_HEIGHT


static func _find_hitbox(enemy: Enemy, group: Hitbox.Group) -> Node3D:
	for node: Node in enemy.find_children("*", "StaticBody3D", true, false):
		var hitbox: Hitbox = node as Hitbox
		if hitbox != null and hitbox.group == group:
			return hitbox
	return null


func _get_enemies() -> Array[Enemy]:
	var enemies: Array[Enemy] = []
	for node: Node in _player.get_tree().get_nodes_in_group(Enemy.GROUP):
		var enemy: Enemy = node as Enemy
		if enemy != null and enemy.is_alive() and not enemy.is_queued_for_deletion():
			enemies.append(enemy)
	return enemies
