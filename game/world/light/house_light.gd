class_name HouseLight
extends Node3D
## Свет, который всё-таки попадает в заколоченный дом: лучи сквозь щели в досках и столб света
## под проломом в крыше. Пятна на полу рисует само солнце, здесь видимый в пыли луч.
## Считается у каждого игрока и только рядом с камерой.

const SHAFT_MATERIAL: ShaderMaterial = preload("res://game/world/light/shaft.tres")
const SKY_COLOR := Color(0.8, 0.88, 1.0)
const GLOW: float = 0.16
const WALL_MASK: int = 1
## Дальше этого расстояния лучей не видно, и дом их не считает.
const VISIBLE_DISTANCE: float = 40.0
const UPDATE_TIME: float = 0.25
## Лучи строятся заново, когда солнце сдвинулось на столько градусов.
const SUN_STEP: float = 1.5
const MAX_LENGTH: float = 9.0
## Лучи короче упираются в откос окна, показывать нечего.
const MIN_LENGTH: float = 0.7
## Сколько света держится в пыли: у луча солнца и у света с неба.
const SUN_DUST: float = 0.032
const SKY_DUST: float = 0.035
## Лампа висит на чердаке под дырой, поэтому края пятна режет сам пролом в потолке.
const LAMP_HEIGHT: float = 2.2

@export_group("Записано сборщиком")
## Щели в досках: X вдоль окна, Z наружу, ширина и высота в масштабе.
@export var gaps: Array[Transform3D] = []
## Проломы в потолке: размеры в масштабе X и Z.
@export var roof_holes: Array[Transform3D] = []

var _left: float = 0.0
var _built_for := Vector3.ZERO
var _sun_shafts := MeshInstance3D.new()
var _sky_shafts := MeshInstance3D.new()
var _lamps: Array[SpotLight3D] = []


func _ready() -> void:
	for shafts: MeshInstance3D in [_sun_shafts, _sky_shafts]:
		shafts.material_override = SHAFT_MATERIAL.duplicate()
		shafts.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		shafts.visible = false
		add_child(shafts)
	for hole: Transform3D in roof_holes:
		var lamp := SpotLight3D.new()
		lamp.position = hole.origin + Vector3.UP * LAMP_HEIGHT
		lamp.rotation.x = -PI * 0.5
		lamp.light_color = SKY_COLOR
		lamp.light_specular = 0.2
		lamp.spot_range = 9.0
		lamp.spot_angle = 24.0
		lamp.spot_attenuation = 0.6
		lamp.shadow_enabled = true
		lamp.distance_fade_enabled = true
		lamp.distance_fade_begin = VISIBLE_DISTANCE - 12.0
		lamp.distance_fade_shadow = VISIBLE_DISTANCE - 12.0
		lamp.distance_fade_length = 10.0
		lamp.visible = false
		add_child(lamp)
		_lamps.append(lamp)
		# Отсвет от пола: вокруг пятна чуть проступают мебель и стены.
		var glow := OmniLight3D.new()
		glow.position = Vector3.FORWARD * (LAMP_HEIGHT + 2.0)
		glow.light_color = SKY_COLOR.lerp(Color(0.8, 0.6, 0.4), 0.5)
		glow.light_energy = GLOW
		glow.light_specular = 0.0
		glow.omni_range = 5.5
		glow.distance_fade_enabled = true
		glow.distance_fade_begin = VISIBLE_DISTANCE - 12.0
		lamp.add_child(glow)


func _physics_process(delta: float) -> void:
	_left -= delta
	if _left > 0.0:
		return
	_left = UPDATE_TIME
	var camera: Camera3D = get_viewport().get_camera_3d()
	var mood: LightMood = DayNight.shown
	var is_near: bool = camera != null and mood != null \
			and camera.global_position.distance_to(global_position) < VISIBLE_DISTANCE
	_sun_shafts.visible = is_near and mood.light_energy > 0.01
	_sky_shafts.visible = is_near and mood.roof_light > 0.01
	for lamp: SpotLight3D in _lamps:
		lamp.visible = _sky_shafts.visible
		if lamp.visible:
			lamp.light_energy = mood.roof_light
	if not is_near:
		return
	_tint(_sun_shafts, mood.light_color, mood.light_energy * SUN_DUST)
	_tint(_sky_shafts, SKY_COLOR, mood.roof_light * SKY_DUST)
	var to_sun: Vector3 = mood.get_direction_to_light()
	if _built_for == Vector3.ZERO or rad_to_deg(_built_for.angle_to(to_sun)) > SUN_STEP:
		_built_for = to_sun
		_sun_shafts.mesh = _build_sun_shafts(to_sun)
		if _sky_shafts.mesh == null:
			_sky_shafts.mesh = _build_sky_shafts()


func _tint(shafts: MeshInstance3D, color: Color, power: float) -> void:
	var material: ShaderMaterial = shafts.material_override
	material.set_shader_parameter(&"color", color)
	material.set_shader_parameter(&"power", power)


## Луч есть, только если щель смотрит на солнце и её не закрывает соседний дом.
func _build_sun_shafts(to_sun: Vector3) -> Mesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var count: int = 0
	for gap: Transform3D in gaps:
		var place: Transform3D = global_transform * gap
		var out: Vector3 = place.basis.z.normalized()
		if out.dot(to_sun) < 0.15 or _cast(place.origin + out * 0.15, to_sun, 60.0) < 60.0:
			continue
		var length: float = _cast(place.origin - out * 0.05, -to_sun, MAX_LENGTH)
		if length < MIN_LENGTH:
			continue
		_add_shaft(tool, gap.origin, gap.basis.x, gap.basis.y, global_basis.inverse() * -to_sun * length, 1.0)
		count += 1
	return tool.commit() if count > 0 else null


func _build_sky_shafts() -> Mesh:
	if roof_holes.is_empty():
		return null
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for hole: Transform3D in roof_holes:
		var length: float = _cast(global_transform * hole.origin, Vector3.DOWN, MAX_LENGTH)
		_add_shaft(tool, hole.origin, hole.basis.x, hole.basis.z, Vector3.DOWN * length, 1.45)
	return tool.commit()


## Четыре грани от отверстия вдоль луча. UV.y — путь от отверстия, UV.x — поперёк грани.
func _add_shaft(tool: SurfaceTool, center: Vector3, side: Vector3, up: Vector3, along: Vector3, spread: float) -> void:
	var corners: Array[Vector3] = [(-side - up) * 0.5, (side - up) * 0.5, (side + up) * 0.5, (up - side) * 0.5]
	for i in 4:
		var a: Vector3 = corners[i]
		var b: Vector3 = corners[(i + 1) % 4]
		var points: Array[Vector3] = [center + a, center + b, center + along + b * spread, center + along + a * spread]
		var uvs: Array[Vector2] = [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]
		for k: int in [0, 1, 2, 0, 2, 3]:
			tool.set_uv(uvs[k])
			tool.add_vertex(points[k])


## Сколько метров луч летит до стены или мебели.
func _cast(from: Vector3, direction: Vector3, length: float) -> float:
	var query := PhysicsRayQueryParameters3D.create(from, from + direction * length, WALL_MASK)
	query.exclude = Player.get_all_rids(get_tree())
	var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(query)
	return length if hit.is_empty() else from.distance_to(hit.position)
