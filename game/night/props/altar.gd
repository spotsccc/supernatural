class_name Altar
extends Node3D
## Алтарь с пятью свечами. Ночью враг рядом гасит их по одной, игрок зажигает обратно.
## Таймер один на алтарь, поэтому толпа гасит не быстрее одного врага.

const GROUP: StringName = &"night_altar"

## У всех. Для интерфейса и звуков.
signal candles_changed(lit_count: int)

@export var stats: NightStats

## Сколько секунд враги уже гасят очередную свечу. Не сбрасывается, когда их отогнали.
var _progress: float = 0.0

@onready var _candles: Array[Node] = $Candles.get_children()
## [биты горящих свечей, гасят ли сейчас]
@onready var _state: HostValue = $State


func _enter_tree() -> void:
	add_to_group(GROUP)


func _ready() -> void:
	for i in _candles.size():
		(_candles[i] as Candle).setup(self, i, stats.light_time)
	_state.changed.connect(_on_state_changed)
	if multiplayer.is_server():
		_state.share([(1 << _candles.size()) - 1, false])


func _physics_process(delta: float) -> void:
	if multiplayer.is_server():
		tick(delta)


func tick(delta: float) -> void:
	var is_burning_down: bool = RunState.is_night() and get_lit_count() > 0 and _has_enemy_near()
	if is_burning_down:
		_progress += delta
		if _progress >= stats.extinguish_time:
			_progress -= stats.extinguish_time
			_extinguish_one()
	_state.share([_get_mask(), is_burning_down])


func is_lit(index: int) -> bool:
	return _get_mask() & (1 << index) != 0


func get_lit_count() -> int:
	var count: int = 0
	for i in _candles.size():
		count += int(is_lit(i))
	return count


## Гасит ли кто-то свечи прямо сейчас.
func is_threatened() -> bool:
	return _state.value != null and _state.value[1]


## Хост.
func light(index: int) -> void:
	_state.share([_get_mask() | (1 << index), is_threatened()])


func _extinguish_one() -> void:
	for i in _candles.size():
		if is_lit(i):
			_state.share([_get_mask() & ~(1 << i), true])
			return


func _has_enemy_near() -> bool:
	for node: Node in get_tree().get_nodes_in_group(Enemy.GROUP):
		var enemy: Enemy = node as Enemy
		if enemy == null or not enemy.is_alive():
			continue
		var offset: Vector3 = enemy.global_position - global_position
		if Vector2(offset.x, offset.z).length() <= stats.altar_radius:
			return true
	return false


func _get_mask() -> int:
	return _state.value[0] if _state.value != null else 0


func _on_state_changed() -> void:
	var has_changed: bool = false
	for i in _candles.size():
		has_changed = (_candles[i] as Candle).show_state(is_lit(i), is_threatened()) or has_changed
	if has_changed:
		candles_changed.emit(get_lit_count())
