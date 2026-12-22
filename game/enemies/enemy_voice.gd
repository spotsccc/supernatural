class_name EnemyVoice
extends AudioStreamPlayer3D
## Голос врага. Играет у каждого игрока сам, по смене состояния. Звуки берёт из EnemySounds:
## пока набор не задан или список пуст, враг молчит.

var sounds: EnemySounds

var _loop: Array[AudioStream] = []  # что повторять, пока враг спит или ворочается


func _ready() -> void:
	unit_size = 4.0
	max_distance = 40.0
	finished.connect(_repeat)


func on_state(previous: Enemy.State, state: Enemy.State) -> void:
	_loop = []
	if sounds == null:
		return
	match state:
		Enemy.State.SLEEPING:
			_loop = sounds.breath
			_repeat()
		Enemy.State.ALERTED:
			_loop = sounds.growl
			_repeat()
		Enemy.State.HUNTING:
			if previous == Enemy.State.WAKING:
				_play_any(sounds.scream)
		Enemy.State.DEAD:
			_play_any(sounds.death)


func play_attack() -> void:
	if sounds != null:
		_play_any(sounds.attack)


func play_pain() -> void:
	if sounds != null:
		_play_any(sounds.pain)


func play_scream() -> void:
	if sounds != null:
		_play_any(sounds.scream)


func play_absorb() -> void:
	if sounds != null:
		_play_any(sounds.absorb)


func _repeat() -> void:
	if not _loop.is_empty():
		_play_any(_loop)


func _play_any(streams: Array[AudioStream]) -> void:
	if streams.is_empty():
		return
	stream = streams.pick_random()
	pitch_scale = randf_range(0.94, 1.06)
	play()
