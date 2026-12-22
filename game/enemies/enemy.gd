class_name Enemy
extends AnimatableBody3D
## Общая основа врагов: здоровье, состояние и приём урона.
## Живёт на хосте: только он меняет health и state, клиентам их копирует синхронизатор в сцене врага.
## Потомки описывают поведение и вид в _on_*, а особые правила урона в _filter_damage.

## Только на хосте. info может быть null, если враг умер не от удара.
signal died(enemy: Enemy, info: DamageInfo)
## У всех.
signal state_changed(state: State)

enum State {
	SLEEPING,
	ALERTED,  ## открыл глаза на шум и водит головой, ищет, кто шумел
	WAKING,   ## увидел или ранен: короткий рывок, и погоня
	HUNTING,
	DEAD,
}

const GROUP: StringName = &"enemies"

@export var stats: EnemyStats

var health: int = 1:
	set = _set_health
var state: State = State.HUNTING:
	set = _set_state


func _enter_tree() -> void:
	add_to_group(GROUP)
	if stats != null and multiplayer.is_server():
		health = stats.max_health


func is_alive() -> bool:
	return state != State.DEAD and health > 0


## Пролетает ли пуля насквозь, не задев врага (призрак). Оружие спрашивает это у хитбокса.
func lets_through(_is_blessed: bool) -> bool:
	return false


## Хост: единственный вход для урона. Хитбокс уже записал в info множитель части тела.
func apply_damage(info: DamageInfo) -> void:
	if not multiplayer.is_server() or not is_alive():
		return
	var damage: int = _filter_damage(info)
	if damage <= 0:
		_on_immune_hit(info)
		return
	health = maxi(health - damage, 0)
	if health > 0:
		_on_damaged(info, damage)
		return
	state = State.DEAD
	_on_killed(info)
	died.emit(self, info)


## Хост: игрок оттолкнул. speed — с какой скоростью отлететь, stun — сколько секунд приходить в себя.
## Кого толчок не берёт (голем, призрак), тот ничего не делает.
func shove(_direction: Vector3, _speed: float, _stun: float) -> void:
	pass


## Хост: ночь началась. Враг просыпается без крика и идёт к алтарю, порог дома его больше не держит.
## Зовётся и повторно, когда цель меняется: сначала вход в церковь, потом алтарь.
## Потомок дополняет: переключается на игрока по правилам спецификации и возвращается к алтарю.
func start_night(altar_position: Vector3) -> void:
	if not multiplayer.is_server() or not is_alive():
		return
	state = State.HUNTING
	_on_night_started(altar_position)


## Какой из двух смертей умрёт. У всех игроков ответ одинаковый без сообщений по сети:
## зерно забега и имя ноды у всех совпадают.
func pick_death() -> int:
	return absi(hash(name) + RunState.run_seed) % 2


## Пули этого оружия вязнут без вреда. Стрелок спрашивает у себя, чтобы не играть звук ранения.
func absorbs(_source: DamageInfo.Source) -> bool:
	return false


## Сколько здоровья снимет удар. 0 значит, что враг неуязвим к нему (призрак, голем).
func _filter_damage(info: DamageInfo) -> int:
	return info.get_total()


func _on_damaged(_info: DamageInfo, _damage: int) -> void:
	pass


func _on_immune_hit(_info: DamageInfo) -> void:
	pass


func _on_killed(_info: DamageInfo) -> void:
	pass


func _on_night_started(_altar_position: Vector3) -> void:
	pass


func _set_health(value: int) -> void:
	health = value


func _set_state(value: State) -> void:
	if state == value:
		return
	state = value
	state_changed.emit(state)
