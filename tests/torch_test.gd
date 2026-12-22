extends Node3D
## Проверка факела: будит спящего за полторы секунды, уходящего не трогает, сквозь стену не светит,
## а бот рядом со спящими его гасит.
## godot --headless --fixed-fps 60 --path . res://tests/torch_test.tscn

const PLAYER: PackedScene = preload("res://game/player/player.tscn")
const S = Enemy.State
const SPOT := Vector3(-2.5, 0.0, 9.0)

var _failed: int = 0
var _arena := EnemyArena.new()
var _player: Player


func _ready() -> void:
	add_child(_arena)
	await _arena.ready_to_play
	_player = _add_player(1, Vector3(10.0, 0.05, 15.0))
	await _wait(0.2)
	await _test_wakes(EnemyArena.ZOMBIE)
	await _test_wakes(EnemyArena.GHOUL)
	await _test_leaves_in_time()
	await _test_harmless()
	await _test_hands()
	await _test_bot()
	print("Факел: ", "всё сошлось" if _failed == 0 else "ошибок %d" % _failed)
	get_tree().quit(mini(_failed, 1))


func _test_wakes(scene: PackedScene) -> void:
	var enemy: WalkingEnemy = _arena.spawn(scene, SPOT, S.SLEEPING)
	await _wait(0.2)
	_stand(1.7)
	await _wait(3.0)
	_check("без огня рядом со спящим можно стоять", enemy.state, S.SLEEPING)
	_player.is_torch_lit = true
	await _wait(1.3)
	_check("полторы секунды ещё не прошли", enemy.state, S.SLEEPING)
	_check("но враг уже шевелится", enemy._animator._is_stirring, true)
	_check("и игрока предупреждают", _player.torch.is_waking_someone(), true)
	await _wait(0.4)
	_check("прошли: вскинулся", enemy.state in [S.WAKING, S.HUNTING], true)
	await _wait(0.4)
	_check("и бросился", enemy.state, S.HUNTING)
	_reset(enemy)


func _test_leaves_in_time() -> void:
	var enemy: WalkingEnemy = _arena.spawn(EnemyArena.ZOMBIE, SPOT, S.SLEEPING)
	await _wait(0.2)
	_player.is_torch_lit = true
	_stand(1.7)
	await _wait(1.2)
	_stand(3.0)
	await _wait(2.0)
	_check("отошёл вовремя: спит дальше", [enemy.state, enemy._torch_sense.get_share()], [S.SLEEPING, 0.0])
	_check("и больше не шевелится", enemy._animator._is_stirring, false)
	_stand(1.7)
	await _wait(1.2)
	_player.is_torch_lit = false
	await _wait(2.0)
	_check("погасил вовремя: спит дальше", enemy.state, S.SLEEPING)
	_reset(enemy)


func _test_harmless() -> void:
	var enemy: WalkingEnemy = _arena.spawn(EnemyArena.ZOMBIE, SPOT, S.SLEEPING)
	_player.is_torch_lit = true
	_stand(2.5)
	await _wait(3.0)
	_check("дальше двух метров свет не будит", enemy.state, S.SLEEPING)
	_reset(enemy)
	enemy = _arena.spawn(EnemyArena.ZOMBIE, Vector3(2.0, 0.0, 3.3), S.SLEEPING)
	_player.is_torch_lit = true
	_player.global_position = Vector3(2.0, 0.05, 4.7)
	await _wait(3.0)
	_check("через стену свет не будит", enemy.state, S.SLEEPING)
	_reset(enemy)


func _test_hands() -> void:
	_player.is_torch_lit = true
	await _wait(0.5)
	var torch: HandTorch = _player.torch
	_check("факел светит", (torch.get_node(^"Light") as Light3D).visible, true)
	_check("с пустыми руками он в левой", torch.get_grip() != null, true)
	_player.inventory.add(ItemStack.create(&"shotgun"))
	await _wait(0.5)
	_check("с ружьём на лямке", [torch.is_strapped, torch.get_grip()], [true, null])
	_player.is_torch_lit = false
	await _wait(0.1)
	_check("погас", (torch.get_node(^"Light") as Light3D).visible, false)
	_player.is_torch_lit = true
	_player.vitals.apply_damage(DamageInfo.create(500.0, DamageInfo.Source.ENEMY, Vector3.ZERO, Vector3.ZERO))
	_player.vitals._die()
	await _wait(0.2)
	_check("у мёртвого факел гаснет", _player.is_torch_lit, false)
	_player.free()


## Человек с огнём стоит далеко от спящего, а бот рядом: дом не должен проснуться.
func _test_bot() -> void:
	_player = _add_player(1, SPOT + Vector3(6.0, 0.05, 0.0))
	var bot: Player = _add_player(-2, SPOT + Vector3(5.0, 0.05, 1.5))
	Bots.add_brain(bot)
	# Общий материал выключил бы z_clip и у себя: пламя пропадало бы в стене.
	_check("у своего факела пламя не тонет в стене, у чужого обычное", [_get_z_clip(_player), _get_z_clip(bot)], [0.2, 1.0])
	_player.is_torch_lit = true
	await _wait(1.0)
	_check("бот зажигает факел вместе с ведущим", bot.is_torch_lit, true)
	var enemy: WalkingEnemy = _arena.spawn(EnemyArena.ZOMBIE, bot.global_position + Vector3(-1.6, 0.0, 0.0), S.SLEEPING)
	await _wait(3.0)
	_check("рядом со спящим гасит", bot.is_torch_lit, false)
	_check("и не будит его", enemy.state, S.SLEEPING)
	enemy.free()
	await _wait(0.5)
	_check("ушёл от спящего: зажёг снова", bot.is_torch_lit, true)
	_player.is_torch_lit = false
	await _wait(0.5)
	_check("ведущий погасил, бот тоже", bot.is_torch_lit, false)


func _get_z_clip(player: Player) -> float:
	var fire: MeshInstance3D = player.get_node(^"Head/Camera3D/TorchHolder/TorchView/Flame/Mesh")
	var material: ShaderMaterial = fire.mesh.surface_get_material(0)
	return snappedf(material.get_shader_parameter(&"z_clip"), 0.01)


func _add_player(id: int, at: Vector3) -> Player:
	var player: Player = PLAYER.instantiate()
	player.name = str(id)
	player.position = at
	add_child(player)
	return player


func _stand(distance: float) -> void:
	_player.global_position = SPOT + Vector3(distance, 0.05, 0.0)


func _reset(enemy: WalkingEnemy) -> void:
	enemy.free()
	_player.is_torch_lit = false
	_player.vitals.health = _player.stats.max_health


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds, true, true).timeout


func _check(name_of_check: String, actual: Variant, expected: Variant) -> void:
	if actual != expected:
		_failed += 1
		printerr("НЕ СОШЛОСЬ: %s: получили %s, ждали %s" % [name_of_check, actual, expected])
