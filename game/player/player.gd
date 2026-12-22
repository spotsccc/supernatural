class_name Player
extends CharacterBody3D
## Игрок от первого лица: движение, поза, обзор и раздача кнопок своим компонентам.
## Здоровье живёт в Vitals, вещи в Inventory, взгляд и подбор в Interactor, положение в сети шлёт NetworkSync.
##
## Человек и бот двигаются одним кодом: движение читает намерения (move_input, wants_*).
## У своего игрока их заполняют клавиши, у бота — его мозг на хосте.

## У хозяина, когда нога коснулась земли. Крадущийся шагает без сигнала. Для звуков.
signal stepped(kind: NoiseEvent.Kind)

const GROUP: StringName = &"players"
## Шум берём на высоте пояса: у самого пола его глушил бы сам пол.
const NOISE_HEIGHT: float = 1.0
const POSTURE_SPEED: float = 7.0
const MAX_PITCH: float = 85.0

@export var stats: PlayerStats
@export_range(0.0005, 0.01, 0.0001) var mouse_sensitivity: float = 0.0022

## Имя над HUD у напарников. Пусто — HUD назовёт игрока по номеру.
var display_name: String = ""

## Намерения. x вправо, y назад, как в Input.get_vector.
var move_input: Vector2 = Vector2.ZERO
var wants_sprint: bool = false
var wants_crouch: bool = false
var wants_jump: bool = false
## Рывок: -1 влево, 1 вправо, 0 — не нужен.
var wants_dodge: float = 0.0

## Персонажем с именем человека управляет код: прогоны баланса без людей. Клавиатура его не двигает.
var is_driven: bool = false

# Эти два свойства хозяин рассылает через StateSync.
@export var is_crouching: bool = false
@export var is_torch_lit: bool = false:
	set = _set_torch

## Верно только у хозяина.
var is_sprinting: bool = false

var _step_distance: float = 0.0

@onready var vitals: Vitals = $Vitals
@onready var inventory: Inventory = $Inventory
@onready var interactor: Interactor = $Interactor
@onready var bandager: Bandager = $Bandager
@onready var shover: Shover = $Shover
@onready var dodger: Dodger = $Dodger
@onready var dropper: ItemDropper = $ItemDropper
@onready var pinger: Pinger = $Pinger
@onready var spectator: Spectator = $Spectator
@onready var salt_placer: SaltPlacer = $Head/Camera3D/SaltPlacer
@onready var torch: HandTorch = $Torch

@onready var _head: Node3D = $Head
@onready var _camera: Camera3D = $Head/Camera3D
@onready var _weapon: Weapon = $Head/Camera3D/Weapon
@onready var _body: PlayerBody = $Body
@onready var _collision: CollisionShape3D = $CollisionShape3D
@onready var _capsule: CapsuleShape3D = _collision.shape as CapsuleShape3D
@onready var _hud: Hud = $Hud


func _enter_tree() -> void:
	# Хозяин игрока — тот, чей id записан в имени ноды. Ботов (отрицательное имя) ведёт хост.
	# Authority проставляется и всем детям; Vitals и Inventory возвращают её хосту.
	set_multiplayer_authority(maxi(name.to_int(), 1))
	add_to_group(GROUP)


func _ready() -> void:
	var is_mine: bool = is_local_human()
	# В сцене камера выключена: включённая перехватывала бы экран у хозяина, когда рядом появляется другой игрок.
	_camera.current = is_mine
	torch.setup(_head, $Head/Camera3D/TorchHolder/TorchView, is_mine)
	torch.is_lit = is_torch_lit
	set_process_unhandled_input(is_mine)
	if is_mine:
		_hud.setup(self)
		inventory.weapon_added.connect(_on_weapon_added)
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	else:
		_hud.queue_free()
		_weapon.make_remote()  # чужое оружие рисуем с обычной глубиной
	_body.setup(self, _weapon, _head, is_mine)
	vitals.downed.connect(_on_downed)
	vitals.revived.connect(_on_revived)
	vitals.died.connect(_on_died)
	_let_players_through()


## Мой собственный игрок, которым я управляю с клавиатуры. У ботов на хосте это false.
func is_local_human() -> bool:
	return is_multiplayer_authority() and name.to_int() > 0 and not is_driven


## Может ли игрок стрелять, бить, брать и выбрасывать вещи. Верно у хозяина и на хосте.
func can_act() -> bool:
	return vitals.is_active() and not bandager.is_bandaging


## Откуда и куда игрок смотрит, без тряски камеры.
func get_eyes() -> Transform3D:
	return _head.global_transform


## Повернуться лицом. Углы в радианах, pitch вверх. Для мозга бота: у человека обзор ведёт мышь.
func turn_to(yaw: float, pitch: float) -> void:
	var limit: float = deg_to_rad(MAX_PITCH)
	rotation.y = yaw
	_head.rotation.x = clampf(pitch, -limit, limit)


## У всех: персонажем вышедшего игрока теперь управляет бот на хосте. Вещи и здоровье остаются.
func hand_over_to_bot(new_name: String, new_display_name: String) -> void:
	interactor.forget_hold()
	name = new_name
	display_name = new_display_name
	set_multiplayer_authority(1)
	($NetworkSync as NetworkTransformSync).restart()
	_weapon.release_trigger()  # вышедший мог держать пилу включённой
	velocity = Vector3.ZERO
	_let_players_through()


## Бот не загораживает дорогу: в узких дверях он иначе запирает игроков и других ботов.
## Расходятся они сами, см. BotMover. Исключение взаимное, но движок хранит его у каждого тела своё.
func _let_players_through() -> void:
	for node: Node in get_tree().get_nodes_in_group(GROUP):
		var other: Player = node as Player
		if other != null and other != self and (_is_bot() or other._is_bot()):
			add_collision_exception_with(other)
			other.add_collision_exception_with(self)


func _is_bot() -> bool:
	return name.to_int() < 0


## Урон принимает Vitals, а враги стучатся к игроку.
func apply_damage(info: DamageInfo) -> void:
	vitals.apply_damage(info)


## Все тела игроков, чтобы лучи проходили сквозь них.
static func get_all_rids(tree: SceneTree) -> Array[RID]:
	var rids: Array[RID] = []
	for player: Node in tree.get_nodes_in_group(GROUP):
		if player is CollisionObject3D:
			rids.append((player as CollisionObject3D).get_rid())
	return rids


# ---------- Кнопки ----------

func _unhandled_input(event: InputEvent) -> void:
	var motion: InputEventMouseMotion = event as InputEventMouseMotion
	if motion != null:
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			_look(motion.screen_relative * mouse_sensitivity)
	elif event.is_action_pressed(&"ui_cancel"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif event is InputEventMouseButton and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		# Первый клик только возвращает курсор в игру, без выстрела.
		if event.is_pressed():
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif vitals.is_dead:
		if event.is_action_pressed(&"shoot"):
			spectator.next(1)
	elif event.is_action_pressed(&"ping"):
		pinger.ping()  # лежачий тоже может показать, откуда идёт враг
	elif event.is_action_released(&"interact"):
		interactor.stop_hold()
	elif event.is_action_released(&"bandage"):
		bandager.stop()
	elif event.is_action_pressed(&"torch"):
		is_torch_lit = not is_torch_lit
	elif can_act():
		_handle_action(event)


func _handle_action(event: InputEvent) -> void:
	if event.is_action_pressed(&"shoot") and salt_placer.is_held():
		salt_placer.place()
	elif event.is_action_pressed(&"shoot"):
		_weapon.try_fire(_camera, self)
	elif event.is_action_pressed(&"shove"):
		# macOS превращает Ctrl+левую кнопку в правую, а Ctrl здесь — присесть: это обычный удар.
		if OS.has_feature("macos") and event is InputEventMouseButton and event.ctrl_pressed:
			_weapon.try_fire(_camera, self)
		else:
			shover.shove()
	elif event.is_action_pressed(&"interact"):
		interactor.press()
	elif event.is_action_pressed(&"bandage"):
		interactor.stop_hold(false)
		bandager.start()
	elif event.is_action_pressed(&"drop"):
		dropper.drop_selected()
	elif event.is_action_pressed(&"slot_next"):
		inventory.select(posmod(inventory.selected + 1, Inventory.SLOTS))
	elif event.is_action_pressed(&"slot_previous"):
		inventory.select(posmod(inventory.selected - 1, Inventory.SLOTS))
	else:
		for i in Inventory.SLOTS:
			if event.is_action_pressed(StringName("slot_%d" % (i + 1))):
				inventory.select(i)


## Поднятое оружие сразу берём в руки, если они пусты. Занятые руки не трогаем.
func _on_weapon_added(slot: int) -> void:
	if inventory.get_selected() == null:
		inventory.select(slot)


func _look(offset: Vector2) -> void:
	if vitals.is_dead:
		spectator.turn(offset)
		return
	rotate_y(-offset.x)
	var limit: float = deg_to_rad(MAX_PITCH)
	_head.rotation.x = clampf(_head.rotation.x - offset.y, -limit, limit)


func _read_movement() -> void:
	move_input = Input.get_vector(&"move_left", &"move_right", &"move_forward", &"move_back")
	wants_sprint = Input.is_action_pressed(&"sprint")
	wants_crouch = Input.is_action_pressed(&"crouch")
	wants_jump = Input.is_action_just_pressed(&"jump")
	wants_dodge = _read_dodge()


## Вбок не бегают, поэтому та же кнопка бега вместе с шагом вбок означает рывок. Нужно свежее нажатие
## одной из двух: кто бежал наискосок и отпустил «вперёд», рвануть не собирался.
func _read_dodge() -> float:
	var is_fresh: bool = Input.is_action_just_pressed(&"sprint") \
		or Input.is_action_just_pressed(&"move_left") or Input.is_action_just_pressed(&"move_right")
	if not is_fresh or not wants_sprint or Input.is_action_pressed(&"move_forward"):
		return 0.0
	return signf(Input.get_axis(&"move_left", &"move_right"))


# ---------- Движение ----------

func _physics_process(delta: float) -> void:
	_update_posture(delta)
	# Чужого игрока двигает не физика, а NetworkSync.
	if not is_multiplayer_authority() or vitals.is_dead:
		return
	if is_local_human():
		_read_movement()
	_update_crouch()
	is_sprinting = _can_sprint()
	if is_sprinting:
		vitals.drain_stamina(stats.sprint_cost * delta)

	if not is_on_floor():
		velocity += get_gravity() * delta
	elif wants_jump and can_act() and not is_crouching:
		velocity.y = stats.jump_velocity
		_make_noise(NoiseEvent.Kind.JUMP)
	wants_jump = false

	var direction: Vector3 = global_basis * Vector3(move_input.x, 0.0, move_input.y)
	var accel: float = stats.acceleration if is_on_floor() else stats.air_acceleration
	var horizontal := Vector3(velocity.x, 0.0, velocity.z)
	horizontal = horizontal.move_toward(direction * _get_speed(), accel * delta)
	if wants_dodge != 0.0 and dodger.start(wants_dodge):
		_weapon.play_dodge(wants_dodge)
		stepped.emit(NoiseEvent.Kind.RUN)
		_make_noise(NoiseEvent.Kind.RUN)
	wants_dodge = 0.0
	if dodger.is_dodging():
		horizontal = dodger.advance(delta)
	velocity.x = horizontal.x
	velocity.z = horizontal.z
	move_and_slide()
	_count_steps(delta)


func _get_speed() -> float:
	if vitals.is_downed:
		return stats.crawl_speed
	if is_crouching or bandager.is_bandaging:
		return stats.crouch_speed
	return stats.sprint_speed if is_sprinting else stats.walk_speed


## Бежать можно только вперёд, стоя и пока есть силы.
func _can_sprint() -> bool:
	return wants_sprint and move_input.y < 0.0 and can_act() and not is_crouching \
		and not vitals.is_exhausted


func _update_crouch() -> void:
	if wants_crouch or not is_crouching:
		is_crouching = wants_crouch and not vitals.is_downed
	else:
		# Встаём, только если над головой есть место.
		is_crouching = test_move(global_transform, Vector3.UP * (stats.stand_height - stats.crouch_height))


func _count_steps(delta: float) -> void:
	if not is_on_floor() or is_crouching or vitals.is_downed or dodger.is_dodging():
		_step_distance = 0.0
		return
	var moved: Vector3 = get_real_velocity() * delta
	_step_distance += Vector2(moved.x, moved.z).length()
	if _step_distance >= (stats.run_step_length if is_sprinting else stats.walk_step_length):
		_step_distance = 0.0
		var kind := NoiseEvent.Kind.RUN if is_sprinting else NoiseEvent.Kind.STEP
		stepped.emit(kind)
		_make_noise(kind)


func _make_noise(kind: NoiseEvent.Kind) -> void:
	NoiseBus.report(kind, global_position + Vector3.UP * NOISE_HEIGHT)


# ---------- Поза ----------

## Позу каждый считает у себя по is_crouching и Vitals: по сети высота головы не идёт.
func _update_posture(delta: float) -> void:
	var height: float = stats.stand_height
	var eyes: float = stats.stand_eyes
	var is_lying: bool = not vitals.is_active()
	if is_lying:
		height = stats.downed_height
		eyes = stats.downed_eyes
	elif is_crouching:
		height = stats.crouch_height
		eyes = stats.crouch_eyes
	_head.position.y = move_toward(_head.position.y, eyes, POSTURE_SPEED * delta)
	if _capsule.height != height:
		_capsule.height = height
		_collision.position.y = height / 2.0


func _set_torch(value: bool) -> void:
	is_torch_lit = value
	if is_node_ready():
		torch.is_lit = value


# ---------- Падение и смерть, у всех игроков ----------

func _on_downed() -> void:
	interactor.stop_hold(false)
	_weapon.visible = false


func _on_revived() -> void:
	_weapon.visible = true


func _on_died() -> void:
	interactor.stop_hold(false)
	_weapon.visible = false
	is_torch_lit = false
	velocity = Vector3.ZERO
	dropper.drop_all()
	# Тело остаётся лежать, но никому не мешает и врагам не стена.
	_collision.set_deferred(&"disabled", true)
	if is_local_human():
		_body.reveal()
		spectator.start(self)
