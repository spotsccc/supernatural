class_name SlotPlanner
extends RefCounted
## Ищет в комнатах места под мебель, спящих и вещи так, чтобы проходы оставались свободными.
## Под любую мебель занято одно и то же место, поэтому навигационная сетка не зависит от зерна.

## Ширина вдоль стены и глубина.
const SIZES: Dictionary[String, Vector2] = {
	"bed": Vector2(2.1, 1.1), "tall": Vector2(1.4, 0.55), "low": Vector2(1.4, 0.65), "small": Vector2(0.75, 0.7),
	"center": Vector2(1.9, 1.5),
}
const GAP: float = 0.06
## Свободное место вокруг спящего.
const BODY: float = 0.75

var rng := RandomNumberGenerator.new()
var interior: HouseInterior


func plan(p_interior: HouseInterior, room: Dictionary, floor_y: float, openings: Array, keep_clear: Array[Rect2],
		outer: Rect2) -> void:
	interior = p_interior
	rng.seed = interior.room_rects.size() * 7 + 3
	var index: int = interior.room_rects.size()
	var rect: Rect2 = room.rect.grow(-0.16)
	interior.room_rects.append(rect)
	interior.room_floors.append(floor_y)
	interior.room_roles.append(",".join(PackedStringArray(room.roles)))
	var busy: Array[Rect2] = keep_clear.duplicate()
	var windows: Array[Rect2] = []
	for opening: Dictionary in openings:
		if opening.kind == "window":
			windows.append(Rect2(opening.p - Vector2.ONE * 0.8, Vector2.ONE * 1.6))
		else:
			busy.append(Rect2(opening.p - Vector2.ONE * 1.25, Vector2.ONE * 2.5))
	var is_hall: bool = "hall" in room.roles
	var area: float = rect.get_area()
	if not is_hall and minf(rect.size.x, rect.size.y) > 4.3 and area > 30.0:
		var size: Vector2 = SIZES.center
		var center: Vector2 = rect.get_center() + Vector2(0, 0.5)
		if rect.size.y > rect.size.x:
			size = Vector2(size.y, size.x)
		var place := Rect2(center - size * 0.5, size)
		if not _hits(place, busy):
			_add(Transform3D(Basis(Vector3.UP, PI * 0.5 if rect.size.y > rect.size.x else 0.0), Vector3(center.x, floor_y, center.y)), "center", index)
			busy.append(place)
	var wanted: PackedStringArray = ["bed", "tall", "low", "small", "low", "tall", "small"]
	if is_hall:
		wanted = ["small", "low"]
	elif area < 24.0:
		wanted = ["bed", "tall", "low", "small"]
	elif area > 45.0:
		wanted.append_array(["tall", "low", "small"])
	for kind: String in wanted:
		var options: Array[Transform3D] = []
		for transform: Transform3D in _along_walls(rect, floor_y, SIZES[kind]):
			var place: Rect2 = _footprint(transform, SIZES[kind])
			if not _hits(place, busy) and not (kind == "tall" and _hits(place, windows)):
				options.append(transform)
		if options.is_empty():
			continue
		var chosen: Transform3D = options[rng.randi() % options.size()]
		_add(chosen, kind, index)
		busy.append(_footprint(chosen, SIZES[kind]).grow(GAP))
	_wall_points(room.rect, floor_y, openings, keep_clear, outer)
	_free_points(rect, floor_y, busy, area)


func _add(transform: Transform3D, kind: String, room: int) -> void:
	interior.slot_transforms.append(transform)
	interior.slot_kinds.append(kind)
	interior.slot_rooms.append(room)


## Места вплотную к каждой стене, лицом в комнату.
func _along_walls(rect: Rect2, y: float, size: Vector2, gap: float = 0.03) -> Array[Transform3D]:
	var result: Array[Transform3D] = []
	for side in 4:
		var length: float = rect.size.x if side % 2 == 0 else rect.size.y
		var steps: int = int((length - size.x) / 0.25)
		for i in steps + 1:
			var t: float = size.x * 0.5 + (length - size.x) * (float(i) / maxi(steps, 1))
			var depth: float = size.y * 0.5 + gap
			var point: Vector2
			var yaw: float
			match side:
				0:
					point = Vector2(rect.position.x + t, rect.position.y + depth)
					yaw = 0.0
				1:
					point = Vector2(rect.position.x + depth, rect.position.y + t)
					yaw = PI * 0.5
				2:
					point = Vector2(rect.position.x + t, rect.end.y - depth)
					yaw = PI
				3:
					point = Vector2(rect.end.x - depth, rect.position.y + t)
					yaw = -PI * 0.5
			result.append(Transform3D(Basis(Vector3.UP, yaw), Vector3(point.x, y, point.y)))
	return result


static func _footprint(transform: Transform3D, size: Vector2) -> Rect2:
	var turned: bool = absf(transform.basis.x.z) > 0.5
	var flat: Vector2 = Vector2(size.y, size.x) if turned else size
	return Rect2(Vector2(transform.origin.x, transform.origin.z) - flat * 0.5, flat)


static func _hits(place: Rect2, others: Array[Rect2]) -> bool:
	for other: Rect2 in others:
		if place.intersects(other):
			return true
	return false


## outer — внешние стены этажа: они толще перегородок, а картина должна прилегать к поверхности.
func _wall_points(room: Rect2, y: float, openings: Array, keep_clear: Array[Rect2], outer: Rect2) -> void:
	var thick: float = 0.215 if y < 0.0 else HousePlans.WALL * 0.5
	var thin: float = HousePlans.PARTITION * 0.5
	var rect: Rect2 = room
	for side: Side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		var inset: float = thick if is_equal_approx(_side(room, side), _side(outer, side)) else thin
		rect = rect.grow_side(side, -inset)
	var busy: Array[Rect2] = keep_clear.duplicate()
	for opening: Dictionary in openings:
		busy.append(Rect2(opening.p - Vector2.ONE * 0.95, Vector2.ONE * 1.9))
	var options: Array[Transform3D] = _along_walls(rect, y + 1.55, Vector2(1.0, 0.0), 0.004)
	for i in options.size():
		var swap: int = rng.randi_range(i, options.size() - 1)
		var held: Transform3D = options[i]
		options[i] = options[swap]
		options[swap] = held
	var added: int = 0
	for transform: Transform3D in options:
		var place: Rect2 = _footprint(transform, Vector2(1.0, 0.05))
		if added < 5 and not _hits(place, busy):
			interior.wall_points.append(transform)
			busy.append(place.grow(0.15))
			added += 1


## Свободный пол: сначала места для спящих подальше друг от друга, потом места для вещей.
func _free_points(rect: Rect2, y: float, busy: Array[Rect2], area: float) -> void:
	var free: Array[Vector2] = []
	var inner: Rect2 = rect.grow(-BODY)
	var x: float = inner.position.x
	while x <= inner.end.x:
		var z: float = inner.position.y
		while z <= inner.end.y:
			if not _hits(Rect2(Vector2(x, z) - Vector2.ONE * BODY * 0.8, Vector2.ONE * BODY * 1.6), busy):
				free.append(Vector2(x, z))
			z += 0.3
		x += 0.3
	var taken: Array[Vector2] = []
	var bodies: int = clampi(int(area / 9.0), 1, 4)
	# Последние — запасные места для спящих: часть точек отсеет SleepPlanner.
	for i in bodies + 3 + 3:
		var best: Vector2 = Vector2.INF
		var best_distance: float = 1.15
		for point: Vector2 in free:
			var distance: float = 100.0 if taken.is_empty() else INF
			for other: Vector2 in taken:
				distance = minf(distance, other.distance_to(point))
			distance += rng.randf() * 0.4
			if distance > best_distance:
				best_distance = distance
				best = point
		if best == Vector2.INF:
			return
		taken.append(best)
		var place := Vector3(best.x, y, best.y)
		if i < bodies or i >= bodies + 3:
			interior.sleep_points.append(place)
		else:
			interior.floor_points.append(place)


static func _side(rect: Rect2, side: Side) -> float:
	match side:
		SIDE_LEFT:
			return rect.position.x
		SIDE_TOP:
			return rect.position.y
		SIDE_RIGHT:
			return rect.end.x
	return rect.end.y
