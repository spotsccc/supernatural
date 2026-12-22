class_name WallKit
extends RefCounted
## Стены с проёмами: ядро, кладка, фахверк, окна. Общее для домов и церкви.
## Стена строится в своих осях: X вдоль, Y вверх, Z наружу.

const BEAM: float = 0.2
## Доски висят снаружи, где темноту дома уже не посчитать, поэтому их изнанка просто чёрная.
const INNER_BOARD := Color(0.07, 0.05, 0.04)

var kit: MeshKit


func _init(p_kit: MeshKit) -> void:
	kit = p_kit


## Проёмы, которые лежат на линии стены, с координатой t вдоль неё.
static func pick(openings: Array, a: Vector2, b: Vector2) -> Array:
	var result: Array = []
	var along: Vector2 = (b - a).normalized()
	for opening: Dictionary in openings:
		var offset: Vector2 = opening.p - a
		if absf(offset.cross(along)) < 0.05 and offset.dot(along) > 0.0 and offset.dot(along) < a.distance_to(b):
			var copy: Dictionary = opening.duplicate()
			copy.t = offset.dot(along)
			result.append(copy)
	result.sort_custom(func(x: Dictionary, y: Dictionary) -> bool: return x.t < y.t)
	return result


static func frame_of(a: Vector2, b: Vector2, y: float) -> Transform3D:
	var along: Vector2 = (b - a).normalized()
	var x := Vector3(along.x, 0.0, along.y)
	return Transform3D(Basis(x, Vector3.UP, x.cross(Vector3.UP)), Vector3(a.x, y, a.y))


## Ядро стены: сплошные куски вокруг проёмов. extend удлиняет концы, чтобы закрыть углы.
func core(length: float, height: float, thickness: float, openings: Array, outside: Color, inside: Color,
		extend: float = 0.0, material: StringName = &"stone") -> void:
	var from: float = -extend
	for opening: Dictionary in openings + [{"t": length + extend, "w": 0.0, "y": 0.0, "h": height}]:
		var left: float = opening.t - opening.w * 0.5
		var right: float = opening.t + opening.w * 0.5
		_piece(from, left, 0.0, height, thickness, outside, inside, material)
		if opening.w > 0.0:
			_piece(left, right, 0.0, opening.y, thickness, outside, inside, material)
			_piece(left, right, opening.y + opening.h, height, thickness, outside, inside, material)
		from = right


func _piece(x0: float, x1: float, y0: float, y1: float, thickness: float, outside: Color, inside: Color,
		material: StringName) -> void:
	if x1 - x0 < 0.01 or y1 - y0 < 0.01:
		return
	var tint: float = kit.tint
	kit.tint = 0.0
	kit.solid(material, Vector3((x0 + x1) * 0.5, (y0 + y1) * 0.5, 0.0), Vector3(x1 - x0, y1 - y0, thickness),
		outside, MeshKit.SPOTS, Basis.IDENTITY, 0.0, [], inside)
	kit.tint = tint


## Свободные от проёмов участки строки кладки.
static func free_spans(length: float, y0: float, y1: float, openings: Array, margin: float, extend: float) -> Array[Vector2]:
	var spans: Array[Vector2] = []
	var from: float = -extend
	for opening: Dictionary in openings:
		if opening.y - margin >= y1 or opening.y + opening.h + margin <= y0:
			continue
		var left: float = opening.t - opening.w * 0.5 - margin
		if left > from:
			spans.append(Vector2(from, left))
		from = maxf(from, opening.t + opening.w * 0.5 + margin)
	if from < length + extend:
		spans.append(Vector2(from, length + extend))
	return spans


## Каменная кладка поверх ядра. gaps — доля выпавших камней, под ними виден раствор.
func masonry(length: float, y0: float, y1: float, z: float, openings: Array, extend: float,
		color: Color = Palette.STONE, gaps: float = 0.04, scale: float = 1.0) -> void:
	var y: float = y0
	while y < y1 - 0.08:
		var row: float = minf(kit.rng.randf_range(0.26, 0.4) * scale, y1 - y)
		if y1 - y - row < 0.12:
			row = y1 - y
		for span: Vector2 in free_spans(length, y, y + row, openings, 0.13, extend):
			var x: float = span.x
			while x < span.y - 0.02:
				var width: float = kit.rng.randf_range(0.38, 0.85) * scale
				if span.y - x - width < 0.25:
					width = span.y - x
				if kit.rng.randf() > gaps:
					var shade: Color = color.lerp(Palette.STONE_DARK, kit.rng.randf() * 0.55)
					kit.stone(x, x + width, y, y + row, z, kit.rng.randf_range(0.03, 0.085), shade)
				x += width
		y += row


## Фахверк: стойки, обвязка и раскосы поверх штукатурки.
func timber(length: float, y0: float, y1: float, z: float, openings: Array, extend: float) -> void:
	var out: float = z + 0.035
	var low := y0 + BEAM * 0.5
	var high := y1 - BEAM * 0.5
	kit.beam(&"wood", Vector3(-extend, high, out), Vector3(length + extend, high, out), 0.11, BEAM, Palette.TIMBER)
	for span: Vector2 in free_spans(length, y0, y0 + BEAM, openings, 0.0, extend):
		kit.beam(&"wood", Vector3(span.x, low, out), Vector3(span.y, low, out), 0.11, BEAM, Palette.TIMBER)
	var posts: Array[float] = [-extend + BEAM * 0.5]
	for opening: Dictionary in openings:
		posts.append(opening.t - opening.w * 0.5 - BEAM * 0.5)
		posts.append(opening.t + opening.w * 0.5 + BEAM * 0.5)
	posts.append(length + extend - BEAM * 0.5)
	posts.sort()
	var all: Array[float] = []
	for i in posts.size():
		all.append(posts[i])
		if i + 1 == posts.size() or _is_opening(openings, (posts[i] + posts[i + 1]) * 0.5):
			continue
		var gap: float = posts[i + 1] - posts[i]
		var parts: int = maxi(1, roundi(gap / 1.7))
		for k in range(1, parts):
			all.append(posts[i] + gap * k / parts)
	for i in all.size():
		kit.beam(&"wood", Vector3(all[i], y0 + BEAM, out), Vector3(all[i], y1 - BEAM, out), BEAM, 0.12,
			Palette.TIMBER, 0.012)
		if i + 1 == all.size() or _is_opening(openings, (all[i] + all[i + 1]) * 0.5):
			continue
		var a: float = all[i] + BEAM * 0.5
		var b: float = all[i + 1] - BEAM * 0.5
		if b - a < 0.45:
			continue
		var middle: float = lerpf(y0, y1, 0.48)
		var kind: float = kit.rng.randf()
		if kind < 0.45:
			var flip: bool = kit.rng.randf() < 0.5
			kit.beam(&"wood", Vector3(a if flip else b, y0 + BEAM, out - 0.01), Vector3(b if flip else a, y1 - BEAM, out - 0.01),
				0.09, 0.17, Palette.TIMBER)
		else:
			kit.beam(&"wood", Vector3(a, middle, out - 0.01), Vector3(b, middle, out - 0.01), 0.09, 0.16, Palette.TIMBER)
			if kind > 0.75:
				kit.beam(&"wood", Vector3(a, y0 + BEAM, out - 0.015), Vector3(b, middle, out - 0.015), 0.08, 0.14, Palette.TIMBER)
	_patches(length, y0, y1, z, openings)


## Места, где штукатурка отвалилась: тёмные неровные пятна.
func _patches(length: float, y0: float, y1: float, z: float, openings: Array) -> void:
	var face := Basis(Vector3.RIGHT, PI * 0.5)
	for i in int(length * 0.7):
		var x: float = kit.rng.randf_range(0.3, length - 0.3)
		var y: float = kit.rng.randf_range(y0 + 0.3, y1 - 0.3)
		var near: bool = false
		for opening: Dictionary in openings:
			near = near or (absf(opening.t - x) < opening.w * 0.5 + 0.5 and y > opening.y - 0.5 and y < opening.y + opening.h + 0.5)
		if not near:
			kit.splat(&"stone", Vector3(x, y, z + 0.004 + i * 0.0004), kit.rng.randf_range(0.15, 0.45), Palette.PLASTER_OLD, face)


func _is_opening(openings: Array, x: float) -> bool:
	for opening: Dictionary in openings:
		if absf(opening.t - x) < opening.w * 0.5 + 0.02:
			return true
	return false


## Рама окна: обвязка, переплёт, осколки стекла и иногда ставни.
func window_frame(opening: Dictionary, thickness: float, broken: float = 0.6) -> void:
	var x0: float = opening.t - opening.w * 0.5
	var x1: float = opening.t + opening.w * 0.5
	var y0: float = opening.y
	var y1: float = opening.y + opening.h
	var depth: float = thickness + 0.14
	kit.box(&"wood", Vector3(opening.t, y0 - 0.02, 0.05), Vector3(opening.w + 0.36, 0.1, depth + 0.08), Palette.TIMBER_LIGHT, MeshKit.FIBRE)
	kit.box(&"wood", Vector3(opening.t, y1 + 0.05, 0.0), Vector3(opening.w + 0.3, 0.14, depth), Palette.TIMBER, MeshKit.FIBRE)
	for x: float in [x0 - 0.05, x1 + 0.05]:
		kit.box(&"wood", Vector3(x, (y0 + y1) * 0.5, 0.0), Vector3(0.12, y1 - y0, depth), Palette.TIMBER, MeshKit.FIBRE)
	# Переплёт. Он же не даёт пролезть: проём ниже роста игрока.
	kit.beam(&"wood", Vector3(opening.t, y0, 0), Vector3(opening.t, y1, 0), 0.06, 0.05, Palette.TIMBER_LIGHT)
	for part: float in [0.36, 0.7]:
		var y: float = lerpf(y0, y1, part)
		if kit.rng.randf() > 0.25:
			kit.beam(&"wood", Vector3(x0, y, 0), Vector3(x1, y, 0), 0.05, 0.05, Palette.TIMBER_LIGHT)
	for side: float in [x0 + 0.02, opening.t + 0.03]:
		for part: float in [0.0, 0.36, 0.7]:
			if kit.rng.randf() > broken:
				continue
			var w: float = opening.w * 0.5 - 0.05
			var bottom: float = lerpf(y0, y1, part) + 0.02
			# Осколок держится в углу рамы: то в левом нижнем, то в правом.
			var from: float = side + (w if kit.rng.randf() < 0.5 else 0.0)
			var way: float = -1.0 if from > side else 1.0
			var points: Array[Vector3] = [Vector3(from, bottom, 0.0), Vector3(from + way * w * kit.rng.randf_range(0.2, 0.9), bottom, 0.0),
				Vector3(from, bottom + kit.rng.randf_range(0.08, 0.4), 0.0)]
			kit.triangle(&"wet", points[0], points[1], points[2], Palette.GLASS)
			kit.triangle(&"wet", points[0], points[2], points[1], Palette.GLASS)
	if kit.rng.randf() < 0.55:
		for side: int in [-1, 1]:
			if kit.rng.randf() < 0.25:
				continue
			var hinge := Vector3(x0 - 0.1 if side < 0 else x1 + 0.1, y0, thickness * 0.5 + 0.12)
			var open: float = kit.rng.randf_range(0.05, 0.5)
			var tilt: float = kit.rng.randf_range(-0.12, 0.12) if kit.rng.randf() < 0.3 else 0.0
			_shutter(hinge, side, open, tilt, opening.w * 0.5, opening.h)


func _shutter(hinge: Vector3, side: int, open: float, tilt: float, width: float, height: float) -> void:
	var basis := Basis(Vector3.UP, -open * side) * Basis(Vector3.BACK, tilt)
	for i in 3:
		var x: float = side * (width / 3.0) * (i + 0.5)
		kit.box(&"wood", hinge + basis * Vector3(x, height * 0.5, 0), Vector3(width / 3.0 - 0.015, height - 0.02, 0.035),
			Palette.TIMBER_LIGHT, MeshKit.FIBRE, basis, 0.006)
	for y: float in [0.2, 0.8]:
		kit.box(&"wood", hinge + basis * Vector3(side * width * 0.5, height * y, 0.03), Vector3(width, 0.09, 0.03),
			Palette.TIMBER, MeshKit.FIBRE, basis)


## Окно забито досками снаружи. Щели между ними записывает в gaps: через них в дом бьют лучи.
## z — где кончается рама. Свой rng, чтобы доски не меняли узор кладки и мест под мебель.
func boards(opening: Dictionary, z: float, rng: RandomNumberGenerator, gaps: Array[Transform3D]) -> void:
	var saved: int = kit.rng.state
	var y: float = opening.y - 0.06
	var top: float = opening.y + opening.h + 0.08
	var center: float = z + 0.022
	# Не в каждом окне есть дыра: полностью глухие делают редкий луч заметнее.
	var broken: int = rng.randi_range(1, 4) if rng.randf() < 0.3 else -1
	var row: int = 0
	while y < top - 0.04:
		var height: float = minf(rng.randf_range(0.17, 0.25), top - y)
		var tilt := Basis(Vector3.BACK, rng.randf_range(-0.012, 0.012))
		var length: float = opening.w + rng.randf_range(0.24, 0.42)
		var shift: float = rng.randf_range(-0.05, 0.05)
		if row == broken:
			# От сломанной доски остался обломок с одной стороны.
			var part: float = rng.randf_range(0.25, 0.5)
			var side: float = -1.0 if rng.randf() < 0.5 else 1.0
			kit.box(&"wood", Vector3(opening.t + side * length * (1.0 - part) * 0.5, y + height * 0.5, center),
				Vector3(length * part, height, 0.035), Palette.TIMBER_LIGHT, MeshKit.FIBRE, tilt, 0.012, [], INNER_BOARD)
			var hole: float = opening.w * 0.5 + length * 0.5 - length * part
			_gap(gaps, opening.t - side * (opening.w - hole) * 0.5, y + height * 0.5, z, hole, height)
		else:
			kit.box(&"wood", Vector3(opening.t + shift, y + height * 0.5, center + rng.randf_range(0.0, 0.012)),
				Vector3(length, height + 0.012, 0.035), Palette.TIMBER_LIGHT.lerp(Palette.TIMBER, rng.randf() * 0.7), MeshKit.FIBRE, tilt, 0.004, [], INNER_BOARD)
		y += height
		if rng.randf() < 0.42 and y > opening.y + 0.05 and y < opening.y + opening.h - 0.1:
			var slit: float = rng.randf_range(0.02, 0.05)
			_gap(gaps, opening.t, y + slit * 0.5, z, opening.w, slit)
			y += slit
		row += 1
	# Стойки, к которым прибиты доски, и ещё одна доска наискось поверх.
	var lean: float = rng.randf_range(0.15, 0.3) * (-1.0 if rng.randf() < 0.5 else 1.0)
	kit.box(&"wood", Vector3(opening.t, opening.y + opening.h * rng.randf_range(0.4, 0.6), center + 0.05),
		Vector3(opening.w + 0.35, 0.16, 0.03), Palette.PLANK, MeshKit.FIBRE, Basis(Vector3.BACK, lean), 0.006)
	kit.collide_box(&"wood", Vector3(opening.t, opening.y + opening.h * 0.5, center), Vector3(opening.w + 0.2, opening.h + 0.1, 0.05))
	kit.rng.state = saved


## Щель в осях дома: X вдоль, Y вверх, Z наружу, размеры лежат в масштабе.
func _gap(gaps: Array[Transform3D], x: float, y: float, z: float, width: float, height: float) -> void:
	gaps.append(kit.frame * Transform3D(Basis.from_scale(Vector3(width, height, 1.0)), Vector3(x, y, z)))


## Коробка двери: косяки и перемычка.
func door_frame(opening: Dictionary, thickness: float, color: Color = Palette.TIMBER) -> void:
	var depth: float = thickness + 0.12
	for side: int in [-1, 1]:
		kit.box(&"wood", Vector3(opening.t + side * (opening.w * 0.5 + 0.04), opening.h * 0.5, 0), Vector3(0.12, opening.h, depth), color, MeshKit.FIBRE)
	kit.box(&"wood", Vector3(opening.t, opening.h + 0.07, 0), Vector3(opening.w + 0.4, 0.18, depth + 0.02), color, MeshKit.FIBRE, Basis.IDENTITY, 0.01)


## Плющ: пятна листьев, которые ползут снизу вверх.
func ivy(x: float, y0: float, y1: float, z: float, width: float) -> void:
	var y: float = y0
	while y < y1:
		var spread: float = width * (1.0 - 0.6 * (y - y0) / maxf(y1 - y0, 0.1))
		kit.leaves(Vector3(x + kit.rng.randf_range(-0.25, 0.25), y, z + 0.08), Vector3(spread, 0.4, 0.13), int(60 * spread) + 20, 0.17, Palette.IVY, 0.12)
		y += 0.4
		x += kit.rng.randf_range(-0.15, 0.15)
