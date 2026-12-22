class_name SceneReveal
## Показывает только что созданный город по частям, пока игрок видит экран загрузки.
## При первом запуске видеокарта собирает шейдеры всего, что увидела. Если показать город сразу,
## игра замирает на одном кадре на десятки секунд и выглядит зависшей. По частям замирания
## короткие: экран загрузки успевает обновляться, а сеть — отвечать остальным.

## Кадры, в которые успевает появиться экран загрузки.
const FIRST_FRAMES: int = 2
## Кадр дольше этого значит, что видеокарта занята сборкой: следующая часть будет меньше.
const SLOW_FRAME_MS: int = 60
## Клиент ждёт своего персонажа: без его камеры показывать город некому.
const CAMERA_TIMEOUT: float = 60.0

static var is_active: bool = false
## От 0 до 1, для полосы загрузки.
static var progress: float = 1.0


## Скрываем в самой видеокарте, а не через visible: его за это время могут менять игровые скрипты.
static func run(scene: Node) -> void:
	if DisplayServer.get_name() == "headless" or is_active:
		return
	is_active = true
	progress = 0.0
	var tree: SceneTree = scene.get_tree()
	var hidden: Array[Node] = scene.find_children("*", "GeometryInstance3D", true, false)
	for node: Node in hidden:
		RenderingServer.instance_set_visible((node as VisualInstance3D).get_instance(), false)
	for i in FIRST_FRAMES:
		await tree.process_frame
	await _wait_for_camera(scene, tree)
	await _wait_for_workers(tree)
	var shown: int = 0
	var part: int = 1
	while shown < hidden.size():
		for i in mini(part, hidden.size() - shown):
			# Нетипизированная переменная: за эти кадры узел могли удалить.
			var node: Variant = hidden[shown]
			if is_instance_valid(node) and (node as Node).is_inside_tree():
				var instance: VisualInstance3D = node as VisualInstance3D
				RenderingServer.instance_set_visible(instance.get_instance(), instance.is_visible_in_tree())
			shown += 1
		progress = float(shown) / hidden.size()
		var began: int = Time.get_ticks_msec()
		await tree.process_frame
		part = maxi(floori(part / 2.0), 1) if Time.get_ticks_msec() - began > SLOW_FRAME_MS else part * 2
	is_active = false


static func _wait_for_camera(scene: Node, tree: SceneTree) -> void:
	var began: int = Time.get_ticks_msec()
	while is_instance_valid(scene) and scene.is_inside_tree() and scene.get_viewport().get_camera_3d() == null \
			and Time.get_ticks_msec() - began < CAMERA_TIMEOUT * 1000.0:
		await tree.process_frame


## Шейдеры собираются в фоновых потоках по очереди. Пустая задача встаёт в её конец:
## раз она выполнена, всё заказанное раньше уже разобрано, и рисовать можно без долгого ожидания.
static func _wait_for_workers(tree: SceneTree) -> void:
	var task: int = WorkerThreadPool.add_task(func() -> void: pass, true)
	while not WorkerThreadPool.is_task_completed(task):
		await tree.process_frame
	WorkerThreadPool.wait_for_task_completion(task)
