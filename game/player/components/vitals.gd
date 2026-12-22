class_name Vitals
extends Node
## Здоровье, падение и смерть игрока, а ещё его выносливость.
## Здоровьем распоряжается хост, остальные видят копию и получают те же сигналы.
## Выносливость считает хозяин игрока: от неё зависят только его собственные бег и взмахи,
## а ждать ответа хоста на каждый шаг нельзя.

## Все сигналы приходят у всех игроков.
signal changed
signal damaged(amount: int)
signal downed
signal revived
signal died

var health: int = 1
var is_downed: bool = false
var is_dead: bool = false
## Сколько раз игрок упал за забег.
var downs: int = 0
## Секунды до смерти лежачего. У клиентов идут по своим часам, решает хост.
var bleedout_left: float = 0.0
## Кто поднимает прямо сейчас. 0, если никто.
var reviver_id: int = 0
## Кто поднял в последний раз. Нужно экрану итогов, читать по сигналу revived.
var revived_by: int = 0
## Только у хозяина игрока.
var stamina: float = 0.0
var is_exhausted: bool = false

var _rest_time: float = 0.0

@onready var _player: Player = get_parent() as Player
@onready var _stats: PlayerStats = _player.stats


func _enter_tree() -> void:
	# Игрок отдаёт права хозяину вместе с детьми, а здоровьем распоряжается хост.
	set_multiplayer_authority(1)


func _ready() -> void:
	health = _stats.max_health
	stamina = _stats.max_stamina


func _physics_process(delta: float) -> void:
	if _player.is_multiplayer_authority():
		_regen_stamina(delta)
	# Пока напарник поднимает, время до смерти стоит: иначе помощь на последней секунде бессмысленна.
	if is_downed and reviver_id == 0:
		bleedout_left = maxf(bleedout_left - delta, 0.0)
		if bleedout_left == 0.0 and multiplayer.is_server():
			_die()


func is_active() -> bool:
	return not is_downed and not is_dead


## Хост: единственный вход для урона. Урона по своим нет, лежачего не добивают.
func apply_damage(info: DamageInfo) -> void:
	if not multiplayer.is_server() or not is_active() or info.attacker_id != DamageInfo.NO_ATTACKER:
		return
	var amount: int = info.get_total()
	if amount <= 0:
		return
	var left: int = maxi(health - amount, 0)
	if left > 0:
		_sync({&"health": left})
	elif downs + 1 >= _stats.fatal_down:
		_sync({&"health": 0, &"downs": downs + 1, &"is_dead": true})
	else:
		_sync({
			&"health": 0, &"downs": downs + 1, &"is_downed": true,
			&"bleedout_left": _stats.bleedout_time, &"reviver_id": 0,
		})


## Хост.
func heal(amount: int) -> void:
	if multiplayer.is_server() and is_active():
		_sync({&"health": mini(health + amount, _stats.max_health)})


## Хост: напарник начал или бросил поднимать. 0 значит бросил.
func set_reviver(id: int) -> void:
	if multiplayer.is_server() and is_downed and reviver_id != id:
		_sync({&"reviver_id": id, &"bleedout_left": bleedout_left})


## Хост: напарник поднял игрока.
func revive(by_id: int) -> void:
	if multiplayer.is_server() and is_downed:
		_sync({
			&"health": _stats.revive_health, &"is_downed": false,
			&"reviver_id": 0, &"revived_by": by_id,
		})
		# Автозагрузка экрана итогов. В тестах и сценах для съёмки её может не быть.
		var run_stats: Node = get_node_or_null(^"/root/RunStats")
		if run_stats != null:
			run_stats.call(&"add_revive", by_id, _player.name.to_int())


## Хозяин игрока: потратить выносливость на взмах. false значит, что её не хватило.
func try_spend_stamina(amount: float) -> bool:
	if stamina < amount:
		return false
	drain_stamina(amount)
	return true


## Хозяин игрока: потратить сколько есть, например на бег.
func drain_stamina(amount: float) -> void:
	stamina = maxf(stamina - amount, 0.0)
	_rest_time = 0.0
	if stamina == 0.0:
		is_exhausted = true


func _regen_stamina(delta: float) -> void:
	_rest_time += delta
	if _rest_time >= _stats.stamina_regen_delay:
		stamina = minf(stamina + _stats.stamina_regen * delta, _stats.max_stamina)
	if stamina >= _stats.sprint_resume_stamina:
		is_exhausted = false


func _die() -> void:
	_sync({&"health": 0, &"is_downed": false, &"is_dead": true, &"reviver_id": 0})


## Хост рассылает только то, что изменилось. Сигналы у всех рождаются из одного места.
func _sync(changes: Dictionary) -> void:
	_receive.rpc(changes)


@rpc("authority", "call_local", "reliable")
func _receive(changes: Dictionary) -> void:
	var old_health: int = health
	var was_downed: bool = is_downed
	var was_dead: bool = is_dead
	for property: StringName in changes:
		set(property, changes[property])
	changed.emit()
	if health < old_health:
		damaged.emit(old_health - health)
	if is_dead and not was_dead:
		died.emit()
	elif is_downed and not was_downed:
		downed.emit()
	elif was_downed and not is_downed:
		revived.emit()
