class_name Banshee
extends WalkingEnemy
## Призрак-банши: плывёт сквозь стены к алтарю, увидев игрока, кричит и гонится за ним.
## Обычные пули и ближний бой проходят насквозь. Ранят освящённые патроны,
## а пойманную в круг из соли (SaltCircle) ранит всё.

enum Mode {
	DRIFT,    ## плывёт к алтарю, лицо милое
	HUNT,     ## гонится за игроком, лицо безумное
	SNUFF,    ## гасит свечи
	TRAPPED,  ## бьётся в круге из соли
}

## Что она делает. Решает хост, клиентам приходит через StateSync.
@export var mode: Mode = Mode.DRIFT:
	set = _set_mode
## Какой из двух смертей умрёт: 0 прогорает, 1 рассыпается вверх. -1 — случайно, но у всех одинаково.
@export var death_variant: int = -1

var _trap_center: Vector3
var _scream_left: float = 0.0


func _ready() -> void:
	super()
	_set_mode(mode)
	_rise_left = _animator.get_busy_time()  # пока проявляется, стоит


func _physics_process(delta: float) -> void:
	if not is_alive():
		return
	_scream_left -= delta
	if is_trapped():
		var center := Vector3(_trap_center.x, global_position.y, _trap_center.z)
		global_position = global_position.move_toward(center, _get_stats().trap_pull * delta)
		return
	super(delta)
	_choose_mode()


func is_trapped() -> bool:
	return mode == Mode.TRAPPED


func lets_through(is_blessed: bool) -> bool:
	return not is_blessed and not is_trapped()


## Хост: круг из соли поймал. Держит, пока круг не позовёт release.
func trap(center: Vector3) -> void:
	_trap_center = center
	_hunter.start()  # замах срывается
	mode = Mode.TRAPPED


## Хост.
func release() -> void:
	if is_trapped():
		mode = Mode.DRIFT


## Руками не сдвинуть.
func shove(_direction: Vector3, _speed: float, _stun: float) -> void:
	pass


func _filter_damage(info: DamageInfo) -> int:
	var is_hurt: bool = is_trapped() or (info.is_blessed and info.is_firearm())
	return info.get_total() if is_hurt else 0


func _on_immune_hit(info: DamageInfo) -> void:
	_show_wisp.rpc(to_local(info.point), global_basis.inverse() * info.direction)


## Удар прошёл насквозь: на его месте только клок тумана.
@rpc("authority", "call_local", "unreliable")
func _show_wisp(local_point: Vector3, local_direction: Vector3) -> void:
	AshEffects.wisp(self, to_global(local_point), global_basis * local_direction)


func _on_damaged(info: DamageInfo, damage: int) -> void:
	super(info, damage)
	if not _hunter.is_swinging():
		_rise_left = maxf(_rise_left, _get_stats().hit_pause)


func _play_wound(point: Vector3, direction: Vector3, hitbox: Hitbox, strength: float, _knock: float) -> void:
	AshEffects.burn(self, point, direction, hitbox, strength)
	_voice.play_pain()
	if not is_trapped():
		(_animator as BansheeAnimator).play_hit()


func _play_death_wound(point: Vector3, direction: Vector3, hitbox: Hitbox, _is_head: bool) -> void:
	AshEffects.burn(self, point, direction, hitbox, 1.8)


## Смертей две, и обе свои: какая из них, все решают одинаково, поэтому выбор хоста не нужен.
func _fall(point: Vector3, direction: Vector3, _knock: float, _death: StringName) -> void:
	if _is_fallen:
		return
	_is_fallen = true
	_body.start_ragdoll(point, direction)
	var variant: int = death_variant if death_variant >= 0 else pick_death()
	var length: float = (_animator as BansheeAnimator).play_own_death(variant)
	AshEffects.crumble(self, length, variant == 1)
	await get_tree().create_timer(length, false).timeout
	$Model.visible = false


func _create_animator(player: AnimationPlayer, skeleton: Skeleton3D) -> EnemyAnimator:
	return BansheeAnimator.new(player, skeleton)


func _create_mover() -> EnemyMover:
	return GhostMover.new(self)


func _choose_mode() -> void:
	if _hunter.target != null:
		if mode != Mode.HUNT and _scream_left <= 0.0:
			_scream_left = _get_stats().scream_interval
			_show_scream.rpc()
			_rise_left = _animator.get_busy_time()
		mode = Mode.HUNT
	else:
		mode = Mode.SNUFF if _hunter.has_arrived() else Mode.DRIFT


@rpc("authority", "call_local", "reliable")
func _show_scream() -> void:
	if is_alive():
		(_animator as BansheeAnimator).play_scream(_get_stats().scream_speed)
		_voice.play_scream()


func _set_mode(value: Mode) -> void:
	mode = value
	if _animator != null:
		(_animator as BansheeAnimator).set_mode(value)


func _get_stats() -> BansheeStats:
	return stats as BansheeStats
