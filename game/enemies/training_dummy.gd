class_name TrainingDummy
extends AnimatableBody3D
## Тренировочный манекен: ходит туда-сюда и получает урон.
## Живёт на хосте: только хост двигает его и меняет HP.
## Клиенты получают положение через NetworkSync (с интерполяцией), а HP через HealthSync.

@export var max_health: int = 100
## Насколько манекен уходит в каждую сторону от точки появления, в метрах.
@export var move_distance: float = 4.0
## Скорость качания туда-сюда (радиан синуса в секунду).
@export var move_speed: float = 1.2
@export var respawn_time: float = 2.0

## Меняет только хост, клиентам значение приходит через HealthSync.
## Всё, что видно (надпись, вспышка, «смерть»), выводится из health в сеттере,
## поэтому выглядит одинаково у всех, кто получил новое значение.
@export var health: int = 100:
	set = _set_health

const FLASH_TIME: float = 0.08  # длительность белой вспышки при попадании

var _start_position: Vector3
var _time: float = 0.0
var _flash_left: float = 0.0
var _base_color: Color

@onready var _shape: CollisionShape3D = $Shape
@onready var _label: Label3D = $HealthLabel
@onready var _material: StandardMaterial3D = ($Mesh as MeshInstance3D).material_override as StandardMaterial3D


func _ready() -> void:
	_start_position = position
	_base_color = _material.albedo_color
	# Двигает манекен только хост. У клиентов его двигает NetworkSync.
	set_physics_process(multiplayer.is_server())
	_update_visuals()


func _physics_process(delta: float) -> void:
	if health <= 0:
		return
	_time += delta
	position = _start_position + Vector3(sin(_time * move_speed) * move_distance, 0.0, 0.0)


func _process(delta: float) -> void:
	_flash_left = maxf(_flash_left - delta, 0.0)
	var flash: float = _flash_left / FLASH_TIME
	_material.albedo_color = _base_color.lerp(Color.WHITE, flash)


## Наносит урон. Работает только на хосте: клиентам HP приедет через HealthSync.
func take_damage(amount: int) -> void:
	if not multiplayer.is_server() or health <= 0:
		return
	health = maxi(health - amount, 0)
	if health == 0:
		get_tree().create_timer(respawn_time).timeout.connect(_respawn)


func is_alive() -> bool:
	return health > 0


func _respawn() -> void:
	health = max_health


func _set_health(value: int) -> void:
	if value < health:
		_flash_left = FLASH_TIME  # белая вспышка при попадании
	health = value
	if is_node_ready():
		_update_visuals()


func _update_visuals() -> void:
	_label.text = "%d / %d" % [health, max_health]
	visible = health > 0
	# Во время физического шага форму менять нельзя, поэтому через set_deferred.
	_shape.set_deferred(&"disabled", health <= 0)
