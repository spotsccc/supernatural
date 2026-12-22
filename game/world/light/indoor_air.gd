class_name IndoorAir
## Темнота под крышей. Рассеянный свет в Godot один на весь мир и проходит сквозь стены,
## поэтому внутри дома и церкви его подменяет ReflectionProbe размером с помещение.
## Насколько там темно, каждый миг говорит DayNight через группу.

const HOUSE_GROUP: StringName = &"house_air"
const CHURCH_GROUP: StringName = &"church_air"
const COLOR := Color(0.6, 0.68, 0.8)
## Край зонда лежит в толще стены: комната темна целиком, а уличная сторона стены светлая.
const BLEND: float = 0.1


static func setup(probe: ReflectionProbe, group: StringName) -> void:
	probe.interior = true
	probe.box_projection = false
	probe.blend_distance = BLEND
	probe.ambient_mode = ReflectionProbe.AMBIENT_COLOR
	probe.ambient_color = COLOR
	probe.ambient_color_energy = 0.0
	# Отражения не нужны: зонд ничего не снимает и почти ничего не стоит.
	probe.cull_mask = 0
	probe.intensity = 1.0
	probe.max_distance = 1.0
	probe.add_to_group(group, true)


static func is_in_church(tree: SceneTree, point: Vector3) -> bool:
	for node: Node in tree.get_nodes_in_group(CHURCH_GROUP):
		var hall: ReflectionProbe = node as ReflectionProbe
		if AABB(-hall.size * 0.5, hall.size).has_point(hall.to_local(point)):
			return true
	return false
