class_name RoofKit
extends RefCounted
## Двускатная крыша из отдельных черепиц. Конёк идёт вдоль X, центр — над началом координат.

var kit: MeshKit


func _init(p_kit: MeshKit) -> void:
	kit = p_kit


## y — низ крыши у стены, width вдоль конька, depth поперёк. Возвращает высоту конька.
## broken — проломы, если смотреть на крышу сверху.
func gable(y: float, width: float, depth: float, pitch: float, overhang: float, holes: float = 0.02,
		broken: Array[Rect2] = []) -> float:
	var rise: float = tan(pitch)
	var top: float = y + depth * 0.5 * rise
	var slope: float = (depth * 0.5 + overhang) / cos(pitch)
	var half: float = width * 0.5 + overhang * 0.8
	for side: int in [-1, 1]:
		# Скат: X вдоль конька, Y вверх по скату, Z наружу.
		var x_axis := Vector3(side, 0, 0)
		var up := Vector3(0, sin(pitch), -side * cos(pitch))
		var saved: Transform3D = kit.frame
		var origin := Vector3(0, y - overhang * rise, side * (depth * 0.5 + overhang))
		kit.frame = saved * Transform3D(Basis(x_axis, up, x_axis.cross(up)), origin)
		var gaps: Array[Rect2] = []
		for hole: Rect2 in broken:
			# На скате X идёт в сторону side, а Y — от карниза к коньку.
			var from: float = (depth * 0.5 + overhang - (hole.end.y if side > 0 else -hole.position.y)) / cos(pitch)
			gaps.append(Rect2(hole.position.x if side > 0 else -hole.end.x, from, hole.size.x, hole.size.y / cos(pitch)))
		for part: Rect2 in HouseBuilder.cut(Rect2(-half, 0.0, half * 2.0, slope), gaps):
			kit.solid(&"stone", Vector3(part.get_center().x, part.get_center().y, -0.06), Vector3(part.size.x, part.size.y, 0.12), Palette.ROOF_DARK.darkened(0.45))
		_tiles(-half, half, slope, holes, gaps)
		for x: float in [-half + 0.05, half - 0.05]:
			kit.beam(&"wood", Vector3(x, 0, -0.12), Vector3(x, slope, -0.12), 0.1, 0.2, Palette.TIMBER)
		var rafters: int = int(width / 0.9)
		for i in rafters:
			var x: float = lerpf(-half + 0.5, half - 0.5, float(i) / (rafters - 1))
			kit.beam(&"wood", Vector3(x, 0.02, -0.19), Vector3(x, overhang * 1.9, -0.19), 0.1, 0.14, Palette.TIMBER_LIGHT)
		kit.frame = saved
	var ridge: float = -half
	while ridge < half:
		var length: float = minf(kit.rng.randf_range(0.4, 0.55), half - ridge)
		kit.box(&"stone", Vector3(ridge + length * 0.5, top + 0.04, 0), Vector3(length - 0.015, 0.16, 0.34), Palette.ROOF, MeshKit.SPOTS, Basis.IDENTITY, 0.02)
		ridge += length
	return top


func _tiles(x0: float, x1: float, slope: float, holes: float, gaps: Array[Rect2]) -> void:
	var row: float = 0.42
	var rows: int = ceili(slope / row)
	for r in rows:
		var y: float = r * row
		var height: float = minf(row + 0.1, slope - y)
		var x: float = x0 - (0.2 if r % 2 == 1 else 0.0)
		while x < x1 - 0.02:
			var width: float = kit.rng.randf_range(0.34, 0.5)
			var a: float = maxf(x, x0)
			var b: float = minf(x + width, x1)
			x += width
			if b - a < 0.05 or kit.rng.randf() < holes:
				continue
			var middle := Vector2((a + b) * 0.5, y + height * 0.5)
			if gaps.any(func(gap: Rect2) -> bool: return gap.grow(0.06).has_point(middle)):
				continue
			var color: Color = Palette.ROOF.lerp(Palette.ROOF_DARK, kit.rng.randf() * 0.8)
			var lift: float = kit.rng.randf_range(0.05, 0.085)
			var sag: float = kit.rng.randf_range(-0.02, 0.02)
			# Нижний край приподнят и лежит на предыдущем ряду.
			var p0 := Vector3(a + 0.008, y + sag, lift)
			var p1 := Vector3(b - 0.008, y + sag, lift)
			var p2 := Vector3(b - 0.008, y + height, 0.012)
			var p3 := Vector3(a + 0.008, y + height, 0.012)
			var down := Vector3(0, 0, -lift)
			color = kit.vary(color)
			kit.quad(&"stone", p0, p1, p2, p3, color)
			kit.quad(&"stone", p0 + down, p1 + down, p1, p0, color.darkened(0.25))
			kit.triangle(&"stone", p1, p1 + down, p2, color.darkened(0.2))
			kit.triangle(&"stone", p0 + down, p0, p3, color.darkened(0.2))


## Треугольник фронтона в осях стены (X вдоль, Z наружу), с фахверком.
func gable_wall(length: float, pitch: float, z: float, thickness: float, y: float) -> void:
	var top: float = length * 0.5 * tan(pitch)
	var a := Vector3(0, y, z)
	var b := Vector3(length, y, z)
	var c := Vector3(length * 0.5, y + top, z)
	var back := Vector3(0, 0, -thickness)
	kit.triangle(&"stone", a, b, c, Palette.PLASTER)
	kit.triangle(&"stone", b + back, a + back, c + back, Palette.PLASTER_IN)
	kit.collide_points(&"stone", PackedVector3Array([a, b, c, a + back, b + back, c + back]))
	var out := Vector3(0, 0, 0.035)
	kit.beam(&"wood", a + out + Vector3(0, 0.1, 0), b + out + Vector3(0, 0.1, 0), 0.11, 0.2, Palette.TIMBER)
	kit.beam(&"wood", a + out, c + out, 0.1, 0.22, Palette.TIMBER)
	kit.beam(&"wood", b + out, c + out, 0.1, 0.22, Palette.TIMBER)
	kit.beam(&"wood", (a + b) * 0.5 + out, c + out, 0.2, 0.12, Palette.TIMBER)
	var half: float = y + top * 0.45
	kit.beam(&"wood", Vector3(length * 0.225, half, z + 0.03), Vector3(length * 0.775, half, z + 0.03), 0.1, 0.18, Palette.TIMBER)
	for side: int in [-1, 1]:
		var x: float = length * 0.5 + side * length * 0.22
		kit.beam(&"wood", Vector3(x, y, z + 0.03), Vector3(x, half, z + 0.03), 0.18, 0.1, Palette.TIMBER)
		kit.beam(&"wood", Vector3(length * 0.5 + side * length * 0.4, y + 0.2, z + 0.025), Vector3(x, half - 0.1, z + 0.025), 0.09, 0.15, Palette.TIMBER)
	# Чердачное окошко: просто тёмный проём в раме.
	var hole := Vector3(length * 0.5 + 0.62, y + 0.35, z)
	kit.box(&"wood", hole + Vector3(0, 0.35, 0.02), Vector3(0.62, 0.72, 0.1), Palette.TIMBER_LIGHT, MeshKit.FIBRE)
	kit.box(&"wood", hole + Vector3(0, 0.35, 0.05), Vector3(0.44, 0.54, 0.09), Color(0.06, 0.05, 0.05), MeshKit.FIBRE)
