extends Node3D
## Снимок города без игры, чтобы смотреть на правки вида:
## godot --path . --write-movie кадр.png --quit-after 6 res://game/world/build/shot.tscn -- <сцена> <фаза> <x,y,z камеры> <x,y,z куда> [зерно] [угол]
## фаза: day, dusk, night.

const PHASES: Dictionary[String, RunState.Phase] = {
	"day": RunState.Phase.LOBBY, "dusk": RunState.Phase.DUSK, "night": RunState.Phase.WAVE_2,
}


func _ready() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	RunState.phase = PHASES[args[1]]
	RunState.set_process(false)
	RunState.phase_time = 30.0
	RunState.night_time = 60.0
	RunState.run_seed = int(args[4]) if args.size() > 4 else 1
	var scene: Node = (load(args[0]) as PackedScene).instantiate()
	add_child(scene)
	if scene.find_child("DayNight", true, false) == null:
		add_child((load("res://game/world/light/day_night.tscn") as PackedScene).instantiate())
		var ground := MeshInstance3D.new()
		var plane := PlaneMesh.new()
		plane.size = Vector2(200, 200)
		var material := StandardMaterial3D.new()
		material.albedo_color = Color(0.45, 0.42, 0.22)
		plane.material = material
		ground.mesh = plane
		if args[3].begins_with("0,") and not "in" in args:
			add_child(ground)
	for player: Node in get_tree().get_nodes_in_group(&"players"):
		player.queue_free()
	var camera := Camera3D.new()
	camera.fov = float(args[5]) if args.size() > 5 else 70.0
	add_child(camera)
	camera.look_at_from_position(_vector(args[2]), _vector(args[3]))
	camera.make_current()


func _vector(text: String) -> Vector3:
	var parts: PackedFloat64Array = text.split_floats(",")
	return Vector3(parts[0], parts[1], parts[2])
