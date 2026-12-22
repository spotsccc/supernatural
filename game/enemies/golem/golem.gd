class_name Golem
extends WalkingEnemy
## Плоть-голем: огромная туша, которая входит через главные ворота и бьёт по площади.
## Из огнестрельного его ранит только винтовка, остальные пули вязнут с мокрым шлепком и без крови.
## Ближний бой ранит как обычно. Попадания его не останавливают и не отталкивают.

const BLOOD_STRENGTH: float = 1.3
const SLAP_FLINCH: float = 0.5
## Насколько далеко своя сетка может быть от голема, чтобы он ей доверял, в метрах.
const OWN_MESH_REACH: float = 2.0

## Стоит у алтаря и давит свечи. Решает хост, клиентам приходит через StateSync.
@export var is_snuffing: bool = false
## Какой из двух смертей умрёт: 0 лицом вперёд, 1 на спину. -1 — случайно, но у всех одинаково.
@export var death_variant: int = -1

var _navigation: WideNavigation
var _walked: float = 0.0
var _last_step_position: Vector3


func _ready() -> void:
	super()
	_rise_left = _animator.get_busy_time()  # пока поднимается из кучи мяса, стоит
	_last_step_position = global_position
	if multiplayer.is_server():
		_navigation = WideNavigation.new()
		_navigation.bake(get_tree(), get_world_3d().navigation_map, _get_stats())


func _exit_tree() -> void:
	if _navigation != null:
		_navigation.free_map()
		_navigation = null


func _physics_process(delta: float) -> void:
	super(delta)
	if is_alive():
		is_snuffing = _hunter.has_arrived()


func _process(delta: float) -> void:
	super(delta)
	if not is_alive():
		return
	_walked += Vector2(
		global_position.x - _last_step_position.x, global_position.z - _last_step_position.z).length()
	_last_step_position = global_position
	if _walked >= _get_stats().step_length:
		_walked = 0.0
		_shake(_get_stats().step_shake)
		_voice.play_step(is_in_church())


## Своя сетка печётся в фоне. Пока её нет или голем оказался в месте, куда она не доходит,
## идёт по общей: лучше протиснуться, чем застрять.
func get_navigation_map() -> RID:
	if _navigation != null and _navigation.is_ready():
		var nearest: Vector3 = NavigationServer3D.map_get_closest_point(_navigation.get_map(), global_position)
		if nearest.distance_to(global_position) <= OWN_MESH_REACH:
			return _navigation.get_map()
	return super()


## Хост: замахивается ли голем на место, где стоит точка. margin — запас сверх радиуса удара, в метрах.
func threatens(point: Vector3, margin: float) -> bool:
	var offset: Vector3 = point - get_strike_center()
	return is_alive() and _hunter.is_winding_up() and absf(offset.y) <= 1.5 \
		and Vector2(offset.x, offset.z).length() <= _get_stats().strike_radius + margin


## Кулаки бьют в землю перед ним, и достаётся всем, кто рядом, а не только цели.
func strike(_target: Node3D) -> void:
	var center: Vector3 = get_strike_center()
	for player: Node3D in _hunter.get_active_players():
		var offset: Vector3 = player.global_position - center
		if absf(offset.y) > 1.5 or Vector2(offset.x, offset.z).length() > _get_stats().strike_radius:
			continue
		var chest: Vector3 = Vector3.UP * 0.9
		if not is_wall_between(global_position + chest, player.global_position + chest):
			_hunter.hit(player)


## Метки входов смотрят наружу, поэтому внутри тот, кто стоит позади каждой из них.
func is_in_church() -> bool:
	var entrances: Array[Node] = get_tree().get_nodes_in_group(&"church_entrance")
	return not entrances.is_empty() and entrances.all(func(entrance: Node) -> bool:
		return (entrance as Node3D).to_local(global_position).z < 0.0)


func absorbs(source: DamageInfo.Source) -> bool:
	return source in [DamageInfo.Source.REVOLVER, DamageInfo.Source.SHOTGUN]


## Руками не сдвинуть.
func shove(_direction: Vector3, _speed: float, _stun: float) -> void:
	pass


func _filter_damage(info: DamageInfo) -> int:
	if info.is_melee():
		return info.get_total()
	if info.source == DamageInfo.Source.RIFLE:
		return roundi(info.get_total() * (_get_stats().blessed_multiplier if info.is_blessed else 1.0))
	return 0


func _on_immune_hit(info: DamageInfo) -> void:
	if info.direction != Vector3.ZERO:
		_show_slap.rpc(to_local(info.point), global_basis.inverse() * info.direction)


## Пуля увязла: у всех шлепок и рябь по коже, крови нет.
@rpc("authority", "call_local", "unreliable")
func _show_slap(local_point: Vector3, local_direction: Vector3) -> void:
	if not is_alive():
		return
	var point: Vector3 = to_global(local_point)
	var direction: Vector3 = (global_basis * local_direction).normalized()
	GolemEffects.slap(self, point, direction, _body.nearest_hitbox(point))
	_body.flinch(point, direction, SLAP_FLINCH)
	_voice.play_absorb()


## Без запинки и толчка: иначе пила держала бы его на месте.
func _play_wound(point: Vector3, direction: Vector3, hitbox: Hitbox, strength: float, _knock: float) -> void:
	HitEffects.hit(self, point, direction, hitbox, strength * BLOOD_STRENGTH)
	_voice.play_pain()
	if HitEffects.flinch_enabled:
		_body.flinch(point, direction, strength)


func _play_death_wound(point: Vector3, direction: Vector3, hitbox: Hitbox, _is_head: bool) -> void:
	HitEffects.kill(self, point, direction, hitbox)


func _on_attack_shown() -> void:
	await get_tree().create_timer(stats.attack_windup, false, true).timeout
	if is_alive():
		GolemEffects.slam(self, get_strike_center())
		_voice.play_slam()
		_shake(_get_stats().strike_shake)


## Смертей две, и обе свои: какая из них, все решают одинаково, поэтому выбор хоста не нужен.
func _fall(point: Vector3, direction: Vector3, _knock: float, _death: StringName) -> void:
	if _is_fallen:
		return
	_is_fallen = true
	_body.start_ragdoll(point, direction)
	var variant: int = death_variant if death_variant >= 0 else pick_death()
	(_animator as GolemAnimator).play_own_death(variant)
	var time: float = 0.0
	for impact: GolemAnimator.Impact in GolemAnimator.get_impacts(variant):
		await get_tree().create_timer(impact.time - time, false, true).timeout
		time = impact.time
		_show_impact(impact)


func _show_impact(impact: GolemAnimator.Impact) -> void:
	var place: Vector3 = (_animator as GolemAnimator).get_bone_position(impact.bone)
	var ground := Vector3(place.x, global_position.y, place.z)
	match impact.kind:
		GolemAnimator.ImpactKind.TEAR:
			GolemEffects.shed(self, place, Vector3.UP, 7)
		GolemAnimator.ImpactKind.DROP:
			GolemEffects.slam(self, ground)
			_voice.play_drop()
			_shake(_get_stats().strike_shake)
		GolemAnimator.ImpactKind.COLLAPSE:
			GolemEffects.collapse(self, ground)
			_voice.play_slam()
			_shake(_get_stats().fall_shake)


func _create_animator(player: AnimationPlayer, skeleton: Skeleton3D) -> EnemyAnimator:
	return GolemAnimator.new(player, skeleton)


## Хост уже решил это по-своему: туша шире и встаёт у алтаря дальше обычных врагов.
func _is_at_altar() -> bool:
	return is_snuffing


func get_strike_center() -> Vector3:
	return global_position + global_basis.z.normalized() * _get_stats().strike_forward


func _shake(strength: float) -> void:
	GroundShake.at(get_tree(), global_position, strength, _get_stats().shake_distance)


func _get_stats() -> GolemStats:
	return stats as GolemStats
