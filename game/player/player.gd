class_name Player
extends CharacterBody3D
## Игрок от первого лица: ходьба, бег, прыжок, обзор мышью, фонарик и стрельба.
## Сетевая синхронизация положения живёт в дочерней ноде NetworkSync (NetworkTransformSync).

@export var walk_speed: float = 4.0
@export var sprint_speed: float = 6.5
@export var jump_velocity: float = 4.2
@export var acceleration: float = 30.0
@export var air_acceleration: float = 8.0
@export_range(0.0005, 0.01, 0.0001) var mouse_sensitivity: float = 0.0022

@onready var _head: Node3D = $Head
@onready var _camera: Camera3D = $Head/Camera3D
@onready var _weapon: Weapon = $Head/Camera3D/Weapon
@onready var _flashlight: SpotLight3D = $Head/Camera3D/Flashlight
@onready var _body: MeshInstance3D = $Body
@onready var _visor: MeshInstance3D = $Head/Visor
@onready var _net_sync: NetworkTransformSync = $NetworkSync

# --- ОТЛАДКА (временно) ---
# B — бот: игрок сам бегает кругами и прыгает.
# I — вкл/выкл интерполяцию чужих игроков (жми в окне, где смотришь).
# L — «рваная» сеть для своего игрока (жми в окне, где бегает бот).
# 1, 2, 3 — этап стрельбы (Weapon.Stage): голая, базовая, сочная.
var _is_bot: bool = false
var _bot_time: float = 0.0


func _enter_tree() -> void:
	# Хозяин игрока — тот, чей id записан в имени ноды.
	# Authority проставляется и всем детям, включая NetworkSync и синхронизатор.
	set_multiplayer_authority(name.to_int())
	add_to_group(&"players")


func _ready() -> void:
	if is_multiplayer_authority():
		ready()
	else:
		ready_remote()


func ready() -> void:
	_camera.current = true
	$Hud.visible = true
	# Своё тело не показываем, чтобы камера не смотрела изнутри капсулы.
	_body.visible = false
	_visor.visible = false
	set_physics_process(true)
	set_process_unhandled_input(true)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func ready_remote() -> void:
	_camera.current = false
	$Hud.visible = false
	# Чужое тело показываем.
	_body.visible = true
	_visor.visible = true
	_weapon.make_remote()  # чужой пистолет рисуем с обычной глубиной
	# Двигает чужого игрока не физика, а NetworkSync.
	set_physics_process(false)
	set_process_unhandled_input(false)


func _unhandled_input(event: InputEvent) -> void:
	var motion: InputEventMouseMotion = event as InputEventMouseMotion
	if motion != null and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		rotate_y(-motion.screen_relative.x * mouse_sensitivity)
		_head.rotation.x = clampf(
			_head.rotation.x - motion.screen_relative.y * mouse_sensitivity,
			deg_to_rad(-85.0),
			deg_to_rad(85.0)
		)
	elif event.is_action_pressed(&"ui_cancel"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif event is InputEventMouseButton and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		# Первый клик только возвращает курсор в игру, без выстрела.
		if event.is_pressed():
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif event.is_action_pressed(&"shoot"):
		_weapon.try_fire(_camera, self)
	elif event.is_action_pressed(&"flashlight"):
		_flashlight.visible = not _flashlight.visible
	elif _is_debug_key(event, KEY_B):
		_is_bot = not _is_bot
		print("Бот: ", "включён" if _is_bot else "выключен")
	elif _is_debug_key(event, KEY_I):
		NetworkTransformSync.debug_interpolation = not NetworkTransformSync.debug_interpolation
		print("Интерполяция: ", "включена" if NetworkTransformSync.debug_interpolation else "выключена")
	elif _is_debug_key(event, KEY_1):
		Weapon.stage = Weapon.Stage.BARE
	elif _is_debug_key(event, KEY_2):
		Weapon.stage = Weapon.Stage.BASIC
	elif _is_debug_key(event, KEY_3):
		Weapon.stage = Weapon.Stage.JUICY
	elif _is_debug_key(event, KEY_L):
		_net_sync.debug_lag = not _net_sync.debug_lag
		print("Рваная сеть: ", "включена" if _net_sync.debug_lag else "выключена")


func _physics_process(delta: float) -> void:
	if not is_on_floor():
		velocity += get_gravity() * delta
	elif Input.is_action_just_pressed(&"jump"):
		velocity.y = jump_velocity

	var input: Vector2
	if _is_bot:
		_bot_time += delta
		input = Vector2(0.0, -1.0)  # всегда бежим вперёд...
		rotate_y(0.8 * delta)  # ...и плавно поворачиваем = бег по кругу
		if is_on_floor() and fmod(_bot_time, 3.0) < delta:  # прыжок раз в 3 с
			velocity.y = jump_velocity
	else:
		input = Input.get_vector(&"move_left", &"move_right", &"move_forward", &"move_back")
	var direction: Vector3 = global_basis * Vector3(input.x, 0.0, input.y)
	var speed: float = sprint_speed if Input.is_action_pressed(&"sprint") else walk_speed
	var accel: float = acceleration if is_on_floor() else air_acceleration
	var horizontal: Vector3 = Vector3(velocity.x, 0.0, velocity.z)
	horizontal = horizontal.move_toward(direction * speed, accel * delta)
	velocity.x = horizontal.x
	velocity.z = horizontal.z
	move_and_slide()


func _is_debug_key(event: InputEvent, key: Key) -> bool:
	var key_event: InputEventKey = event as InputEventKey
	return key_event != null and key_event.is_pressed() and not key_event.is_echo() \
		and key_event.physical_keycode == key
