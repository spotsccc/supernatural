class_name BotHands
extends RefCounted
## Руки бота: чем бить, когда стрелять, что взять себе.
## Оружие у бота то же, что у человека: через Weapon он нажимает на тот же спуск.

const MELEE_SLOT: int = 0
const GUN_SLOT: int = 1
## Вблизи топор и пила лучше огнестрельного.
const MELEE_DISTANCE: float = 2.2
## Подходим чуть ближе, чем достаёт оружие: враг ещё и двигается.
const MELEE_STOP: float = 1.0
## Голем широкий: топор достаёт до него отсюда, а отскочить от замаха успеваешь.
const GOLEM_STOP: float = 1.9
const MELEE_ANGLE: float = 20.0
## Прицел считаем наведённым, если он отклонился от цели не больше этого, в метрах.
const AIM_TOLERANCE: float = 0.25
## Призрака и голема берёт не всякое оружие. После стольких ударов без урона пробуем другое.
const USELESS_AFTER: int = 5
const USELESS_TIME: float = 15.0
const CHECK_DELAY: float = 0.6
## Перезарядку дробовика прерываем, только если враг уже здесь.
const RELOAD_ABORT_DISTANCE: float = 3.5
## С этого расстояния призрак, летящий на бота, сразу вплывает в насыпанный круг.
const SALT_DISTANCE: float = 3.0
## Второй круг сыплем, только если первый не сработал.
const SALT_PAUSE: float = 10.0


## Удар, результат которого ещё проверяем.
class Attempt:
	var enemy: Enemy
	var key: String
	var health: int
	var left: float = CHECK_DELAY


## Патроны берегут для другого врага: этого бьём врукопашную.
var is_gun_saved: bool = false

## Целится из ружья в голову, а не в грудь. Боты так не умеют, это для опытного игрока в прогонах.
var is_aiming_at_head: bool = false

var _player: Player
var _senses: BotSenses
var _stats: BotStats
var _weapon: Weapon
var _camera: Camera3D
var _is_holding_trigger: bool = false
var _pause_left: float = 0.0
var _aim_offset: Vector2 = Vector2.ZERO
var _drift_left: float = 0.0
var _attempts: Array[Attempt] = []
## Сколько ударов подряд прошли впустую и до какого времени оружие считаем бесполезным.
var _failures: Dictionary[String, int] = {}
var _useless_until: Dictionary[String, float] = {}
var _clock: float = 0.0
var _next_salt: float = 0.0


func _init(player: Player, senses: BotSenses, stats: BotStats) -> void:
	_player = player
	_senses = senses
	_stats = stats
	_camera = player.get_node(^"Head/Camera3D")
	_weapon = _camera.get_node(^"Weapon")


func tick(delta: float) -> void:
	_clock += delta
	_pause_left -= delta
	for i in range(_attempts.size() - 1, -1, -1):
		_attempts[i].left -= delta
		if _attempts[i].left <= 0.0:
			_judge(_attempts[i])
			_attempts.remove_at(i)


# ---------- Бой ----------

## Есть ли чем ранить этого врага. Кулаками бьём всегда, пока не выяснилось, что они не берут.
func can_hurt(enemy: Enemy) -> bool:
	return _can_salt(enemy) or _is_useful(enemy, MELEE_SLOT) or (_has_ammo() and _is_useful(enemy, GUN_SLOT))


## Можно ли стрелять: есть патроны, враг в пределах дальности и выстрел никого не разбудит.
func can_shoot(enemy: Enemy) -> bool:
	if is_gun_saved or not _has_ammo() or not _is_useful(enemy, GUN_SLOT):
		return false
	var gun: WeaponStats = Arsenal.get_stats(_player.inventory.gun)
	return _player.get_eyes().origin.distance_to(BotSenses.get_aim_point(enemy)) <= _get_gun_range(gun) \
		and not _senses.would_wake(gun.noise, _player.global_position)


func choose_weapon(enemy: Enemy, distance: float) -> void:
	var prefers_melee: bool = distance <= MELEE_DISTANCE and _has_good_melee() \
		and _is_useful(enemy, MELEE_SLOT)
	_select(GUN_SLOT if can_shoot(enemy) and not prefers_melee else MELEE_SLOT)


func is_shooting_mode() -> bool:
	return _player.inventory.selected == GUN_SLOT


## Куда смотреть, с человеческой ошибкой: она понемногу плавает.
func get_aim(enemy: Enemy, delta: float) -> Vector3:
	var point: Vector3 = _get_target_point(enemy)
	if not is_shooting_mode():
		return point
	_drift_left -= delta
	if _drift_left <= 0.0:
		_drift_left = _stats.aim_drift_time
		_aim_offset = Vector2.from_angle(randf() * TAU) * randf() * tan(deg_to_rad(_stats.aim_error))
	var eyes: Transform3D = _player.get_eyes()
	var distance: float = eyes.origin.distance_to(point)
	return point + (eyes.basis.x * _aim_offset.x + eyes.basis.y * _aim_offset.y) * distance


func attack(enemy: Enemy) -> void:
	var needs_reload: bool = _weapon.get_loaded() <= 0.0 and _weapon.get_reserve() > 0
	if needs_reload and not _weapon.is_reloading:
		_weapon.start_reload()
	if needs_reload or not _is_aimed_at(enemy):
		if not _is_holding_trigger or needs_reload:
			release()
		return
	if not _weapon.is_ready():
		return
	var distance: float = _player.global_position.distance_to(enemy.global_position)
	if _weapon.is_reloading and distance > RELOAD_ABORT_DISTANCE:
		return
	if is_shooting_mode() and _pause_left > 0.0:
		return
	# Пила работает, пока держим спуск, поэтому нажимаем один раз и проверяем её по времени.
	var is_sawing: bool = _is_holding_trigger and _weapon.stats.kind == WeaponStats.Kind.SAW
	if not is_sawing and not _weapon.try_fire(_camera, _player):
		_weapon.release_trigger()
		return
	if is_shooting_mode():
		_weapon.release_trigger()  # огнестрельное стреляет один раз на нажатие
		_pause_left = _weapon.stats.fire_interval + _stats.shot_pause * randf_range(0.5, 1.5)
	else:
		_is_holding_trigger = true
	if not is_sawing or _attempts.is_empty():
		_remember(enemy)


## Насыпать соль перед призраком, если её дали игроки. Возвращает true, если насыпал.
func try_salt(enemy: Enemy) -> bool:
	if not _can_salt(enemy) or _player.global_position.distance_to(enemy.global_position) > SALT_DISTANCE:
		return false
	var direction: Vector3 = BotMover.flat(enemy.global_position - _player.global_position)
	if direction.angle_to(-_player.global_basis.z) > deg_to_rad(MELEE_ANGLE):
		return false
	_select(_find_salt())
	_player.salt_placer.place()
	_next_salt = _clock + SALT_PAUSE
	return true


func release() -> void:
	if _is_holding_trigger:
		_is_holding_trigger = false
		_weapon.release_trigger()


## Пока спокойно: дозарядить оружие и держать его наготове.
func prepare() -> void:
	var inventory: Inventory = _player.inventory
	for slot: int in [GUN_SLOT, MELEE_SLOT]:
		var stack: ItemStack = inventory.get_slot(slot)
		if stack == null or not Arsenal.BY_ITEM.has(stack.id) or Arsenal.get_reload_room(stack) == 0:
			continue
		# Канистру ради початого бака не тратим.
		if slot == MELEE_SLOT and stack.fuel > 0.0:
			continue
		if inventory.count_of(Arsenal.BY_ITEM[stack.id].ammo_id) == 0:
			continue
		_select(slot)
		if inventory.selected == slot and not _weapon.is_reloading and _weapon.is_ready():
			_weapon.start_reload()
		return
	_select(GUN_SLOT if _has_ammo() else MELEE_SLOT)


# ---------- Вещи ----------

## Берёт сам: оружие в пустой слот и патроны к своему, пока не занял ими отведённые карманы.
func needs(stack: ItemStack) -> bool:
	var inventory: Inventory = _player.inventory
	match Items.get_data(stack.id).slot:
		ItemData.Slot.MELEE:
			return inventory.melee == null
		ItemData.Slot.GUN:
			return inventory.gun == null
	for weapon: ItemStack in [inventory.gun, inventory.melee]:
		if weapon != null and Arsenal.BY_ITEM.has(weapon.id) and Arsenal.BY_ITEM[weapon.id].ammo_id == stack.id:
			var limit: int = _stats.ammo_pockets * Items.get_data(stack.id).stack_size
			return inventory.count_of(stack.id) < limit and can_accept(stack)
	return false


## Подарок игрока берёт любой, если есть куда положить. Оружие меняет на подаренное.
func can_accept(stack: ItemStack) -> bool:
	var data: ItemData = Items.get_data(stack.id)
	if data.slot != ItemData.Slot.POCKET:
		return true
	return _player.inventory.pockets.any(func(pocket: ItemStack) -> bool:
		return pocket == null or (pocket.id == stack.id and pocket.count < data.stack_size))


# ---------- Внутреннее ----------

func _select(slot: int) -> void:
	if _player.inventory.selected != slot:
		release()
		_player.inventory.select(slot)


func _has_ammo() -> bool:
	var gun: ItemStack = _player.inventory.gun
	return gun != null and (gun.loaded > 0 or _player.inventory.count_of(Arsenal.BY_ITEM[gun.id].ammo_id) > 0)


## Топор без сил и пила без бензина не лучше выстрела в упор.
func _has_good_melee() -> bool:
	var melee: ItemStack = _player.inventory.melee
	if melee == null:
		return false
	if Arsenal.BY_ITEM[melee.id].kind == WeaponStats.Kind.SAW:
		return melee.fuel > 0.0
	return _player.vitals.stamina >= Arsenal.get_stats(melee).stamina_cost


## Дробью издалека только тратишь патроны.
func _get_gun_range(gun: WeaponStats) -> float:
	return gun.half_damage_distance if gun.half_damage_distance > 0.0 else gun.max_range


func _get_target_point(enemy: Enemy) -> Vector3:
	return BotSenses.get_head_point(enemy) if is_aiming_at_head and is_shooting_mode() \
		else BotSenses.get_aim_point(enemy)


func _is_aimed_at(enemy: Enemy) -> bool:
	if _weapon.stats == null:
		return false
	var eyes: Transform3D = _player.get_eyes()
	var offset: Vector3 = _get_target_point(enemy) - eyes.origin
	var angle: float = rad_to_deg(offset.angle_to(-eyes.basis.z))
	if is_shooting_mode():
		return angle <= _stats.aim_error + rad_to_deg(atan2(AIM_TOLERANCE, offset.length()))
	return angle <= MELEE_ANGLE and offset.length() <= _weapon.stats.max_range + AIM_TOLERANCE


func _can_salt(enemy: Enemy) -> bool:
	return enemy is Banshee and not (enemy as Banshee).is_trapped() and _clock >= _next_salt and _find_salt() >= 0


## Слот с солью или -1.
func _find_salt() -> int:
	for index: int in _player.inventory.pockets.size():
		var stack: ItemStack = _player.inventory.pockets[index]
		if stack != null and stack.id == SaltPlacer.SALT:
			return Inventory.SLOTS - Inventory.POCKETS + index
	return -1


func _is_useful(enemy: Enemy, slot: int) -> bool:
	return _useless_until.get(_get_key(enemy, slot), 0.0) <= _clock


## Освящённые патроны — другое оружие: призрака берут только они. В круге из соли его берёт всё,
## поэтому прежние промахи по нему не считаются.
func _get_key(enemy: Enemy, slot: int) -> String:
	var stack: ItemStack = _player.inventory.get_slot(slot)
	var kind: String = "fists" if stack == null else String(stack.id)
	if slot == GUN_SLOT and stack != null and stack.loaded_blessed > 0:
		kind += "+"
	if enemy is Banshee and (enemy as Banshee).is_trapped():
		kind += " в соли"
	return "%d %s" % [enemy.get_instance_id(), kind]


func _remember(enemy: Enemy) -> void:
	var attempt := Attempt.new()
	attempt.enemy = enemy
	attempt.key = _get_key(enemy, _player.inventory.selected)
	attempt.health = enemy.health
	_attempts.append(attempt)


func _judge(attempt: Attempt) -> void:
	if not is_instance_valid(attempt.enemy) or not attempt.enemy.is_alive():
		_failures.erase(attempt.key)
	elif attempt.enemy.health < attempt.health:
		_failures[attempt.key] = 0
	else:
		_failures[attempt.key] = _failures.get(attempt.key, 0) + 1
		if _failures[attempt.key] >= USELESS_AFTER:
			_failures[attempt.key] = 0
			_useless_until[attempt.key] = _clock + USELESS_TIME
