extends "res://game/player/weapon/shooting_showcase.gd"
## Сцена для проверки всего оружия: та же ночная улица, но зомби идут на игрока по-настоящему.
## 1–6 — взять оружие (1 кулаки, 2 топор, 3 пила, 4 револьвер, 5 дробовик, 6 винтовка), патроны не кончаются.
## V — дубль: зомби выходят заново, и игрок сам бьёт их этим оружием. R — всё на место.
## Мышь, ЛКМ, перезарядка (клавиша R занята сбросом, поэтому P), T и F1 работают как обычно.
## Аргументы после «--» (id оружия или fists) снимают дубли сами и закрывают игру: так пишется видео.

const WEAPONS: Array[StringName] = [&"fists", &"axe", &"chainsaw", &"revolver", &"shotgun", &"rifle"]
const NAMES: Array[String] = ["кулаки", "топор", "бензопила", "револьвер", "дробовик", "винтовка"]
## Где стоят зомби для каждого оружия: x и z.
const LINEUPS: Dictionary[StringName, Array] = {
	&"fists": [Vector2(0.2, -2.6)],
	&"axe": [Vector2(0.1, -3.4), Vector2(0.9, -6.6)],
	&"chainsaw": [Vector2(0.1, -3.2), Vector2(0.8, -5.0)],
	&"revolver": [Vector2(0.3, -6.0), Vector2(1.2, -8.0), Vector2(-0.4, -10.5)],
	&"shotgun": [Vector2(0.3, -5.6), Vector2(1.2, -5.8), Vector2(-0.6, -6.0), Vector2(0.4, -10.0)],
	&"rifle": [Vector2(0.4, -11.0), Vector2(1.0, -14.0), Vector2(0.0, -18.0)],
}
const AIM_PART: Dictionary[StringName, String] = {
	&"fists": "Head", &"axe": "Head", &"chainsaw": "Chest", &"revolver": "Head", &"shotgun": "Chest", &"rifle": "Chest",
}
const TAKE_LIMIT: float = 6.5

var _current: StringName = &"shotgun"


func _ready() -> void:
	super()
	get_window().size = Vector2i(1280, 720)
	Weapon.is_ammo_endless = false
	_give(_current)
	var takes: PackedStringArray = OS.get_cmdline_user_args()
	if takes.is_empty():
		return
	_help.visible = false
	await _wait(1.0)
	for id: String in takes:
		_give(StringName(id))
		await play_take()
	get_tree().quit()


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	var index: int = event.physical_keycode - KEY_1
	if index >= 0 and index < WEAPONS.size():
		_give(WEAPONS[index])
		_update_help()
	elif event.physical_keycode == KEY_P:
		_get_weapon().start_reload()
	else:
		super(event)


func play_take() -> void:
	if _is_busy:
		return
	_is_busy = true
	reset()
	await _wait(0.4)
	var weapon: Weapon = _get_weapon()
	var time_left: float = TAKE_LIMIT
	var is_holding: bool = false
	while time_left > 0.0:
		await get_tree().process_frame
		var delta: float = get_process_delta_time()
		time_left -= delta
		var target: Enemy = _get_nearest()
		if target == null:
			break
		var hitbox: Node3D = target.find_child("Hitbox_" + AIM_PART[_current], true, false).get_node(^"Box/Shape")
		var angles: Vector2 = _angles_to(hitbox.global_position)
		var head: Node3D = _player.get_node(^"Head")
		var share: float = 1.0 - exp(-14.0 * delta)
		_player.rotation.y = lerp_angle(_player.rotation.y, angles.y, share)
		head.rotation.x = lerp_angle(head.rotation.x, angles.x, share)
		var is_aimed: bool = absf(angle_difference(_player.rotation.y, angles.y)) < 0.03 \
			and absf(head.rotation.x - angles.x) < 0.03
		var distance: float = target.global_position.distance_to(_player.global_position)
		var is_near: bool = distance < weapon.stats.max_range + 0.1
		if weapon.stats.kind == WeaponStats.Kind.SAW:
			if is_near != is_holding:
				is_holding = is_near
				if is_near:
					weapon.try_fire(_player.get_node(^"Head/Camera3D"), _player)
				else:
					weapon.release_trigger()
		elif is_aimed and is_near and weapon.is_ready():
			weapon.try_fire(_player.get_node(^"Head/Camera3D"), _player)
			weapon.release_trigger()
	weapon.release_trigger()
	await _wait(1.0)
	if weapon.stats.magazine_size > 0:
		weapon.start_reload()
		await _wait(2.8)
	_is_busy = false


func _get_weapon() -> Weapon:
	return _player.get_node(^"Head/Camera3D/Weapon")


func _give(id: StringName) -> void:
	_current = id
	var inventory: Inventory = _player.inventory
	inventory.melee = null
	inventory.gun = null
	inventory.pockets.fill(null)
	if id != &"fists":
		var stack := ItemStack.create(id)
		var stats: WeaponStats = Arsenal.BY_ITEM[id]
		stack.loaded = stats.magazine_size
		stack.fuel = stats.fuel_capacity
		inventory.add(stack)
		for i: int in Inventory.POCKETS:
			inventory.pockets[i] = ItemStack.create(stats.ammo_id, 99) if stats.ammo_id else null
		inventory.sync()
	inventory.select(1 if inventory.gun != null else 0)


func _get_nearest() -> Enemy:
	var nearest: Enemy = null
	for zombie: Node in _zombies.get_children():
		var enemy: Enemy = zombie as Enemy
		if enemy.is_alive() and (nearest == null or enemy.global_position.z > nearest.global_position.z):
			nearest = enemy
	return nearest


func _spawn_zombies() -> void:
	for zombie: Node in _zombies.get_children():
		_zombies.remove_child(zombie)
		zombie.queue_free()
	for point: Vector2 in LINEUPS[_current]:
		var zombie: Zombie = ZOMBIE_SCENE.instantiate()
		zombie.position = Vector3(point.x, 0.0, point.y)
		_zombies.add_child(zombie)


func _update_help() -> void:
	_help.text = "\n".join([
		"Оружие: %s   (1–6)" % NAMES[WEAPONS.find(_current)],
		"V снять дубль целиком",
		"ЛКМ бить, P перезарядить",
		"R всё на место",
		"T замедление%s, F1 подсказка" % (" (вкл)" if Engine.time_scale < 1.0 else ""),
	])
