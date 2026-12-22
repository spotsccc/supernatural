class_name AshEffects
extends HitEffects
## Эффекты банши вместо крови: угольки в прожжённой ране, пепел при смерти, туман от удара насквозь.

const EMBER_COLOR := Color(1.0, 0.42, 0.08)
const EMBER_GLOW: float = 3.0
const ASH_COLOR := Color(0.36, 0.36, 0.38)
const WISP_COLOR := Color(0.5, 0.85, 0.8)
const PILE_COLOR := Color(0.13, 0.13, 0.14)
## Где в теле рождается пепел, в метрах от пола.
const BODY_CENTER := Vector3(0.0, 1.1, 0.0)
const BODY_SIZE := Vector3(0.35, 0.8, 0.3)

static var _ash_materials: Dictionary[StringName, StandardMaterial3D] = {}


## Удар прошёл сквозь призрака.
static func wisp(owner: Node3D, point: Vector3, direction: Vector3) -> void:
	var mist: GPUParticles3D = _make_ash(10, 0.7, &"wisp", Vector2(0.22, 0.22))
	var process: ParticleProcessMaterial = mist.process_material
	process.direction = direction
	process.spread = 35.0
	process.initial_velocity_min = 0.2
	process.initial_velocity_max = 1.4
	process.damping_min = 1.5
	process.damping_max = 3.0
	process.gravity = Vector3(0, 0.3, 0)
	process.scale_curve = _make_curve(0.4, 1.5)
	process.color_ramp = _make_fade(0.35)
	_emit(owner.get_tree().current_scene, mist, point)


## Освящённая пуля или удар в круге: сноп искр, облачко пепла и тлеющее место на теле.
static func burn(owner: Node3D, point: Vector3, direction: Vector3, attach_to: Node3D, strength: float) -> void:
	var root: Node = owner.get_tree().current_scene
	var sparks: GPUParticles3D = _make_ash(int(26 * strength), 0.6, &"spark", Vector2(0.012, 0.05))
	sparks.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Z_BILLBOARD_Y_TO_VELOCITY
	var process: ParticleProcessMaterial = sparks.process_material
	process.direction = -direction + Vector3.UP * 0.4
	process.spread = 55.0
	process.initial_velocity_min = 0.8
	process.initial_velocity_max = 4.5 * sqrt(strength)
	process.damping_min = 2.0
	process.damping_max = 5.0
	process.gravity = Vector3(0, -3.0, 0)
	process.scale_curve = _make_curve(1.0, 0.1)
	_emit(root, sparks, point)

	var dust: GPUParticles3D = _make_ash(int(12 * strength), 0.9, &"ash_cloud", Vector2(0.2, 0.2))
	process = dust.process_material
	process.direction = direction
	process.spread = 60.0
	process.initial_velocity_min = 0.3
	process.initial_velocity_max = 1.8
	process.damping_min = 2.0
	process.damping_max = 4.0
	process.gravity = Vector3(0, -0.4, 0)
	process.scale_curve = _make_curve(0.4, 1.5)
	process.color_ramp = _make_fade(0.5)
	_emit(root, dust, point)

	if attach_to != null:
		var smoulder: GPUParticles3D = _make_ash(20, 1.6, &"ember", Vector2(0.014, 0.014))
		smoulder.explosiveness = 0.0
		process = smoulder.process_material
		process.direction = Vector3.UP
		process.spread = 40.0
		process.initial_velocity_max = 0.5
		process.gravity = Vector3(0, 0.5, 0)
		process.scale_curve = _make_curve(1.0, 0.1)
		_emit(attach_to, smoulder, point)


## Смерть за length секунд. Обычно пепел осыпается вниз и ложится кучкой, is_rising — улетает вверх.
static func crumble(owner: Node3D, length: float, is_rising: bool) -> void:
	for kind: StringName in [&"flake", &"ember"]:
		var is_ember: bool = kind == &"ember"
		var side: float = 0.018 if is_ember else 0.035
		var ash: GPUParticles3D = _make_ash(220 if is_ember else 420, 2.2, kind, Vector2(side, side))
		# Одна порция дольше самой смерти: частицы рождаются, пока тело тает.
		ash.explosiveness = 0.0
		ash.lifetime = maxf(length * 0.85, 0.1)
		ash.randomness = 0.4
		var process: ParticleProcessMaterial = ash.process_material
		process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
		process.emission_box_extents = BODY_SIZE
		process.direction = Vector3.UP
		process.spread = 60.0 if is_rising else 180.0
		process.initial_velocity_min = 0.1
		process.initial_velocity_max = 0.9
		process.gravity = Vector3(0, 0.9 if is_rising else -1.6, 0)
		process.turbulence_enabled = true
		process.turbulence_noise_strength = 0.6
		process.turbulence_noise_scale = 2.0
		process.angle_min = -180.0
		process.angle_max = 180.0
		process.angular_velocity_min = -200.0
		process.angular_velocity_max = 200.0
		process.scale_min = 0.4
		process.scale_max = 1.4
		process.scale_curve = _make_curve(1.0, 0.2)
		_emit(owner, ash, owner.global_position + BODY_CENTER)
	if not is_rising:
		_spawn_pile(owner, length)


static func _spawn_pile(owner: Node3D, length: float) -> void:
	var pile: Decal = _make_decal(1.3)
	pile.modulate = PILE_COLOR
	pile.size.y = 0.3
	pile.albedo_mix = 0.0
	owner.add_child(pile)
	pile.create_tween().tween_property(pile, ^"albedo_mix", 0.9, length)


static func _make_ash(amount: int, lifetime: float, material: StringName, size: Vector2) -> GPUParticles3D:
	var particles: GPUParticles3D = _make_particles(amount, lifetime, &"mist", size)
	(particles.draw_pass_1 as QuadMesh).material = _get_ash_material(material)
	return particles


static func _get_ash_material(kind: StringName) -> StandardMaterial3D:
	if _ash_materials.has(kind):
		return _ash_materials[kind]
	var material := StandardMaterial3D.new()
	material.albedo_texture = _get_mist_texture()
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.vertex_color_use_as_albedo = true
	material.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	match kind:
		&"ember", &"spark":
			material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			material.albedo_color = EMBER_COLOR * EMBER_GLOW
			material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
			material.alpha_scissor_threshold = 0.2
			if kind == &"spark":  # вытянута вдоль полёта, поворот к камере ей мешает
				material.billboard_mode = BaseMaterial3D.BILLBOARD_DISABLED
				material.cull_mode = BaseMaterial3D.CULL_DISABLED
		&"flake":
			material.albedo_color = ASH_COLOR
			material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
			material.alpha_scissor_threshold = 0.25
		&"ash_cloud":
			material.albedo_color = ASH_COLOR
		&"wisp":
			material.albedo_color = WISP_COLOR
			material.emission_enabled = true
			material.emission = WISP_COLOR * 0.25
	_ash_materials[kind] = material
	return material
