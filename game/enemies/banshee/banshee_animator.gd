class_name BansheeAnimator
extends EnemyAnimator
## Движения банши. Лицо искажают сами анимации: в покое и в пути оно милое, в погоне безумное.

const MOVE_SPEED: float = 3.5
## В конце крика и удара лицо снова милое. Дальше идёт погоня, поэтому концы не доигрываем,
## иначе безумие на лице мигало бы с каждым ударом.
const SCREAM_TAIL: float = 0.45
const ATTACK_TAIL: float = 0.35
const LOOPS: Array[StringName] = [&"idle", &"move", &"hunt", &"trapped", &"snuff"]

var mode: Banshee.Mode = Banshee.Mode.DRIFT


func _init(player: AnimationPlayer, skeleton: Skeleton3D) -> void:
	super(player, skeleton)
	move_speed = MOVE_SPEED
	for loop: StringName in LOOPS:
		player.get_animation(loop).loop_mode = Animation.LOOP_LINEAR


## Банши не спит: она проявляется из воздуха и сразу идёт.
func show_state(_previous: Enemy.State, state: Enemy.State) -> void:
	_state = state
	if state == Enemy.State.HUNTING:
		_play_once(&"appear", 1.0)


func set_mode(new_mode: Banshee.Mode) -> void:
	mode = new_mode
	if mode == Banshee.Mode.TRAPPED:
		_busy_left = 0.0  # круг обрывает и замах, и крик


func play_attack() -> void:
	super()
	_busy_left -= ATTACK_TAIL


func play_scream(speed: float) -> void:
	_play_once(&"scream", speed)
	_busy_left -= SCREAM_TAIL / speed


## Замах не прерываем: урон от него на хосте всё равно пройдёт.
func play_hit() -> void:
	if _busy_left <= 0.0 or _player.current_animation == &"hit":
		_play_once(&"hit", 1.0)
		_player.seek(0.0)


func play_own_death(variant: int) -> float:
	_player.speed_scale = 1.0
	_play_once(&"death_burn" if variant == 0 else &"death_fade", 1.0)
	return _player.current_animation_length


func tick(delta: float, position: Vector3) -> void:
	is_manual = mode != Banshee.Mode.DRIFT
	super(delta, position)
	if _busy_left > 0.0:
		return
	match mode:
		Banshee.Mode.HUNT:
			_play(&"hunt", 0.3)
		Banshee.Mode.SNUFF:
			_play(&"snuff", 0.4)
		Banshee.Mode.TRAPPED:
			_play(&"trapped", 0.15)
