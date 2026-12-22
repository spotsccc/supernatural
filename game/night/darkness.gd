class_name Darkness
extends CanvasLayer
## Тьма: через минуту после начала ночи ранит всех, кто не на территории церкви.
## Урон наносит хост, а затемнение экрана каждый игрок считает у себя.

const FADE_SPEED: float = 1.5

@export var stats: NightStats

var _time: float = 0.0
var _strength: float = 0.0

@onready var _overlay: ColorRect = $Overlay
@onready var _warning: Label = $Warning


func _physics_process(delta: float) -> void:
	if multiplayer.is_server():
		tick(delta)


func _process(delta: float) -> void:
	_strength = move_toward(_strength, float(_is_local_player_outside()), delta * FADE_SPEED)
	visible = _strength > 0.0
	(_overlay.material as ShaderMaterial).set_shader_parameter(&"strength", _strength)
	_warning.modulate.a = _strength


func tick(delta: float) -> void:
	if not RunState.is_darkness_active():
		_time = 0.0
		return
	_time += delta
	if _time < stats.darkness_interval:
		return
	_time -= stats.darkness_interval
	for player: Node3D in NightPlayers.get_living(get_tree()):
		if NightPlayers.is_on_grounds(player) or not player.has_method(&"apply_damage"):
			continue
		var info := DamageInfo.create(
			stats.darkness_damage, DamageInfo.Source.DARKNESS, player.global_position, Vector3.DOWN)
		info.uses_multipliers = false
		player.call(&"apply_damage", info)


func _is_local_player_outside() -> bool:
	if not RunState.is_darkness_active():
		return false
	var my_name: String = str(multiplayer.get_unique_id())
	for player: Node3D in NightPlayers.get_living(get_tree()):
		if player.name == my_name:
			return not NightPlayers.is_on_grounds(player)
	return false
