class_name GolemEffects
extends HitEffects
## Эффекты голема: мокрый шлепок от бесполезной пули, пыль от удара по земле, куски мяса при смерти.

const SLIME_COLOR := Color(0.72, 0.6, 0.5)
const DUST_COLOR := Color(0.36, 0.33, 0.28)
## Куски туши крупнее обычных во столько раз.
const SLAB_SCALE: float = 5.0

static var _golem_materials: Dictionary[StringName, StandardMaterial3D] = {}


## Пуля увязла: светлые брызги слизи назад, к стрелку, и расходящееся мокрое кольцо. Крови нет.
static func slap(owner: Node3D, point: Vector3, direction: Vector3, attach_to: Node3D) -> void:
	var root: Node = owner.get_tree().current_scene
	var drops: GPUParticles3D = _make_golem(30, 0.55, &"slime", Vector2(0.045, 0.11))
	drops.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Z_BILLBOARD_Y_TO_VELOCITY
	var process: ParticleProcessMaterial = drops.process_material
	process.direction = -direction
	process.spread = 70.0
	process.initial_velocity_min = 0.6
	process.initial_velocity_max = 3.0
	process.gravity = Vector3(0, -9.8, 0)
	process.scale_min = 0.5
	process.scale_max = 1.3
	_emit(root, drops, point)
	if attach_to != null:
		_spawn_ripple(attach_to, point, direction)


## Кулаки в землю.
static func slam(owner: Node3D, point: Vector3) -> void:
	var dust: GPUParticles3D = _make_golem(46, 1.1, &"dust", Vector2(0.55, 0.55))
	var process: ParticleProcessMaterial = dust.process_material
	process.direction = Vector3.UP
	process.spread = 88.0
	process.flatness = 0.3
	process.initial_velocity_min = 1.5
	process.initial_velocity_max = 5.0
	process.damping_min = 4.0
	process.damping_max = 7.0
	process.gravity = Vector3(0, 0.2, 0)
	process.scale_curve = _make_curve(0.4, 1.6)
	process.color_ramp = _make_fade(0.4)
	process.angle_min = -180.0
	process.angle_max = 180.0
	_emit(owner.get_tree().current_scene, dust, point + Vector3.UP * 0.1)


## От туши отваливаются крупные куски.
static func shed(owner: Node3D, point: Vector3, direction: Vector3, count: int) -> void:
	var root: Node = owner.get_tree().current_scene
	if chunks_enabled:
		_spawn_chunks(root, point, direction, count, SLAB_SCALE, 1.0)
	if blood_enabled:
		_spawn_blood(root, point, direction, 2.0)


## Туша рухнула: пыль, веер кусков и большая лужа.
static func collapse(owner: Node3D, point: Vector3) -> void:
	slam(owner, point)
	shed(owner, point + Vector3.UP * 0.6, Vector3.UP, 12)
	if decals_enabled:
		_spawn_splat(owner, owner.get_tree().current_scene, point + Vector3.UP * 0.4, 4.5, 5.0)


## Мокрое кольцо на коже: быстро расходится и тает.
static func _spawn_ripple(bone_node: Node3D, point: Vector3, direction: Vector3) -> void:
	var ring := MeshInstance3D.new()
	ring.add_to_group(GROUP)
	var torus := TorusMesh.new()
	torus.inner_radius = 0.8
	torus.outer_radius = 1.0
	torus.rings = 24
	torus.ring_segments = 6
	ring.mesh = torus
	var material: StandardMaterial3D = _get_golem_material(&"ripple").duplicate()
	ring.material_override = material
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	bone_node.add_child(ring)
	ring.global_transform = Transform3D(Basis(Quaternion(Vector3.UP, -direction.normalized())), point)
	ring.scale = Vector3.ONE * 0.03
	var tween: Tween = ring.create_tween().set_parallel()
	tween.tween_property(ring, ^"scale", Vector3(0.42, 0.09, 0.42), 0.4).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	tween.tween_property(material, ^"albedo_color:a", 0.0, 0.4)
	tween.chain().tween_callback(ring.queue_free)


static func _make_golem(amount: int, lifetime: float, material: StringName, size: Vector2) -> GPUParticles3D:
	var particles: GPUParticles3D = _make_particles(amount, lifetime, &"mist", size)
	(particles.draw_pass_1 as QuadMesh).material = _get_golem_material(material)
	return particles


static func _get_golem_material(kind: StringName) -> StandardMaterial3D:
	if _golem_materials.has(kind):
		return _golem_materials[kind]
	var material := StandardMaterial3D.new()
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	match kind:
		&"slime":
			material.albedo_color = SLIME_COLOR
			material.albedo_texture = _get_mist_texture()
			material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
			material.alpha_scissor_threshold = 0.25
			material.cull_mode = BaseMaterial3D.CULL_DISABLED
			material.roughness = 0.1
		&"dust":
			material.albedo_color = DUST_COLOR
			material.albedo_texture = _get_mist_texture()
			material.vertex_color_use_as_albedo = true
			material.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		&"ripple":
			material.albedo_color = Color(SLIME_COLOR, 0.8)
			material.roughness = 0.05
			material.metallic_specular = 0.9
	_golem_materials[kind] = material
	return material
