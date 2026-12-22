class_name BulletImpact
extends Node3D
## Попадание по миру на третьем этапе: дырка, пыль, осколки и искры.
## Вид зависит от материала поверхности, а цвет осколков и пыли берётся с самой поверхности.

enum Surface { STONE, WOOD, METAL }

## Материалы мира без текстур, поэтому тип узнаём по имени файла материала.
const SURFACE_BY_FILE: Dictionary[String, Surface] = {
	"wood": Surface.WOOD,
	"floor": Surface.WOOD,
	"metal": Surface.METAL,
}
const PARTICLES_LIFE: float = 3.0

@export var hole_textures: Dictionary[Surface, Texture2D] = {}
@export var hole_normals: Dictionary[Surface, Texture2D] = {}

@onready var _hole: Decal = $Hole
@onready var _dust: GPUParticles3D = $Dust
@onready var _chips: GPUParticles3D = $Chips
@onready var _sparks: GPUParticles3D = $Sparks
@onready var _flash: OmniLight3D = $SparkLight


## point и normal — в мировых координатах. Вызывать после add_child.
## Кулак и топор выбивают крошку, но пулевой дырки не оставляют: has_hole = false.
func setup(target: Node3D, point: Vector3, normal: Vector3, has_hole: bool = true) -> void:
	_hole.visible = has_hole
	var material: Material = _find_material(target, point)
	var surface: Surface = Surface.STONE
	var color: Color = Color(0.5, 0.48, 0.45)
	if material != null:
		surface = SURFACE_BY_FILE.get(material.resource_path.get_file().get_basename(), Surface.STONE)
		if material is BaseMaterial3D:
			color = (material as BaseMaterial3D).albedo_color

	# Y смотрит наружу по нормали. На стене Z смотрит вниз, чтобы щепки шли вдоль досок.
	var down: Vector3 = Vector3.DOWN if absf(normal.y) < 0.9 else Vector3.BACK
	var x: Vector3 = normal.cross(down).normalized()
	global_transform = Transform3D(Basis(x, normal, x.cross(normal)), point)

	_hole.texture_albedo = hole_textures[surface]
	_hole.texture_normal = hole_normals[surface]
	_hole.rotation.y = randf_range(-0.08, 0.08) if surface == Surface.WOOD else randf() * TAU
	_hole.scale = Vector3.ONE * randf_range(0.85, 1.2)

	_chips.amount = 10 if surface == Surface.METAL else 22
	_sparks.amount = 36 if surface == Surface.METAL else 8
	_sparks.visible = surface != Surface.WOOD
	_flash.visible = surface == Surface.METAL
	(_dust.process_material as ParticleProcessMaterial).color = color.lightened(0.35)
	(_chips.process_material as ParticleProcessMaterial).color = color.lightened(0.12)
	for particles: GPUParticles3D in [_dust, _chips, _sparks]:
		particles.emitting = particles.visible
	var tween: Tween = create_tween()
	tween.tween_property(_flash, ^"light_energy", 0.0, 0.1)
	# Дырка остаётся, а отработавшие частицы убираем, чтобы не копились.
	tween.tween_interval(PARTICLES_LIFE)
	tween.tween_callback(func() -> void:
		for node: Node in [_dust, _chips, _sparks, _flash]:
			node.queue_free())


## Дома собраны из CSG, и столкновение у них одно на весь дом.
## Ищем коробку, на поверхность которой пришлась точка попадания.
static func _find_material(target: Node3D, point: Vector3) -> Material:
	if target is CSGBox3D:
		return (target as CSGBox3D).material
	if target is CSGCombiner3D:
		var best: Material = null
		var best_distance: float = INF
		for node: Node in target.get_children():
			var box: CSGBox3D = node as CSGBox3D
			if box == null:
				continue
			var outside: Vector3 = box.to_local(point).abs() - box.size * 0.5
			var distance: float = absf(maxf(outside.x, maxf(outside.y, outside.z)))
			if distance < best_distance:
				best_distance = distance
				best = box.material
		return best
	for node: Node in target.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance: MeshInstance3D = node as MeshInstance3D
		if mesh_instance.mesh != null and mesh_instance.mesh.get_surface_count() > 0:
			return mesh_instance.get_active_material(0)
	return null
