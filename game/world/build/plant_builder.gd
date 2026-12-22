class_name PlantBuilder
## Деревья, трава и цветы. Каждое растение — одна сетка, размножает её MultiMesh.


## Лиственное дерево: кривой ствол, ветви и облака листьев.
static func leafy(seed_value: int, leaves: int, leaf_size: float) -> ArrayMesh:
	var kit := MeshKit.new(seed_value)
	var base := Vector3(0, -0.2, 0)
	var lean := Vector3(kit.rng.randf_range(-0.25, 0.25), 1.0, kit.rng.randf_range(-0.25, 0.25))
	var width: float = 0.34
	var joints: Array[Vector3] = [base]
	for i in 4:
		var next: Vector3 = joints[-1] + (lean + Vector3(kit.rng.randf_range(-0.3, 0.3), 0, kit.rng.randf_range(-0.3, 0.3))) * 0.85
		_limb(kit, joints[-1], next, width, width * 0.78)
		width *= 0.78
		joints.append(next)
	var clusters: Array[Vector3] = [joints[-1] + Vector3(0, 0.9, 0)]
	for i in 7:
		var angle: float = TAU * i / 7.0 + kit.rng.randf_range(-0.3, 0.3)
		var from: Vector3 = joints[2 + i % 3]
		var reach: float = kit.rng.randf_range(1.1, 1.9)
		var middle: Vector3 = from + Vector3(cos(angle) * reach * 0.6, reach * 0.35, sin(angle) * reach * 0.6)
		var end: Vector3 = from + Vector3(cos(angle) * reach, reach * kit.rng.randf_range(0.6, 1.0), sin(angle) * reach)
		_limb(kit, from, middle, 0.12, 0.08)
		_limb(kit, middle, end, 0.08, 0.04)
		clusters.append(end)
	for cluster: Vector3 in clusters:
		var size := Vector3(1.15, 0.8, 1.15) * kit.rng.randf_range(0.8, 1.2)
		kit.leaves(cluster, size, int(leaves / float(clusters.size())), leaf_size, Palette.LEAVES, 0.8)
	return kit.build_combined()


static func _limb(kit: MeshKit, from: Vector3, to: Vector3, bottom: float, top: float) -> void:
	var along: Vector3 = (to - from).normalized()
	var side: Vector3 = along.cross(Vector3.FORWARD).normalized()
	kit.cylinder(&"wood", from, from.distance_to(to) + 0.03, bottom, top, 6, Palette.TIMBER.lightened(0.05), 1.0, Basis(side, along, side.cross(along)))


## Ель: ярусы свисающих лап вокруг ствола.
static func pine(seed_value: int, height: float) -> ArrayMesh:
	var kit := MeshKit.new(seed_value)
	kit.cylinder(&"wood", Vector3(0, -0.2, 0), height * 0.95, 0.24, 0.04, 6, Palette.TIMBER)
	var tiers: int = 9
	for i in tiers:
		var part: float = float(i) / tiers
		var y: float = height * (0.17 + 0.8 * part)
		var radius: float = lerpf(height * 0.25, 0.25, part)
		var boughs: int = 9 - int(part * 4.0)
		for k in boughs:
			var angle: float = TAU * (k + 0.5 * (i % 2)) / boughs + kit.rng.randf_range(-0.15, 0.15)
			var out := Vector3(cos(angle), 0, sin(angle))
			var across := Vector3(-out.z, 0, out.x) * radius * 0.42
			var tip: Vector3 = out * radius * kit.rng.randf_range(0.85, 1.15) + Vector3(0, y - radius * 0.42, 0)
			var root := Vector3(0, y + height * 0.07, 0)
			var bend: Vector3 = out * radius * 0.55 + Vector3(0, y - radius * 0.02, 0)
			var color: Color = kit.vary(Palette.PINE[kit.rng.randi() % 2]).lerp(Color.BLACK, 0.18 * (1.0 - part))
			kit.triangle(&"foliage", root, bend + across, bend - across, color, 0.2)
			kit.triangle(&"foliage", tip, bend - across, bend + across, color.lightened(0.05), 0.5)
	return kit.build_combined()


static func bush(seed_value: int) -> ArrayMesh:
	var kit := MeshKit.new(seed_value)
	for i in 4:
		var angle: float = TAU * i / 4.0
		kit.leaves(Vector3(cos(angle) * 0.4, 0.45, sin(angle) * 0.4), Vector3(0.6, 0.5, 0.6), 60, 0.26, Palette.IVY, 0.35)
	return kit.build_combined()


## Пучок травы. Травинка — сужающаяся полоска с изгибом.
static func grass(seed_value: int, blades: int, height: float) -> ArrayMesh:
	var kit := MeshKit.new(seed_value)
	kit.tint = 0.16
	for i in blades:
		var angle: float = kit.rng.randf() * TAU
		var spot := Vector3(cos(angle), 0, sin(angle)) * kit.rng.randf_range(0.0, 0.22)
		var lean := Vector3(cos(angle), 0, sin(angle)) * kit.rng.randf_range(0.05, 0.3)
		var side: Vector3 = Vector3(-sin(angle), 0, cos(angle)) * kit.rng.randf_range(0.012, 0.024)
		var tall: float = height * kit.rng.randf_range(0.55, 1.15)
		var color: Color = kit.vary(Palette.GRASS[kit.rng.randi() % 3])
		var middle: Vector3 = spot + lean * 0.35 + Vector3(0, tall * 0.55, 0)
		kit.quad(&"foliage", spot - side, spot + side, middle + side * 0.8, middle - side * 0.8, color.darkened(0.12), 0.15)
		kit.triangle(&"foliage", middle - side * 0.8, middle + side * 0.8, spot + lean + Vector3(0, tall, 0), color, 0.7)
	return kit.build_combined()


static func flowers(seed_value: int, petals: Color) -> ArrayMesh:
	var kit := MeshKit.new(seed_value)
	for i in 5:
		var spot := Vector3(kit.rng.randf_range(-0.25, 0.25), 0, kit.rng.randf_range(-0.25, 0.25))
		var top: Vector3 = spot + Vector3(kit.rng.randf_range(-0.05, 0.05), kit.rng.randf_range(0.25, 0.45), kit.rng.randf_range(-0.05, 0.05))
		var side := Vector3(0.008, 0, 0.004)
		kit.quad(&"foliage", spot - side, spot + side, top + side, top - side, Palette.GRASS[2], 0.4)
		for k in 5:
			var a: float = TAU * k / 5.0
			var out := Vector3(cos(a), 0.25, sin(a)) * 0.055
			var across := Vector3(-sin(a), 0, cos(a)) * 0.028
			kit.quad(&"foliage", top, top + out * 0.6 - across, top + out, top + out * 0.6 + across, kit.vary(petals), 0.5)
	return kit.build_combined()
