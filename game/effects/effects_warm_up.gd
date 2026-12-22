class_name EffectsWarmUp
## Прогрев эффектов попадания. Видеокарта собирает шейдеры эффекта, когда видит его впервые:
## без прогрева первый удар по врагу замораживал игру на несколько секунд.
## Поэтому за чёрным экраном один раз играем все эффекты по-настоящему, теми же функциями.
## Там же показываем то, что впервые появляется позже: факел, сильных врагов, круг из соли и Тьму.

const CRUMBLE_TIME: float = 0.3
const MODELS: Array[PackedScene] = [
	preload("res://game/enemies/banshee/banshee_model.tscn"), preload("res://game/enemies/golem/golem.glb"),
]

## Собранный шейдер живёт, пока жив хоть один такой материал. Материалы частиц у каждого
## эффекта свои и исчезают вместе с ним, поэтому по одному оставляем до конца игры.
static var _kept: Array[Material] = []


## stage — место перед камерой. Всё, что эффекты крепят к телу врага, крепится к нему.
static func play(stage: Node3D) -> void:
	# Эффекты создаются в текущей сцене. В части тестов её нет.
	if stage.get_tree().current_scene == null:
		return
	var point: Vector3 = stage.global_position
	var away: Vector3 = -stage.global_basis.z
	HitEffects.kill(stage, point, away, stage)
	HitEffects.burst(stage, point, away)
	AshEffects.wisp(stage, point, away)
	AshEffects.burn(stage, point, away, stage, 1.0)
	for is_rising: bool in [false, true]:
		AshEffects.crumble(stage, CRUMBLE_TIME, is_rising)
	GolemEffects.slap(stage, point, away, stage)
	GolemEffects.slam(stage, point)
	_show_night(stage)


## Эти копии прячет и хранит тот, кто дал stage: без них Godot выбросил бы собранные шейдеры.
static func _show_night(stage: Node3D) -> void:
	for scene: PackedScene in MODELS:
		stage.add_child(scene.instantiate())
	var torch: Node3D = (load("res://game/player/torch/torch_view.tscn") as PackedScene).instantiate()
	torch.visible = true
	stage.add_child(torch)
	var salt: Node3D = (load(SaltCircle.SCENE_PATH) as PackedScene).instantiate()
	salt.process_mode = Node.PROCESS_MODE_DISABLED  # ловить призрака этому кругу нельзя
	stage.add_child(salt)
	for veil: Node in stage.get_tree().current_scene.find_children("DarkVeil", "MeshInstance3D", true, false):
		var copy: MeshInstance3D = veil.duplicate() as MeshInstance3D
		copy.set_script(null)
		copy.visible = true
		stage.add_child(copy)


## Убрать всё, что наиграли, пока экран ещё чёрный.
static func clean_up(tree: SceneTree) -> void:
	# После перезапуска материалы уже есть, второй набор только занимал бы память.
	if _kept.is_empty():
		for node: Node in tree.get_nodes_in_group(HitEffects.GROUP):
			var particles: GPUParticles3D = node as GPUParticles3D
			if particles != null:
				_kept.append(particles.process_material)
	HitEffects.clear(tree)
