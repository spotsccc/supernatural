class_name MeshKit
extends RefCounted
## Копилка геометрии для сборщика города: коробки, балки и камни с цветом в вершинах.
## Всё одного материала попадает в одну сетку, поэтому дом рисуется за несколько вызовов.

const MATERIALS: Dictionary[StringName, String] = {
	&"stone": "res://game/world/materials/stone.tres",
	&"wood": "res://game/world/materials/wood.tres",
	&"metal": "res://game/world/materials/metal.tres",
	&"wet": "res://game/world/materials/wet.tres",
	&"ground": "res://game/world/materials/ground.tres",
	&"foliage": "res://game/world/materials/foliage.tres",
}
## Рисунок поверхности, уходит в альфу вершины.
const SPOTS: float = 0.0
const FIBRE: float = 1.0
## Грани коробки углами против часовой стрелки, если смотреть снаружи.
const FACES: Array = [
	[4, 5, 6, 7], [1, 0, 3, 2], [5, 1, 2, 6], [0, 4, 7, 3], [7, 6, 2, 3], [0, 1, 5, 4],
]
enum Face { FRONT, BACK, RIGHT, LEFT, TOP, BOTTOM }

class Surface:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	var shapes: Array[Shape3D] = []
	var shape_transforms: Array[Transform3D] = []

## Текущая система координат: стена или предмет строятся в своих осях.
var frame: Transform3D = Transform3D.IDENTITY
## Насколько гуляет яркость соседних деталей.
var tint: float = 0.08
var rng := RandomNumberGenerator.new()
var surfaces: Dictionary[StringName, Surface] = {}


func _init(seed_value: int = 1) -> void:
	rng.seed = seed_value


func surface(material: StringName) -> Surface:
	if not surfaces.has(material):
		surfaces[material] = Surface.new()
	return surfaces[material]


func vary(color: Color) -> Color:
	var shift: float = 1.0 + rng.randf_range(-tint, tint)
	return Color(color.r * shift, color.g * shift, color.b * shift * rng.randf_range(0.97, 1.03))


## Углы против часовой стрелки, если смотреть снаружи.
func quad(material: StringName, a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color,
		pattern: float = SPOTS) -> void:
	var s: Surface = surface(material)
	var first: int = s.vertices.size()
	var normal: Vector3 = (frame.basis * (b - a).cross(c - a)).normalized()
	var along: float = a.distance_to(b)
	var across: float = b.distance_to(c)
	var offset := Vector2(rng.randf() * 50.0, rng.randf() * 50.0)
	# U всегда вдоль длинной стороны: по ней идут волокна дерева.
	var u := Vector2(along, 0.0) if along >= across else Vector2(0.0, along)
	var v := Vector2(0.0, across) if along >= across else Vector2(across, 0.0)
	for point: Vector3 in [a, b, c, d]:
		s.vertices.append(frame * point)
		s.normals.append(normal)
		s.colors.append(Color(color.r, color.g, color.b, pattern))
	s.uvs.append_array([offset, offset + u, offset + u + v, offset + v])
	s.indices.append_array([first, first + 2, first + 1, first, first + 3, first + 2])


func triangle(material: StringName, a: Vector3, b: Vector3, c: Vector3, color: Color,
		pattern: float = SPOTS) -> void:
	var s: Surface = surface(material)
	var first: int = s.vertices.size()
	var normal: Vector3 = (frame.basis * (b - a).cross(c - a)).normalized()
	for point: Vector3 in [a, b, c]:
		s.vertices.append(frame * point)
		s.normals.append(normal)
		s.colors.append(Color(color.r, color.g, color.b, pattern))
		s.uvs.append(Vector2(point.x + point.z, point.y))
	s.indices.append_array([first, first + 2, first + 1])


## Коробка. rough сдвигает углы, чтобы детали выглядели тёсаными вручную.
## back — отдельный цвет задней грани: у стены внутри и снаружи разная отделка.
func box(material: StringName, center: Vector3, size: Vector3, color: Color, pattern: float = SPOTS,
		basis: Basis = Basis.IDENTITY, rough: float = 0.0, skip: Array = [], back: Color = Color.TRANSPARENT) -> void:
	var half: Vector3 = size * 0.5
	var corners: Array[Vector3] = []
	for corner: Vector3 in [
		Vector3(-1, -1, -1), Vector3(1, -1, -1), Vector3(1, 1, -1), Vector3(-1, 1, -1),
		Vector3(-1, -1, 1), Vector3(1, -1, 1), Vector3(1, 1, 1), Vector3(-1, 1, 1),
	]:
		var point: Vector3 = corner * half
		if rough > 0.0:
			point += Vector3(rng.randf_range(-rough, rough), rng.randf_range(-rough, rough), rng.randf_range(-rough, rough))
		corners.append(center + basis * point)
	var shade: Color = vary(color)
	for i in FACES.size():
		if i in skip:
			continue
		var f: Array = FACES[i]
		var face_color: Color = back if i == Face.BACK and back.a > 0.0 else shade
		quad(material, corners[f[0]], corners[f[1]], corners[f[2]], corners[f[3]], face_color, pattern)


## Брус между двумя точками. width — в сторону, height — поперёк, вверх.
func beam(material: StringName, from: Vector3, to: Vector3, width: float, height: float, color: Color,
		rough: float = 0.008) -> void:
	var along: Vector3 = (to - from).normalized()
	var up: Vector3 = Vector3.UP if absf(along.y) < 0.95 else Vector3.BACK
	var side: Vector3 = along.cross(up).normalized()
	var basis := Basis(along, side.cross(along).normalized(), side)
	box(material, (from + to) * 0.5, Vector3(from.distance_to(to), height, width), color, FIBRE, basis, rough)


## Многогранный столб или конус: бочки, стволы, трубы, шпили.
func cylinder(material: StringName, base: Vector3, height: float, bottom: float, top: float, sides: int,
		color: Color, pattern: float = FIBRE, basis: Basis = Basis.IDENTITY) -> void:
	var shade: Color = vary(color)
	for i in sides:
		var a: float = TAU * i / sides
		var b: float = TAU * (i + 1) / sides
		var va := Vector3(cos(a), 0.0, -sin(a))
		var vb := Vector3(cos(b), 0.0, -sin(b))
		var lift := Vector3.UP * height
		if top > 0.001:
			quad(material, base + basis * (vb * bottom + lift * 0.0), base + basis * (vb * top + lift),
				base + basis * (va * top + lift), base + basis * (va * bottom), shade, pattern)
			triangle(material, base + basis * lift, base + basis * (va * top + lift), base + basis * (vb * top + lift), shade, pattern)
		else:
			triangle(material, base + basis * (va * bottom), base + basis * (vb * bottom), base + basis * lift, shade, pattern)


## Плита камня на стене: передняя грань и скошенные края. Строится в осях стены, Z наружу.
func stone(x0: float, x1: float, y0: float, y1: float, z: float, depth: float, color: Color,
		material: StringName = &"stone") -> void:
	var j := func() -> float: return rng.randf_range(0.0, 0.03)
	var bevel: float = 0.02
	var a := Vector3(x0 + j.call(), y0 + j.call(), z)
	var b := Vector3(x1 - j.call(), y0 + j.call(), z)
	var c := Vector3(x1 - j.call(), y1 - j.call(), z)
	var d := Vector3(x0 + j.call(), y1 - j.call(), z)
	var fa := a + Vector3(bevel, bevel, depth)
	var fb := b + Vector3(-bevel, bevel, depth)
	var fc := c + Vector3(-bevel, -bevel, depth)
	var fd := d + Vector3(bevel, -bevel, depth)
	var shade: Color = vary(color)
	quad(material, fa, fb, fc, fd, shade)
	quad(material, a, b, fb, fa, shade)
	quad(material, b, c, fc, fb, shade)
	quad(material, c, d, fd, fc, shade)
	quad(material, d, a, fa, fd, shade)


## Пучок листьев: ромбы, случайно повёрнутые вокруг центра.
func leaves(center: Vector3, radius: Vector3, count: int, size: float, colors: Array[Color], sway: float = 1.0) -> void:
	for i in count:
		var offset := Vector3(rng.randfn(), rng.randfn(), rng.randfn()).normalized() * pow(rng.randf(), 0.4)
		var basis := Basis.from_euler(Vector3(rng.randf_range(-1.2, 1.2), rng.randf() * TAU, rng.randf_range(-1.2, 1.2)))
		var point: Vector3 = center + offset * radius
		var length: float = size * rng.randf_range(0.7, 1.3)
		# Сверху листья светлее: крона читается объёмом даже без теней.
		var color: Color = vary(colors[rng.randi() % colors.size()]).lerp(Color.BLACK, 0.22 * (0.5 - offset.y * 0.5))
		quad(&"foliage", point - basis.x * length * 0.5, point + basis.z * length * 0.32,
			point + basis.x * length * 0.5, point - basis.z * length * 0.32, color, sway)


## Плоская клякса на поверхности: кровь, слизь, иней. Лежит в плоскости XZ.
func splat(material: StringName, center: Vector3, radius: float, color: Color, basis: Basis = Basis.IDENTITY,
		stretch: float = 1.0) -> void:
	var count: int = 14
	var points: Array[Vector3] = []
	for i in count:
		var angle: float = TAU * i / count
		var r: float = radius * rng.randf_range(0.55, 1.0) * (1.35 if rng.randf() < 0.2 else 1.0)
		points.append(center + basis * Vector3(cos(angle) * r * stretch, 0.0, -sin(angle) * r))
	var shade: Color = vary(color)
	for i in count:
		triangle(material, center, points[i], points[(i + 1) % count], shade)


func collide_box(material: StringName, center: Vector3, size: Vector3, basis: Basis = Basis.IDENTITY) -> void:
	var shape := BoxShape3D.new()
	shape.size = size
	_add_shape(material, shape, Transform3D(basis, center))


func collide_points(material: StringName, points: PackedVector3Array) -> void:
	var shape := ConvexPolygonShape3D.new()
	shape.points = points
	_add_shape(material, shape, Transform3D.IDENTITY)


## Коробка, которую и видно, и нельзя пройти.
func solid(material: StringName, center: Vector3, size: Vector3, color: Color, pattern: float = SPOTS,
		basis: Basis = Basis.IDENTITY, rough: float = 0.0, skip: Array = [], back: Color = Color.TRANSPARENT) -> void:
	box(material, center, size, color, pattern, basis, rough, skip, back)
	collide_box(material, center, size, basis)


## Все материалы одной сеткой: нужна MultiMesh (деревья, трава).
func build_combined() -> ArrayMesh:
	var mesh := ArrayMesh.new()
	for material: StringName in surfaces:
		build_mesh(material, mesh)
	return mesh


func build_mesh(material: StringName, mesh: ArrayMesh = ArrayMesh.new()) -> ArrayMesh:
	var s: Surface = surfaces[material]
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = s.vertices
	arrays[Mesh.ARRAY_NORMAL] = s.normals
	arrays[Mesh.ARRAY_COLOR] = s.colors
	arrays[Mesh.ARRAY_TEX_UV] = s.uvs
	arrays[Mesh.ARRAY_INDEX] = s.indices
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES)
	mesh.surface_set_material(mesh.get_surface_count() - 1, load(MATERIALS[material]))
	return mesh


## Каждый материал — своё тело: по материалу стрельба выбирает вид пулевой дырки.
func build(parent: Node3D) -> void:
	for material: StringName in surfaces:
		var s: Surface = surfaces[material]
		var holder: Node3D = parent
		if not s.shapes.is_empty():
			var body := StaticBody3D.new()
			body.name = String(material).capitalize()
			body.collision_mask = 0
			parent.add_child(body)
			holder = body
			for i in s.shapes.size():
				var shape := CollisionShape3D.new()
				shape.name = "Shape%d" % i
				shape.shape = s.shapes[i]
				shape.transform = s.shape_transforms[i]
				body.add_child(shape)
		if not s.vertices.is_empty():
			var instance := MeshInstance3D.new()
			instance.name = String(material).capitalize() + "Mesh"
			instance.mesh = build_mesh(material)
			holder.add_child(instance)


func _add_shape(material: StringName, shape: Shape3D, transform: Transform3D) -> void:
	var s: Surface = surface(material)
	s.shapes.append(shape)
	s.shape_transforms.append(frame * transform)
