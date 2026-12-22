class_name Weapon
extends Node3D
## Оружие в руках: спуск, взмах, отдача, вспышка и следы от пуль.
## Что в руках, решает Inventory. Попадание считает только хозяин игрока и сразу показывает эффекты,
## а урон, патроны и бензин просит у хоста через WeaponHost.
##
## У стрельбы три этапа (Stage). В игре всегда третий, первые два нужны сценам съёмки «до/после».

enum Stage {
	BARE = 1,   ## голая стрельба: луч и урон, ничего не видно и не слышно
	BASIC = 2,  ## базовые вспышка, звук, крошка и дырка
	JUICY = 3,  ## отдача пружиной, тряска, разброс, дым, искры, дырки по материалу
}

const MAX_BULLET_HOLES: int = 80
const FLASH_TIME: float = 0.05
const RECOIL_RECOVERY: float = 14.0

const CAMERA_SHAKE_DECAY: float = 3.2
const SHAKE_ROLL: float = 2.2  # градусы
const SHAKE_OFFSET: float = 0.02  # метры
const WARM_UP_TIME: float = 0.4
## Сборка шейдеров съедает всё время прогрева за один кадр, а рисуются эффекты в следующих.
const WARM_UP_FRAMES: int = 10
const HOLES_GROUP: StringName = &"bullet_holes"

## Толчок: оружие резко уходит вперёд поперёк груди и возвращается.
const SHOVE_TIME: float = 0.38
const SHOVE_PEAK: float = 0.3  # доля времени до самой дальней точки
const SHOVE_REACH: Vector3 = Vector3(-0.12, 0.05, -0.26)
const SHOVE_TURN: Vector3 = Vector3(0.1, 0.25, 0.75)  # радианы
## Куда клонит голову за взмахом: справа, слева, сверху. Градусы: x — вниз-вверх, z — набок.
const SWING_LEAN: Array[Vector3] = [Vector3(0.0, 0.0, 0.9), Vector3(0.0, 0.0, -0.9), Vector3(-1.4, 0.0, 0.0)]
const FINISHER_SHAKE: float = 0.3
const SHOVE_SHAKE: float = 0.45
## Нажатие чуть раньше срока не теряется, а ждёт готовности столько секунд.
const CLICK_BUFFER: float = 0.18
const DRY_CLICK_PAUSE: float = 0.3
const EQUIP_TIME: float = 0.3
const HIT_SOUND_SCENE: PackedScene = preload("res://game/player/weapon/hit_sound.tscn")
## Пила трясёт камеру, пока режет: сколько тряски держать и как быстро она пропадает без цели.
const SAW_SHAKE: float = 0.42
## Какую долю времени рука несёт патрон до щелчка.
const SHELL_MOMENT: float = 0.6
const SAW_CUT_TIME: float = 0.16
## Базовые жёсткость и затухание пружин. Их меняет WeaponStats.recoil_tempo.
const SPRING_POSITION: Vector2 = Vector2(260.0, 20.0)
const SPRING_ROTATION: Vector2 = Vector2(190.0, 17.0)
const SPRING_CAMERA: Vector2 = Vector2(150.0, 19.0)

static var stage: Stage = Stage.JUICY
## Отдача и тряска третьего этапа на любом этапе. Нужно для ролика, где улучшения добавляются по одному.
static var is_recoil_forced: bool = false
## Стрелять без патронов в сценах съёмки.
static var is_ammo_endless: bool = false

## Пистолет первых двух этапов.
@export var pistol_stats: WeaponStats
@export var bullet_hole_scene: PackedScene
@export var muzzle_blast_scene: PackedScene
@export var impact_scene: PackedScene

## Что сейчас в руках. null, если выбран карман с предметом, а не оружие.
var stats: WeaponStats
var is_reloading: bool = false
var inventory: Inventory

var _model: WeaponModel
var _shown_slot: int = -1
var _is_remote: bool = false
var _hold_shift: Vector3 = Vector3.ZERO
var _clock: float = 0.0
## Когда можно стрелять снова, для каждого оружия отдельно: сменой рук паузу не обойти.
var _ready_at: Dictionary[DamageInfo.Source, float] = {}
var _equipped_at: float = 0.0
var _is_trigger_held: bool = false
var _click_left: float = 0.0
var _is_reload_wanted: bool = false
## Взмах уже начат, до удара осталось столько секунд. -1, если не замахиваемся.
var _strike_left: float = -1.0
var _combo: SwingCombo = SwingCombo.new()
var _swing_index: int = 0
var _is_sawing: bool = false
var _shove_left: float = 0.0
var _saw_tick_left: float = 0.0
var _cut_left: float = 0.0
## Выстрелы, на которые хост ещё не ответил. Их уже нет в магазине, хотя хост об этом не знает.
var _shots_in_flight: int = 0
## Патроны в магазине по последним данным хоста: всего и освящённых.
var _host_loaded: Vector2i = Vector2i.ZERO
var _is_own_change: bool = false

var _flash_left: float = 0.0
var _bullet_holes: Array[Node3D] = []
var _spread: float = 0.0  # добавка к разбросу от серии выстрелов, в градусах
var _shake: float = 0.0
var _shown_stage: Stage = Stage.BASIC
var _shell_tween: Tween  # щелчки патронов, пока их вставляют по одному
var _kick_position: RecoilSpring = RecoilSpring.new(SPRING_POSITION.x, SPRING_POSITION.y)
var _kick_rotation: RecoilSpring = RecoilSpring.new(SPRING_ROTATION.x, SPRING_ROTATION.y)
var _kick_camera: RecoilSpring = RecoilSpring.new(SPRING_CAMERA.x, SPRING_CAMERA.y)

@onready var _rest_position: Vector3 = position
@onready var _rest_rotation: Vector3 = rotation
@onready var _player: Player = owner as Player
@onready var _host: WeaponHost = $Host
@onready var _muzzle_flash: Node3D = $MuzzleFlash
@onready var _shot_sound: AudioStreamPlayer3D = $ShotSound
@onready var _action_sound: AudioStreamPlayer3D = $ActionSound
@onready var _saw_sound: AudioStreamPlayer3D = $SawSound
@onready var _basic_sound: AudioStream = _shot_sound.stream
@onready var _muzzle: Node3D = $Muzzle
@onready var _barrel_smoke: GPUParticles3D = $Muzzle/BarrelSmoke
@onready var _barrel_smoke_timer: Timer = $Muzzle/BarrelSmoke/Timer
@onready var _camera: Camera3D = get_parent() as Camera3D


func _ready() -> void:
	# Дети готовы раньше игрока, поэтому его переменные ещё пусты.
	inventory = _player.get_node(^"Inventory") as Inventory
	inventory.changed.connect(_on_inventory_changed)
	# Сразу, а не в следующем _process: бот меняет слот и жмёт на спуск в одном кадре.
	inventory.selected_changed.connect(_refresh_held)
	_barrel_smoke_timer.timeout.connect(func() -> void: _barrel_smoke.emitting = false)
	_shown_stage = stage
	_refresh_held()
	_warm_up.call_deferred()


func _process(delta: float) -> void:
	_clock += delta
	_flash_left = maxf(_flash_left - delta, 0.0)
	_muzzle_flash.visible = _flash_left > 0.0
	if _shown_stage != stage:
		_reset_recoil()
		_shown_stage = stage
		_refresh_held()
	if _shown_slot != inventory.selected:
		_refresh_held()
	if is_multiplayer_authority():
		_process_trigger(delta)
	_process_saw_look(delta)
	if stage == Stage.JUICY or is_recoil_forced:
		_process_juicy(delta)
		return
	var weight: float = 1.0 - exp(-RECOIL_RECOVERY * delta)
	position = position.lerp(_rest_position, weight)
	rotation = rotation.lerp(_rest_rotation, weight)


func _unhandled_input(event: InputEvent) -> void:
	if not _player.is_local_human():
		return
	# Правую отпускают и после Ctrl+левой на macOS, см. Player.
	if event.is_action_released(&"shoot") or event.is_action_released(&"shove") or event.is_action_pressed(&"ui_cancel"):
		release_trigger()
	elif event.is_action_pressed(&"reload") and not event.is_echo():
		start_reload()


## Кнопку мыши отпустили в другом окне: события об этом не будет.
func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and is_node_ready():
		release_trigger()


# --- Что в руках ---

## Предмет, которым сейчас действуем. null значит кулаки (или карман, тогда и stats пуст).
func get_held_stack() -> ItemStack:
	match inventory.selected:
		0: return inventory.melee
		1: return inventory.gun
	return null


## Точка, из которой смотрит и стреляет игрок.
func get_eye() -> Vector3:
	return _camera.global_position


## Лежачий, мёртвый или занятый бинтом игрок оружием не пользуется.
func can_act() -> bool:
	return _player.can_act()


## Параметры предмета. На первых двух этапах вместо револьвера пистолет.
func get_stats_for(stack: ItemStack) -> WeaponStats:
	if stage != Stage.JUICY and stack != null and stack.id == pistol_stats.item_id:
		return pistol_stats
	return Arsenal.get_stats(stack)


func _on_inventory_changed() -> void:
	if _is_own_change:
		return
	if _predicts_ammo() and inventory.gun != null:
		_host_loaded = Vector2i(inventory.gun.loaded, inventory.gun.loaded_blessed)
		_predict_ammo()
	_refresh_held()


## Свой игрок на клиенте: патроны списываем сразу, не дожидаясь хоста.
func _predicts_ammo() -> bool:
	return is_multiplayer_authority() and not multiplayer.is_server()


## Хост ещё не знает о последних выстрелах, поэтому его число патронов больше настоящего.
func _predict_ammo() -> void:
	if inventory.gun == null:
		return
	inventory.gun.loaded = maxi(_host_loaded.x - _shots_in_flight, 0)
	inventory.gun.loaded_blessed = maxi(_host_loaded.y - _shots_in_flight, 0)
	_is_own_change = true
	inventory.changed.emit()
	_is_own_change = false


## Сверяет руки с инвентарём. У всех игроков: чужое оружие тоже видно.
func _refresh_held() -> void:
	_shown_slot = inventory.selected
	var stack: ItemStack = get_held_stack()
	# Пустой слот огнестрельного и карманы — это пустые руки, а не кулаки.
	var fresh: WeaponStats = null
	if stack != null or inventory.selected == 0:
		fresh = get_stats_for(stack)
	if fresh == stats and _model != null:
		return
	var has_same_model: bool = _model != null and stats != null and fresh != null \
		and fresh.model_scene == stats.model_scene
	stats = fresh
	_stop_actions()
	if not has_same_model:
		_show_model()
	_model.on_stage_changed()
	if stats != null:
		_set_recoil_tempo(stats.recoil_tempo)


func _show_model() -> void:
	if _model != null:
		_model.queue_free()
	_model = (stats.model_scene.instantiate() if stats != null else WeaponModel.new()) as WeaponModel
	add_child(_model)
	if _is_remote:
		_model.make_remote()
	_muzzle.position = _model.get_muzzle_position()
	_equipped_at = _clock
	_model.play_equip(EQUIP_TIME)


## Прерывает всё, что делали прежним оружием.
func _stop_actions() -> void:
	_strike_left = -1.0
	_is_reload_wanted = false
	_click_left = 0.0
	_spread = 0.0
	if is_reloading:
		is_reloading = false
		_action_sound.stop()
		if _model != null:
			_model.stop_reload()
	if _is_sawing:
		_set_sawing(false)
	_barrel_smoke.emitting = false


## Модель в руках. К её рукам тело игрока подводит свои.
func get_model() -> WeaponModel:
	return _model


## Чужое оружие тело опускает от глаз к своим рукам. shift — от места, где его держат от первого лица.
func set_hold_shift(shift: Vector3) -> void:
	_rest_position += shift - _hold_shift
	_hold_shift = shift


## Чужое оружие: включаем обычную глубину, иначе оно просвечивает сквозь стены.
func make_remote() -> void:
	_is_remote = true
	_model.make_remote()


# --- Спуск ---

## Нажать на спуск. Вызывается только у хозяина игрока. Держит спуск нажатым до release_trigger.
## Возвращает false, если оружие ещё не готово. Тогда нажатие немного подождёт и сработает само.
func try_fire(camera: Camera3D, _shooter: CollisionObject3D) -> bool:
	_camera = camera
	_is_trigger_held = true
	if _use():
		return true
	# В сценах съёмки спуск жмут каждый кадр, пока не выстрелит, там ждать нажатию незачем.
	_click_left = 0.0 if is_ammo_endless else CLICK_BUFFER
	return false


func release_trigger() -> void:
	_is_trigger_held = false
	if _is_sawing:
		_set_sawing(false)


## Топор уже летит или пила режет: руки заняты.
func can_shove() -> bool:
	return _strike_left < 0.0 and not _is_sawing


## Хозяин: рывок вбок наклоняет голову.
func play_dodge(side: float) -> void:
	_kick_camera.kick(Vector3(0.0, 0.0, deg_to_rad(-2.2) * side) * 27.0)


## У всех: толчок руками вместе с тем, что в них есть. has_hit — кого-то задело.
func play_shove(has_hit: bool) -> void:
	_shove_left = SHOVE_TIME
	_kick_camera.kick(Vector3(deg_to_rad(-1.6), 0.0, 0.0) * 27.0)
	if has_hit:
		_shake = minf(_shake + SHOVE_SHAKE, 1.0)


func start_reload() -> void:
	_is_reload_wanted = true


## Пауза после прошлого выстрела или взмаха кончилась, оружие уже в руках.
func is_ready() -> bool:
	return stats != null and _strike_left < 0.0 and _clock >= _ready_at.get(stats.source, 0.0) \
		and _clock >= _equipped_at + EQUIP_TIME


## Сколько осталось в самом оружии: патронов или секунд бензина. Кулаки и топор всегда готовы, у них 1.
func get_loaded() -> float:
	var stack: ItemStack = get_held_stack()
	if stats == null:
		return 0.0
	if stack == null:
		return 1.0
	# Смотрим на предмет, а не на stats: у пустой пилы там уже параметры дубинки.
	match Arsenal.BY_ITEM[stack.id].kind:
		WeaponStats.Kind.GUN: return stack.loaded
		WeaponStats.Kind.SAW: return stack.fuel
	return 1.0


## Сколько патронов или канистр к этому оружию лежит в карманах.
func get_reserve() -> int:
	var stack: ItemStack = get_held_stack()
	if stack == null or not Arsenal.BY_ITEM.has(stack.id):
		return 0
	return inventory.count_of(Arsenal.BY_ITEM[stack.id].ammo_id)


func _process_trigger(delta: float) -> void:
	if not can_act():
		_stop_actions()
		release_trigger()
		return
	if _strike_left >= 0.0:
		_strike_left -= delta
		if _strike_left < 0.0:
			_strike()
	if _is_sawing:
		_process_sawing(delta)
	elif _click_left > 0.0 or (_is_trigger_held and stats != null and stats.kind != WeaponStats.Kind.GUN):
		_click_left -= delta
		if _use():
			_click_left = 0.0
	if _is_reload_wanted and not is_reloading and is_ready():
		_is_reload_wanted = false
		_begin_reload()


func _use() -> bool:
	if not is_ready() or not can_act() or _shove_left > 0.0:
		return false
	match stats.kind:
		WeaponStats.Kind.GUN:
			return _shoot()
		WeaponStats.Kind.MELEE:
			return false if is_reloading else _swing()
		WeaponStats.Kind.SAW:
			if is_reloading:
				return false
			_set_sawing(true)
	return true


func _set_ready_in(seconds: float) -> void:
	_ready_at[stats.source] = _clock + seconds


# --- Выстрел ---

func _shoot() -> bool:
	var gun: ItemStack = inventory.gun
	if gun.loaded <= 0:
		if not is_reloading:
			_set_ready_in(DRY_CLICK_PAUSE)
			_show_dry_click.rpc()
			_is_reload_wanted = true
		return false
	if is_reloading:
		if not stats.reloads_one_by_one:
			return false
		_show_reload.rpc(false)  # хост прервёт её сам, когда получит выстрел
	_set_ready_in(stats.fire_interval)

	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var players: Array[RID] = Player.get_all_rids(get_tree())
	var view: Basis = _get_view_with_spread()
	var targets: Array = []  # что просим у хоста: [путь, точка в мире]
	var marks: Array = []    # что рисуем у всех: [путь, точка и нормаль в координатах цели]
	for direction: Vector3 in WeaponBallistics.get_directions(view, stats):
		var hit: Dictionary = WeaponBallistics.cast_bullet(
			space, get_eye(), direction, stats.max_range, stats.hit_radius, players, gun.loaded_blessed > 0)
		if hit.is_empty() or hit["collider"] == null:
			continue
		if WeaponBallistics.is_target(hit["collider"]):
			targets.append([(hit["collider"] as Node).get_path(), hit["position"]])
		marks.append(_make_mark(hit))
	# Сначала показываем: если враг умрёт от этого выстрела, след ещё успеет за него зацепиться.
	_show_shot.rpc(marks)
	if _predicts_ammo():
		_shots_in_flight += 1
		_predict_ammo()
	_host.send_shot(gun.id, targets)
	return true


## Хост разобрался с выстрелом. Свежий инвентарь от него уже пришёл, с этим выстрелом внутри.
func acknowledge_shot() -> void:
	if not is_multiplayer_authority():
		_acknowledge_shot.rpc_id(get_multiplayer_authority())


@rpc("any_peer", "call_remote", "reliable")
func _acknowledge_shot() -> void:
	if multiplayer.get_remote_sender_id() != 1:
		return
	_shots_in_flight = maxi(_shots_in_flight - 1, 0)
	_predict_ammo()


## Взгляд игрока. На третьем этапе случайно отклоняется в пределах разброса.
func _get_view_with_spread() -> Basis:
	var view: Basis = _camera.global_basis.orthonormalized()
	if stage != Stage.JUICY or stats.spread_max <= 0.0:
		return view
	var angle: float = deg_to_rad(minf(stats.spread_min + _spread, stats.spread_max))
	_spread = minf(_spread + stats.spread_per_shot, stats.spread_max)
	# sqrt раскладывает пули по кругу равномерно, без него они кучкуются в центре.
	var axis: Vector3 = view.x.rotated(view.z, randf() * TAU)
	return view.rotated(axis, angle * sqrt(randf()))


## Точку и нормаль шлём в координатах цели: если цель двигается,
## у других игроков она стоит в другом месте, и дырка должна поехать вместе с ней.
func _make_mark(hit: Dictionary) -> Array:
	var target: Node3D = hit["collider"] as Node3D
	return [target.get_path(), target.to_local(hit["position"]), target.global_basis.inverse() * hit["normal"]]


# --- Удар и пила ---

func _swing() -> bool:
	if stats.stamina_cost > 0.0 and not _player.vitals.try_spend_stamina(stats.stamina_cost):
		return false
	_set_ready_in(stats.fire_interval)
	_strike_left = stats.strike_delay
	_swing_index = _combo.advance(stats, _clock)
	_show_swing.rpc(_swing_index)
	return true


## Замах закончился, лезвие дошло до цели.
func _strike() -> void:
	var stack: ItemStack = inventory.melee
	var hit: Dictionary = _reach()
	var targets: Array = []
	if not hit.is_empty():
		if WeaponBallistics.is_target(hit["collider"]):
			targets.append([(hit["collider"] as Node).get_path(), hit["position"]])
		_show_strike.rpc(_make_mark(hit))
	_host.send_strike(&"" if stack == null else stack.id, targets)


## До чего достаём оружием ближнего боя прямо сейчас.
func _reach() -> Dictionary:
	var hit: Dictionary = WeaponBallistics.cast(
		get_world_3d().direct_space_state, get_eye(), -_camera.global_basis.z.normalized(),
		stats.max_range, stats.hit_radius, Player.get_all_rids(get_tree()))
	return {} if hit.is_empty() or hit["collider"] == null else hit


func _set_sawing(is_on: bool) -> void:
	_is_sawing = is_on
	if not is_multiplayer_authority():
		return
	_saw_tick_left = stats.fire_interval if stats != null else 0.0
	_host.send_sawing(is_on)
	_show_sawing.rpc(is_on)


func _process_sawing(delta: float) -> void:
	_saw_tick_left -= delta
	if _saw_tick_left > 0.0:
		return
	# Цикла нет намеренно: на просевшем кадре лишние шаги хост всё равно отклонит.
	_saw_tick_left = maxf(_saw_tick_left + stats.fire_interval, 0.0)
	var hit: Dictionary = _reach()
	if hit.is_empty() or not WeaponBallistics.is_target(hit["collider"]):
		return
	_host.send_saw_hit((hit["collider"] as Node).get_path(), hit["position"])
	_show_cut.rpc()


# --- Перезарядка ---

func _begin_reload() -> void:
	var stack: ItemStack = get_held_stack()
	if Arsenal.get_reload_room(stack) == 0 or inventory.count_of(Arsenal.BY_ITEM[stack.id].ammo_id) == 0:
		return
	_show_reload.rpc(true)
	_host.send_reload(true)


## Хост: патроны в магазине, можно стрелять. Говорит всем.
func finish_reload() -> void:
	_finish_reload.rpc()


@rpc("any_peer", "call_local", "reliable")
func _finish_reload() -> void:
	if multiplayer.get_remote_sender_id() == 1 and is_reloading:
		is_reloading = false
		_model.stop_reload()


# --- Показ у всех игроков, включая самого стрелка. Вызвать может только хозяин этого игрока. ---

@rpc("authority", "call_local", "reliable")
func _show_shot(marks: Array) -> void:
	if stage == Stage.BARE or stats == null:
		return
	if stage == Stage.JUICY:
		_play_juicy_shot()
	else:
		_play_basic_shot()
	for mark: Array in marks:
		_show_mark(mark, true)
	_play_hits(marks)


@rpc("authority", "call_local", "reliable")
func _show_dry_click() -> void:
	_model.play_dry_click()
	if stats != null:
		_play_action(stats.dry_sounds)


@rpc("authority", "call_local", "reliable")
func _show_swing(index: int) -> void:
	if stats == null:
		return
	_model.play_swing(stats, index)
	_swing_index = index
	_kick_camera.kick(SWING_LEAN[index % SWING_LEAN.size()] * deg_to_rad(27.0))
	_play_action(stats.swing_sounds)


@rpc("authority", "call_local", "reliable")
func _show_strike(mark: Array) -> void:
	if stats == null:
		return
	_model.play_strike()
	_kick_springs()
	if SwingCombo.is_finisher(stats, _swing_index):
		_shake = minf(_shake + FINISHER_SHAKE, 1.0)
	if _show_mark(mark, false):
		_play_action(stats.strike_sounds)
	else:
		_play_hits([mark])


@rpc("authority", "call_local", "reliable")
func _show_sawing(is_on: bool) -> void:
	_is_sawing = is_on
	_model.set_running(is_on)


@rpc("authority", "call_local", "unreliable")
func _show_cut() -> void:
	_cut_left = SAW_CUT_TIME


@rpc("authority", "call_local", "reliable")
func _show_reload(is_on: bool) -> void:
	is_reloading = is_on
	if _shell_tween != null:
		_shell_tween.kill()
	var stack: ItemStack = get_held_stack()
	if not is_on or stack == null or not Arsenal.BY_ITEM.has(stack.id):
		_model.stop_reload()
		return
	var full: WeaponStats = Arsenal.BY_ITEM[stack.id]  # у пустой пилы stats — это дубинка
	_model.play_reload(full.reload_time, full.reloads_one_by_one)
	if full.reloads_one_by_one:
		_play_shells(full)
	else:
		_play_action(full.reload_sounds)


## Щелчок на каждый патрон, в такт левой руке. Замолкает, когда перезарядка кончилась или её прервали.
func _play_shells(full: WeaponStats) -> void:
	var insert_time: float = full.reload_time * SHELL_MOMENT
	_shell_tween = create_tween().set_loops()
	_shell_tween.tween_interval(insert_time)
	_shell_tween.tween_callback(_play_action.bind(full.reload_sounds))
	_shell_tween.tween_interval(full.reload_time - insert_time)


## След на мире. Кровь и раны на врагах рисуют сами враги. Возвращает true, если попали в мир.
func _show_mark(mark: Array, has_hole: bool) -> bool:
	var target: Node3D = get_node_or_null(mark[0]) as Node3D
	if target == null:
		return false
	var point: Vector3 = target.to_global(mark[1])
	var normal: Vector3 = (target.global_basis * (mark[2] as Vector3)).normalized()
	if stage == Stage.BASIC:
		_add_bullet_hole(target, point, normal)
	elif not WeaponBallistics.is_target(target):
		var impact: BulletImpact = impact_scene.instantiate() as BulletImpact
		target.add_child(impact)
		impact.setup(target, point, normal, has_hole)
		_remember_hole(impact)
		return true
	return false


func _play_basic_shot() -> void:
	_flash_left = FLASH_TIME
	_muzzle_flash.rotation.z = randf() * TAU
	_muzzle_flash.visible = true
	if is_recoil_forced:
		_kick_springs()
	else:
		position = _rest_position + Vector3(0.0, 0.0, stats.kick_distance)
		rotation = _rest_rotation + Vector3(deg_to_rad(stats.kick_angle), 0.0, 0.0)
	_shot_sound.stream = _basic_sound
	_shot_sound.pitch_scale = randf_range(0.95, 1.05)
	_shot_sound.play()


func _play_juicy_shot() -> void:
	_kick_springs()
	_model.play_shot(stats.fire_interval)
	var blast: MuzzleBlast = muzzle_blast_scene.instantiate() as MuzzleBlast
	blast.configure(stats)
	_muzzle.add_child(blast)
	_barrel_smoke.emitting = true
	_barrel_smoke_timer.start()
	if not stats.shot_sounds.is_empty():
		_shot_sound.stream = stats.shot_sounds.pick_random()
		_shot_sound.pitch_scale = randf_range(0.96, 1.04)
		_shot_sound.play()


## Один звук на врага, сколько бы дробин он ни поймал. Попадание в голову важнее.
func _play_hits(marks: Array) -> void:
	if stage != Stage.JUICY:
		return
	var heard: Dictionary[Node, Hitbox] = {}
	for mark: Array in marks:
		var hitbox: Hitbox = get_node_or_null(mark[0]) as Hitbox
		if hitbox == null or hitbox.absorbs(stats.source):
			continue
		if not heard.has(hitbox.owner_enemy) or hitbox.group == Hitbox.Group.HEAD:
			heard[hitbox.owner_enemy] = hitbox
	for hitbox: Hitbox in heard.values():
		var sound: AudioStream = stats.body_hit_sound
		if hitbox.group == Hitbox.Group.HEAD:
			sound = stats.head_hit_sound
		if sound != null:
			_play_hit_later(sound, hitbox.global_position, stats.hit_sound_delay)


func _play_hit_later(sound: AudioStream, point: Vector3, delay: float) -> void:
	await get_tree().create_timer(delay, false).timeout
	if not is_inside_tree():
		return
	var player: AudioStreamPlayer3D = HIT_SOUND_SCENE.instantiate()
	player.stream = sound
	add_child(player)
	player.global_position = point
	player.finished.connect(player.queue_free)
	player.play()


func _play_action(sounds: Array[AudioStream]) -> void:
	if sounds.is_empty() or stage == Stage.BARE:
		return
	_action_sound.stream = sounds.pick_random()
	_action_sound.pitch_scale = randf_range(0.96, 1.04)
	_action_sound.play()


func _process_saw_look(delta: float) -> void:
	_cut_left = maxf(_cut_left - delta, 0.0)
	var is_cutting: bool = _is_sawing and _cut_left > 0.0
	_model.is_cutting = is_cutting
	if is_cutting:
		_shake = maxf(_shake, SAW_SHAKE)
	var loop: AudioStream = null
	if _is_sawing and stats != null:
		loop = stats.cut_loop if is_cutting else stats.idle_loop
	if _saw_sound.stream != loop:
		_saw_sound.stream = loop
		if loop != null:
			_saw_sound.play()


# --- Отдача ---

func _set_recoil_tempo(tempo: float) -> void:
	var springs: Dictionary[RecoilSpring, Vector2] = {
		_kick_position: SPRING_POSITION, _kick_rotation: SPRING_ROTATION, _kick_camera: SPRING_CAMERA,
	}
	for spring: RecoilSpring in springs:
		spring.stiffness = springs[spring].x * tempo * tempo
		spring.damping = springs[spring].y * tempo


func _kick_springs() -> void:
	# На втором этапе у пистолета нет камеры и тряски, их берём у револьвера.
	var recoil: WeaponStats = Arsenal.BY_ITEM[stats.item_id] if stats == pistol_stats else stats
	var tempo: float = recoil.recoil_tempo
	# Скорость пружины подобрана так, чтобы пик отклонения был близок к числам из stats.
	_kick_position.kick(Vector3(0.0, 0.012, recoil.kick_distance) * 30.0 * tempo)
	_kick_rotation.kick(Vector3(
		deg_to_rad(recoil.kick_angle),
		deg_to_rad(randf_range(-2.0, 2.0)),
		deg_to_rad(randf_range(-5.0, 5.0))
	) * 25.0 * tempo)
	_kick_camera.kick(Vector3(
		deg_to_rad(recoil.camera_kick),
		deg_to_rad(recoil.camera_kick_side) * randf_range(-1.0, 1.0),
		0.0
	) * 27.0 * tempo)
	_shake = minf(_shake + recoil.shake, 1.0)


## Отдача на пружинах: оружие отбрасывает, оно возвращается и чуть проскакивает.
func _process_juicy(delta: float) -> void:
	_kick_position.step(delta)
	_kick_rotation.step(delta)
	_shove_left = maxf(_shove_left - delta, 0.0)
	var shove: float = _get_shove_share()
	position = _rest_position + _kick_position.value + SHOVE_REACH * shove
	rotation = _rest_rotation + _kick_rotation.value + SHOVE_TURN * shove
	if stats != null:
		_spread = maxf(_spread - stats.spread_recovery * delta, 0.0)

	if _camera == null or not is_multiplayer_authority():
		return
	_kick_camera.step(delta)
	_shake = maxf(_shake - CAMERA_SHAKE_DECAY * delta, 0.0)
	# Квадрат делает тряску резкой в начале и мягкой в конце. Крен и сдвиг не уводят прицел.
	var power: float = _shake * _shake
	_camera.rotation = _kick_camera.value
	_camera.rotation.z += deg_to_rad(SHAKE_ROLL) * power * randf_range(-1.0, 1.0)
	_camera.h_offset = SHAKE_OFFSET * power * randf_range(-1.0, 1.0)
	_camera.v_offset = SHAKE_OFFSET * power * randf_range(-1.0, 1.0)


## Насколько руки сейчас вытянуты, от 0 до 1: вперёд рывком, назад плавно.
func _get_shove_share() -> float:
	var time: float = 1.0 - _shove_left / SHOVE_TIME
	if time < SHOVE_PEAK:
		return ease(time / SHOVE_PEAK, 0.4)
	return 1.0 - smoothstep(SHOVE_PEAK, 1.0, time)


## При смене этапа ставим оружие и камеру ровно, чтобы кадры «до» и «после» совпадали.
func _reset_recoil() -> void:
	for spring: RecoilSpring in [_kick_position, _kick_rotation, _kick_camera]:
		spring.reset()
	_shake = 0.0
	_spread = 0.0
	_flash_left = 0.0
	_barrel_smoke.emitting = false
	position = _rest_position
	rotation = _rest_rotation
	if _camera != null and is_multiplayer_authority():
		_camera.rotation = Vector3.ZERO
		_camera.h_offset = 0.0
		_camera.v_offset = 0.0


# --- Следы пуль ---

## Убирает все дырки со сцены (кнопка «сброс» в сцене для съёмки).
static func clear_holes(tree: SceneTree) -> void:
	for hole: Node in tree.get_nodes_in_group(HOLES_GROUP):
		hole.queue_free()


## След крепится к самому объекту, поэтому двигается вместе с ним.
func _add_bullet_hole(target: Node3D, point: Vector3, normal: Vector3) -> void:
	var hole: Node3D = bullet_hole_scene.instantiate() as Node3D
	target.add_child(hole)
	# Декаль проецируется вдоль своей оси -Y, поэтому Y смотрит наружу по нормали.
	var basis_on_surface: Basis = Basis(Quaternion(Vector3.UP, normal))
	if normal.is_equal_approx(Vector3.DOWN):
		basis_on_surface = Basis(Vector3.RIGHT, PI)
	basis_on_surface = basis_on_surface * Basis(Vector3.UP, randf() * TAU)
	hole.global_transform = Transform3D(basis_on_surface, point)

	_remember_hole(hole)


func _remember_hole(hole: Node3D) -> void:
	hole.add_to_group(HOLES_GROUP)
	_bullet_holes.append(hole)
	if _bullet_holes.size() > MAX_BULLET_HOLES:
		# Нетипизированная переменная: объект мог быть удалён вместе с целью.
		var oldest: Variant = _bullet_holes.pop_front()
		if is_instance_valid(oldest):
			(oldest as Node3D).queue_free()


# --- Прогрев ---

## Видеокарта собирает шейдеры эффекта, когда видит его впервые, и игра в этот момент замирает.
## Поэтому сразу после появления один раз рисуем все эффекты и всё оружие прямо перед камерой,
## а экран загрузки держим поверх: пауза уходит в загрузку, а не на первый выстрел.
## Рисуем именно в главном окне: для другого окна видеокарте нужны другие шейдеры.
func _warm_up() -> void:
	if _camera == null or not _player.is_local_human():
		return
	RunOverlay.hold_loading(self)
	# На паузе частицы стоят, и прогревать было бы нечего. Без паузы ждём, пока покажется город.
	while get_tree().paused or SceneReveal.is_active:
		await get_tree().process_frame

	var holder: Node3D = Node3D.new()
	_camera.add_child(holder)
	holder.position = Vector3(0.0, 0.0, -1.5)
	var effects: Array[Node] = [_barrel_smoke.duplicate(), _muzzle_flash.duplicate()]
	for scene: PackedScene in [muzzle_blast_scene, impact_scene, bullet_hole_scene]:
		effects.append(scene.instantiate())
	for effect: Node in effects:
		effect.set_script(null)  # без скрипта эффект не удалит сам себя
		holder.add_child(effect)
		(effect as Node3D).position = Vector3.ZERO
		(effect as Node3D).visible = true
		var particles: Array[Node] = effect.find_children("*", "GPUParticles3D")
		if effect is GPUParticles3D:
			particles.append(effect)
		for node: Node in particles:
			(node as GPUParticles3D).emitting = true
		await SceneReveal.show_part(get_tree())
	# Оружие рисуется двумя способами: своё поверх стен и чужое, с обычной глубиной.
	for item_stats: WeaponStats in Arsenal.BY_ITEM.values() + [Arsenal.FISTS]:
		for is_remote: bool in [false, true]:
			var model: WeaponModel = item_stats.model_scene.instantiate() as WeaponModel
			holder.add_child(model)
			if is_remote:
				model.make_remote()
			await SceneReveal.show_part(get_tree())
	await EffectsWarmUp.play(holder)
	await get_tree().create_timer(WARM_UP_TIME).timeout
	for i in WARM_UP_FRAMES:
		await get_tree().process_frame
	EffectsWarmUp.clean_up(get_tree())
	# Прячем, а не удаляем: вместе с последним материалом Godot выбросил бы и собранный шейдер.
	holder.visible = false
	holder.process_mode = Node.PROCESS_MODE_DISABLED
	RunOverlay.release_loading(self)
