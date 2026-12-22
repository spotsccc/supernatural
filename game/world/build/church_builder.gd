class_name ChurchBuilder
extends RefCounted
## Церковь: зал 20 × 12 м, алтарь в глубине, главные ворота, боковая дверь и пролом в стене.
## Начало координат — порог ворот на уровне земли, зал уходит в -Z, лицо к +Z.

const FLOOR: float = 0.2
const LENGTH: float = 20.0
const HALF: float = 6.0
const HEIGHT: float = 6.6
const WALL: float = 0.6
const GATE := {"w": 3.4, "h": 4.3}
const SIDE_Z: float = -12.0
const BREACH_Z: float = -14.5
const TOWER := Vector3(8.6, 0.0, -2.6)
const TOWER_SIZE: float = 4.8
## Территория церкви: внутри неё Тьма не ранит.
## От стен можно отойти на пять метров.
const GROUNDS := Rect2(-HALF - WALL - 5.0, -LENGTH - WALL - 5.0, HALF * 2.0 + WALL * 2.0 + 10.0, LENGTH + WALL * 2.0 + 10.0)

var kit := MeshKit.new(77)
var walls: WallKit
var root := Node3D.new()



func build() -> Node3D:
	root.name = "Church"
	walls = WallKit.new(kit)
	_floor()
	_walls()
	_roof()
	_tower()
	_inside()
	_markers()
	kit.build(root)
	return root


func _opening(t: float, w: float, y: float, h: float, kind: String) -> Dictionary:
	return {"t": t, "w": w, "y": y, "h": h, "kind": kind}


func _floor() -> void:
	kit.solid(&"stone", Vector3(0, FLOOR - 0.26, -LENGTH * 0.5), Vector3(HALF * 2.0 + WALL, 0.5, LENGTH + WALL), Palette.MORTAR)
	var saved: Transform3D = kit.frame
	kit.frame = Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3(-HALF, FLOOR - 0.03, 0))
	var z: float = 0.0
	while z < LENGTH - 0.01:
		for i in 12:
			var color: Color = Palette.STONE.lerp(Palette.STONE_DARK, 0.75 if (i + int(z)) % 2 == 0 else 0.2)
			kit.stone(i, i + 1.0, z, z + 1.0, 0.0, 0.03, color)
		z += 1.0
	# Дорожка от ворот к алтарю.
	kit.frame = saved
	kit.box(&"stone", Vector3(0, FLOOR + 0.012, -8.4), Vector3(1.7, 0.02, 14.0), Palette.CLOTH[0].darkened(0.15))
	for side: int in [-1, 1]:
		kit.box(&"stone", Vector3(side * 0.76, FLOOR + 0.018, -8.4), Vector3(0.09, 0.02, 14.0), Palette.CLOTH[2])
	_ramp(Vector3(0, 0, WALL * 0.5), 0.0, GATE.w + 0.8)
	_ramp(Vector3(HALF + WALL * 0.5, 0, SIDE_Z), PI * 0.5, 2.2)
	_ramp(Vector3(-HALF - WALL * 0.5, 0, BREACH_Z), -PI * 0.5, 3.0)


## Порог: на вид плита, на деле пологий скат.
func _ramp(origin: Vector3, yaw: float, width: float) -> void:
	kit.frame = Transform3D(Basis(Vector3.UP, yaw), origin)
	kit.box(&"stone", Vector3(0, FLOOR * 0.5 - 0.01, 0.35), Vector3(width, FLOOR, 0.75), Palette.STONE, MeshKit.SPOTS, Basis.IDENTITY, 0.015)
	var half: float = width * 0.5
	kit.collide_points(&"stone", PackedVector3Array([
		Vector3(-half, FLOOR - 0.01, -0.1), Vector3(half, FLOOR - 0.01, -0.1), Vector3(-half, FLOOR - 0.01, 0.5), Vector3(half, FLOOR - 0.01, 0.5),
		Vector3(-half - 0.8, -0.1, 1.2), Vector3(half + 0.8, -0.1, 1.2), Vector3(-half - 0.8, -0.1, -0.1), Vector3(half + 0.8, -0.1, -0.1),
	]))
	kit.frame = Transform3D.IDENTITY


func _walls() -> void:
	var corners: Array[Vector2] = [Vector2(-HALF, 0), Vector2(HALF, 0), Vector2(HALF, -LENGTH), Vector2(-HALF, -LENGTH)]
	var sets: Array = [
		[_opening(HALF, GATE.w, 0.0, GATE.h, "gate")],
		[_opening(4.8, 1.0, 2.4, 2.8, "tall"), _opening(8.6, 1.0, 2.4, 2.8, "tall"), _opening(-SIDE_Z, 1.5, 0.0, 2.5, "side"), _opening(16.0, 1.0, 2.4, 2.8, "tall")],
		[_opening(3.0, 1.0, 2.4, 2.8, "tall"), _opening(9.0, 1.0, 2.4, 2.8, "tall")],
		[_opening(LENGTH + BREACH_Z, 2.3, 0.0, 2.7, "breach"), _opening(10.0, 1.0, 2.4, 2.8, "tall"), _opening(13.6, 1.0, 2.4, 2.8, "tall"), _opening(17.2, 1.0, 2.4, 2.8, "tall")],
	]
	for i in 4:
		var a: Vector2 = corners[i]
		var b: Vector2 = corners[(i + 1) % 4]
		var length: float = a.distance_to(b)
		var out: float = WALL * 0.5
		kit.frame = WallKit.frame_of(a, b, FLOOR)
		walls.core(length, HEIGHT, WALL, sets[i], Palette.MORTAR, Palette.PLASTER_IN, out)
		walls.masonry(length, -0.5, HEIGHT, out, sets[i], out + 0.05, Palette.STONE, 0.03, 1.35)
		for opening: Dictionary in sets[i]:
			match opening.kind:
				"tall":
					_tall_window(opening)
				"gate":
					_gate(opening)
				"side":
					walls.door_frame(opening, WALL)
				"breach":
					_breach(opening)
		# Контрфорсы держат длинные стены и режут их на ровные части.
		if i % 2 == 1:
			for t: float in [0.4, 2.8, 6.7, 10.6 if i == 1 else 11.8, 14.0 if i == 1 else 15.4, 18.0 if i == 1 else 19.4]:
				if i == 1 and t < 5.0:
					continue
				kit.solid(&"stone", Vector3(t, 1.9, out + 0.35), Vector3(0.7, 4.6, 0.7), Palette.STONE_DARK, 0.0, Basis.IDENTITY, 0.03)
				kit.box(&"stone", Vector3(t, 4.35, out + 0.22), Vector3(0.76, 0.5, 0.6), Palette.STONE, 0.0, Basis(Vector3.RIGHT, 0.5), 0.03)
		# Деревянный пояс внутри.
		kit.beam(&"wood", Vector3(0, HEIGHT - 0.15, -out - 0.08), Vector3(length, HEIGHT - 0.15, -out - 0.08), 0.2, 0.3, Palette.TIMBER)
	kit.frame = Transform3D.IDENTITY


func _tall_window(opening: Dictionary) -> void:
	var x0: float = opening.t - opening.w * 0.5
	var y1: float = opening.y + opening.h
	for side: int in [-1, 1]:
		kit.box(&"stone", Vector3(opening.t + side * 0.58, opening.y + opening.h * 0.5, 0), Vector3(0.18, opening.h + 0.2, WALL + 0.18), Palette.STONE_DARK, 0.0, Basis.IDENTITY, 0.01)
		# Стрельчатый верх: два скошенных камня.
		kit.box(&"stone", Vector3(opening.t + side * 0.34, y1 - 0.12, 0), Vector3(0.75, 0.34, WALL + 0.16), Palette.STONE_DARK, 0.0, Basis(Vector3.BACK, -side * 0.75), 0.01)
	kit.box(&"stone", Vector3(opening.t, opening.y - 0.06, 0), Vector3(1.4, 0.16, WALL + 0.3), Palette.STONE, 0.0, Basis.IDENTITY, 0.01)
	kit.beam(&"metal", Vector3(opening.t, opening.y, 0), Vector3(opening.t, y1, 0), 0.04, 0.04, Palette.IRON)
	var panes: Array[Color] = [Color(0.50, 0.22, 0.14), Color(0.62, 0.48, 0.20), Color(0.20, 0.38, 0.38)]
	for row in 7:
		var y: float = opening.y + row * 0.4
		kit.beam(&"metal", Vector3(x0, y, 0), Vector3(x0 + 1.0, y, 0), 0.03, 0.03, Palette.IRON)
		for column in 2:
			if kit.rng.randf() < 0.4 or row == 6:
				continue
			var x: float = x0 + column * 0.5
			var color: Color = panes[kit.rng.randi() % 3]
			kit.box(&"wet", Vector3(x + 0.25, y + 0.2, 0), Vector3(0.46, 0.36, 0.02), color)


func _gate(opening: Dictionary) -> void:
	walls.door_frame(opening, WALL, Palette.TIMBER)
	kit.box(&"stone", Vector3(opening.t, opening.h + 0.45, 0.1), Vector3(opening.w + 1.4, 0.5, WALL + 0.4), Palette.STONE_DARK, 0.0, Basis.IDENTITY, 0.03)
	# Створки распахнуты и вросли в землю: закрыть ворота нельзя.
	for side: int in [-1, 1]:
		var basis := Basis(Vector3.UP, -side * 1.95) * Basis(Vector3.BACK, side * 0.03)
		var hinge := Vector3(opening.t + side * opening.w * 0.5, 0, WALL * 0.5 + 0.1)
		var center: Vector3 = hinge + basis * Vector3(-side * opening.w * 0.25, opening.h * 0.5 - 0.12, 0)
		for i in 6:
			var x: float = -side * (i + 0.5) * opening.w * 0.5 / 6.0
			kit.box(&"wood", hinge + basis * Vector3(x, opening.h * 0.5 - 0.12, 0), Vector3(opening.w / 12.0 - 0.01, opening.h - 0.1, 0.09), Palette.TIMBER_LIGHT, 1.0, basis, 0.006)
		for y: float in [0.5, 2.0, 3.5]:
			kit.box(&"metal", hinge + basis * Vector3(-side * opening.w * 0.25, y, 0.06), Vector3(opening.w * 0.5, 0.12, 0.03), Palette.IRON, 0.0, basis)
		kit.collide_box(&"wood", center, Vector3(opening.w * 0.5, opening.h, 0.12), basis)


func _breach(opening: Dictionary) -> void:
	for side: int in [-1, 1]:
		for i in 9:
			var y: float = i * 0.31
			var reach: float = kit.rng.randf_range(0.05, 0.32) * (1.0 if i > 1 else 0.5)
			kit.box(&"stone", Vector3(opening.t + side * (opening.w * 0.5 + 0.12 - reach * 0.5), y + 0.15, 0), Vector3(reach + 0.3, 0.3, WALL + 0.1), Palette.STONE_DARK, 0.0, Basis.IDENTITY, 0.05)
	for i in 7:
		var x: float = opening.t - 1.15 + i * 0.38
		var drop: float = kit.rng.randf_range(0.1, 0.45) * (0.4 if i in [2, 3, 4] else 1.0)
		kit.box(&"stone", Vector3(x, opening.h - drop * 0.5 + 0.1, 0), Vector3(0.36, drop + 0.25, WALL + 0.08), Palette.STONE_DARK, 0.0, Basis.IDENTITY, 0.05)
	for i in 34:
		var side: float = -1.0 if kit.rng.randf() < 0.5 else 1.0
		var spot := Vector3(opening.t + side * kit.rng.randf_range(1.0, 2.1), 0.0, kit.rng.randf_range(-1.6, 2.2))
		if absf(spot.z) < 0.5:
			continue
		var size: float = kit.rng.randf_range(0.14, 0.42)
		kit.box(&"stone", spot + Vector3(0, size * 0.3 - (0.2 if spot.z > 0.3 else 0.0), 0), Vector3(size * 1.4, size, size), Palette.STONE, 0.0, Basis.from_euler(Vector3(kit.rng.randf(), kit.rng.randf() * 6.0, 0.3)), 0.04)


func _roof() -> void:
	var y: float = FLOOR + HEIGHT
	var pitch: float = deg_to_rad(50.0)
	var roof := RoofKit.new(kit)
	kit.frame = Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(0, 0, -LENGTH * 0.5))
	var depth: float = HALF * 2.0 + WALL
	roof.gable(y - 0.02, LENGTH + WALL, depth, pitch, 0.6, 0.03)
	kit.frame = WallKit.frame_of(Vector2(-HALF - WALL * 0.5, 0), Vector2(HALF + WALL * 0.5, 0), y)
	roof.gable_wall(depth, pitch, WALL * 0.5, WALL, -0.1)
	kit.frame = WallKit.frame_of(Vector2(HALF + WALL * 0.5, -LENGTH), Vector2(-HALF - WALL * 0.5, -LENGTH), y)
	roof.gable_wall(depth, pitch, WALL * 0.5, WALL, -0.1)
	kit.frame = Transform3D.IDENTITY
	# Стропильные фермы видны из зала: потолка нет.
	var top: float = depth * 0.5 * tan(pitch)
	for i in 6:
		var z: float = -1.6 - i * 3.35
		kit.beam(&"wood", Vector3(-HALF, y + 0.05, z), Vector3(HALF, y + 0.05, z), 0.26, 0.3, Palette.TIMBER)
		kit.beam(&"wood", Vector3(0, y, z), Vector3(0, y + top - 0.4, z), 0.22, 0.22, Palette.TIMBER)
		for side: int in [-1, 1]:
			kit.beam(&"wood", Vector3(side * HALF, y + 0.05, z), Vector3(0, y + top - 0.45, z), 0.2, 0.24, Palette.TIMBER)
			kit.beam(&"wood", Vector3(0, y + 1.2, z), Vector3(side * 2.9, y + top * 0.48, z), 0.16, 0.18, Palette.TIMBER)
			kit.beam(&"wood", Vector3(side * HALF, y - 1.6, z), Vector3(side * (HALF - 1.4), y, z), 0.18, 0.2, Palette.TIMBER)


## Башня рядом с фасадом: её шпиль видно со всего города.
func _tower() -> void:
	var half: float = TOWER_SIZE * 0.5
	var corners: Array[Vector2] = [Vector2(-half, half), Vector2(half, half), Vector2(half, -half), Vector2(-half, -half)]
	var stone_height: float = 11.0
	var top: float = 15.0
	kit.collide_box(&"stone", TOWER + Vector3(0, top * 0.5, 0), Vector3(TOWER_SIZE + 0.5, top, TOWER_SIZE + 0.5))
	for i in 4:
		var a: Vector2 = corners[i] + Vector2(TOWER.x, TOWER.z)
		var b: Vector2 = corners[(i + 1) % 4] + Vector2(TOWER.x, TOWER.z)
		kit.frame = WallKit.frame_of(a, b, 0.0)
		kit.box(&"stone", Vector3(half, stone_height * 0.5, 0), Vector3(TOWER_SIZE + 0.4, stone_height, 0.4), Palette.MORTAR)
		var slits: Array = [_opening(half, 0.5, 4.0, 1.3, "slit"), _opening(half, 0.5, 8.0, 1.3, "slit")]
		walls.masonry(TOWER_SIZE, -0.4, stone_height, 0.2, slits, 0.25, Palette.STONE, 0.03, 1.3)
		for slit: Dictionary in slits:
			kit.box(&"stone", Vector3(half, slit.y + slit.h * 0.5, 0.21), Vector3(slit.w + 0.1, slit.h + 0.1, 0.02), Color(0.06, 0.05, 0.05))
		var bell: Array = [_opening(half, 1.5, 1.2, 1.9, "bell")]
		kit.frame = WallKit.frame_of(a, b, stone_height)
		kit.box(&"stone", Vector3(half, 2.0, 0.04), Vector3(TOWER_SIZE + 0.5, 4.0, 0.5), Palette.PLASTER)
		walls.timber(TOWER_SIZE, 0.0, 4.0, 0.29, bell, 0.25)
		kit.box(&"stone", Vector3(half, 2.15, 0.3), Vector3(1.5, 1.9, 0.02), Color(0.05, 0.05, 0.05))
		for slat in 5:
			kit.box(&"wood", Vector3(half, 1.4 + slat * 0.38, 0.34), Vector3(1.5, 0.05, 0.24), Palette.TIMBER_LIGHT, 1.0, Basis(Vector3.RIGHT, 0.6))
	kit.frame = Transform3D.IDENTITY
	# Шпиль: четыре ската рядами черепицы.
	var rows: int = 17
	var spire: float = 7.6
	for i in 4:
		kit.frame = Transform3D(Basis(Vector3.UP, i * PI * 0.5), TOWER + Vector3(0, top, 0))
		for r in rows:
			var y0: float = spire * r / rows
			var y1: float = spire * (r + 1) / rows
			var w0: float = _spire_width(y0 / spire)
			var w1: float = _spire_width(y1 / spire)
			var count: int = maxi(1, roundi(w0 * 2.0 / 0.42))
			for k in count:
				var x0: float = lerpf(-w0, w0, float(k) / count)
				var x1: float = lerpf(-w0, w0, float(k + 1) / count)
				var u0: float = lerpf(-w1, w1, float(k) / count)
				var u1: float = lerpf(-w1, w1, float(k + 1) / count)
				var lift: float = kit.rng.randf_range(0.03, 0.07)
				kit.quad(&"stone", Vector3(x0, y0 - 0.05, w0 + lift), Vector3(x1, y0 - 0.05, w0 + lift), Vector3(u1, y1, w1), Vector3(u0, y1, w1),
					kit.vary(Palette.ROOF.lerp(Palette.ROOF_DARK, kit.rng.randf() * 0.8)))
	kit.frame = Transform3D(Basis.IDENTITY, TOWER + Vector3(0, top, 0))
	kit.box(&"wood", Vector3(0, -0.05, 0), Vector3(TOWER_SIZE + 1.3, 0.14, TOWER_SIZE + 1.3), Palette.TIMBER, 1.0)
	kit.beam(&"metal", Vector3(0, spire - 0.2, 0), Vector3(0, spire + 1.5, 0), 0.09, 0.09, Palette.IRON)
	kit.beam(&"metal", Vector3(-0.4, spire + 0.95, 0), Vector3(0.4, spire + 0.95, 0), 0.08, 0.08, Palette.IRON)
	kit.frame = Transform3D.IDENTITY


static func _spire_width(part: float) -> float:
	# У карниза скат положе: силуэт с изломом, как у деревенских колоколен.
	return lerpf(3.1, 2.2, part / 0.18) if part < 0.18 else lerpf(2.2, 0.02, (part - 0.18) / 0.82)


func _inside() -> void:
	# Помост алтаря: пологий со всех сторон, чтобы на него всходили и враги.
	var center := Vector3(0, FLOOR, -17.0)
	kit.box(&"stone", center + Vector3(0, 0.075, 0), Vector3(6.0, 0.15, 4.6), Palette.STONE_DARK, 0.0, Basis.IDENTITY, 0.01)
	kit.box(&"stone", center + Vector3(0, 0.16, 0), Vector3(5.2, 0.1, 3.9), Palette.STONE, 0.0, Basis.IDENTITY, 0.01)
	var points := PackedVector3Array()
	for x: int in [-1, 1]:
		for z: int in [-1, 1]:
			points.append(center + Vector3(x * 2.6, 0.21, z * 1.95))
			points.append(center + Vector3(x * 3.2, -0.05, z * 2.5))
	kit.collide_points(&"stone", points)
	# Большой крест на дальней стене.
	kit.beam(&"wood", Vector3(0, 2.4, -19.55), Vector3(0, 5.8, -19.55), 0.3, 0.16, Palette.TIMBER)
	kit.beam(&"wood", Vector3(-1.1, 4.8, -19.53), Vector3(1.1, 4.8, -19.53), 0.16, 0.3, Palette.TIMBER)


func _markers() -> void:
	_marker("Gate", &"church_entrance", Vector3(0, FLOOR, 0))
	_marker("SideDoor", &"church_entrance", Vector3(HALF, FLOOR, SIDE_Z), PI * 0.5)
	_marker("Breach", &"church_entrance", Vector3(-HALF, FLOOR, BREACH_Z), -PI * 0.5)
	_marker("Altar", &"altar", Vector3(0, FLOOR + 0.21, -17.0))
	_marker("Whetstone", &"whetstone", Vector3(-5.1, FLOOR, -5.0), PI * 0.5)
	_marker("Bell", &"bell", Vector3(4.6, FLOOR, -2.0), -PI * 0.5)
	# Полки под флаконы: каменные ниши на консолях.
	var shelves: Array[Vector3] = [Vector3(5.45, 1.25, -6.7), Vector3(5.45, 1.25, -14.2), Vector3(-5.45, 1.25, -9.0)]
	for i in 3:
		var side: float = signf(shelves[i].x)
		kit.solid(&"stone", shelves[i] - Vector3(0, 0.06, 0), Vector3(0.5, 0.12, 0.7), Palette.STONE, 0.0, Basis.IDENTITY, 0.01)
		kit.box(&"stone", shelves[i] + Vector3(side * 0.08, -0.26, 0), Vector3(0.32, 0.3, 0.3), Palette.STONE_DARK, 0.0, Basis.IDENTITY, 0.02)
		_marker("HolyWater%d" % (i + 1), &"holy_water", shelves[i], -side * PI * 0.5)
	var grounds := Area3D.new()
	grounds.name = "Grounds"
	grounds.collision_layer = 0
	grounds.collision_mask = 1
	grounds.add_to_group(&"church_grounds", true)
	root.add_child(grounds)
	var shape := CollisionShape3D.new()
	shape.name = "Shape"
	var box := BoxShape3D.new()
	box.size = Vector3(GROUNDS.size.x, 24.0, GROUNDS.size.y)
	shape.shape = box
	shape.position = Vector3(GROUNDS.get_center().x, 9.0, GROUNDS.get_center().y)
	grounds.add_child(shape)
	# Помещение зала: внутри него темно по-своему и чисто от Тьмы, см. DarkVeil.
	var air := ReflectionProbe.new()
	air.name = "Air"
	air.size = Vector3(HALF * 2.0 + 0.8, 16.0, LENGTH + 0.8)
	air.position = Vector3(0, 7.5, -LENGTH * 0.5)
	IndoorAir.setup(air, IndoorAir.CHURCH_GROUP)
	root.add_child(air)
	_furnish()
	_torches()


func _marker(id: String, group: StringName, position: Vector3, yaw: float = 0.0) -> void:
	var marker := Marker3D.new()
	marker.name = id
	marker.position = position
	marker.rotation.y = yaw
	marker.add_to_group(group, true)
	root.add_child(marker)


func _furnish() -> void:
	var holder := Node3D.new()
	holder.name = "Furniture"
	root.add_child(holder)
	for row in 5:
		for side: int in [-1, 1]:
			# Часть скамей сдвинута: сюда уже кто-то врывался.
			var skew: float = [0.0, 0.12, -0.05, 0.3, 0.02][row] * side
			if row == 3 and side == -1:
				continue
			_place(holder, "pew", Vector3(side * 3.0, FLOOR, -4.4 - row * 1.75), PI + skew)
	var spots: Array[Vector3] = [Vector3(-2.3, FLOOR + 0.21, -18.4), Vector3(2.3, FLOOR + 0.21, -18.4), Vector3(-5.2, FLOOR, -1.0), Vector3(5.3, FLOOR, -9.6)]
	for i in spots.size():
		_place(holder, "candles", spots[i], i * 0.7)
		var light := FlameLight.new()
		light.name = "CandleLight%d" % i
		light.position = spots[i] + Vector3(0, 1.75, 0)
		light.light_color = Color(1.0, 0.66, 0.34)
		light.light_energy = 1.3
		light.flicker = 0.08
		light.omni_range = 9.0
		light.shadow_enabled = i < 2
		light.add_to_group(&"candle_light", true)
		holder.add_child(light)
		for k: int in [-1, 0, 1]:
			var flame := MeshInstance3D.new()
			flame.name = "Flame%d_%d" % [i, k + 1]
			flame.mesh = load("res://game/world/church/flame.tres")
			flame.position = spots[i] + Basis(Vector3.UP, i * 0.7) * Vector3(k * 0.28, 1.5 - 0.05 * absi(k), 0)
			holder.add_child(flame)


## Факелы у всех входов и посередине зала: по ним видно, кто переступил порог.
func _torches() -> void:
	var holder := Node3D.new()
	holder.name = "Torches"
	root.add_child(holder)
	var spots: Array[Transform3D] = []
	for point: Vector3 in [Vector3(-2.55, 2.5, 0), Vector3(2.55, 2.5, 0)]:
		spots.append(Transform3D(Basis(Vector3.UP, PI), point))
	spots.append(Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(HALF, 2.4, SIDE_Z + 1.5)))
	spots.append(Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(-HALF, 2.4, BREACH_Z + 2.0)))
	for i in spots.size():
		_place(holder, "torch", spots[i].origin, spots[i].basis.get_euler().y)
		var light := FlameLight.new()
		light.name = "TorchLight%d" % i
		light.position = spots[i] * Vector3(0, 0.52, 0.42)
		light.light_color = Color(1.0, 0.56, 0.24)
		light.light_energy = 2.4
		light.omni_range = 9.5
		light.omni_attenuation = 1.2
		light.shadow_enabled = true
		light.flicker = 0.16
		holder.add_child(light)
		var flame := MeshInstance3D.new()
		flame.name = "Flame"
		flame.mesh = load("res://game/world/church/torch_flame.tres")
		flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		light.add_child(flame)


func _place(holder: Node3D, prop: String, position: Vector3, yaw: float) -> void:
	var node: Node3D = (load("res://game/world/props/%s.scn" % prop) as PackedScene).instantiate()
	node.position = position
	node.rotation.y = yaw
	node.name = "%s%d" % [prop.to_pascal_case(), holder.get_child_count()]
	holder.add_child(node)
