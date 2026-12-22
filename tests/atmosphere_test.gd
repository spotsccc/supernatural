extends Node3D
## Проверка темноты и тишины: окна заколочены, в дома попадают лучи, ночью нет луны, а спящего
## слышно в комнате и только вплотную через стену.
## godot --headless --fixed-fps 60 --path . res://tests/atmosphere_test.tscn

const TOWN: PackedScene = preload("res://game/world/town.tscn")
const DAY_NIGHT: PackedScene = preload("res://game/world/light/day_night.tscn")
const ZOMBIE: PackedScene = preload("res://game/enemies/zombie/zombie.tscn")
const EYE: float = 1.62

var _failed: int = 0
var _camera := Camera3D.new()


func _ready() -> void:
	add_child(_camera)
	_camera.make_current()
	await _test_houses()
	_test_night_light()
	await _test_breath()
	print("Атмосфера: ", "всё сошлось" if _failed == 0 else "ошибок %d" % _failed)
	get_tree().quit(mini(_failed, 1))


func _test_houses() -> void:
	var town: Town = TOWN.instantiate()
	add_child(town)
	town.get_node(^"Enemies").process_mode = Node.PROCESS_MODE_DISABLED
	await get_tree().physics_frame
	await get_tree().physics_frame
	var plans: Dictionary[String, Dictionary] = HousePlans.all()
	var lit_houses: int = 0
	for interior: HouseInterior in town.get_interiors():
		var house: House = interior.get_house()
		var plan: Dictionary = plans[house.scene_file_path.get_file().get_basename()]
		for level: int in plan.levels:
			for opening: Dictionary in plan.levels[level].openings:
				if opening.kind == "window":
					_check("%s: окно %s заколочено" % [interior.title, opening.p], _is_window_shut(house, plan, level, opening), true)
		_camera.global_position = house.global_position + Vector3.UP * 2.0
		_camera.make_current()
		await _wait(0.6)
		var light: HouseLight = house.get_node(^"Light")
		var shafts: Array[Node] = light.find_children("*", "MeshInstance3D", false, false)
		var has_sun: bool = (shafts[0] as MeshInstance3D).mesh != null
		var has_sky: bool = (shafts[1] as MeshInstance3D).mesh != null
		_check("%s: под проломом столб света" % interior.title, has_sky, plan.has("roof_holes"))
		lit_houses += int(has_sun or has_sky)
	_check("свет пробивается почти в каждый дом", lit_houses >= town.get_interiors().size() - 1, true)
	town.free()


## Взгляд из комнаты сквозь середину окна упирается в доски.
func _is_window_shut(house: House, plan: Dictionary, level: int, opening: Dictionary) -> bool:
	var size: Vector2 = plan.size
	var along_x: bool = absf(absf(opening.p.y) - size.y * 0.5) < 0.05
	var out := Vector3(0, 0, signf(opening.p.y)) if along_x else Vector3(signf(opening.p.x), 0, 0)
	var middle := Vector3(opening.p.x, HouseBuilder.level_y(level) + opening.y + opening.h * 0.5, opening.p.y)
	var query := PhysicsRayQueryParameters3D.create(house.to_global(middle), house.to_global(middle + out * 1.2), 1)
	return not get_world_3d().direct_space_state.intersect_ray(query).is_empty()


func _test_night_light() -> void:
	var sky: DayNight = DAY_NIGHT.instantiate()
	add_child(sky)
	RunState.phase = RunState.Phase.WAVE_2
	RunState.night_time = 60.0
	sky.apply(sky._current())
	_check("ночью луна не светит", (sky.get_node(^"Sun") as Light3D).visible, false)
	_check("Тьма стоит у стен церкви", DayNight.shown.dark_distance, 0.0)
	RunState.phase = RunState.Phase.DUSK
	var previous: float = INF
	for part: float in [0.1, 0.4, 0.7, 1.0]:
		RunState.phase_time = RunState.TIMINGS.dusk * part
		var mood: LightMood = sky._current()
		_check("на закате Тьма подступает", mood.dark_distance < previous, true)
		previous = mood.dark_distance
	RunState.reset()
	_check("днём Тьмы нет", sky._current().dark_density, 0.0)
	sky.free()


func _test_breath() -> void:
	var rules: EnemyRules = SleepBreath.RULES
	var wall := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.16, 4.0, 20.0)
	shape.shape = box
	wall.add_child(shape)
	add_child(wall)
	var enemy: WalkingEnemy = ZOMBIE.instantiate()
	enemy.state = Enemy.State.SLEEPING
	enemy.position = Vector3(1.0, 0.0, 0.0)
	add_child(enemy)
	enemy.set_physics_process(false)
	var voice: EnemyVoice = enemy.find_children("*", "EnemyVoice", true, false)[0]
	_camera.global_position = Vector3(6.0, EYE, 0.0)
	await _wait(2.0)
	_check("в той же комнате слышно", voice.volume_db, 0.0)
	_camera.global_position = Vector3(-4.0, EYE, 0.0)
	await _wait(2.0)
	_check("через стену издали не слышно", voice.volume_db, SleepBreath.SILENCE_DB)
	_camera.global_position = Vector3(-0.5, EYE, 0.0)
	await _wait(2.0)
	_check("вплотную к стене слышно", voice.volume_db, rules.breath_wall_db)
	_camera.global_position.z = -1.6
	for i in 48:
		_camera.global_position.z += 4.0 / 60.0
		await get_tree().physics_frame
	_check("свои шаги глушат дыхание за стеной", voice.volume_db < -40.0, true)
	enemy.state = Enemy.State.HUNTING
	_check("проснувшийся звучит в полный голос", [voice.volume_db, voice.max_distance], [0.0, 40.0])


func _wait(seconds: float) -> void:
	for i in roundi(seconds * Engine.physics_ticks_per_second):
		await get_tree().physics_frame


func _check(name_of_check: String, actual: Variant, expected: Variant) -> void:
	if actual != expected:
		_failed += 1
		printerr("НЕ СОШЛОСЬ: %s: получили %s, ждали %s" % [name_of_check, actual, expected])
