class_name WeaponHost
extends Node
## Хозяйская половина оружия: патроны, бензин, перезарядка и урон.
## Лежит внутри Weapon. Стрелок считает попадание у себя, как видит на экране, и присылает заявку.
## Хост проверяет, что она правдоподобна, тратит патрон и только потом наносит урон.
## Методы send_* зовёт стрелок, остальное выполняется только на хосте.

## Запас на задержку сети: у хоста и стрелок, и враг стоят немного в другом месте. В метрах.
const DISTANCE_SLACK: float = 3.0
const MELEE_SLACK: float = 1.2
const WALL_TOLERANCE: float = 0.5
## Точка попадания не может быть дальше этого от своего хитбокса, в метрах.
const MAX_TARGET_OFFSET: float = 3.0
## Насколько раньше срока можно прислать выстрел, в долях паузы: пакеты приходят неровно.
const EARLY_SHARE: float = 0.5
const SAW_NOISE_INTERVAL: float = 0.5
const SAW_SYNC_INTERVAL: float = 0.5
## Сколько дробин нужно поймать, чтобы отлететь в полную силу, и какая доля остаётся от одной.
const FULL_KNOCKBACK_PELLETS: float = 4.0
const MIN_KNOCKBACK_SHARE: float = 0.4

var _clock: float = 0.0
## Когда можно стрелять снова, для каждого оружия отдельно.
var _next_use: Dictionary[DamageInfo.Source, float] = {}
var _reload_left: float = 0.0
## Что перезаряжаем. null, если не перезаряжаем.
var _reload_stack: ItemStack
var _is_sawing: bool = false
var _combo: SwingCombo = SwingCombo.new()
var _saw_noise_left: float = 0.0
var _saw_sync_left: float = 0.0

@onready var _weapon: Weapon = get_parent() as Weapon


func _process(delta: float) -> void:
	_clock += delta
	if not multiplayer.is_server():
		return
	if _reload_stack != null:
		_process_reload(delta)
	if _is_sawing:
		_process_saw(delta)


# --- Заявки стрелка ---

## hits — попавшие дробины: [путь к цели, точка в мире]. Пусто, если промах: патрон всё равно потрачен.
func send_shot(item_id: StringName, hits: Array) -> void:
	_send(_shoot, [item_id, hits])


func send_strike(item_id: StringName, hits: Array) -> void:
	_send(_strike, [item_id, hits])


func send_sawing(is_on: bool) -> void:
	_send(_set_sawing, [is_on])


func send_saw_hit(target_path: NodePath, point: Vector3) -> void:
	_send(_saw_hit, [target_path, point])


func send_reload(is_on: bool) -> void:
	_send(_set_reloading, [is_on])


func _send(method: Callable, arguments: Array) -> void:
	if multiplayer.is_server():
		method.callv(arguments)
	else:
		method.rpc_id.callv([1] + arguments)


# --- Огнестрельное ---

## «authority»: прислать может только хозяин этого оружия, то есть за чужое не попросишь.
@rpc("authority", "call_remote", "reliable")
func _shoot(item_id: StringName, hits: Array) -> void:
	if not multiplayer.is_server():
		return
	_fire(item_id, hits)
	_weapon.acknowledge_shot()  # и при отказе тоже: стрелок уже списал патрон у себя


func _fire(item_id: StringName, hits: Array) -> void:
	var gun: ItemStack = _weapon.inventory.gun
	if gun == null or gun.id != item_id or gun.loaded <= 0 or not _weapon.can_act():
		return
	var stats: WeaponStats = _weapon.get_stats_for(gun)
	if not _take_turn(stats, stats.fire_interval):
		return
	_reload_stack = null
	var is_blessed: bool = gun.loaded_blessed > 0
	if not Weapon.is_ammo_endless:
		gun.loaded -= 1
		gun.loaded_blessed = maxi(gun.loaded_blessed - 1, 0)
		_weapon.inventory.sync()
	NoiseBus.report(stats.noise, _weapon.get_eye())
	for info_and_target: Array in _collect_damage(stats, hits):
		var info: DamageInfo = info_and_target[0]
		info.is_blessed = is_blessed
		(info_and_target[1] as Node).call(&"apply_damage", info)


## Складывает дробины по врагам: каждый получает один удар, а не девять, и один раз отлетает.
## Возвращает пары [DamageInfo, цель].
func _collect_damage(stats: WeaponStats, hits: Array) -> Array[Array]:
	var totals: Dictionary[Node, float] = {}
	var counts: Dictionary[Node, int] = {}
	var best: Dictionary[Node, Array] = {}  # враг → [цель, точка, множитель] самой важной дробины
	var eye: Vector3 = _weapon.get_eye()
	for hit: Array in hits.slice(0, stats.pellet_grid.x * stats.pellet_grid.y):
		var target: Node3D = _find_target(hit[0], hit[1], stats.max_range + DISTANCE_SLACK)
		if target == null:
			continue
		var hitbox: Hitbox = target as Hitbox
		var enemy: Node = target if hitbox == null else hitbox.owner_enemy
		var multiplier: float = 1.0
		if hitbox != null and stats.uses_multipliers:
			multiplier = hitbox.get_multiplier()
		# Дистанция у хоста чуть другая, поэтому дальше предела считаем как на самом пределе.
		var distance: float = minf(eye.distance_to(hit[1]), stats.max_range)
		totals[enemy] = totals.get(enemy, 0.0) + stats.damage * stats.get_falloff(distance) * multiplier
		counts[enemy] = counts.get(enemy, 0) + 1
		if not best.has(enemy) or multiplier > best[enemy][2]:
			best[enemy] = [target, hit[1], multiplier]

	var result: Array[Array] = []
	for enemy: Node in totals:
		var point: Vector3 = best[enemy][1]
		# Хитбокс умножит урон сам, поэтому сумму делим на его множитель.
		var info: DamageInfo = _make_info(stats, totals[enemy] / float(best[enemy][2]), point)
		if stats.pellet_grid != Vector2i.ONE:
			var share: float = clampf(counts[enemy] / FULL_KNOCKBACK_PELLETS, MIN_KNOCKBACK_SHARE, 1.0)
			info.knockback *= share * stats.get_falloff(minf(eye.distance_to(point), stats.max_range))
		result.append([info, best[enemy][0]])
	return result


# --- Ближний бой ---

@rpc("authority", "call_remote", "reliable")
func _strike(item_id: StringName, hits: Array) -> void:
	if not multiplayer.is_server() or not _weapon.can_act():
		return
	var stack: ItemStack = null  # без предмета бьём кулаками
	if not item_id.is_empty():
		stack = _weapon.inventory.melee
		if stack == null or stack.id != item_id:
			return
	var stats: WeaponStats = Arsenal.get_stats(stack)
	if stats == null or stats.kind != WeaponStats.Kind.MELEE or not _take_turn(stats, stats.fire_interval):
		return
	NoiseBus.report(stats.noise, _weapon.get_eye())
	var swing: int = _combo.advance(stats, _clock)  # считаем и промахи
	if hits.is_empty():
		return
	var point: Vector3 = hits[0][1]
	var target: Node3D = _find_target(hits[0][0], point, stats.max_range + MELEE_SLACK)
	if target == null:
		return
	var damage: float = stats.damage
	if stack != null and stack.sharp_hits > 0 and _is_enemy(target):
		damage = stats.sharp_damage
		stack.sharp_hits -= 1
		_weapon.inventory.sync()
	var info: DamageInfo = _make_info(stats, damage, point)
	if SwingCombo.is_finisher(stats, swing):
		info.knockback = stats.finisher_knockback
	target.call(&"apply_damage", info)


@rpc("authority", "call_remote", "reliable")
func _set_sawing(is_on: bool) -> void:
	if not multiplayer.is_server():
		return
	if is_on and not _is_sawing:
		_saw_noise_left = 0.0
		_saw_sync_left = SAW_SYNC_INTERVAL
	elif _is_sawing and not is_on:
		_weapon.inventory.sync()
	_is_sawing = is_on


@rpc("authority", "call_remote", "reliable")
func _saw_hit(target_path: NodePath, point: Vector3) -> void:
	if not multiplayer.is_server() or not _is_sawing:
		return
	var stats: WeaponStats = Arsenal.get_stats(_weapon.inventory.melee)
	if stats == null or stats.kind != WeaponStats.Kind.SAW or not _take_turn(stats, stats.fire_interval):
		return
	var target: Node3D = _find_target(target_path, point, stats.max_range + MELEE_SLACK)
	if target != null:
		target.call(&"apply_damage", _make_info(stats, stats.damage * stats.fire_interval, point))


## Бензин тратит время работы, а не попадания.
func _process_saw(delta: float) -> void:
	var saw: ItemStack = _weapon.inventory.melee
	var stats: WeaponStats = Arsenal.get_stats(saw)
	if saw == null or stats == null or stats.kind != WeaponStats.Kind.SAW or not _weapon.can_act():
		_is_sawing = false
		return
	_saw_noise_left -= delta
	if _saw_noise_left <= 0.0:
		_saw_noise_left = SAW_NOISE_INTERVAL
		NoiseBus.report(stats.noise, _weapon.get_eye())
	saw.fuel = maxf(saw.fuel - delta, 0.0)
	_saw_sync_left -= delta
	if _saw_sync_left <= 0.0 or saw.fuel <= 0.0:
		_saw_sync_left = SAW_SYNC_INTERVAL
		_is_sawing = saw.fuel > 0.0
		_weapon.inventory.sync()


# --- Перезарядка ---

@rpc("authority", "call_remote", "reliable")
func _set_reloading(is_on: bool) -> void:
	if not multiplayer.is_server():
		return
	_reload_stack = null
	if not is_on:
		return
	var stack: ItemStack = _weapon.get_held_stack()
	if not _can_reload(stack):
		_weapon.finish_reload()
		return
	_reload_stack = stack
	_reload_left = Arsenal.BY_ITEM[stack.id].reload_time


func _process_reload(delta: float) -> void:
	# Оружие могли выбросить или убрать, пока руки заняты.
	if _weapon.get_held_stack() != _reload_stack or not _weapon.can_act():
		_reload_stack = null
		_weapon.finish_reload()
		return
	_reload_left -= delta
	if _reload_left > 0.0:
		return
	var stats: WeaponStats = Arsenal.BY_ITEM[_reload_stack.id]
	_load(_reload_stack, stats)
	if stats.reloads_one_by_one and _can_reload(_reload_stack):
		_reload_left += stats.reload_time
		return
	_reload_stack = null
	_weapon.finish_reload()


func _can_reload(stack: ItemStack) -> bool:
	return Arsenal.get_reload_room(stack) > 0 and _weapon.can_act() \
		and _weapon.inventory.count_of(Arsenal.BY_ITEM[stack.id].ammo_id) > 0


func _load(stack: ItemStack, stats: WeaponStats) -> void:
	var count: int = 1 if stats.reloads_one_by_one else Arsenal.get_reload_room(stack)
	var taken: ItemStack = _weapon.inventory.take(stats.ammo_id, count)
	if stats.kind == WeaponStats.Kind.SAW:
		stack.fuel = stats.fuel_capacity if taken.count > 0 else stack.fuel
	else:
		stack.loaded += taken.count
		stack.loaded_blessed += taken.blessed
	_weapon.inventory.sync()


# --- Проверки ---

## Скорострельность. Чуть раньше срока можно, но следующий срок от этого не сдвигается,
## поэтому в среднем быстрее положенного не выстрелить.
func _take_turn(stats: WeaponStats, interval: float) -> bool:
	var next: float = _next_use.get(stats.source, 0.0)
	if _clock < next - interval * EARLY_SHARE:
		return false
	_next_use[stats.source] = maxf(next, _clock) + interval
	return true


## Цель из заявки или null, если попасть в неё так нельзя.
func _find_target(path: NodePath, point: Vector3, max_distance: float) -> Node3D:
	var target: Node3D = get_node_or_null(path) as Node3D
	if not WeaponBallistics.is_target(target) or target.is_in_group(&"players"):
		return null  # цели уже нет или это свой
	if target.has_method(&"is_alive") and not target.call(&"is_alive"):
		return null
	var eye: Vector3 = _weapon.get_eye()
	if eye.distance_to(point) > max_distance or point.distance_to(target.global_position) > MAX_TARGET_OFFSET:
		return null
	# Стена: если луч от глаз упёрся в неё заметно раньше цели, стреляли сквозь стену.
	var wall: Dictionary = WeaponBallistics.find_wall(
		_weapon.get_world_3d().direct_space_state, eye, point,
		Player.get_all_rids(get_tree()))
	if not wall.is_empty() and wall["collider"] != target \
			and eye.distance_to(wall["position"]) < eye.distance_to(point) - WALL_TOLERANCE:
		return null
	return target


func _is_enemy(target: Node) -> bool:
	return target is Hitbox or target.is_in_group(Enemy.GROUP)


func _make_info(stats: WeaponStats, amount: float, point: Vector3) -> DamageInfo:
	var direction: Vector3 = (point - _weapon.get_eye()).normalized()
	var info: DamageInfo = DamageInfo.create(amount, stats.source, point, direction)
	info.uses_multipliers = stats.uses_multipliers
	info.knockback = stats.knockback
	info.attacker_id = _weapon.owner.name.to_int()
	return info
