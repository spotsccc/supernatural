class_name NetworkTransformSync
extends MultiplayerSynchronizer
## Сетевая синхронизация положения родителя с буферной (снимковой) интерполяцией.
##
## Как пользоваться: добавь эту ноду ребёнком в любую Node3D (игрок, монстр...),
## через Add Child Node → NetworkTransformSync (ищи по имени). Больше ничего настраивать не нужно:
## список синхронизируемых свойств нода собирает сама в _init().
## У хозяина нода записывает состояние родителя, у остальных — плавно его воспроизводит.
## Необязательно: нода, наклон которой (rotation.x) тоже передаём. У игрока это голова.
@export var pitch_node: Node3D
## Насколько в прошлом показываем чужой объект, в секундах.
## Должно быть больше интервала между пакетами, лучше в 2 раза.
@export var interpolation_delay: float = 0.2
## Необязательно, для отладки: шарик, который показывает самый свежий снимок.
@export var debug_marker: Node3D

# Эти свойства гоняет по сети MultiplayerSynchronizer.
@export var sync_time: float  # когда сделан снимок, по часам хозяина
@export var sync_position: Vector3
@export var sync_yaw: float
@export var sync_pitch: float

# --- ОТЛАДКА ---
## Одна переменная на всё окно: выключает сглаживание у всех чужих объектов.
static var debug_interpolation: bool = true
## «Рваная» сеть у хозяина: снимки уходят со случайными паузами до 0.4 с.
var debug_lag: bool = false
var _lag_hold: float = 0.0


## Один снимок состояния, пришедший по сети.
class Snapshot:
	var time: float
	var position: Vector3
	var yaw: float
	var pitch: float


const _NEVER := SceneReplicationConfig.REPLICATION_MODE_NEVER
const _ALWAYS := SceneReplicationConfig.REPLICATION_MODE_ALWAYS

var _target: Node3D  # кого двигаем — наш родитель
var _snapshots: Array[Snapshot] = []
var _clock_offset: float = INF  # разница часов «мои − хозяина», пока не знаем


func _init() -> void:
	# Пути свойств считаются от root_path. Делаем корнем саму эту ноду:
	# ".:x" — наше свойство, "..:x" — свойство родителя.
	root_path = NodePath(".")
	var config := SceneReplicationConfig.new()
	# Только в момент появления: чтобы объект сразу встал в правильное место.
	_add_property(config, "..:position", _NEVER)
	_add_property(config, "..:rotation", _NEVER)
	# Постоянно: снимки для интерполяции.
	_add_property(config, ".:sync_time", _ALWAYS)
	_add_property(config, ".:sync_position", _ALWAYS)
	_add_property(config, ".:sync_yaw", _ALWAYS)
	_add_property(config, ".:sync_pitch", _ALWAYS)
	replication_config = config


func _add_property(
	config: SceneReplicationConfig, path: String, mode: SceneReplicationConfig.ReplicationMode
) -> void:
	config.add_property(NodePath(path))
	config.property_set_spawn(NodePath(path), true)
	config.property_set_replication_mode(NodePath(path), mode)


func _ready() -> void:
	_target = get_parent() as Node3D
	# Наш собственный сигнал: пришёл пакет, sync_* уже обновлены. У хозяина не срабатывает.
	synchronized.connect(_on_snapshot_received)
	restart()


## Начать заново. Звать у всех, когда у родителя сменился хозяин: у нового свои часы.
func restart() -> void:
	_snapshots.clear()
	_clock_offset = INF
	_capture()  # стартовые значения = где объект стоит сейчас
	# Хозяин только отправляет, остальные только принимают.
	var is_owner: bool = is_multiplayer_authority()
	set_process(not is_owner)
	set_physics_process(is_owner)
	if is_owner and debug_marker != null:
		debug_marker.visible = false


# ---------- Хозяин: записываем состояние для отправки ----------

func _physics_process(delta: float) -> void:
	# Родитель обрабатывается раньше детей, так что тут он уже сдвинулся в этом тике.
	if debug_lag:
		_lag_hold -= delta
		if _lag_hold > 0.0:
			return  # «пакеты теряются»: не обновляем то, что уходит в сеть
		_lag_hold = randf_range(0.0, 0.4)
	_capture()


func _capture() -> void:
	sync_time = _now()
	sync_position = _target.position
	sync_yaw = _target.rotation.y
	if pitch_node != null:
		sync_pitch = pitch_node.rotation.x


# ---------- Остальные: копим снимки и воспроизводим ----------

func _on_snapshot_received() -> void:
	# Тот же снимок может прийти повторно, такие пропускаем.
	if not _snapshots.is_empty() and sync_time <= _snapshots.back().time:
		return
	var snap := Snapshot.new()
	snap.time = sync_time
	snap.position = sync_position
	snap.yaw = sync_yaw
	snap.pitch = sync_pitch
	_snapshots.append(snap)
	# Самая маленькая разница = пакет, дошедший быстрее всех.
	_clock_offset = minf(_clock_offset, _now() - sync_time)


func _process(_delta: float) -> void:
	if _snapshots.is_empty():
		return  # ещё ни одного пакета: стоим там, где заспавнились
	var newest: Snapshot = _snapshots.back()
	if debug_marker != null:
		debug_marker.global_position = newest.position + Vector3(0.0, 2.2, 0.0)
	if not debug_interpolation:
		_apply(newest, newest, 0.0)
		return

	# Какой момент времени хозяина мы сейчас рисуем.
	var render_time: float = _now() - _clock_offset - interpolation_delay

	# Выкидываем снимки, которые уже полностью в прошлом. Оставляем один «до».
	while _snapshots.size() >= 2 and _snapshots[1].time <= render_time:
		_snapshots.pop_front()

	var from: Snapshot = _snapshots[0]
	if _snapshots.size() == 1 or render_time <= from.time:
		_apply(from, from, 0.0)  # снимка «после» нет: стоим на последнем
		return
	var to: Snapshot = _snapshots[1]
	var t: float = (render_time - from.time) / (to.time - from.time)
	_apply(from, to, t)


func _apply(from: Snapshot, to: Snapshot, t: float) -> void:
	_target.position = from.position.lerp(to.position, t)
	_target.rotation.y = lerp_angle(from.yaw, to.yaw, t)
	if pitch_node != null:
		pitch_node.rotation.x = lerpf(from.pitch, to.pitch, t)


func _now() -> float:
	return Time.get_ticks_usec() / 1_000_000.0  # секунды с запуска окна
