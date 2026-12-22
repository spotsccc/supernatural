class_name Weapon
extends Node3D
## Оружие в руках: выстрел лучом из центра камеры, отдача, вспышка и следы от пуль.
## Луч пускает только хозяин игрока, результат выстрела рассылает всем через RPC _show_shot,
## а урон просит у хоста через RPC _request_damage.
##
## У стрельбы три этапа (Stage), они переключаются клавишами 1, 2 и 3. Это нужно для ролика «до/после».
## Этап каждый игрок выбирает у себя: по сети он не передаётся, урон и проверки хоста от него не зависят.

enum Stage {
	BARE = 1,   ## голая стрельба: луч и урон, ничего не видно и не слышно
	BASIC = 2,  ## базовые вспышка, звук, крошка и дырка
	JUICY = 3,  ## отдача пружиной, тряска, разброс, дым, искры, дырки по материалу
}

const MAX_BULLET_HOLES: int = 80
const FLASH_TIME: float = 0.05
const RECOIL_RECOVERY: float = 14.0
## Во что попадает пуля: мир и игроки (слой 1) и хитбоксы врагов (слой 3).
## Капсулы движения врагов (слой 4) пули не ловят: по ним только ходят и толкаются.
const WORLD_MASK: int = 1 | Hitbox.LAYER
## Запас для проверок на хосте, в метрах: стрелок у хоста виден с задержкой.
const HIT_DISTANCE_SLACK: float = 3.0
const WALL_TOLERANCE: float = 0.5

const CAMERA_SHAKE_DECAY: float = 3.2
const SHAKE_ROLL: float = 2.2  # градусы
const SHAKE_OFFSET: float = 0.02  # метры
const WARM_UP_TIME: float = 0.4
const WARM_UP_FADE: float = 0.3
const CYLINDER_STEP: float = TAU / 6.0
const HAMMER_COCKED: float = 0.4  # радианы
const COCK_DELAY: float = 0.09
const COCK_TIME: float = 0.13
const PISTOL_HAND_SHIFT: float = -0.012  # рукоять пистолета чуть впереди рукояти револьвера
const HOLES_GROUP: StringName = &"bullet_holes"

static var stage: Stage = Stage.JUICY
## Отдача и тряска третьего этапа на любом этапе. Нужно для ролика, где улучшения добавляются по одному.
static var is_recoil_forced: bool = false

@export var stats: WeaponStats
@export var bullet_hole_scene: PackedScene

@export_group("Этап 3")
@export var juicy_stats: WeaponStats
@export var muzzle_blast_scene: PackedScene
@export var impact_scene: PackedScene
@export var juicy_sounds: Array[AudioStream] = []

var _cooldown: float = 0.0
var _flash_left: float = 0.0
var _bullet_holes: Array[Node3D] = []
var _last_damage_time: float = -INF  # используется только на хосте
var _spread: float = 0.0  # добавка к разбросу от серии выстрелов, в градусах
var _shake: float = 0.0
var _cylinder_angle: float = 0.0
var _cock_tween: Tween
var _shown_stage: Stage = Stage.BASIC
var _kick_position: RecoilSpring = RecoilSpring.new(260.0, 20.0)
var _kick_rotation: RecoilSpring = RecoilSpring.new(190.0, 17.0)
var _kick_camera: RecoilSpring = RecoilSpring.new(150.0, 19.0)

@onready var _rest_position: Vector3 = position
@onready var _rest_rotation: Vector3 = rotation
@onready var _muzzle_flash: Node3D = $MuzzleFlash
@onready var _shot_sound: AudioStreamPlayer3D = $ShotSound
@onready var _basic_sound: AudioStream = _shot_sound.stream
@onready var _muzzle: Node3D = $Muzzle
@onready var _revolver: Node3D = $Revolver
@onready var _hand: Node3D = $Hand
@onready var _cylinder: Node3D = _revolver.find_child("Cylinder")
@onready var _hammer: Node3D = _revolver.find_child("Hammer")
@onready var _barrel_smoke: GPUParticles3D = $Muzzle/BarrelSmoke
@onready var _barrel_smoke_timer: Timer = $Muzzle/BarrelSmoke/Timer
@onready var _camera: Camera3D = get_parent() as Camera3D


func _ready() -> void:
	_barrel_smoke_timer.timeout.connect(func() -> void: _barrel_smoke.emitting = false)
	_setup_revolver()
	_show_model()
	_shown_stage = stage
	_warm_up.call_deferred()


## Видеокарта собирает шейдеры эффекта, когда видит его впервые, и игра в этот момент замирает.
## Поэтому сразу после появления один раз рисуем все эффекты и вспышку прямо перед камерой,
## а экран на это время закрываем чёрным: пауза уходит в загрузку, а не на первый выстрел.
## Рисуем именно в главном окне: для другого окна видеокарте нужны другие шейдеры.
func _warm_up() -> void:
	if _camera == null or not is_multiplayer_authority():
		return
	var cover: CanvasLayer = CanvasLayer.new()
	cover.layer = 100
	var black: ColorRect = ColorRect.new()
	black.color = Color.BLACK
	black.mouse_filter = Control.MOUSE_FILTER_IGNORE
	black.set_anchors_preset(Control.PRESET_FULL_RECT)
	cover.add_child(black)
	add_child(cover)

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
	await get_tree().create_timer(WARM_UP_TIME).timeout
	# Прячем, а не удаляем: вместе с последним материалом Godot выбросил бы и собранный шейдер.
	holder.visible = false
	var fade: Tween = create_tween()
	fade.tween_property(black, ^"color:a", 0.0, WARM_UP_FADE)
	fade.tween_callback(cover.queue_free)


func _process(delta: float) -> void:
	_cooldown = maxf(_cooldown - delta, 0.0)
	_flash_left = maxf(_flash_left - delta, 0.0)
	_muzzle_flash.visible = _flash_left > 0.0
	if _shown_stage != stage:
		_reset_recoil()
		_shown_stage = stage
		_show_model()
	if stage == Stage.JUICY or is_recoil_forced:
		_process_juicy(delta)
		return
	var weight: float = 1.0 - exp(-RECOIL_RECOVERY * delta)
	position = position.lerp(_rest_position, weight)
	rotation = rotation.lerp(_rest_rotation, weight)


## Модель пришла из GLB, поэтому настройки «оружие в руках» ставим здесь, как у пистолета в сцене:
## отдельный слой, без тени, и глубина сжата, чтобы ствол не протыкал стены.
func _setup_revolver() -> void:
	for node: Node in _revolver.find_children("*", "MeshInstance3D"):
		var part: MeshInstance3D = node as MeshInstance3D
		part.layers = 2
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var material: BaseMaterial3D = part.mesh.surface_get_material(0).duplicate() as BaseMaterial3D
		material.use_z_clip_scale = true
		material.z_clip_scale = 0.2
		material.metallic = 0.6  # чистый металл ночью чёрный: отражать там нечего
		part.material_override = material
	_hammer.rotation.x = HAMMER_COCKED


## Револьвер только на третьем этапе, на остальных старый пистолет. Рука общая.
func _show_model() -> void:
	_revolver.visible = stage == Stage.JUICY
	_hand.position.z = 0.0 if stage == Stage.JUICY else PISTOL_HAND_SHIFT
	for part: Node in $Model.get_children():
		if part.is_in_group(&"pistol_part"):
			(part as Node3D).visible = stage != Stage.JUICY


## Курок бьёт сразу, потом большой палец взводит его, а барабан поворачивается на одну камору.
func _play_revolver_action() -> void:
	if _cock_tween != null:
		_cock_tween.kill()
	_cylinder.rotation.z = _cylinder_angle
	_cylinder_angle = fmod(_cylinder_angle + CYLINDER_STEP, TAU)
	_hammer.rotation.x = 0.0
	_cock_tween = create_tween().set_parallel()
	_cock_tween.tween_property(_hammer, ^"rotation:x", HAMMER_COCKED, COCK_TIME) \
		.set_delay(COCK_DELAY).set_trans(Tween.TRANS_QUAD)
	_cock_tween.tween_property(_cylinder, ^"rotation:z", CYLINDER_STEP, COCK_TIME).as_relative() \
		.set_delay(COCK_DELAY).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## Отдача на пружинах: оружие отбрасывает, оно возвращается и чуть проскакивает.
func _process_juicy(delta: float) -> void:
	_kick_position.step(delta)
	_kick_rotation.step(delta)
	position = _rest_position + _kick_position.value
	rotation = _rest_rotation + _kick_rotation.value
	_spread = maxf(_spread - juicy_stats.spread_recovery * delta, 0.0)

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


## Направление выстрела. На третьем этапе случайно отклоняется в пределах разброса.
func _shot_direction(camera: Camera3D) -> Vector3:
	var forward: Vector3 = -camera.global_basis.z
	if stage != Stage.JUICY:
		return forward
	var angle: float = deg_to_rad(minf(juicy_stats.spread_min + _spread, juicy_stats.spread_max))
	_spread = minf(_spread + juicy_stats.spread_per_shot, juicy_stats.spread_max)
	# sqrt раскладывает пули по кругу равномерно, без него они кучкуются в центре.
	forward = forward.rotated(camera.global_basis.x, angle * sqrt(randf()))
	return forward.rotated(-camera.global_basis.z, randf() * TAU).normalized()


## Стреляет из центра камеры. Вызывается только у хозяина игрока.
## Возвращает false, если оружие ещё не готово.
func try_fire(camera: Camera3D, shooter: CollisionObject3D) -> bool:
	if _cooldown > 0.0:
		return false
	_cooldown = juicy_stats.fire_interval if stage == Stage.JUICY else stats.fire_interval

	var from: Vector3 = camera.global_position
	var to: Vector3 = from + _shot_direction(camera) * stats.max_range
	var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(
		from, to, WORLD_MASK, [shooter.get_rid()]
	)
	var hit: Dictionary = camera.get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		_show_shot.rpc(NodePath(), Vector3.ZERO, Vector3.ZERO)
		return true

	var target: Node3D = hit["collider"] as Node3D
	var point: Vector3 = hit["position"]
	var normal: Vector3 = hit["normal"]
	if target == null:
		_show_shot.rpc(NodePath(), Vector3.ZERO, Vector3.ZERO)
		return true

	# Попадание считаем у себя (как видим на экране), а урон наносит хост после проверки.
	if target.has_method(&"take_damage"):
		if multiplayer.is_server():
			_request_damage(target.get_path(), point)
		else:
			_request_damage.rpc_id(1, target.get_path(), point)

	# Точку и нормаль шлём в координатах цели: если цель двигается,
	# у других игроков она стоит в другом месте, и дырка должна поехать вместе с ней.
	var local_point: Vector3 = target.to_local(point)
	var local_normal: Vector3 = target.global_basis.inverse() * normal
	_show_shot.rpc(target.get_path(), local_point, local_normal)
	return true


## Клиент сообщает хосту «я попал в target в точке point». Выполняется только на хосте.
## «authority»: прислать может только хозяин этого оружия, то есть за чужое оружие не попросишь.
## Хост не пересчитывает выстрел, а только проверяет, что попадание правдоподобно.
@rpc("authority", "call_remote", "reliable")
func _request_damage(target_path: NodePath, point: Vector3) -> void:
	if not multiplayer.is_server():
		return
	var target: Node3D = get_node_or_null(target_path) as Node3D
	if target == null or not target.has_method(&"take_damage"):
		return  # цели уже нет (например, умерла и удалилась)
	if target.has_method(&"is_alive") and not target.call(&"is_alive"):
		return

	# 1. Скорострельность. Пакеты могут прийти пачкой из-за неровной сети, поэтому даём запас в 2 раза.
	var now: float = Time.get_ticks_msec() / 1000.0
	if now - _last_damage_time < stats.fire_interval * 0.5:
		print("[хост] отклонено: слишком часто")
		return

	# 2. Дальность. Глаза стрелка на хосте видны с задержкой, поэтому немного запаса.
	var eye: Vector3 = (get_parent() as Node3D).global_position
	var distance: float = eye.distance_to(point)
	if distance > stats.max_range + HIT_DISTANCE_SLACK:
		print("[хост] отклонено: слишком далеко (", distance, " м)")
		return

	# 3. Стена. Луч от глаз до точки: если по пути что-то кроме цели, значит стреляли сквозь стену.
	var shooter: CollisionObject3D = owner as CollisionObject3D
	var exclude: Array[RID] = []
	if shooter != null:
		exclude.append(shooter.get_rid())
	var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(
		eye, point, WORLD_MASK, exclude
	)
	var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty() and hit["collider"] != target:
		var blocked_at: float = eye.distance_to(hit["position"])
		if blocked_at < distance - WALL_TOLERANCE:
			print("[хост] отклонено: мешает ", (hit["collider"] as Node).name)
			return

	_last_damage_time = now
	# Если цель умеет реагировать на точку попадания (дёрнуться, упасть от выстрела), отдаём её.
	if target.has_method(&"take_hit"):
		target.call(&"take_hit", stats.damage, point, (point - eye).normalized())
	else:
		target.call(&"take_damage", stats.damage)


## Чужое оружие: включаем обычную глубину, иначе пистолет просвечивает сквозь стены.
## Материалы пистолета в сцене общие для всех копий, поэтому для чужого делаем свои копии.
func make_remote() -> void:
	for node: Node in find_children("*", "MeshInstance3D"):
		var mesh_instance: MeshInstance3D = node as MeshInstance3D
		var material: BaseMaterial3D = mesh_instance.get_active_material(0) as BaseMaterial3D
		if material == null:
			continue
		var own_material: BaseMaterial3D = material.duplicate() as BaseMaterial3D
		own_material.use_z_clip_scale = false
		mesh_instance.material_override = own_material


## Эффекты выстрела у всех игроков, включая самого стрелка (call_local).
## Вызвать может только хозяин этого игрока (authority). Пустой путь значит промах.
@rpc("authority", "call_local", "reliable")
func _show_shot(target_path: NodePath, local_point: Vector3, local_normal: Vector3) -> void:
	if stage == Stage.BARE:
		return
	if stage == Stage.JUICY:
		_play_juicy_shot()
	else:
		_play_shot_effects()
	if target_path.is_empty():
		return
	var target: Node3D = get_node_or_null(target_path) as Node3D
	if target == null:
		return
	var point: Vector3 = target.to_global(local_point)
	var normal: Vector3 = (target.global_basis * local_normal).normalized()
	if stage == Stage.BASIC:
		_add_bullet_hole(target, point, normal)
	elif not target.has_method(&"take_damage"):
		# Кровь и раны на врагах рисует HitEffects, каменная крошка нужна только миру.
		_add_impact(target, point, normal)


func _play_shot_effects() -> void:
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


func _kick_springs() -> void:
	# Скорость пружины подобрана так, чтобы пик отклонения был близок к числам из stats.
	_kick_position.kick(Vector3(0.0, 0.012, juicy_stats.kick_distance) * 30.0)
	_kick_rotation.kick(Vector3(
		deg_to_rad(juicy_stats.kick_angle),
		deg_to_rad(randf_range(-2.0, 2.0)),
		deg_to_rad(randf_range(-5.0, 5.0))
	) * 25.0)
	_kick_camera.kick(Vector3(
		deg_to_rad(juicy_stats.camera_kick),
		deg_to_rad(juicy_stats.camera_kick_side) * randf_range(-1.0, 1.0),
		0.0
	) * 27.0)
	_shake = minf(_shake + juicy_stats.shake, 1.0)


func _play_juicy_shot() -> void:
	_kick_springs()
	_play_revolver_action()
	_muzzle.add_child(muzzle_blast_scene.instantiate())
	_barrel_smoke.emitting = true
	_barrel_smoke_timer.start()
	_shot_sound.stream = juicy_sounds.pick_random()
	_shot_sound.pitch_scale = randf_range(0.96, 1.04)
	_shot_sound.play()


func _add_impact(target: Node3D, point: Vector3, normal: Vector3) -> void:
	var impact: BulletImpact = impact_scene.instantiate() as BulletImpact
	target.add_child(impact)
	impact.setup(target, point, normal)
	_remember_hole(impact)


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
