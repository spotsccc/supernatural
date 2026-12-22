extends Node
## Тир для бота: сколько его выстрелов попадает по идущему врагу. Запуск:
##   godot --headless --fixed-fps 60 res://tests/balance/aim_range.tscn -- gun=revolver enemy=zombie
## Числа нужны, чтобы понимать, на какого стрелка похожи боты в прогонах баланса.

const TARGETS: int = 40
const CHURCH: PackedScene = preload("res://game/night/test/test_church.tscn")
const PLAYER: PackedScene = preload("res://game/player/player.tscn")
const ENEMIES: Dictionary[String, PackedScene] = {
	"zombie": preload("res://game/enemies/zombie/zombie.tscn"),
	"ghoul": preload("res://game/enemies/ghoul/ghoul.tscn"),
}
const SPAWN_DISTANCE: float = 14.0

var _shots: int = 0
var _hits: int = 0
var _kills: int = 0
var _distance: float = 0.0
var _enemy: Enemy
var _bot: Player


func _ready() -> void:
	seed(1)
	var world: Node3D = CHURCH.instantiate()
	add_child(world)
	await TestNavigation.bake(world)
	RunState.start_run()
	RunState.ring_bell()
	# Врагов ставим сами, по одному.
	world.get_node(^"Night/WaveDirector").set_physics_process(false)
	for node: Node in get_tree().get_nodes_in_group(Enemy.GROUP):
		node.queue_free()
	_bot = PLAYER.instantiate()
	_bot.name = "-2"
	_bot.position = Vector3(0.0, 0.05, 2.0)
	world.get_node(^"Players").add_child(_bot)
	var gun := StringName(_get_arg("gun", "revolver"))
	Bots.add_brain(_bot)
	if _get_arg("aim", "") == "head":
		(_bot.get_node(^"BotBrain") as BotBrain)._hands.is_aiming_at_head = true
	NoiseBus.noise_made.connect(_on_noise)
	var altar: Altar = get_tree().get_first_node_in_group(Altar.GROUP)
	for i in TARGETS:
		await get_tree().create_timer(1.0, false, true).timeout
		_give_gun(gun)
		_enemy = ENEMIES[_get_arg("enemy", "zombie")].instantiate()
		_enemy.position = altar.global_position + altar.global_basis.z.rotated(
			Vector3.UP, randf_range(-0.5, 0.5)) * SPAWN_DISTANCE
		world.add_child(_enemy)
		_enemy.start_night(altar.global_position)
		var health: int = _enemy.health
		while is_instance_valid(_enemy) and health > 0:
			await get_tree().physics_frame
			var left: int = _enemy.health if is_instance_valid(_enemy) and _enemy.is_alive() else 0
			# Вплотную бот добивает кулаками, это не выстрел.
			_hits += int(left < health and _bot.inventory.selected == ItemData.Slot.GUN)
			health = left
			# Стрелок не падает и не перезаряжается: иначе вместо меткости мерили бы выживание.
			_bot.vitals.health = 100
			_bot.inventory.gun.loaded = maxi(_bot.inventory.gun.loaded, 2)
		_kills += 1
	print("ТИР %s: выстрелов %d, попали %d (%d %%), убито %d, выстрелов на врага %.1f, средняя дальность %.1f м" % [
		gun, _shots, _hits, roundi(100.0 * _hits / maxi(_shots, 1)), _kills, float(_shots) / _kills, _distance / maxi(_shots, 1)])
	get_tree().quit()


## Полный магазин, а топора нет: считаем только выстрелы.
func _give_gun(gun: StringName) -> void:
	var stack := ItemStack.create(gun, 1)
	stack.loaded = Arsenal.get_stats(stack).magazine_size
	_bot.inventory.gun = stack


func _on_noise(noise: NoiseEvent) -> void:
	if noise.kind in [NoiseEvent.Kind.REVOLVER, NoiseEvent.Kind.SHOTGUN, NoiseEvent.Kind.RIFLE] and is_instance_valid(_enemy):
		_shots += 1
		_distance += _bot.global_position.distance_to(_enemy.global_position)


func _get_arg(key: String, default: String) -> String:
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with(key + "="):
			return argument.get_slice("=", 1)
	return default
