extends "res://game/enemies/arena/enemy_showcase.gd"
## Показ банши, круга из соли и флеш-голема: четыре сценки, клавиши 1–4.
## Для съёмки номер передаётся после «--», как в enemy_showcase.gd.

const BANSHEE: PackedScene = preload("res://game/enemies/banshee/banshee.tscn")
const GOLEM: PackedScene = preload("res://game/enemies/golem/golem.tscn")
const FAR_ALTAR := Vector3(0.0, 0.0, 60.0)


func _play_scene(scene: int, take: int) -> void:
	match scene:
		1: await _play_wall_and_scream(take)
		2: await _play_salt(take)
		3: await _play_golem(take)
		4: await _play_golem_deaths(take)


func _play_wall_and_scream(take: int) -> void:
	_look_from(Vector3(5.2, 1.9, 10.2), Vector3(1.9, 1.2, 4.6))
	_caption.text = "Банши плывёт к алтарю сквозь стены"
	var ghost: Banshee = _arena.spawn(BANSHEE, Vector3(2.0, 0, 3.2), S.HUNTING)
	ghost.start_night(FAR_ALTAR)
	await _wait(3.5)
	if take != _take:
		return
	_add_dummy(Vector3(2.0, 0, 11.2))
	_caption.text = "Увидела игрока: милое лицо становится безумным"
	await _wait(0.25)
	if take != _take:
		return
	_look_from(ghost.global_position + Vector3(0.45, 1.75, 1.5), ghost.global_position + Vector3(0.0, 1.62, 0.0))
	await _wait(1.35)
	if take != _take:
		return
	_look_from(Vector3(4.9, 1.7, 11.9), Vector3(2.0, 1.2, 9.6))
	await _wait(3.8)


func _play_salt(take: int) -> void:
	_arena.add_child(_make_salt_place())
	_look_from(Vector3(2.3, 1.7, 10.6), Vector3(-0.3, 1.1, 7.8))
	_add_dummy(Vector3(-2.6, 0, 13.4))
	var ghost: Banshee = _arena.spawn(BANSHEE, Vector3(0, 0, 7.2), S.HUNTING)
	_caption.text = "Обычные пули и топор проходят насквозь"
	await _wait(2.4)
	if take != _take:
		return
	for i: int in 3:
		_shoot(ghost, "Chest", 25.0, DamageInfo.Source.REVOLVER)
		await _wait(0.45)
		if take != _take:
			return
	SaltCircle.place(get_tree(), Vector3(0, 0, 9.6))
	_caption.text = "Круг из соли держит её 8 секунд, и в нём ранит всё"
	_look_from(Vector3(3.6, 2.2, 12.2), Vector3(-0.1, 0.9, 9.0))
	ghost.start_night(FAR_ALTAR)
	await _wait(2.6)
	if take != _take:
		return
	for i: int in 3:
		_shoot(ghost, "Chest", 60.0, DamageInfo.Source.AXE)
		await _wait(0.7)
		if take != _take:
			return
	ghost.death_variant = 0
	_caption.text = "Смерть первая: прогорает в пепел"
	_shoot(ghost, "Chest", 999.0, DamageInfo.Source.AXE)
	await _wait(3.9)
	if take != _take:
		return
	_caption.text = "Смерть вторая: её уносит вверх (освящённый патрон)"
	var second: Banshee = _arena.spawn(BANSHEE, Vector3(0.6, 0, 9.2), S.HUNTING)
	second.death_variant = 1
	await _wait(2.5)
	if take != _take:
		return
	_shoot(second, "Head", 999.0, DamageInfo.Source.RIFLE, true)
	await _wait(3.8)


func _play_golem(take: int) -> void:
	_look_from(Vector3(-0.3, 1.8, 10.4), Vector3(-1.9, 1.5, 6.4))
	var golem: Golem = _arena.spawn(GOLEM, Vector3(-2.0, 0, 6.4), S.HUNTING, 0.4)
	_caption.text = "Флеш-голем"
	await _wait(3.3)
	if take != _take:
		return
	_caption.text = "Револьвер и дробовик: мокрый шлепок, крови нет"
	for i: int in 3:
		_shoot(golem, "Stomach" if i == 1 else "Chest", 25.0, DamageInfo.Source.REVOLVER)
		await _wait(0.5)
		if take != _take:
			return
	_caption.text = "Винтовка ранит"
	for i: int in 2:
		_shoot(golem, "Chest", 130.0, DamageInfo.Source.RIFLE)
		await _wait(0.7)
		if take != _take:
			return
	_caption.text = "Удар по земле достаёт всех рядом"
	_look_from(Vector3(4.6, 1.8, 10.2), Vector3(-0.9, 1.2, 11.2))
	_add_dummy(Vector3(-0.4, 0, 12.6))
	_add_dummy(Vector3(-1.7, 0, 12.6))
	golem.start_night(FAR_ALTAR)
	await _wait(5.2)


func _play_golem_deaths(take: int) -> void:
	_look_from(Vector3(3.6, 1.7, 14.2), Vector3(-0.2, 1.0, 9.0))
	_add_dummy(Vector3(0.0, 0, 26.0))
	for variant: int in 2:
		var golem: Golem = _arena.spawn(GOLEM, Vector3(0, 0, 8.6), S.HUNTING, 0.5)
		golem.death_variant = variant
		_caption.text = ["Смерть первая: падает на колени и рушится вперёд", "Смерть вторая: теряет руку и рушится на спину"][variant]
		await _wait(3.3 if variant == 0 else 3.25)
		if take != _take:
			return
		_shoot(golem, "Chest", 9999.0, DamageInfo.Source.RIFLE)
		await _wait(4.6)
		if take != _take:
			return
		golem.queue_free()


## Точный выстрел или удар со стороны первого игрока в указанную часть тела.
func _shoot(enemy: Enemy, part: String, amount: float, source: DamageInfo.Source, is_blessed: bool = false) -> void:
	if not is_instance_valid(enemy):
		return
	var hitbox: Hitbox = enemy.find_child("Hitbox_" + part, true, false).get_node(^"Box")
	var from: Vector3 = _dummies[0].global_position + Vector3.UP * 1.5 if not _dummies.is_empty() else _camera.position
	var target: Vector3 = hitbox.global_position + Vector3(randf_range(-0.15, 0.15), randf_range(-0.1, 0.1), 0.0)
	var query := PhysicsRayQueryParameters3D.create(from, target + (target - from), 4)
	var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(query)
	var point: Vector3 = hit.get("position", target)
	var info := DamageInfo.create(amount, source, point, (target - from).normalized())
	info.is_blessed = is_blessed
	hitbox.apply_damage(info)


func _make_salt_place() -> Node:
	var place := Node3D.new()
	var spawner := SaltCircleSpawner.new()
	place.add_child(spawner)
	spawner.spawn_path = ^".."
	return place
