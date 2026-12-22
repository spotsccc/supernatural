extends Node
## Пересобирает город после правки планировок, предметов или мест домов:
## godot --headless --path . res://game/world/build/bake.tscn -- [props] [houses] [church] [terrain]
## Без аргументов собирает всё. Дома и церковь переставляют в town.tscn, потом собирают terrain.

const PROPS_DIR: String = "res://game/world/props/"
const HOUSES_DIR: String = "res://game/world/houses/"


func _ready() -> void:
	var parts: PackedStringArray = OS.get_cmdline_user_args()
	var all: bool = parts.is_empty()
	if all or "props" in parts:
		for id: String in PropBuilder.names():
			_save(PropBuilder.new().build(id), PROPS_DIR + id + ".scn")
	if all or "houses" in parts:
		var plans: Dictionary[String, Dictionary] = HousePlans.all()
		for id: String in plans:
			var builder := HouseBuilder.new()
			var house: House = builder.build(id, plans[id])
			await _drop_unreachable(builder)
			print("%s: мест под мебель %d, под спящих %d" % [id, builder.interior.slot_kinds.size(), builder.interior.sleep_points.size()])
			_save(house, HOUSES_DIR + id + ".scn")
	if all or "church" in parts:
		_save(ChurchBuilder.new().build(), "res://game/world/church/church.scn")
	if all or "terrain" in parts:
		await TerrainBuilder.new().rebuild(self)
	get_tree().quit()


func _save(root: Node, path: String) -> void:
	_own(root, root)
	var scene := PackedScene.new()
	scene.pack(root)
	var err: Error = ResourceSaver.save(scene, path, ResourceSaver.FLAG_COMPRESS)
	if err != OK:
		printerr("Не сохранилось: ", path)
	root.free()


## Вложенные готовые сцены (мебель церкви) сохраняются ссылкой, а не копией.
func _own(node: Node, root: Node) -> void:
	for child: Node in node.get_children():
		child.owner = root
		if child.scene_file_path.is_empty():
			_own(child, root)


## Спящий, вещь или шкаф не должны попасть в карман, отрезанный мебелью от входа.
func _drop_unreachable(builder: HouseBuilder) -> void:
	var real: HouseInterior = builder.interior
	for step in 2:
		var copy: House = builder.root.duplicate()
		add_child(copy)
		var interior: HouseInterior = copy.get_node(^"Interior")
		NavBaker.prepare_house(interior)
		await get_tree().physics_frame
		var mesh: NavigationMesh = NavBaker.bake(copy, interior.thresholds[interior.front_threshold] * Vector3(0, 0, -0.5), 0.45)
		if step == 1:
			await SleepPlanner.plan(real, interior)
		copy.free()
		var is_reachable := func(point: Vector3) -> bool: return NavBaker.has_point(mesh, point)
		if step == 0:
			# Сначала убираем мебель, к которой не подойти: это само открывает часть карманов.
			for i in range(real.slot_kinds.size() - 1, -1, -1):
				var half: Vector2 = SlotPlanner.SIZES[real.slot_kinds[i]] * 0.5 + Vector2(0.8, 0.8)
				var sides: Array = [Vector3(0, 0, half.y)]
				var needed: int = 1
				# К столу посреди комнаты подходят с любой стороны, лишь бы не с одной-единственной.
				if real.slot_kinds[i] == "center":
					sides.append_array([Vector3(0, 0, -half.y), Vector3(half.x, 0, 0), Vector3(-half.x, 0, 0)])
					needed = 2
				var open: int = sides.filter(func(side: Vector3) -> bool: return is_reachable.call(real.slot_transforms[i] * side)).size()
				if open < needed:
					real.slot_transforms.remove_at(i)
					real.slot_kinds.remove_at(i)
					real.slot_rooms.remove_at(i)
		else:
			for i in range(real.sleep_points.size() - 1, -1, -1):
				if real.sleep_yaws[i].is_empty() or not is_reachable.call(real.sleep_points[i]):
					real.sleep_points.remove_at(i)
					real.sleep_yaws.remove_at(i)
			real.floor_points = PackedVector3Array(Array(real.floor_points).filter(is_reachable))
