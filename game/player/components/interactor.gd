class_name Interactor
extends Node
## Взаимодействие взглядом: ищет Interactable перед глазами, отсчитывает удержание и просит хост.
## Короткое нажатие делает быстро и шумно, удержание до quiet_hold_time — тихо.
## Поэтому у вещей с тихим способом быстрое действие срабатывает, когда кнопку отпустили.
## Бот на хосте пользуется теми же start_hold и stop_hold, только цель называет сам.

## Запас для проверок на хосте: он видит игрока с задержкой, а пакеты приходят неровно.
const DISTANCE_SLACK: float = 1.5
const TIME_SLACK: float = 0.3
## Луч идёт к предмету чуть дальше преграды: область двери или сундука бывает внутри их коробки.
const BEHIND_SURFACE: float = 0.15
const WALL_MASK: int = 1
const MAX_SKIPPED: int = 4

## У хозяина: на что он смотрит и сколько уже держит кнопку.
var target: Interactable
var held_time: float = 0.0
var is_holding: bool = false

# Только на хосте: что игрок удерживает по его словам и с какого момента.
var _host_target: Interactable
var _host_start: float = 0.0
var _clock: float = 0.0

@onready var _player: Player = get_parent() as Player


func _process(delta: float) -> void:
	_clock += delta


func _physics_process(delta: float) -> void:
	if multiplayer.is_server() and _host_target != null and not _player.can_act():
		_end()
	if not _player.is_multiplayer_authority():
		return
	if _player.is_local_human():
		var seen: Interactable = _find_target() if _player.can_act() else null
		if is_holding and seen != target:
			stop_hold(false)
		target = seen
	if is_holding:
		_update_hold(delta)


func _exit_tree() -> void:
	if multiplayer.is_server():
		_end()


## Человек нажал кнопку. Предмет мог исчезнуть после последней проверки: его забрал напарник.
func press() -> void:
	if is_instance_valid(target):
		start_hold(target)


## Хозяин: нажать кнопку на цели.
func start_hold(new_target: Interactable) -> void:
	if new_target == null or is_holding or not _player.can_act():
		return
	target = new_target
	is_holding = true
	held_time = 0.0
	if multiplayer.is_server():
		_begin(target.get_path())
	else:
		_begin.rpc_id(1, target.get_path())
	_update_hold(0.0)


## Хозяин: отпустить кнопку. is_release = false, если действие сорвалось.
func stop_hold(is_release: bool = true) -> void:
	if not is_holding:
		return
	if is_release and is_instance_valid(target) and target.has_quiet_way and held_time >= target.hold_time:
		_finish(false)
		return
	is_holding = false
	if multiplayer.is_server():
		_end()
	else:
		_end.rpc_id(1)


## Хозяин сменился: прежний уже не отпустит кнопку, поэтому отпускаем за него.
func forget_hold() -> void:
	is_holding = false
	target = null
	if multiplayer.is_server():
		_end()


## Доля удержания для полоски, от 0 до 1.
func get_progress() -> float:
	if not is_holding or not is_instance_valid(target):
		return 0.0
	var full: float = _get_full_time(target)
	return clampf(held_time / full, 0.0, 1.0) if full > 0.0 else 0.0


func _update_hold(delta: float) -> void:
	if not is_instance_valid(target) or not _player.can_act() or target.get_prompt(_player).is_empty():
		stop_hold(false)
		return
	held_time += delta
	if held_time >= _get_full_time(target):
		_finish(target.has_quiet_way)


func _get_full_time(of: Interactable) -> float:
	return maxf(of.quiet_hold_time, of.hold_time) if of.has_quiet_way else of.hold_time


func _finish(is_quiet: bool) -> void:
	is_holding = false
	if multiplayer.is_server():
		_complete(target.get_path(), is_quiet)
	else:
		_complete.rpc_id(1, target.get_path(), is_quiet)


## Ищем в два луча: первый узнаёт, где стена, второй собирает области до неё.
## Игроков первый луч пропускает, чтобы напарник не заслонял предмет.
func _find_target() -> Interactable:
	var eyes: Transform3D = _player.get_eyes()
	var from: Vector3 = eyes.origin
	var direction: Vector3 = -eyes.basis.z
	var space: PhysicsDirectSpaceState3D = _player.get_world_3d().direct_space_state
	var wall_query := PhysicsRayQueryParameters3D.create(
		from, from + direction * Interactable.MAX_DISTANCE, WALL_MASK, Player.get_all_rids(get_tree())
	)
	var wall: Dictionary = space.intersect_ray(wall_query)
	var reach: float = Interactable.MAX_DISTANCE
	if not wall.is_empty():
		reach = minf(reach, from.distance_to(wall["position"]) + BEHIND_SURFACE)

	var skipped: Array[RID] = []
	for i in MAX_SKIPPED:
		var query := PhysicsRayQueryParameters3D.create(
			from, from + direction * reach, Interactable.LAYER, skipped
		)
		query.collide_with_areas = true
		query.collide_with_bodies = false
		var hit: Dictionary = space.intersect_ray(query)
		if hit.is_empty():
			return null
		var found: Interactable = hit["collider"] as Interactable
		if found != null and not found.get_prompt(_player).is_empty():
			return found
		skipped.append(hit["rid"])  # пустая подпись: смотрим, что за ней
	return null


# ---------- Хост ----------

@rpc("authority", "call_remote", "reliable")
func _begin(path: NodePath) -> void:
	if not multiplayer.is_server():
		return
	_end()
	var asked: Interactable = get_node_or_null(path) as Interactable
	if asked == null or not _is_allowed(asked):
		return
	_host_target = asked
	_host_start = _now()
	if asked is ReviveArea:
		(asked as ReviveArea).player.vitals.set_reviver(_player.name.to_int())


@rpc("authority", "call_remote", "reliable")
func _end() -> void:
	if not multiplayer.is_server():
		return
	if is_instance_valid(_host_target) and _host_target is ReviveArea:
		var vitals: Vitals = (_host_target as ReviveArea).player.vitals
		# Двое могли поднимать одновременно: чужую помощь не отменяем.
		if vitals.reviver_id == _player.name.to_int():
			vitals.set_reviver(0)
	_host_target = null


@rpc("authority", "call_remote", "reliable")
func _complete(path: NodePath, is_quiet: bool) -> void:
	if not multiplayer.is_server():
		return
	var asked: Interactable = get_node_or_null(path) as Interactable
	if asked != null and asked == _host_target and _is_allowed(asked):
		var is_really_quiet: bool = is_quiet and asked.has_quiet_way
		var needed: float = _get_full_time(asked) if is_really_quiet else asked.hold_time
		if _now() - _host_start >= needed - TIME_SLACK:
			asked.interact(_player, is_really_quiet)
	_end()


func _is_allowed(asked: Interactable) -> bool:
	var distance: float = _player.get_eyes().origin.distance_to(asked.global_position)
	return _player.can_act() and distance <= Interactable.MAX_DISTANCE + DISTANCE_SLACK


## Свои часы вместо часов компьютера: тесты идут быстрее настоящего времени.
func _now() -> float:
	return _clock
