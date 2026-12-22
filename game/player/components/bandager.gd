class_name Bandager
extends Node
## Перевязка: игрок держит кнопку, хост проверяет время, тратит бинт и лечит.
## Во время перевязки нельзя стрелять, бегать и брать вещи (Player.can_act).

const BANDAGE: StringName = &"bandage"
const TIME_SLACK: float = 0.3

## Верно у хозяина и на хосте.
var is_bandaging: bool = false
var held_time: float = 0.0

@onready var _player: Player = get_parent() as Player


func _physics_process(delta: float) -> void:
	if not is_bandaging:
		return
	held_time += delta
	if not _player.vitals.is_active():
		stop()
	elif _player.is_multiplayer_authority() and held_time >= _player.stats.bandage_time:
		is_bandaging = false
		if multiplayer.is_server():
			_apply()
		else:
			_complete.rpc_id(1)


func can_bandage() -> bool:
	return _player.can_act() and _player.inventory.count_of(BANDAGE) > 0 \
		and _player.vitals.health < _player.stats.max_health


## Хозяин.
func start() -> void:
	if not can_bandage():
		return
	_set_bandaging(true)
	if not multiplayer.is_server():
		_set_bandaging.rpc_id(1, true)


## Хозяин.
func stop() -> void:
	if not is_bandaging:
		return
	_set_bandaging(false)
	if _player.is_multiplayer_authority() and not multiplayer.is_server():
		_set_bandaging.rpc_id(1, false)


func get_progress() -> float:
	return clampf(held_time / _player.stats.bandage_time, 0.0, 1.0) if is_bandaging else 0.0


@rpc("authority", "call_remote", "reliable")
func _set_bandaging(value: bool) -> void:
	is_bandaging = value and (is_bandaging or can_bandage())
	held_time = 0.0


@rpc("authority", "call_remote", "reliable")
func _complete() -> void:
	if not multiplayer.is_server() or not is_bandaging:
		return
	is_bandaging = false
	if held_time >= _player.stats.bandage_time - TIME_SLACK:
		_apply()


func _apply() -> void:
	if _player.vitals.is_active() and _player.inventory.take(BANDAGE, 1).count == 1:
		_player.vitals.heal(_player.stats.bandage_heal)
