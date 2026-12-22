class_name SceneReveal
## Показывает только что созданный город по частям, пока игрок видит экран загрузки.
## При первом запуске видеокарта собирает шейдеры всего, что есть в сцене. Город целиком замораживал
## один кадр на минуту, и игра выглядела зависшей. По частям замирания короткие: экран загрузки
## успевает обновляться, а сеть — отвечать остальным.

## Кадры, в которые успевает появиться экран загрузки.
const FIRST_FRAMES: int = 2
const FIRST_LAUNCH_MS: int = 2000
## Кадр дольше этого значит, что видеокарта занята сборкой: следующая часть будет меньше.
const SLOW_FRAME_MS: int = 60
## Клиент ждёт своего персонажа: без его камеры показывать город некому.
const CAMERA_TIMEOUT: float = 60.0
## Столько рабочий поток ждёт остальных на перекличке. Дольше нельзя: они нужны и самой игре.
const ROLL_CALL_MS: int = 15
const ROLL_CALL_PAUSE: float = 0.1
## На случай, если перекличка так и не соберётся: игра важнее гладкой загрузки.
## Одного раза достаточно: значит, здесь потоки вместе не собрать, и больше не ждём вовсе.
const WORKERS_TIMEOUT: float = 120.0

static var is_active: bool = false
## От 0 до 1, для полосы загрузки.
static var progress: float = 1.0
## Шейдеры собирались заметно долго: значит, это первый запуск на этом компьютере.
static var _is_first_launch: bool = false
static var _can_wait: bool = true


## Одной невидимости мало: шейдеры движок собирает и для скрытых предметов. Поэтому на время
## отнимаем у них саму сетку, прямо в видеокарте. Узлы об этом не знают, и игровые скрипты не мешают.
static func run(scene: Node) -> void:
	if DisplayServer.get_name() == "headless" or is_active:
		return
	is_active = true
	progress = 0.0
	var tree: SceneTree = scene.get_tree()
	var waiting: Array[Node] = scene.find_children("*", "GeometryInstance3D", true, false)
	for node: Node in waiting:
		_hold(node)
	# Игроки, враги и вещи появляются в городе чуть позже него самого.
	var on_added: Callable = func(node: Node) -> void:
		if node is GeometryInstance3D:
			_hold(node)
			waiting.append(node)
	tree.node_added.connect(on_added)
	var asked: int = Time.get_ticks_msec()
	await _build_in_background(tree)
	_is_first_launch = _can_wait and Time.get_ticks_msec() - asked > FIRST_LAUNCH_MS
	await _wait_for_camera(scene, tree)
	var shown: int = 0
	var part: int = 1
	while shown < waiting.size():
		for i in mini(part, waiting.size() - shown):
			# Нетипизированная переменная: за эти кадры узел могли удалить.
			var node: Variant = waiting[shown]
			if is_instance_valid(node):
				_show(node as GeometryInstance3D)
			shown += 1
		progress = float(shown) / waiting.size()
		var began: int = Time.get_ticks_msec()
		await tree.process_frame
		part = maxi(floori(part / 2.0), 1) if Time.get_ticks_msec() - began > SLOW_FRAME_MS else part * 2
	tree.node_added.disconnect(on_added)
	is_active = false


static func _hold(node: Node) -> void:
	RenderingServer.instance_set_base((node as GeometryInstance3D).get_instance(), RID())


## Вместе с сеткой видеокарта забывает всё, что к ней относилось: материалы, скелет, мимику.
static func _show(node: GeometryInstance3D) -> void:
	var instance: RID = node.get_instance()
	RenderingServer.instance_set_base(instance, node.get_base())
	var body: MeshInstance3D = node as MeshInstance3D
	if body == null or body.mesh == null:
		return
	for surface in body.get_surface_override_material_count():
		var material: Material = body.get_surface_override_material(surface)
		if material != null:
			RenderingServer.instance_set_surface_override_material(instance, surface, material.get_rid())
	for shape in body.get_blend_shape_count():
		RenderingServer.instance_set_blend_shape_weight(instance, shape, body.get_blend_shape_value(shape))
	var skin: SkinReference = body.get_skin_reference()
	if skin != null:
		RenderingServer.instance_attach_skeleton(instance, skin.get_skeleton())


## Для прогрева эффектов: они появляются по одному, и у каждого свои шейдеры.
static func show_part(tree: SceneTree) -> void:
	if _is_first_launch:
		await _build_in_background(tree)
	await tree.process_frame


## Пока шейдеры собираются в фоне, трёхмерную картинку не просим: она ждала бы их в одном кадре.
static func _build_in_background(tree: SceneTree) -> void:
	tree.root.disable_3d = true
	for i in FIRST_FRAMES:
		await tree.process_frame
	await _wait_for_workers(tree)
	tree.root.disable_3d = false


static func _wait_for_camera(scene: Node, tree: SceneTree) -> void:
	var began: int = Time.get_ticks_msec()
	while is_instance_valid(scene) and scene.is_inside_tree() and tree.root.get_camera_3d() == null \
			and Time.get_ticks_msec() - began < CAMERA_TIMEOUT * 1000.0:
		await tree.process_frame


## Шейдеры собирают рабочие потоки движка, и спросить у них, закончили ли они, нельзя.
## Поэтому устраиваем перекличку: если все потоки разом откликнулись, ни один не занят сборкой.
static func _wait_for_workers(tree: SceneTree) -> void:
	var count: int = OS.get_processor_count()
	var began: int = Time.get_ticks_msec()
	while _can_wait:
		var call := RollCall.new(count)
		var group: int = WorkerThreadPool.add_group_task(call.answer, count, count, true)
		while not WorkerThreadPool.is_group_task_completed(group):
			await tree.process_frame
		WorkerThreadPool.wait_for_group_task_completion(group)
		if call.is_full:
			return
		_can_wait = Time.get_ticks_msec() - began < WORKERS_TIMEOUT * 1000.0
		await tree.create_timer(ROLL_CALL_PAUSE).timeout


class RollCall:
	var is_full: bool = false
	var _count: int
	var _present: int = 0
	var _mutex := Mutex.new()

	func _init(count: int) -> void:
		_count = count

	func answer(_index: int) -> void:
		_mutex.lock()
		_present += 1
		is_full = is_full or _present == _count
		_mutex.unlock()
		var until: int = Time.get_ticks_msec() + ROLL_CALL_MS
		while not is_full and Time.get_ticks_msec() < until:
			OS.delay_usec(500)
		_mutex.lock()
		_present -= 1
		_mutex.unlock()
