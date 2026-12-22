class_name Night
extends Node3D
## Ночь в церкви. Лежит в корне города один раз, с нулевым положением.
## По меткам города ставит алтарь, флаконы, точило и колокол, запускает волны
## и решает, чем закончился забег.

const ALTAR_SCENE: PackedScene = preload("res://game/night/props/altar.tscn")
const HOLY_WATER_SCENE: PackedScene = preload("res://game/night/props/holy_water.tscn")
const WHETSTONE_SCENE: PackedScene = preload("res://game/night/props/whetstone.tscn")
const BELL_SCENE: PackedScene = preload("res://game/night/props/bell.tscn")

## Нет, пока город не расставил метки, и на картах без церкви.
var altar: Altar

@onready var waves: WaveDirector = $WaveDirector


func _ready() -> void:
	RunState.phase_changed.connect(_on_phase_changed)
	# Город может создавать метки в своём _ready, а он выполняется после нашего.
	_place_props.call_deferred()


func _physics_process(_delta: float) -> void:
	if multiplayer.is_server():
		check_outcome()


## Хост. Рассвет по таймеру объявляет сам RunState.
func check_outcome() -> void:
	if RunState.phase == RunState.Phase.LOBBY or RunState.phase == RunState.Phase.RESULTS:
		return
	var players: Array[Node3D] = NightPlayers.get_all(get_tree())
	if not players.is_empty() and not players.any(NightPlayers.is_standing):
		RunState.finish(RunState.Outcome.DEFEAT)
	elif altar == null or not RunState.is_night():
		return  # днём алтарь никто не гасит, и пустая церковь ничего не решает
	elif altar.get_lit_count() == 0:
		RunState.finish(RunState.Outcome.DEFEAT)
	elif waves.is_night_cleared():
		RunState.finish(RunState.Outcome.VICTORY)


func _on_phase_changed(phase: RunState.Phase) -> void:
	if multiplayer.is_server() and altar != null and RunState.is_night():
		waves.begin_wave(phase - RunState.Phase.WAVE_1)


## Имена одинаковы у всех игроков: по ним находят друг друга сетевые вызовы.
func _place_props() -> void:
	altar = _place(ALTAR_SCENE, &"altar", "Altar") as Altar
	_place(HOLY_WATER_SCENE, &"holy_water", "HolyWater")
	_place(WHETSTONE_SCENE, &"whetstone", "Whetstone")
	_place(BELL_SCENE, &"bell", "Bell")
	if altar == null:
		push_warning("На карте нет метки altar: ночь не начнётся")
	else:
		waves.altar_position = altar.global_position


## Ставит сцену на каждую метку группы. Возвращает первую.
func _place(scene: PackedScene, group: StringName, base_name: String) -> Node3D:
	var first: Node3D
	var markers: Array[Node] = get_tree().get_nodes_in_group(group)
	for i in markers.size():
		var prop: Node3D = scene.instantiate()
		prop.name = "%s%d" % [base_name, i]
		add_child(prop)
		prop.global_transform = (markers[i] as Node3D).global_transform
		if first == null:
			first = prop
	return first
