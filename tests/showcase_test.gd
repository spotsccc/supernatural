extends Node
## Показы врагов: сценку можно сменить в любой момент, и старая не трогает удалённых врагов.
## Саму ошибку скрипта в журнале ловит run_all.sh.

const FOLDER: String = "res://game/enemies/arena/"
const SHOWCASES: Array[String] = ["enemy_showcase", "strong_showcase"]
const SCENES: int = 4
## Когда меняем сценку: до появления врага, между выстрелами, после смерти.
const TIMES: Array[float] = [0.02, 1.0, 2.6, 3.6, 4.4, 5.3, 6.6, 7.4]
const FULL_TIME: float = 20.0  # самая длинная сценка короче

var _failed: int = 0


func _ready() -> void:
	for showcase: String in SHOWCASES:
		await _test_showcase(showcase)
	print("Показы врагов: %s" % ("всё сошлось" if _failed == 0 else "НЕ СОШЛОСЬ: ошибок %d" % _failed))
	get_tree().quit(mini(_failed, 1))


func _test_showcase(showcase: String) -> void:
	var stage: Node = (load(FOLDER + showcase + ".tscn") as PackedScene).instantiate()
	add_child(stage)
	for scene: int in range(1, SCENES + 1):
		for time: float in TIMES:
			_press(scene)
			await _wait(time)
	# Две клавиши в одном кадре: остаётся один учебный дом, а не два.
	_press(1)
	_press(2)
	await _wait(1.0)
	var arenas: int = stage.get_children().filter(func(node: Node) -> bool: return node is EnemyArena).size()
	if arenas != 1:
		_failed += 1
		print("НЕ СОШЛОСЬ: %s, учебных домов %d, а нужен 1" % [showcase, arenas])
	for scene: int in range(1, SCENES + 1):
		_press(scene)
		await _wait(FULL_TIME)
	stage.queue_free()
	await get_tree().process_frame


func _press(scene: int) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = (KEY_0 + scene) as Key
	event.pressed = true
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds, true, true).timeout
