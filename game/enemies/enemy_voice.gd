class_name EnemyVoice
extends AudioStreamPlayer3D
## Голос врага. Играет у каждого игрока сам, по смене состояния. Звуки берёт из EnemySounds:
## пока набор не задан или список пуст, враг молчит.

## Пауза между вдохами спящего и между рыками настороженного, от и до, с.
const BREATH_PAUSE := Vector2(0.2, 0.7)
const GROWL_PAUSE := Vector2(1.5, 3.5)

var sounds: EnemySounds

var _loop: Array[AudioStream] = []  # что повторять, пока враг спит, ворочается или бормочет
var _pause: Vector2 = BREATH_PAUSE
var _pause_timer := Timer.new()
var _body := AudioStreamPlayer3D.new()  # шаги и удары о землю, чтобы они не обрывали голос
var _sleep := SleepBreath.new(self)
var _is_asleep: bool = false
var _breath: Array[AudioStream] = []  # свой храп у каждого, чтобы дом не дышал хором


func _ready() -> void:
	_speak_loud()
	_pause_timer.one_shot = true
	_pause_timer.timeout.connect(_repeat)
	add_child(_pause_timer)
	_body.unit_size = 6.0
	_body.max_distance = 60.0
	_body.max_polyphony = 4
	add_child(_body)
	finished.connect(_wait_for_repeat)
	if sounds != null and not sounds.breath.is_empty():
		_breath = [sounds.breath.pick_random()]


func _physics_process(delta: float) -> void:
	if _is_asleep:
		_sleep.tick(delta)


func _speak_loud() -> void:
	unit_size = 4.0
	max_distance = 40.0
	volume_db = 0.0
	attenuation_filter_cutoff_hz = SleepBreath.CLEAR_CUTOFF


func on_state(previous: Enemy.State, state: Enemy.State) -> void:
	if sounds == null:
		return
	_is_asleep = state == Enemy.State.SLEEPING
	if _is_asleep:
		_sleep.start()
	else:
		_speak_loud()
	if not _loop.is_empty() or state == Enemy.State.DEAD:
		stop()  # проснулся или умер: храп обрывается, даже если новому состоянию сказать нечего
	_loop = []
	_pause_timer.stop()
	match state:
		Enemy.State.SLEEPING:
			_loop = _breath
			_pause = BREATH_PAUSE
			_pause_timer.start(randf_range(0.05, 2.0))
		Enemy.State.ALERTED:
			_loop = sounds.growl
			_pause = GROWL_PAUSE
			_repeat()
		Enemy.State.WAKING:
			pass  # миг тишины перед криком
		Enemy.State.HUNTING:
			if previous == Enemy.State.WAKING:
				_play_any(sounds.scream)
			_loop = sounds.murmur
			_pause = sounds.murmur_pause
			if not playing and not _loop.is_empty():
				_pause_timer.start(randf_range(0.05, 1.0))
		Enemy.State.DEAD:
			_play_any(sounds.death)


func play_attack() -> void:
	if sounds != null:
		_play_any(sounds.attack)


## Ворчит сквозь сон. Дыхание вернётся само, когда звук кончится.
func play_stir() -> void:
	if sounds != null:
		_play_any(sounds.growl)


## Пила режет несколько раз в секунду: начатый крик не обрываем, иначе враг заикается.
func play_pain() -> void:
	if sounds != null and not (playing and stream in sounds.pain):
		_play_any(sounds.pain)


func _wait_for_repeat() -> void:
	if not _loop.is_empty():
		_pause_timer.start(randf_range(_pause.x, _pause.y))


func play_scream() -> void:
	if sounds != null:
		_play_any(sounds.scream)


func play_absorb() -> void:
	if sounds != null:
		_play_any(sounds.absorb)


func play_step(is_indoors: bool) -> void:
	if sounds != null:
		_play_on_body(sounds.step_indoors if is_indoors else sounds.step)


func play_drop() -> void:
	if sounds != null:
		_play_on_body(sounds.drop)


func play_slam() -> void:
	if sounds != null:
		_play_on_body(sounds.slam)


func _repeat() -> void:
	if not _loop.is_empty():
		_play_any(_loop)


func _play_any(streams: Array[AudioStream]) -> void:
	if streams.is_empty():
		return
	stream = streams.pick_random()
	pitch_scale = randf_range(0.94, 1.06)
	play()


func _play_on_body(streams: Array[AudioStream]) -> void:
	if streams.is_empty():
		return
	_body.stream = streams.pick_random()
	_body.pitch_scale = randf_range(0.95, 1.05)
	_body.play()
