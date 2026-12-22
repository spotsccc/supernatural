class_name PropBuilder
extends RefCounted
## Мебель и мелочи для домов и дворов. Начало координат на полу, лицо к +Z, спина у стены.
## Точки Loot — места, куда можно положить вещь.

const W: float = MeshKit.FIBRE

var kit: MeshKit
var root: Node3D


static func names() -> Array[String]:
	return [
		"bed", "bed_red", "bench", "stove", "crates", "wardrobe", "bookshelf", "cupboard", "rack", "dresser", "desk", "side_table",
		"chest", "barrel", "crate", "stool", "basket", "clock", "table", "workbench", "table_round", "rug_red", "rug_blue",
		"picture", "mirror", "mirror_covered", "frost", "salt_line", "hook", "blood_trail", "blood", "blood_wall", "slime", "note",
		"splinters", "limb", "books", "hay", "sack",
		"well", "cart", "woodpile", "stump", "fence", "fence_broken", "stone_wall", "grave", "cross", "lantern_post", "candles", "torch", "pew",
		"trough", "barrel_flowers", "rubble",
	]


func build(id: String) -> Node3D:
	kit = MeshKit.new(hash(id))
	root = Chest.new() if id == "chest" else Node3D.new()
	root.name = id.to_pascal_case()
	call("_" + id)
	kit.build(root)
	return root


func _loot(x: float, y: float, z: float) -> void:
	var marker := Marker3D.new()
	marker.name = "Loot%d" % root.get_child_count()
	marker.position = Vector3(x, y, z)
	root.add_child(marker)
	marker.add_to_group(&"loot_spot", true)


func _legs(w: float, d: float, h: float, thick: float = 0.08, color: Color = Palette.FURNITURE) -> void:
	for x: int in [-1, 1]:
		for z: int in [-1, 1]:
			kit.box(&"wood", Vector3(x * (w * 0.5 - thick), h * 0.5, z * (d * 0.5 - thick)), Vector3(thick, h, thick), color, W, Basis.IDENTITY, 0.004)


func _boards(center: Vector3, size: Vector3, count: int, color: Color, along_x: bool = true) -> void:
	for i in count:
		var part: float = (i + 0.5) / count - 0.5
		var offset := Vector3(0, 0, part * size.z) if along_x else Vector3(part * size.x, 0, 0)
		var piece := Vector3(size.x, size.y, size.z / count - 0.008) if along_x else Vector3(size.x / count - 0.008, size.y, size.z)
		kit.box(&"wood", center + offset, piece, color, W, Basis.IDENTITY, 0.004)


## --- Кровати и крупное у стены: 2.1 × 1.1 ---

func _bed(cloth: Color = Palette.CLOTH[1]) -> void:
	for x: int in [-1, 1]:
		var h: float = 1.05 if x < 0 else 0.7
		_boards(Vector3(x * 1.0, h * 0.5 + 0.1, 0), Vector3(0.07, h - 0.1, 0.95), 4, Palette.FURNITURE)
		for z: int in [-1, 1]:
			kit.box(&"wood", Vector3(x * 1.0, h * 0.5 + 0.06, z * 0.5), Vector3(0.1, h + 0.12, 0.1), Palette.TIMBER, W)
	kit.box(&"wood", Vector3(0, 0.3, 0), Vector3(1.95, 0.16, 0.98), Palette.FURNITURE, W)
	kit.box(&"stone", Vector3(0, 0.46, 0), Vector3(1.9, 0.18, 0.92), Palette.LINEN, 0.0, Basis.IDENTITY, 0.02)
	kit.box(&"stone", Vector3(0.28, 0.5, 0.02), Vector3(1.3, 0.18, 1.0), cloth, 0.0, Basis.IDENTITY, 0.035)
	kit.box(&"stone", Vector3(-0.42, 0.59, 0.02), Vector3(0.22, 0.06, 1.0), Palette.LINEN, 0.0, Basis.IDENTITY, 0.02)
	kit.box(&"stone", Vector3(-0.74, 0.6, 0.0), Vector3(0.36, 0.13, 0.66), Palette.LINEN.lightened(0.15), 0.0, Basis(Vector3.UP, 0.12), 0.03)
	kit.collide_box(&"wood", Vector3(0, 0.3, 0), Vector3(2.08, 0.6, 1.02))
	_loot(0.45, 0.62, 0.2)


func _bed_red() -> void:
	_bed(Palette.CLOTH[0])


func _bench() -> void:
	_boards(Vector3(0, 0.45, 0.08), Vector3(1.9, 0.06, 0.55), 3, Palette.FURNITURE)
	_boards(Vector3(0, 0.8, -0.26), Vector3(1.9, 0.5, 0.05), 5, Palette.TIMBER_LIGHT, false)
	_legs(1.8, 0.55, 0.44)
	kit.box(&"stone", Vector3(-0.45, 0.52, 0.08), Vector3(0.7, 0.1, 0.5), Palette.CLOTH[2], 0.0, Basis(Vector3.UP, 0.08), 0.03)
	kit.box(&"stone", Vector3(0.62, 0.62, -0.1), Vector3(0.4, 0.32, 0.12), Palette.CLOTH[0], 0.0, Basis(Vector3.RIGHT, -0.4), 0.04)
	kit.collide_box(&"wood", Vector3(0, 0.27, 0.05), Vector3(1.9, 0.54, 0.65))
	kit.collide_box(&"wood", Vector3(0, 0.8, -0.27), Vector3(1.9, 0.6, 0.08))
	_loot(0.1, 0.54, 0.12)


func _stove() -> void:
	for y in 3:
		kit.frame = Transform3D(Basis.IDENTITY, Vector3(-0.95, y * 0.3, 0.45))
		WallKit.new(kit).masonry(1.9, 0.0, 0.3, 0.0, [], 0.0, Palette.STONE, 0.0, 0.8)
	kit.frame = Transform3D.IDENTITY
	kit.solid(&"stone", Vector3(0, 0.45, 0), Vector3(1.94, 0.9, 0.96), Palette.STONE_DARK)
	kit.box(&"metal", Vector3(0.1, 0.92, 0), Vector3(1.5, 0.05, 0.85), Palette.IRON)
	kit.box(&"stone", Vector3(-0.35, 0.42, 0.52), Vector3(0.5, 0.42, 0.08), Color(0.05, 0.04, 0.04))
	kit.box(&"metal", Vector3(-0.35, 0.67, 0.55), Vector3(0.6, 0.06, 0.05), Palette.IRON)
	kit.solid(&"stone", Vector3(-0.6, 1.75, -0.2), Vector3(0.55, 1.75, 0.5), Palette.STONE, 0.0, Basis.IDENTITY, 0.02)
	kit.cylinder(&"metal", Vector3(0.45, 0.95, -0.1), 0.28, 0.2, 0.22, 8, Palette.IRON, 0.0)
	_loot(0.05, 1.0, 0.2)


func _crates() -> void:
	_crate_at(Vector3(-0.62, 0, 0), 0.75, 0.05)
	_crate_at(Vector3(0.25, 0, -0.05), 0.7, -0.12)
	_crate_at(Vector3(-0.45, 0.75, -0.08), 0.6, 0.3)
	kit.cylinder(&"stone", Vector3(0.8, 0, 0.1), 0.5, 0.25, 0.18, 7, Palette.LINEN.darkened(0.25), 0.0)
	kit.collide_box(&"wood", Vector3(-0.15, 0.37, 0), Vector3(1.75, 0.74, 0.85))
	kit.collide_box(&"wood", Vector3(-0.45, 1.05, -0.08), Vector3(0.65, 0.6, 0.65))
	_loot(0.28, 0.74, 0.02)


func _crate_at(origin: Vector3, size: float, yaw: float) -> void:
	var basis := Basis(Vector3.UP, yaw)
	kit.box(&"wood", origin + Vector3(0, size * 0.5, 0), Vector3.ONE * size * 0.94, Palette.PLANK, W, basis)
	for y: float in [0.06, size - 0.06]:
		for side: int in [-1, 1]:
			kit.box(&"wood", origin + basis * Vector3(0, y, side * size * 0.48), Vector3(size, 0.1, 0.04), Palette.TIMBER_LIGHT, W, basis, 0.004)
			kit.box(&"wood", origin + basis * Vector3(side * size * 0.48, y, 0), Vector3(0.04, 0.1, size), Palette.TIMBER_LIGHT, W, basis, 0.004)
	kit.beam(&"wood", origin + basis * Vector3(-size * 0.45, 0.1, size * 0.48), origin + basis * Vector3(size * 0.45, size - 0.1, size * 0.48), 0.03, 0.09, Palette.TIMBER_LIGHT)


## --- Высокое у стены: 1.4 × 0.55 ---

func _wardrobe() -> void:
	kit.solid(&"wood", Vector3(0, 1.0, -0.02), Vector3(1.3, 1.9, 0.48), Palette.FURNITURE, W)
	kit.box(&"wood", Vector3(0, 2.0, 0), Vector3(1.42, 0.12, 0.56), Palette.TIMBER, W)
	kit.box(&"wood", Vector3(0, 0.06, 0), Vector3(1.4, 0.14, 0.54), Palette.TIMBER, W)
	for side: int in [-1, 1]:
		kit.box(&"wood", Vector3(side * 0.31, 1.03, 0.235), Vector3(0.56, 1.7, 0.03), Palette.TIMBER_LIGHT, W)
		for y: float in [0.62, 1.42]:
			kit.box(&"wood", Vector3(side * 0.31, y, 0.255), Vector3(0.4, 0.62, 0.02), Palette.FURNITURE, W)
		kit.box(&"metal", Vector3(side * 0.07, 1.0, 0.27), Vector3(0.03, 0.12, 0.03), Palette.BRASS)


func _shelf_frame(levels: Array[float], height: float) -> void:
	for side: int in [-1, 1]:
		kit.box(&"wood", Vector3(side * 0.66, height * 0.5, 0), Vector3(0.06, height, 0.42), Palette.FURNITURE, W)
	kit.box(&"wood", Vector3(0, height * 0.5, -0.2), Vector3(1.3, height, 0.03), Palette.TIMBER, W)
	for y: float in levels:
		kit.box(&"wood", Vector3(0, y, 0), Vector3(1.28, 0.04, 0.4), Palette.FURNITURE, W)
		kit.collide_box(&"wood", Vector3(0, y, 0), Vector3(1.28, 0.04, 0.4))
	kit.collide_box(&"wood", Vector3(0, height * 0.5, -0.2), Vector3(1.36, height, 0.05))
	for side: int in [-1, 1]:
		kit.collide_box(&"wood", Vector3(side * 0.66, height * 0.5, 0), Vector3(0.06, height, 0.42))


func _books_row(x0: float, x1: float, y: float, z: float = -0.02) -> void:
	var x: float = x0
	while x < x1:
		var w: float = kit.rng.randf_range(0.035, 0.075)
		var h: float = kit.rng.randf_range(0.2, 0.31)
		var lean: float = kit.rng.randf_range(-0.05, 0.05) if kit.rng.randf() < 0.8 else 0.25
		kit.box(&"stone", Vector3(x + w * 0.5, y + h * 0.5, z), Vector3(w, h, 0.22), Palette.BOOKS[kit.rng.randi() % Palette.BOOKS.size()], 0.0, Basis(Vector3.BACK, lean))
		x += w + 0.006


func _bookshelf() -> void:
	_shelf_frame([0.08, 0.5, 0.92, 1.34, 1.76, 2.05], 2.08)
	_books_row(-0.6, 0.55, 0.1)
	_books_row(-0.6, 0.1, 0.52)
	_books_row(-0.62, -0.25, 0.94)
	_books_row(-0.3, 0.6, 1.36)
	_books_row(-0.6, 0.3, 1.78)
	_loot(0.2, 0.96, 0.05)
	_loot(0.38, 0.54, 0.05)


func _cupboard() -> void:
	kit.solid(&"wood", Vector3(0, 0.45, 0), Vector3(1.34, 0.86, 0.5), Palette.FURNITURE, W)
	kit.box(&"wood", Vector3(0, 0.9, 0.01), Vector3(1.4, 0.05, 0.54), Palette.TIMBER_LIGHT, W)
	for side: int in [-1, 1]:
		kit.box(&"wood", Vector3(side * 0.32, 0.45, 0.26), Vector3(0.56, 0.66, 0.02), Palette.TIMBER_LIGHT, W)
		kit.box(&"wood", Vector3(side * 0.64, 1.45, -0.1), Vector3(0.05, 1.1, 0.28), Palette.FURNITURE, W)
	kit.solid(&"wood", Vector3(0, 1.45, -0.24), Vector3(1.3, 1.1, 0.03), Palette.TIMBER, W)
	for y: float in [1.45, 1.98]:
		kit.solid(&"wood", Vector3(0, y, -0.1), Vector3(1.3, 0.04, 0.28), Palette.FURNITURE, W)
	for i in 6:
		kit.cylinder(&"stone", Vector3(-0.5 + i * 0.19, 1.47, -0.1), kit.rng.randf_range(0.1, 0.22), 0.05, 0.06, 7, Palette.LINEN.lerp(Palette.CLOTH[i % 3], 0.4), 0.0)
	_loot(-0.3, 0.94, 0.1)
	_loot(0.3, 0.94, 0.1)


func _rack() -> void:
	_shelf_frame([0.35, 0.9, 1.45, 1.95], 2.0)
	for i in 4:
		kit.cylinder(&"stone", Vector3(-0.45 + i * 0.2, 1.47, 0), 0.24, 0.08, 0.07, 7, Palette.SLIME.lerp(Palette.STONE, 0.5 + 0.1 * i), 0.0)
	kit.cylinder(&"wood", Vector3(-0.4, 0.37, 0), 0.32, 0.15, 0.13, 8, Palette.PLANK)
	kit.box(&"wood", Vector3(0.35, 0.47, 0), Vector3(0.45, 0.2, 0.3), Palette.TIMBER_LIGHT, W)
	_loot(-0.15, 0.94, 0.05)
	_loot(0.35, 0.94, 0.05)


func _clock() -> void:
	kit.solid(&"wood", Vector3(0, 0.95, -0.05), Vector3(0.42, 1.9, 0.32), Palette.FURNITURE, W)
	kit.box(&"wood", Vector3(0, 1.95, -0.04), Vector3(0.56, 0.12, 0.42), Palette.TIMBER, W)
	kit.box(&"wood", Vector3(0, 0.1, -0.04), Vector3(0.54, 0.2, 0.4), Palette.TIMBER, W)
	kit.cylinder(&"stone", Vector3(0, 1.62, 0.11), 0.02, 0.16, 0.16, 12, Palette.LINEN, 0.0, Basis(Vector3.RIGHT, PI * 0.5))
	kit.box(&"wood", Vector3(0.02, 1.66, 0.14), Vector3(0.02, 0.12, 0.01), Palette.IRON)
	kit.box(&"wood", Vector3(0.04, 1.6, 0.14), Vector3(0.09, 0.02, 0.01), Palette.IRON)
	kit.box(&"stone", Vector3(0, 0.85, 0.112), Vector3(0.2, 0.8, 0.02), Color(0.07, 0.05, 0.04))
	kit.cylinder(&"metal", Vector3(0, 0.62, 0.125), 0.015, 0.07, 0.07, 10, Palette.BRASS, 0.0, Basis(Vector3.RIGHT, PI * 0.5))


## --- Низкое у стены: 1.4 × 0.65 ---

func _dresser() -> void:
	kit.solid(&"wood", Vector3(0, 0.45, 0), Vector3(1.28, 0.78, 0.5), Palette.FURNITURE, W)
	kit.box(&"wood", Vector3(0, 0.87, 0.01), Vector3(1.36, 0.06, 0.56), Palette.TIMBER_LIGHT, W)
	_legs(1.34, 0.54, 0.1)
	for row in 3:
		for side: int in [-1, 1]:
			var pulled: float = 0.12 if kit.rng.randf() < 0.25 else 0.0
			kit.box(&"wood", Vector3(side * 0.31, 0.2 + row * 0.25, 0.26 + pulled * 0.5), Vector3(0.58, 0.21, 0.03 + pulled), Palette.TIMBER_LIGHT, W)
			kit.box(&"metal", Vector3(side * 0.31, 0.2 + row * 0.25, 0.29 + pulled), Vector3(0.09, 0.03, 0.03), Palette.BRASS)
	_books_row(-0.6, -0.38, 0.9)
	_loot(0.3, 0.92, 0.08)
	_loot(-0.12, 0.92, 0.08)


func _desk() -> void:
	_boards(Vector3(0, 0.77, 0), Vector3(1.36, 0.05, 0.6), 3, Palette.TIMBER_LIGHT)
	_legs(1.34, 0.58, 0.75)
	kit.box(&"wood", Vector3(0.42, 0.55, 0.0), Vector3(0.42, 0.38, 0.5), Palette.FURNITURE, W)
	for side: int in [0, 1]:
		kit.box(&"wood", Vector3(0.42, 0.45 + side * 0.19, 0.26), Vector3(0.36, 0.15, 0.02), Palette.TIMBER_LIGHT, W)
	kit.box(&"stone", Vector3(-0.35, 0.81, 0.05), Vector3(0.3, 0.02, 0.22), Palette.LINEN, 0.0, Basis(Vector3.UP, 0.2))
	kit.box(&"stone", Vector3(-0.38, 0.83, -0.15), Vector3(0.24, 0.05, 0.17), Palette.BOOKS[1], 0.0, Basis(Vector3.UP, -0.3))
	kit.collide_box(&"wood", Vector3(0, 0.78, 0), Vector3(1.36, 0.06, 0.6))
	kit.collide_box(&"wood", Vector3(0, 0.38, -0.05), Vector3(1.3, 0.74, 0.44))
	_loot(0.0, 0.82, 0.1)
	_loot(0.42, 0.82, 0.05)


func _side_table() -> void:
	_boards(Vector3(0, 0.72, 0), Vector3(1.2, 0.05, 0.55), 3, Palette.PLANK)
	_legs(1.18, 0.54, 0.7)
	kit.cylinder(&"stone", Vector3(-0.4, 0.75, -0.05), 0.22, 0.09, 0.05, 8, Palette.CLOTH[1], 0.0)
	kit.collide_box(&"wood", Vector3(0, 0.37, 0), Vector3(1.2, 0.74, 0.55))
	_loot(0.05, 0.77, 0.08)
	_loot(0.4, 0.77, 0.02)


func _chest() -> void:
	var chest: Chest = root as Chest
	chest.collision_layer = Interactable.LAYER
	chest.collision_mask = 0
	chest.has_quiet_way = true
	_boards(Vector3(0, 0.05, 0), Vector3(1.0, 0.06, 0.56), 3, Palette.TIMBER)
	for side: int in [-1, 1]:
		_boards(Vector3(0, 0.27, side * 0.27), Vector3(1.02, 0.42, 0.05), 1, Palette.FURNITURE)
		kit.box(&"wood", Vector3(side * 0.5, 0.27, 0), Vector3(0.05, 0.42, 0.56), Palette.FURNITURE, W)
		kit.box(&"metal", Vector3(side * 0.36, 0.26, 0.3), Vector3(0.07, 0.46, 0.02), Palette.IRON)
	# Дно приподнято, чтобы вещи лежали у края и их было видно.
	kit.box(&"stone", Vector3(0, 0.3, 0), Vector3(0.94, 0.06, 0.5), Palette.CLOTH[0].darkened(0.35), 0.0, Basis.IDENTITY, 0.01)
	kit.collide_box(&"wood", Vector3(0, 0.17, 0), Vector3(1.05, 0.34, 0.6))
	var lid := Node3D.new()
	lid.name = "Lid"
	lid.position = Vector3(0, 0.49, -0.28)
	root.add_child(lid)
	var top := MeshKit.new(5)
	for i in 4:
		var a: float = PI * (i + 0.5) / 4.0
		var spot := Vector3(0, sin(a) * 0.16 + 0.02, 0.29 - cos(a) * 0.27)
		top.box(&"wood", spot, Vector3(1.04, 0.05, 0.22), Palette.TIMBER_LIGHT, W, Basis(Vector3.RIGHT, a - PI * 0.5), 0.003)
	for side: int in [-1, 1]:
		top.box(&"wood", Vector3(side * 0.49, 0.06, 0.28), Vector3(0.05, 0.12, 0.5), Palette.FURNITURE, W)
	top.box(&"wood", Vector3(0, -0.02, 0.585), Vector3(0.14, 0.16, 0.03), Palette.BRASS)
	var mesh := MeshInstance3D.new()
	mesh.name = "Mesh"
	mesh.mesh = top.build_mesh(&"wood")
	lid.add_child(mesh)
	var reach := CollisionShape3D.new()
	reach.name = "Reach"
	var shape := BoxShape3D.new()
	shape.size = Vector3(1.1, 0.7, 0.66)
	reach.shape = shape
	reach.position = Vector3(0, 0.35, 0)
	root.add_child(reach)


## --- Мелкое: 0.75 × 0.7 ---

func _barrel() -> void:
	kit.cylinder(&"wood", Vector3.ZERO, 0.45, 0.26, 0.33, 10, Palette.PLANK)
	kit.cylinder(&"wood", Vector3(0, 0.45, 0), 0.45, 0.33, 0.27, 10, Palette.PLANK)
	for y: float in [0.12, 0.72]:
		kit.cylinder(&"metal", Vector3(0, y, 0), 0.06, 0.315, 0.32, 10, Palette.IRON, 0.0)
	kit.collide_box(&"wood", Vector3(0, 0.45, 0), Vector3(0.56, 0.9, 0.56))
	_loot(0, 0.93, 0)


func _crate() -> void:
	_crate_at(Vector3.ZERO, 0.62, 0.15)
	kit.collide_box(&"wood", Vector3(0, 0.31, 0), Vector3(0.66, 0.62, 0.66), Basis(Vector3.UP, 0.15))
	_loot(0, 0.65, 0.05)


func _stool() -> void:
	kit.cylinder(&"wood", Vector3(0, 0.44, 0), 0.05, 0.2, 0.2, 9, Palette.FURNITURE)
	for i in 3:
		var a: float = TAU * i / 3.0
		kit.beam(&"wood", Vector3(cos(a) * 0.2, 0, sin(a) * 0.2), Vector3(cos(a) * 0.12, 0.45, sin(a) * 0.12), 0.05, 0.05, Palette.TIMBER)
	kit.collide_box(&"wood", Vector3(0, 0.25, 0), Vector3(0.36, 0.5, 0.36))
	_loot(0, 0.51, 0)


func _basket() -> void:
	kit.cylinder(&"wood", Vector3.ZERO, 0.34, 0.2, 0.28, 9, Palette.TIMBER_LIGHT.lightened(0.15))
	for i in 5:
		kit.cylinder(&"stone", Vector3(kit.rng.randf_range(-0.13, 0.13), 0.3, kit.rng.randf_range(-0.13, 0.13)), 0.12, 0.05, 0.07, 6, Palette.ROOF.lerp(Palette.CLOTH[2], i * 0.2), 0.0)
	kit.collide_box(&"wood", Vector3(0, 0.19, 0), Vector3(0.44, 0.38, 0.44))


## --- Середина комнаты: 1.9 × 1.5 ---

func _chair_at(origin: Vector3, yaw: float, fallen: bool = false) -> void:
	var saved: Transform3D = kit.frame
	kit.frame = saved * Transform3D(Basis(Vector3.UP, yaw), origin)
	if fallen:
		kit.frame = kit.frame * Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3(0, 0.22, 0.3))
	kit.box(&"wood", Vector3(0, 0.45, 0), Vector3(0.4, 0.05, 0.4), Palette.FURNITURE, W)
	for x: int in [-1, 1]:
		kit.box(&"wood", Vector3(x * 0.17, 0.22, 0.17), Vector3(0.05, 0.44, 0.05), Palette.TIMBER, W)
		kit.box(&"wood", Vector3(x * 0.17, 0.48, -0.18), Vector3(0.05, 0.96, 0.05), Palette.TIMBER, W)
	for y: float in [0.65, 0.85]:
		kit.box(&"wood", Vector3(0, y, -0.18), Vector3(0.34, 0.1, 0.03), Palette.FURNITURE, W)
	kit.frame = saved


func _table() -> void:
	_boards(Vector3(0, 0.76, 0), Vector3(1.7, 0.06, 0.8), 4, Palette.TIMBER_LIGHT)
	_legs(1.6, 0.76, 0.74, 0.1)
	kit.beam(&"wood", Vector3(-0.7, 0.2, 0), Vector3(0.7, 0.2, 0), 0.07, 0.08, Palette.TIMBER)
	_chair_at(Vector3(-0.35, 0, -0.52), 0.1)
	_chair_at(Vector3(0.4, 0, 0.52), PI + 0.35)
	kit.cylinder(&"metal", Vector3(-0.5, 0.79, 0.1), 0.02, 0.13, 0.15, 9, Palette.IRON, 0.0)
	kit.cylinder(&"stone", Vector3(0.62, 0.79, -0.15), 0.16, 0.04, 0.05, 7, Palette.SLIME.darkened(0.3), 0.0)
	kit.collide_box(&"wood", Vector3(0, 0.39, 0), Vector3(1.7, 0.8, 0.8))
	_loot(-0.1, 0.81, 0.15)
	_loot(0.35, 0.81, 0.1)


func _table_round() -> void:
	kit.cylinder(&"wood", Vector3(0, 0.74, 0), 0.05, 0.58, 0.6, 12, Palette.TIMBER_LIGHT)
	kit.cylinder(&"wood", Vector3.ZERO, 0.74, 0.16, 0.08, 7, Palette.FURNITURE)
	kit.box(&"wood", Vector3(0, 0.05, 0), Vector3(0.7, 0.08, 0.12), Palette.TIMBER, W)
	kit.box(&"wood", Vector3(0, 0.05, 0), Vector3(0.12, 0.08, 0.7), Palette.TIMBER, W)
	_chair_at(Vector3(-0.72, 0, 0.05), PI * 0.5)
	_chair_at(Vector3(0.5, 0, -0.1), -PI * 0.5 + 0.3, true)
	kit.collide_box(&"wood", Vector3(0, 0.39, 0), Vector3(1.0, 0.8, 1.0))
	_loot(0.0, 0.8, 0.25)
	_loot(-0.2, 0.8, -0.15)


func _workbench() -> void:
	_boards(Vector3(0, 0.84, 0), Vector3(1.8, 0.09, 0.7), 3, Palette.PLANK)
	_legs(1.7, 0.66, 0.8, 0.13, Palette.TIMBER)
	_boards(Vector3(0, 0.25, 0), Vector3(1.6, 0.04, 0.55), 3, Palette.TIMBER_LIGHT)
	kit.box(&"metal", Vector3(-0.7, 0.95, 0.2), Vector3(0.14, 0.14, 0.22), Palette.IRON)
	kit.box(&"wood", Vector3(-0.3, 0.92, -0.15), Vector3(0.4, 0.06, 0.12), Palette.TIMBER_LIGHT, W, Basis(Vector3.UP, 0.4))
	kit.collide_box(&"wood", Vector3(0, 0.44, 0), Vector3(1.8, 0.9, 0.7))
	_loot(0.1, 0.9, 0.12)
	_loot(0.6, 0.9, 0.05)


## --- Полы, стены, следы ---

func _rug(base: Color, edge: Color) -> void:
	kit.box(&"stone", Vector3(0, 0.012, 0), Vector3(2.4, 0.016, 1.6), edge)
	kit.box(&"stone", Vector3(0, 0.018, 0), Vector3(2.16, 0.016, 1.36), base)
	kit.box(&"stone", Vector3(0, 0.022, 0), Vector3(1.7, 0.016, 0.9), edge)
	kit.box(&"stone", Vector3(0, 0.026, 0), Vector3(1.56, 0.016, 0.76), base)
	kit.box(&"stone", Vector3(0, 0.03, 0), Vector3(0.42, 0.014, 0.42), edge, 0.0, Basis(Vector3.UP, PI * 0.25))
	for side: int in [-1, 1]:
		for i in 12:
			kit.box(&"stone", Vector3(side * 1.24, 0.01, -0.72 + i * 0.13), Vector3(0.1, 0.01, 0.05), Palette.LINEN)


func _rug_red() -> void:
	_rug(Palette.CLOTH[0], Palette.CLOTH[2])


func _rug_blue() -> void:
	_rug(Palette.CLOTH[1], Palette.LINEN.darkened(0.2))


func _picture() -> void:
	kit.box(&"wood", Vector3(0, 0.1, 0.02), Vector3(0.72, 0.56, 0.05), Palette.BRASS.darkened(0.3), W, Basis(Vector3.BACK, 0.06))
	kit.box(&"stone", Vector3(0, 0.1, 0.035), Vector3(0.6, 0.44, 0.05), Color(0.30, 0.34, 0.26), 0.0, Basis(Vector3.BACK, 0.06))
	kit.box(&"stone", Vector3(0, -0.02, 0.05), Vector3(0.6, 0.18, 0.03), Color(0.40, 0.36, 0.18), 0.0, Basis(Vector3.BACK, 0.06))
	kit.box(&"stone", Vector3(0.12, 0.1, 0.055), Vector3(0.14, 0.16, 0.03), Palette.ROOF, 0.0, Basis(Vector3.BACK, 0.06))


func _mirror() -> void:
	kit.box(&"wood", Vector3(0, 0.0, 0.02), Vector3(0.7, 1.1, 0.05), Palette.BRASS.darkened(0.2), W)
	kit.box(&"wet", Vector3(0, 0.0, 0.03), Vector3(0.58, 0.98, 0.05), Color(0.50, 0.58, 0.60))


## Улика призрака: зеркало занавешено тканью.
func _mirror_covered() -> void:
	_mirror()
	for i in 7:
		var x: float = -0.39 + i * 0.13
		var z: float = 0.09 + 0.03 * (i % 2)
		var low: float = -0.62 - kit.rng.randf() * 0.16
		kit.box(&"stone", Vector3(x, (0.6 + low) * 0.5, z), Vector3(0.14, 0.6 - low, 0.04), Color(0.16, 0.15, 0.17), 0.0, Basis(Vector3.UP, 0.35 if i % 2 else -0.35), 0.015)
	kit.box(&"stone", Vector3(0, 0.6, 0.05), Vector3(0.94, 0.07, 0.16), Color(0.13, 0.12, 0.14), 0.0, Basis.IDENTITY, 0.02)


## Улика призрака: иней расползся по стене.
func _frost() -> void:
	var face := Basis(Vector3.RIGHT, PI * 0.5)
	kit.tint = 0.03
	for i in 9:
		var spot := Vector3(kit.rng.randf_range(-0.65, 0.65), kit.rng.randf_range(-1.0, 0.75), 0.006 + i * 0.001)
		kit.splat(&"wet", spot, kit.rng.randf_range(0.2, 0.5), Palette.FROST.darkened(0.12 * kit.rng.randf()), face)
	for i in 46:
		var a: float = kit.rng.randf() * TAU
		var from := Vector3(kit.rng.randf_range(-0.7, 0.7), kit.rng.randf_range(-1.1, 0.85), 0.012)
		var to: Vector3 = from + Vector3(cos(a), sin(a), kit.rng.randf_range(0.05, 0.25)).normalized() * kit.rng.randf_range(0.1, 0.3)
		kit.beam(&"wet", from, to, 0.02, 0.025, Palette.FROST, 0.004)


## Улика призрака: дорожка соли поперёк порога, вдоль X.
func _salt_line() -> void:
	kit.tint = 0.03
	for i in 26:
		var x: float = -0.6 + i * 0.048
		var z: float = kit.rng.randf_range(-0.03, 0.03)
		kit.cylinder(&"stone", Vector3(x, 0.0, z), kit.rng.randf_range(0.02, 0.05), kit.rng.randf_range(0.05, 0.09), 0.0, 6, Palette.SALT, 0.0)
	for i in 30:
		kit.box(&"stone", Vector3(kit.rng.randf_range(-0.6, 0.6), 0.012, kit.rng.randf_range(-0.18, 0.18)), Vector3.ONE * 0.018, Palette.SALT)


## Улика голема: мясной крюк на цепи. Начало координат — у потолка.
func _hook() -> void:
	for i in 9:
		kit.box(&"metal", Vector3(0, -0.05 - i * 0.075, 0), Vector3(0.05, 0.08, 0.015), Palette.IRON, 0.0, Basis(Vector3.UP, PI * 0.5 * (i % 2)))
	var last := Vector3(0, -0.7, 0)
	for i in 8:
		var a: float = lerpf(PI * 0.5, -PI * 0.95, i / 7.0)
		var next := Vector3(cos(a) * 0.12, -0.92 + sin(a) * 0.13, 0)
		kit.beam(&"metal", last, next, 0.03, 0.03, Palette.IRON.lightened(0.15))
		last = next
	kit.beam(&"metal", last, last + Vector3(-0.02, 0.1, 0), 0.015, 0.015, Palette.IRON.lightened(0.15))
	kit.box(&"wet", Vector3(-0.03, -1.22, 0), Vector3(0.2, 0.44, 0.17), Palette.BLOOD.lightened(0.12), 0.0, Basis(Vector3.BACK, 0.12), 0.05)
	kit.box(&"stone", Vector3(-0.02, -1.0, 0), Vector3(0.08, 0.12, 0.08), Palette.LINEN, 0.0, Basis.IDENTITY, 0.02)


## Улика голема: широкий след волочения вдоль Z, длина 2 м. Город сам кладёт их цепочкой.
func _blood_trail() -> void:
	for i in 14:
		var z: float = -1.0 + i * 0.155
		kit.splat(&"wet", Vector3(kit.rng.randf_range(-0.16, 0.16), 0.012 + i * 0.0007, z), kit.rng.randf_range(0.34, 0.52), Palette.BLOOD, Basis(Vector3.UP, PI * 0.5), 1.4)


func _blood() -> void:
	for i in 5:
		kit.splat(&"wet", Vector3(kit.rng.randf_range(-0.35, 0.35), 0.012 + i * 0.001, kit.rng.randf_range(-0.35, 0.35)), kit.rng.randf_range(0.1, 0.38), Palette.BLOOD)
	for i in 14:
		var a: float = kit.rng.randf() * TAU
		kit.splat(&"wet", Vector3(cos(a), 0.0, sin(a)) * kit.rng.randf_range(0.4, 0.9) + Vector3(0, 0.014, 0), kit.rng.randf_range(0.02, 0.07), Palette.BLOOD)


func _blood_wall() -> void:
	var face := Basis(Vector3.RIGHT, PI * 0.5)
	for i in 6:
		var spot := Vector3(kit.rng.randf_range(-0.3, 0.3), kit.rng.randf_range(-0.25, 0.3), 0.006 + i * 0.001)
		kit.splat(&"wet", spot, kit.rng.randf_range(0.08, 0.28), Palette.BLOOD, face)
	for i in 7:
		var x: float = kit.rng.randf_range(-0.35, 0.35)
		var length: float = kit.rng.randf_range(0.2, 0.7)
		kit.box(&"wet", Vector3(x, 0.05 - length * 0.5, 0.008), Vector3(0.03, length, 0.006), Palette.BLOOD, 0.0, Basis.IDENTITY, 0.004)


func _slime() -> void:
	for i in 5:
		var spot := Vector3(kit.rng.randf_range(-0.4, 0.4), 0.012 + i * 0.001, kit.rng.randf_range(-0.4, 0.4))
		kit.splat(&"wet", spot, kit.rng.randf_range(0.15, 0.4), Palette.SLIME)
		kit.cylinder(&"wet", spot, 0.05, 0.13, 0.05, 7, Palette.SLIME.lightened(0.12), 0.0)


func _note() -> void:
	kit.box(&"stone", Vector3(0, 0.008, 0), Vector3(0.2, 0.008, 0.28), Palette.LINEN.lightened(0.2), 0.0, Basis(Vector3.UP, 0.3))
	for i in 6:
		kit.box(&"stone", Basis(Vector3.UP, 0.3) * Vector3(0, 0.014, -0.1 + i * 0.035), Vector3(0.14, 0.003, 0.01), Color(0.2, 0.15, 0.12), 0.0, Basis(Vector3.UP, 0.3))


## Улика голема: щепки от выломанной коробки двери. Начало координат — середина порога.
func _splinters() -> void:
	for i in 16:
		var spot := Vector3(kit.rng.randf_range(-0.9, 0.9), 0.04, kit.rng.randf_range(-1.6, 0.6))
		var a: float = kit.rng.randf() * TAU
		var to: Vector3 = spot + Vector3(cos(a), kit.rng.randf_range(0.0, 0.1), sin(a)) * kit.rng.randf_range(0.2, 0.7)
		kit.beam(&"wood", spot, to, 0.05, 0.04, Palette.TIMBER_LIGHT, 0.02)
	for side: int in [-1, 1]:
		for i in 6:
			var y: float = 0.4 + i * 0.32
			var from := Vector3(side * 0.62, y, 0)
			kit.beam(&"wood", from, from + Vector3(-side * kit.rng.randf_range(0.08, 0.24), kit.rng.randf_range(-0.3, 0.3), kit.rng.randf_range(-0.3, 0.0)), 0.05, 0.06, Palette.TIMBER_LIGHT.lightened(0.15), 0.02)


func _limb() -> void:
	var skin := Color(0.62, 0.50, 0.42)
	kit.beam(&"stone", Vector3(-0.3, 0.07, 0), Vector3(0.02, 0.08, 0.05), 0.1, 0.1, Palette.CLOTH[1].darkened(0.3), 0.02)
	kit.beam(&"stone", Vector3(0.0, 0.08, 0.05), Vector3(0.28, 0.05, -0.02), 0.075, 0.07, skin, 0.01)
	kit.box(&"stone", Vector3(0.34, 0.05, -0.03), Vector3(0.11, 0.045, 0.1), skin, 0.0, Basis.IDENTITY, 0.01)
	for i in 4:
		kit.beam(&"stone", Vector3(0.38, 0.05, -0.07 + i * 0.027), Vector3(0.47, 0.02, -0.09 + i * 0.035), 0.02, 0.022, skin)
	kit.box(&"wet", Vector3(-0.32, 0.07, 0), Vector3(0.05, 0.1, 0.1), Palette.BLOOD, 0.0, Basis.IDENTITY, 0.02)
	kit.splat(&"wet", Vector3(-0.42, 0.012, 0.02), 0.3, Palette.BLOOD)


func _books() -> void:
	for i in 7:
		var spot := Vector3(kit.rng.randf_range(-0.5, 0.5), 0.03 + 0.05 * (i % 3), kit.rng.randf_range(-0.35, 0.35))
		kit.box(&"stone", spot, Vector3(0.17, 0.05, 0.24), Palette.BOOKS[i % 5], 0.0, Basis(Vector3.UP, kit.rng.randf() * TAU))
	kit.box(&"stone", Vector3(0.1, 0.02, 0.45), Vector3(0.34, 0.02, 0.24), Palette.LINEN, 0.0, Basis(Vector3.UP, 0.6))


func _hay() -> void:
	for i in 40:
		var a: float = kit.rng.randf() * TAU
		var spot := Vector3(kit.rng.randf_range(-0.6, 0.6), kit.rng.randf_range(0.02, 0.12), kit.rng.randf_range(-0.5, 0.5))
		kit.beam(&"wood", spot, spot + Vector3(cos(a), 0.05, sin(a)) * 0.35, 0.025, 0.025, Color(0.72, 0.60, 0.30))


func _sack() -> void:
	kit.cylinder(&"stone", Vector3.ZERO, 0.45, 0.27, 0.2, 8, Palette.LINEN.darkened(0.3), 0.0, Basis(Vector3.BACK, 0.12))
	kit.cylinder(&"stone", Vector3(-0.06, 0.44, 0), 0.12, 0.09, 0.14, 7, Palette.LINEN.darkened(0.25), 0.0)
	kit.collide_box(&"stone", Vector3(0, 0.25, 0), Vector3(0.44, 0.5, 0.44))


## --- Улица ---

func _well() -> void:
	for ring in 3:
		var count: int = 12
		for i in count:
			var a: float = TAU * (i + 0.5 * (ring % 2)) / count
			kit.box(&"stone", Vector3(cos(a) * 1.0, 0.15 + ring * 0.29, sin(a) * 1.0), Vector3(0.5, 0.28, 0.32), Palette.STONE, 0.0, Basis(Vector3.UP, -a + PI * 0.5), 0.025)
	kit.cylinder(&"stone", Vector3(0, 0.0, 0), 0.4, 0.9, 0.9, 12, Color(0.05, 0.06, 0.06), 0.0)
	for side: int in [-1, 1]:
		kit.beam(&"wood", Vector3(side * 1.1, 0, 0), Vector3(side * 1.1, 2.5, 0), 0.16, 0.16, Palette.TIMBER)
	kit.beam(&"wood", Vector3(-1.2, 1.9, 0), Vector3(1.2, 1.9, 0), 0.18, 0.18, Palette.PLANK)
	kit.box(&"wood", Vector3(0.1, 1.55, 0), Vector3(0.03, 0.6, 0.03), Palette.LINEN)
	kit.cylinder(&"wood", Vector3(0.1, 0.98, 0), 0.3, 0.13, 0.17, 8, Palette.PLANK)
	kit.frame = Transform3D(Basis.IDENTITY, Vector3(0, 0, 0))
	RoofKit.new(kit).gable(2.4, 2.4, 1.6, deg_to_rad(42.0), 0.3, 0.05)
	kit.surfaces[&"stone"].shapes.clear()
	kit.surfaces[&"stone"].shape_transforms.clear()
	kit.collide_box(&"stone", Vector3(0, 0.5, 0), Vector3(2.1, 1.0, 2.1))


func _cart() -> void:
	var tilt := Basis(Vector3.RIGHT, 0.12)
	kit.frame = Transform3D(tilt, Vector3(0, 0.75, 0))
	_boards(Vector3.ZERO, Vector3(1.3, 0.07, 2.4), 5, Palette.PLANK, false)
	for side: int in [-1, 1]:
		_boards(Vector3(side * 0.68, 0.28, 0), Vector3(0.05, 0.5, 2.4), 1, Palette.TIMBER_LIGHT)
		kit.beam(&"wood", Vector3(side * 0.55, -0.02, 1.1), Vector3(side * 0.45, -0.1, 3.0), 0.09, 0.09, Palette.TIMBER)
	kit.frame = Transform3D.IDENTITY
	for side: int in [-1, 1]:
		var hub := Vector3(side * 0.88, 0.62, -0.1)
		for i in 12:
			var a: float = TAU * i / 12.0
			var b: float = TAU * (i + 1) / 12.0
			kit.beam(&"wood", hub + Vector3(0, sin(a), cos(a)) * 0.58, hub + Vector3(0, sin(b), cos(b)) * 0.58, 0.08, 0.09, Palette.TIMBER)
			if i % 2 == 0:
				kit.beam(&"wood", hub, hub + Vector3(0, sin(a), cos(a)) * 0.55, 0.05, 0.05, Palette.TIMBER_LIGHT)
	kit.collide_box(&"wood", Vector3(0, 0.7, 0), Vector3(1.8, 1.3, 2.4))


func _woodpile() -> void:
	for row in 5:
		for i in 9 - row % 2:
			var x: float = -1.0 + i * 0.25 + (row % 2) * 0.125
			kit.cylinder(&"wood", Vector3(x, 0.13 + row * 0.215, -0.4), 0.8 + kit.rng.randf_range(-0.05, 0.05), 0.125, 0.12, 7, Palette.TIMBER_LIGHT.lerp(Palette.TIMBER, kit.rng.randf()), W, Basis(Vector3.RIGHT, PI * 0.5))
	kit.collide_box(&"wood", Vector3(0, 0.55, 0), Vector3(2.3, 1.1, 0.8))


## Колода для рубки. У старта на ней лежит топор.
func _stump() -> void:
	kit.cylinder(&"wood", Vector3.ZERO, 0.55, 0.36, 0.31, 9, Palette.TIMBER_LIGHT)
	for i in 6:
		var a: float = kit.rng.randf() * TAU
		kit.beam(&"wood", Vector3(cos(a), 0.05, sin(a)) * 0.7, Vector3(cos(a + 0.6), 0.05, sin(a + 0.6)) * 0.95, 0.1, 0.08, Palette.PLANK)
	kit.collide_box(&"wood", Vector3(0, 0.27, 0), Vector3(0.55, 0.54, 0.55))
	_loot(0, 0.6, 0)


## Забор: одна секция 2.4 м вдоль X.
func _fence(broken: bool = false) -> void:
	for x: int in [-1, 1]:
		kit.box(&"wood", Vector3(x * 1.2, 0.6, 0), Vector3(0.14, 1.3, 0.14), Palette.TIMBER, W, Basis(Vector3.BACK, kit.rng.randf_range(-0.04, 0.04)), 0.015)
	for i in 3:
		if broken and i == 1:
			continue
		var y: float = 0.3 + i * 0.34
		var drop: float = 0.45 if broken and i == 2 else kit.rng.randf_range(-0.04, 0.04)
		kit.beam(&"wood", Vector3(-1.25, y, 0.09), Vector3(1.25, y - drop, 0.09), 0.05, 0.24, Palette.TIMBER_LIGHT, 0.02)
	kit.collide_box(&"wood", Vector3(0, 0.6, 0.04), Vector3(2.5, 1.25, 0.2))


func _fence_broken() -> void:
	_fence(true)


func _stone_wall() -> void:
	for side: int in [0, 1]:
		kit.frame = Transform3D(Basis(Vector3.UP, PI * side), Vector3(-1.25 if side == 0 else 1.25, 0, 0.0))
		WallKit.new(kit).masonry(2.5, -0.1, 0.75, 0.17, [], 0.0, Palette.STONE, 0.03)
	kit.frame = Transform3D.IDENTITY
	kit.solid(&"stone", Vector3(0, 0.3, 0), Vector3(2.5, 0.9, 0.36), Palette.MORTAR)
	for i in 5:
		kit.box(&"stone", Vector3(-1.0 + i * 0.5, 0.82, 0), Vector3(0.5, 0.16, 0.5), Palette.STONE.lerp(Palette.STONE_DARK, kit.rng.randf()), 0.0, Basis.IDENTITY, 0.035)


func _grave() -> void:
	var lean := Basis(Vector3.RIGHT, kit.rng.randf_range(-0.12, 0.05))
	kit.box(&"stone", Vector3(0, 0.42, 0), Vector3(0.62, 0.95, 0.16), Palette.STONE_DARK.lightened(0.1), 0.0, lean, 0.03)
	kit.box(&"stone", lean * Vector3(0, 0.94, 0.02), Vector3(0.42, 0.2, 0.15), Palette.STONE_DARK.lightened(0.1), 0.0, lean, 0.03)
	kit.box(&"ground", Vector3(0, 0.05, 0.95), Vector3(0.75, 0.2, 1.6), Color(0.36, 0.29, 0.19), 0.0, Basis.IDENTITY, 0.07)
	kit.collide_box(&"stone", Vector3(0, 0.45, 0), Vector3(0.65, 0.95, 0.25))


func _cross() -> void:
	kit.beam(&"wood", Vector3(0, -0.1, 0), Vector3(0.05, 1.25, 0), 0.12, 0.1, Palette.TIMBER, 0.015)
	kit.beam(&"wood", Vector3(-0.35, 0.86, 0.03), Vector3(0.4, 0.92, 0.03), 0.1, 0.12, Palette.TIMBER, 0.015)
	kit.box(&"ground", Vector3(0, 0.04, 0.9), Vector3(0.7, 0.18, 1.5), Color(0.36, 0.29, 0.19), 0.0, Basis.IDENTITY, 0.07)
	kit.collide_box(&"wood", Vector3(0, 0.6, 0), Vector3(0.3, 1.2, 0.2))


func _lantern_post() -> void:
	kit.beam(&"wood", Vector3(0, -0.1, 0), Vector3(0.05, 3.1, 0), 0.16, 0.16, Palette.TIMBER, 0.02)
	kit.beam(&"wood", Vector3(0, 2.9, 0), Vector3(0.75, 2.95, 0), 0.1, 0.1, Palette.TIMBER)
	kit.beam(&"wood", Vector3(0.05, 2.35, 0), Vector3(0.5, 2.9, 0), 0.07, 0.07, Palette.TIMBER)
	kit.box(&"metal", Vector3(0.66, 2.78, 0), Vector3(0.02, 0.2, 0.02), Palette.IRON)
	kit.box(&"metal", Vector3(0.66, 2.68, 0), Vector3(0.26, 0.05, 0.26), Palette.IRON)
	kit.box(&"wet", Vector3(0.66, 2.48, 0), Vector3(0.18, 0.34, 0.18), Palette.GLASS.darkened(0.4))
	kit.box(&"metal", Vector3(0.66, 2.3, 0), Vector3(0.24, 0.04, 0.24), Palette.IRON)
	kit.collide_box(&"wood", Vector3(0, 1.5, 0), Vector3(0.2, 3.0, 0.2))


## Свечи в церкви. Огонь и свет добавляет ChurchCandles.
func _candles() -> void:
	kit.cylinder(&"metal", Vector3.ZERO, 0.06, 0.22, 0.2, 9, Palette.IRON, 0.0)
	kit.cylinder(&"metal", Vector3(0, 0.06, 0), 1.15, 0.03, 0.03, 6, Palette.IRON, 0.0)
	kit.beam(&"metal", Vector3(-0.3, 1.2, 0), Vector3(0.3, 1.2, 0), 0.04, 0.04, Palette.IRON)
	for i: int in [-1, 0, 1]:
		kit.cylinder(&"metal", Vector3(i * 0.28, 1.2, 0), 0.03, 0.05, 0.08, 7, Palette.IRON, 0.0)
		kit.cylinder(&"stone", Vector3(i * 0.28, 1.23, 0), 0.16 + 0.05 * (1 - absi(i)), 0.035, 0.032, 7, Palette.LINEN.lightened(0.2), 0.0)
	kit.collide_box(&"metal", Vector3(0, 0.7, 0), Vector3(0.3, 1.4, 0.3))


## Факел на стене: Z смотрит в зал. Огонь добавляет ChurchBuilder.
func _torch() -> void:
	kit.box(&"metal", Vector3(0, 0, 0.02), Vector3(0.12, 0.3, 0.04), Palette.IRON)
	kit.beam(&"metal", Vector3(0, -0.02, 0.02), Vector3(0, 0.02, 0.27), 0.04, 0.04, Palette.IRON)
	kit.beam(&"wood", Vector3(0, -0.28, 0.17), Vector3(0, 0.34, 0.37), 0.065, 0.065, Palette.TIMBER)
	kit.cylinder(&"wood", Vector3(0, 0.26, 0.35), 0.16, 0.06, 0.075, 7, Palette.TIMBER.darkened(0.6))


func _pew() -> void:
	_boards(Vector3(0, 0.45, 0.05), Vector3(3.0, 0.06, 0.42), 2, Palette.FURNITURE)
	kit.box(&"wood", Vector3(0, 0.78, -0.2), Vector3(3.0, 0.42, 0.05), Palette.FURNITURE, W, Basis(Vector3.RIGHT, -0.12))
	for x: float in [-1.5, 0.0, 1.5]:
		kit.box(&"wood", Vector3(x, 0.24, 0.02), Vector3(0.08, 0.46, 0.48), Palette.TIMBER, W)
	for x: int in [-1, 1]:
		kit.box(&"wood", Vector3(x * 1.52, 0.55, -0.02), Vector3(0.07, 1.05, 0.5), Palette.TIMBER, W)
	kit.collide_box(&"wood", Vector3(0, 0.24, 0.02), Vector3(3.1, 0.5, 0.5))
	kit.collide_box(&"wood", Vector3(0, 0.75, -0.2), Vector3(3.1, 0.5, 0.1))


func _trough() -> void:
	kit.box(&"stone", Vector3(0, 0.25, 0), Vector3(1.8, 0.5, 0.7), Palette.STONE_DARK, 0.0, Basis.IDENTITY, 0.03)
	kit.box(&"wet", Vector3(0, 0.49, 0), Vector3(1.5, 0.04, 0.42), Color(0.18, 0.24, 0.20))
	kit.collide_box(&"stone", Vector3(0, 0.25, 0), Vector3(1.8, 0.5, 0.7))


func _barrel_flowers() -> void:
	kit.cylinder(&"wood", Vector3.ZERO, 0.5, 0.36, 0.42, 10, Palette.PLANK)
	kit.cylinder(&"metal", Vector3(0, 0.3, 0), 0.06, 0.41, 0.42, 10, Palette.IRON, 0.0)
	kit.cylinder(&"ground", Vector3(0, 0.42, 0), 0.06, 0.38, 0.38, 10, Color(0.24, 0.18, 0.12), 0.0)
	kit.leaves(Vector3(0, 0.72, 0), Vector3(0.45, 0.28, 0.45), 70, 0.2, Palette.GRASS, 0.3)
	var red: Array[Color] = [Color(0.72, 0.16, 0.10), Color(0.85, 0.70, 0.25)]
	kit.leaves(Vector3(0, 0.95, 0), Vector3(0.42, 0.16, 0.42), 20, 0.12, red, 0.4)
	kit.collide_box(&"wood", Vector3(0, 0.28, 0), Vector3(0.75, 0.56, 0.75))


func _rubble() -> void:
	for i in 26:
		var a: float = kit.rng.randf() * TAU
		var r: float = sqrt(kit.rng.randf()) * 1.1
		var size: float = kit.rng.randf_range(0.14, 0.42)
		kit.box(&"stone", Vector3(cos(a) * r, size * 0.35 + (1.1 - r) * 0.18, sin(a) * r), Vector3(size * 1.3, size, size), Palette.STONE.lerp(Palette.STONE_DARK, kit.rng.randf()), 0.0,
			Basis.from_euler(Vector3(kit.rng.randf(), kit.rng.randf() * TAU, kit.rng.randf())), 0.04)
