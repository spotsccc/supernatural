class_name HitEffects
extends RefCounted
## Эффекты попадания по врагу: брызги крови, отлетающие куски, пятна крови на земле и на теле.
## Всё рисуется локально у каждого игрока (вызывается из RPC _show_hit), по сети ничего не шлём.
## Каждый эффект можно выключить флагом: это нужно для ролика (показать «до/после») и для отладки.

static var flinch_enabled: bool = true  ## дёрганье тела (HitFlinch) и запинка
static var blood_enabled: bool = true   ## брызги крови частицами
static var chunks_enabled: bool = true  ## куски плоти с физикой
static var decals_enabled: bool = true  ## пятна крови на земле и раны на теле
static var gore_enabled: bool = true    ## голову разносит от смертельного попадания в неё

const GROUP: StringName = &"hit_fx"     ## все созданные эффекты, чтобы их можно было убрать
const MAX_CHUNKS: int = 80
const MAX_DECALS: int = 80
const WORLD_MASK: int = 1
const DROP_COLOR := Color(0.5, 0.015, 0.015)
const MIST_COLOR := Color(0.42, 0.02, 0.02)
const SPLAT_COLOR := Color(0.25, 0.006, 0.008)
const MEAT_COLOR := Color(0.5, 0.05, 0.045)
const BONE_COLOR := Color(0.6, 0.55, 0.47)
const POOL_DELAY: float = 1.1  # через сколько после смерти начинает натекать лужа, с

static var _splat_texture: Texture2D
static var _mist_texture: Texture2D
static var _materials: Dictionary[StringName, StandardMaterial3D] = {}
static var _chunk_meshes: Array[Mesh] = []
static var _chunks: Array[Node3D] = []
static var _decals: Array[Node3D] = []


## Обычное попадание. point и direction — в мировых координатах, direction — куда летела пуля.
static func hit(owner: Node3D, point: Vector3, direction: Vector3, attach_to: Node3D, strength: float = 1.0) -> void:
	var root: Node = owner.get_tree().current_scene
	if blood_enabled:
		_spawn_blood(root, point, direction, strength)
		if attach_to != null:
			_spawn_dribble(attach_to, point, direction)
	if chunks_enabled:
		_spawn_chunks(root, point, direction, randi_range(2, 3) + int(strength), 1.0)
	if decals_enabled:
		_spawn_floor_splats(owner, root, point, direction, strength)
		if attach_to != null:
			_spawn_wound(attach_to, point, direction, 0.13 * sqrt(strength))


## Смертельное попадание: всего больше.
static func kill(owner: Node3D, point: Vector3, direction: Vector3, attach_to: Node3D) -> void:
	hit(owner, point, direction, attach_to, 1.8)
	if chunks_enabled:
		_spawn_chunks(owner.get_tree().current_scene, point, direction, 5, 1.2)


## Голову разнесло: облако крови и куски во все стороны.
static func burst(owner: Node3D, center: Vector3, direction: Vector3) -> void:
	var root: Node = owner.get_tree().current_scene
	if blood_enabled:
		_spawn_blood(root, center, (direction + Vector3.UP * 0.6).normalized(), 2.2)
		_spawn_blood(root, center, Vector3.UP, 1.4)
	if chunks_enabled:
		_spawn_chunks(root, center, (direction * 0.6 + Vector3.UP).normalized(), 16, 1.5, 1.2)
	if decals_enabled:
		for i in 3:
			_spawn_floor_splats(owner, root, center, direction.rotated(Vector3.UP, randf_range(-1.2, 1.2)), 1.5)


## Через секунду после смерти под телом медленно натекает лужа.
## get_position — функция, которая скажет, где тело лежит в этот момент.
static func pool_later(owner: Node3D, get_position: Callable) -> void:
	if not decals_enabled:
		return
	# Труп за эту секунду могут убрать, поэтому помним номер, а не саму ноду.
	var owner_id: int = owner.get_instance_id()
	owner.get_tree().create_timer(POOL_DELAY, false).timeout.connect(func() -> void:
		var body: Node3D = instance_from_id(owner_id) as Node3D
		if body == null or not body.is_inside_tree():
			return
		var position: Vector3 = get_position.call()
		_spawn_splat(body, body.get_tree().current_scene, position + Vector3.UP * 0.3, randf_range(2.2, 2.7), 6.0))


## Рваный обрубок: им закрываем шею, когда головы больше нет.
static func make_stump() -> MeshInstance3D:
	var stump := MeshInstance3D.new()
	stump.mesh = _get_chunk_mesh(0)
	stump.scale = Vector3(0.062, 0.05, 0.062)
	return stump


## Убрать все куски и пятна (кнопка «сброс» в тестовой сцене).
static func clear(tree: SceneTree) -> void:
	for node: Node in tree.get_nodes_in_group(GROUP):
		node.queue_free()
	_chunks.clear()
	_decals.clear()


# --- Кровь частицами ---

static func _spawn_blood(root: Node, point: Vector3, direction: Vector3, strength: float) -> void:
	# Облако: сразу заметно, куда попал, и быстро тает.
	var mist: GPUParticles3D = _make_particles(int(14 * strength), 0.45, &"mist", Vector2(0.17, 0.17))
	var mist_process: ParticleProcessMaterial = mist.process_material
	mist_process.direction = direction
	mist_process.spread = 50.0
	mist_process.initial_velocity_min = 0.3
	mist_process.initial_velocity_max = 2.0 * strength
	mist_process.damping_min = 5.0
	mist_process.damping_max = 8.0
	mist_process.gravity = Vector3(0, -0.6, 0)
	mist_process.angle_min = -180.0
	mist_process.angle_max = 180.0
	mist_process.scale_min = 0.7
	mist_process.scale_max = 1.3 * sqrt(strength)
	mist_process.scale_curve = _make_curve(0.35, 1.6)
	mist_process.color_ramp = _make_fade(0.65)
	_emit(root, mist, point)

	# Струи: вытянутые по скорости капли. Основная часть по ходу пули, остальное назад, к стрелку.
	for side: float in [1.0, -1.0]:
		var share: float = 1.0 if side > 0.0 else 0.75
		var drops: GPUParticles3D = _make_particles(int(34 * strength * share), 0.8, &"drop", Vector2(0.012, 0.07))
		drops.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Z_BILLBOARD_Y_TO_VELOCITY
		var process: ParticleProcessMaterial = drops.process_material
		process.direction = direction * side + Vector3.UP * 0.35
		process.spread = 24.0 if side > 0.0 else 38.0
		process.initial_velocity_min = 0.8
		process.initial_velocity_max = 5.0 * sqrt(strength) * share
		process.damping_min = 0.5
		process.damping_max = 2.0
		process.gravity = Vector3(0, -9.8, 0)
		process.scale_min = 0.5
		process.scale_max = 1.5
		process.scale_curve = _make_curve(1.0, 0.3)
		_emit(root, drops, point)


## Из раны ещё секунду толчками течёт кровь. Источник прикреплён к кости и двигается с ней.
static func _spawn_dribble(bone_node: Node3D, point: Vector3, direction: Vector3) -> void:
	var drops: GPUParticles3D = _make_particles(26, 0.6, &"drop", Vector2(0.012, 0.05))
	drops.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Z_BILLBOARD_Y_TO_VELOCITY
	drops.explosiveness = 0.0
	drops.lifetime = 0.9
	var process: ParticleProcessMaterial = drops.process_material
	process.direction = -direction + Vector3.UP * 0.2
	process.spread = 14.0
	process.initial_velocity_min = 0.3
	process.initial_velocity_max = 1.1
	process.gravity = Vector3(0, -9.8, 0)
	process.scale_min = 0.5
	process.scale_max = 1.1
	_emit(bone_node, drops, point)


static func _make_particles(amount: int, lifetime: float, material: StringName, size: Vector2) -> GPUParticles3D:
	var particles := GPUParticles3D.new()
	particles.add_to_group(GROUP)
	particles.one_shot = true
	particles.explosiveness = 0.95
	particles.amount = maxi(4, amount)
	particles.lifetime = lifetime
	particles.fixed_fps = 0  # плавно и в замедлении
	particles.local_coords = false
	particles.emitting = false
	particles.process_material = ParticleProcessMaterial.new()
	var quad := QuadMesh.new()
	quad.size = size
	quad.material = _get_material(material)
	particles.draw_pass_1 = quad
	return particles


static func _emit(parent: Node, particles: GPUParticles3D, point: Vector3) -> void:
	parent.add_child(particles)
	# Без поворота: направление разлёта задано в мировых координатах, а кость может быть повёрнута.
	particles.global_transform = Transform3D(Basis.IDENTITY, point)
	particles.finished.connect(particles.queue_free)
	particles.emitting = true


static func _make_curve(from: float, to: float) -> CurveTexture:
	var texture := CurveTexture.new()
	texture.curve = Curve.new()
	texture.curve.max_value = maxf(from, to)
	texture.curve.add_point(Vector2(0, from))
	texture.curve.add_point(Vector2(1, to))
	return texture


static func _make_fade(alpha: float) -> GradientTexture1D:
	var texture := GradientTexture1D.new()
	texture.gradient = Gradient.new()
	texture.gradient.set_color(0, Color(1, 1, 1, alpha))
	texture.gradient.set_color(1, Color(1, 1, 1, 0))
	return texture


static func _get_material(kind: StringName) -> StandardMaterial3D:
	if _materials.has(kind):
		return _materials[kind]
	var material := StandardMaterial3D.new()
	match kind:
		&"mist":
			material.albedo_color = MIST_COLOR
			material.albedo_texture = _get_mist_texture()
			material.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
			material.vertex_color_use_as_albedo = true
			material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			material.roughness = 1.0
			material.emission_enabled = true
			material.emission = MIST_COLOR * 0.15
		&"drop":
			material.albedo_color = DROP_COLOR
			material.albedo_texture = _get_mist_texture()
			material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
			material.alpha_scissor_threshold = 0.25
			material.cull_mode = BaseMaterial3D.CULL_DISABLED
			material.roughness = 0.3
			# Чуть-чуть своего света, иначе ночью капли выглядят чёрными точками.
			material.emission_enabled = true
			material.emission = DROP_COLOR * 0.2
		&"flesh":
			material.vertex_color_use_as_albedo = true
			material.vertex_color_is_srgb = true
			material.roughness = 0.35  # мокрый блеск
			material.metallic_specular = 0.3
	_materials[kind] = material
	return material


# --- Куски ---

static func _spawn_chunks(root: Node, point: Vector3, direction: Vector3, count: int, size_scale: float, spread: float = 0.6) -> void:
	for i in count:
		var chunk := RigidBody3D.new()
		chunk.add_to_group(GROUP)
		chunk.collision_layer = 0
		chunk.collision_mask = WORLD_MASK
		chunk.mass = 0.05
		chunk.continuous_cd = true
		chunk.angular_damp = 2.0
		var size: float = lerpf(0.01, 0.034, pow(randf(), 1.6)) * size_scale  # мелких больше, чем крупных
		var mesh_instance := MeshInstance3D.new()
		mesh_instance.mesh = _get_chunk_mesh(randi() % 6)
		mesh_instance.scale = Vector3(randf_range(0.7, 1.5), randf_range(0.4, 0.8), randf_range(0.7, 1.2)) * size
		chunk.add_child(mesh_instance)
		var shape := CollisionShape3D.new()
		var sphere := SphereShape3D.new()
		sphere.radius = size * 0.6
		shape.shape = sphere
		chunk.add_child(shape)
		root.add_child(chunk)
		chunk.global_position = point + direction * 0.03
		chunk.rotation = Vector3(randf() * TAU, randf() * TAU, randf() * TAU)
		# Каждый третий летит назад, к стрелку: так куски видно с его стороны.
		var side: float = -0.7 if i % 3 == 1 else 1.0
		var spray: Vector3 = direction * side + Vector3(
			randf_range(-spread, spread), randf_range(0.1, 0.9), randf_range(-spread, spread))
		chunk.linear_velocity = spray.normalized() * randf_range(1.5, 4.5)
		chunk.angular_velocity = Vector3(randf_range(-20, 20), randf_range(-20, 20), randf_range(-20, 20))
		if size > 0.02:
			if blood_enabled:
				_add_trail(chunk)
		_on_landing(chunk, size)
		_remember(_chunks, chunk, MAX_CHUNKS)


## За крупным куском тянется след из капель.
static func _add_trail(chunk: RigidBody3D) -> void:
	var trail: GPUParticles3D = _make_particles(14, 0.5, &"drop", Vector2(0.01, 0.03))
	trail.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Z_BILLBOARD_Y_TO_VELOCITY
	trail.explosiveness = 0.0
	var process: ParticleProcessMaterial = trail.process_material
	process.spread = 180.0
	process.initial_velocity_max = 0.3
	process.gravity = Vector3(0, -6.0, 0)
	process.scale_min = 0.5
	process.scale_max = 1.2
	_emit(chunk, trail, chunk.global_position)


## Первый удар о землю или стену: кусок шлёпается и быстро останавливается (иначе шар катится
## очень долго), а крупный ещё и оставляет маленькое пятно.
static func _on_landing(chunk: RigidBody3D, size: float) -> void:
	chunk.contact_monitor = true
	chunk.max_contacts_reported = 1
	chunk.body_entered.connect(func(_body: Node) -> void:
		chunk.set_deferred(&"contact_monitor", false)
		chunk.linear_damp = 3.0
		chunk.angular_damp = 10.0
		if decals_enabled and size > 0.02:
			_spawn_splat(chunk, chunk.get_tree().current_scene, chunk.global_position + Vector3.UP * 0.1, size * 5.0, 0.1)
	, CONNECT_ONE_SHOT)


## Несколько рваных комков на всю игру: шар с вершинами, сдвинутыми шумом. Последние два — осколки кости.
static func _get_chunk_mesh(index: int) -> Mesh:
	if not _chunk_meshes.is_empty():
		return _chunk_meshes[index]
	for i in 6:
		var is_bone: bool = i >= 4
		var sphere := SphereMesh.new()
		sphere.radius = 1.0
		sphere.height = 2.0
		sphere.radial_segments = 10
		sphere.rings = 6
		var noise := FastNoiseLite.new()
		noise.seed = 11 + i
		noise.frequency = 0.9
		var faces: PackedVector3Array = sphere.get_faces()
		var tool := SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		tool.set_smooth_group(-1)  # грани плоские, рваный вид
		for vertex: Vector3 in faces:
			var bump: float = noise.get_noise_3dv(vertex)
			var color: Color = MEAT_COLOR.lerp(Color(0.2, 0.0, 0.005), clampf(0.4 - bump * 1.5, 0.0, 1.0))
			if is_bone:
				color = BONE_COLOR.lerp(MEAT_COLOR, clampf(0.2 + bump * 2.5, 0.0, 1.0))
			tool.set_color(color)
			tool.add_vertex(vertex * (1.0 + bump * 1.1) * (Vector3(1.2, 0.35, 0.7) if is_bone else Vector3.ONE))
		tool.generate_normals()
		tool.set_material(_get_material(&"flesh"))
		_chunk_meshes.append(tool.commit())
	return _chunk_meshes[index]


# --- Пятна и раны ---

## Кровь падает за спину зомби, туда, куда летела пуля: одно крупное пятно и несколько мелких дальше.
static func _spawn_floor_splats(owner: Node3D, root: Node, point: Vector3, direction: Vector3, strength: float) -> void:
	var away: Vector3 = Vector3(direction.x, 0, direction.z).normalized()
	var side: Vector3 = away.cross(Vector3.UP)
	_spawn_splat(owner, root, point + away * randf_range(0.2, 0.5), randf_range(0.3, 0.5) * strength, 0.15)
	for i in 3:
		var drop: Vector3 = point + away * randf_range(0.5, 1.6) + side * randf_range(-0.4, 0.4)
		_spawn_splat(owner, root, drop, randf_range(0.08, 0.2) * strength, 0.15)


## Пятно на полу под точкой from. Растекается до размера size за grow_time секунд.
static func _spawn_splat(owner: Node3D, root: Node, from: Vector3, size: float, grow_time: float) -> void:
	var query := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 3.0, WORLD_MASK)
	var ground: Dictionary = owner.get_world_3d().direct_space_state.intersect_ray(query)
	if ground.is_empty():
		return
	var decal := _make_decal(size)
	decal.size.y = 0.12  # тонкое, чтобы не красить ноги
	root.add_child(decal)
	decal.global_position = ground["position"]
	decal.rotate_y(randf() * TAU)
	var full: Vector3 = decal.size
	decal.size = Vector3(full.x * 0.25, full.y, full.z * 0.25)
	decal.create_tween().tween_property(decal, ^"size", full, grow_time)\
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_remember(_decals, decal, MAX_DECALS)


## Рана на теле: пятно, прикреплённое к кости, поэтому двигается вместе с ней.
static func _spawn_wound(bone_node: Node3D, point: Vector3, direction: Vector3, size: float) -> void:
	var decal := _make_decal(size * randf_range(0.85, 1.25))
	decal.size.y = 0.34  # хитбокс чуть больше тела, пятно должно дотянуться до кожи
	bone_node.add_child(decal)
	# Decal проецирует вдоль своей оси -Y: направляем её по ходу пули.
	var up: Vector3 = -direction.normalized()
	var side: Vector3 = up.cross(Vector3.UP if absf(up.y) < 0.9 else Vector3.RIGHT).normalized()
	decal.global_basis = Basis(side, up, side.cross(up)).orthonormalized()
	decal.global_position = point
	decal.rotate_object_local(Vector3.UP, randf() * TAU)
	_remember(_decals, decal, MAX_DECALS)


static func _make_decal(size: float) -> Decal:
	var decal := Decal.new()
	decal.add_to_group(GROUP)
	decal.texture_albedo = _get_splat_texture()
	decal.modulate = SPLAT_COLOR
	decal.size = Vector3(size, 0.4, size)
	decal.albedo_mix = 0.95
	decal.upper_fade = 0.1
	decal.lower_fade = 0.1
	return decal


## Пятно крови рисуем кодом: круг с рваными краями и брызгами. Один раз на всю игру.
static func _get_splat_texture() -> Texture2D:
	if _splat_texture != null:
		return _splat_texture
	const N: int = 128
	var image := Image.create(N, N, false, Image.FORMAT_RGBA8)
	var noise := FastNoiseLite.new()
	noise.seed = 7
	noise.frequency = 0.035
	var c: float = N / 2.0
	var blobs: Array[Vector3] = []  # x, y, радиус мелких брызг
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	for i in 16:
		var angle: float = rng.randf() * TAU
		var dist: float = rng.randf_range(0.5, 0.92) * c
		blobs.append(Vector3(c + cos(angle) * dist, c + sin(angle) * dist, rng.randf_range(1.0, 5.0)))
	for y in N:
		for x in N:
			var d: float = Vector2(x - c, y - c).length() / (c * 0.55)
			var edge: float = 1.0 + noise.get_noise_2d(x, y) * 0.9
			var a: float = clampf((edge - d) * 12.0, 0.0, 1.0)
			for b: Vector3 in blobs:
				a = maxf(a, clampf(b.z - Vector2(x - b.x, y - b.y).length(), 0.0, 1.0))
			image.set_pixel(x, y, Color(1, 1, 1, a))
	image.generate_mipmaps()
	_splat_texture = ImageTexture.create_from_image(image)
	return _splat_texture


## Мягкое рваное облачко: для тумана и (с жёстким краем) для капель.
static func _get_mist_texture() -> Texture2D:
	if _mist_texture != null:
		return _mist_texture
	const N: int = 64
	var image := Image.create(N, N, false, Image.FORMAT_RGBA8)
	var noise := FastNoiseLite.new()
	noise.seed = 5
	noise.frequency = 0.1
	var c: float = N / 2.0
	for y in N:
		for x in N:
			var d: float = Vector2(x + 0.5 - c, y + 0.5 - c).length() / c
			var a: float = clampf(1.0 - d, 0.0, 1.0) * clampf(0.7 + noise.get_noise_2d(x, y) * 2.2, 0.0, 1.0)
			image.set_pixel(x, y, Color(1, 1, 1, a))
	image.generate_mipmaps()
	_mist_texture = ImageTexture.create_from_image(image)
	return _mist_texture


static func _remember(list: Array[Node3D], node: Node3D, limit: int) -> void:
	list.append(node)
	while list.size() > limit:
		# Нетипизированная переменная: объект мог быть удалён вместе с телом.
		var old: Variant = list.pop_front()
		if is_instance_valid(old):
			(old as Node3D).queue_free()
