class_name SaltCircle
extends Node3D
## Круг из соли на земле. Ждёт призрака, ловит его на hold_time секунд и делает материальным,
## а потом выгорает. Создаёт круг только хост: SaltCircle.place(...). Ловит тоже хост.

const RULES: SaltRules = preload("res://game/items/salt/salt_rules.tres")
const SCENE_PATH: String = "res://game/items/salt/salt_circle.tscn"
const SPAWNER_GROUP: StringName = &"salt_circle_spawner"
const SEGMENTS: int = 72
const BAND_WIDTH: float = 0.16
const BAND_HEIGHT: float = 0.018
const GROUND_MASK: int = 1
## Призрак этажом выше или ниже круга не считается.
const HEIGHT_REACH: float = 1.5
const BURN_START: float = 0.35  # в какую долю времени круг начинает таять

## Хост: кого держит. Пока никого, круг просто лежит.
var captive: Banshee
var _held_time: float = 0.0
var _is_burning: bool = false
var _material: ShaderMaterial

@onready var _band: MeshInstance3D = $Band
@onready var _light: OmniLight3D = $Light


## Хост: насыпать круг. null — на этой карте кругам негде лежать.
static func place(tree: SceneTree, position: Vector3) -> SaltCircle:
	var spawner: MultiplayerSpawner = tree.get_first_node_in_group(SPAWNER_GROUP) as MultiplayerSpawner
	if spawner == null or not spawner.is_multiplayer_authority():
		return null
	return spawner.spawn(position) as SaltCircle


func _ready() -> void:
	_material = _band.material_override.duplicate()
	_band.material_override = _material
	_band.mesh = _build_band()
	_light.visible = false


func _physics_process(delta: float) -> void:
	if not multiplayer.is_server():
		return
	if captive == null:
		_catch()
		return
	_held_time += delta
	if _held_time >= RULES.hold_time or not is_instance_valid(captive) or not captive.is_alive():
		queue_free()


func _process(delta: float) -> void:
	if not _is_burning:
		return
	if not multiplayer.is_server():
		_held_time += delta
	var share: float = _held_time / RULES.hold_time
	_material.set_shader_parameter(&"burn", clampf((share - BURN_START) / (1.0 - BURN_START), 0.0, 1.0))
	_light.light_energy = 1.2 * (1.0 - share * 0.6) * randf_range(0.85, 1.0)


func _exit_tree() -> void:
	if multiplayer.is_server() and is_instance_valid(captive):
		captive.release()


## Кого держит другой круг, второй раз не ловим: круг подождёт, пока призрак освободится.
func _catch() -> void:
	for node: Node in get_tree().get_nodes_in_group(Enemy.GROUP):
		var ghost: Banshee = node as Banshee
		if ghost == null or not ghost.is_alive() or ghost.is_trapped() or not _contains(ghost.global_position):
			continue
		captive = ghost
		ghost.trap(global_position)
		_show_burning.rpc()
		return


func _contains(point: Vector3) -> bool:
	var offset: Vector3 = point - global_position
	return absf(offset.y) <= HEIGHT_REACH and Vector2(offset.x, offset.z).length() <= RULES.radius


@rpc("authority", "call_local", "reliable")
func _show_burning() -> void:
	_is_burning = true
	_held_time = 0.0
	_light.visible = true
	create_tween().tween_method(
		func(value: float) -> void: _material.set_shader_parameter(&"glow", value), 0.0, 1.0, 0.25)


## Валик соли по кругу. Каждую точку опускаем на землю, чтобы круг не висел над кочками и ступенями.
func _build_band() -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i: int in SEGMENTS + 1:
		var angle: float = TAU * i / SEGMENTS
		var out := Vector3(cos(angle), 0.0, sin(angle))
		# Рука дрожит: круг не идеально ровный, но концы сходятся.
		var radius: float = RULES.radius + 0.03 * sin(angle * 5.0) + 0.02 * sin(angle * 11.0)
		var ground: float = _ground_height(out * radius)
		for k: int in 3:
			var side: float = (k - 1) * 0.5
			tool.set_uv(Vector2(angle * RULES.radius, side + 0.5))
			tool.set_normal((Vector3.UP + out * side).normalized())
			var lift: float = BAND_HEIGHT if k == 1 else 0.004
			tool.add_vertex(out * (radius + side * BAND_WIDTH) + Vector3.UP * (ground + lift))
	for i: int in SEGMENTS:
		for k: int in 2:
			var a: int = i * 3 + k
			for index: int in [a, a + 3, a + 1, a + 1, a + 3, a + 4]:
				tool.add_index(index)
	return tool.commit()


func _ground_height(offset: Vector3) -> float:
	var from: Vector3 = global_position + offset + Vector3.UP * 0.5
	var query := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN, GROUND_MASK)
	query.exclude = Player.get_all_rids(get_tree())
	var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(query)
	return 0.0 if hit.is_empty() else (hit["position"] as Vector3).y - global_position.y
