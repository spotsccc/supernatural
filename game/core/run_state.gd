extends Node
## Автозагрузка RunState: фаза забега, таймер, зерно случайности и итог.
## Решает хост, остальные получают те же сигналы. Правила победы и волн здесь не живут:
## их проверяет режиссёр ночи и зовёт finish().

## Приходит у всех, когда фаза сменилась.
signal phase_changed(phase: Phase)
## Приходит у всех, когда забег закончился.
signal run_finished(outcome: Outcome)

enum Phase { LOBBY, DAY, DUSK, WAVE_1, WAVE_2, WAVE_3, RESULTS }
enum Outcome { NONE, VICTORY, DEFEAT }
enum StrongEnemy { GHOST, GOLEM }

const TIMINGS: RunTimings = preload("res://game/core/run_timings.tres")

var phase: Phase = Phase.LOBBY
var outcome: Outcome = Outcome.NONE
## Одно зерно на забег: по нему все одинаково собирают интерьеры, лут и улики.
var run_seed: int = 0
var strong_enemy: StrongEnemy = StrongEnemy.GHOST
## Секунды от начала текущей фазы и от начала ночи. У клиентов идут по своим часам.
var phase_time: float = 0.0
var night_time: float = 0.0


func _process(delta: float) -> void:
	if phase == Phase.LOBBY or phase == Phase.RESULTS:
		return
	phase_time += delta
	if is_night():
		night_time += delta
	if multiplayer.is_server() and phase_time >= get_phase_length(phase):
		_advance()


func is_night() -> bool:
	return phase in [Phase.WAVE_1, Phase.WAVE_2, Phase.WAVE_3]


func is_darkness_active() -> bool:
	return is_night() and night_time >= TIMINGS.darkness_delay


func get_phase_length(of_phase: Phase) -> float:
	match of_phase:
		Phase.DAY:
			return TIMINGS.day
		Phase.DUSK:
			return TIMINGS.dusk
		Phase.WAVE_1, Phase.WAVE_2, Phase.WAVE_3:
			return TIMINGS.wave
	return INF


func get_time_left() -> float:
	return maxf(get_phase_length(phase) - phase_time, 0.0)


## Хост: начать забег. Звать до загрузки города, чтобы зерно уже было у всех.
## Пробные сцены сами задают зерно и сильного врага, в забеге их выбирает случай.
func start_run(new_seed: int = randi(), enemy: int = randi() % StrongEnemy.size()) -> void:
	if not multiplayer.is_server():
		return
	_setup_run.rpc(new_seed, enemy)
	_set_phase.rpc(Phase.DAY)


## Для пробных сцен без сети: перейти сразу к этой фазе, будто прежние волны уже прошли.
func skip_to(new_phase: Phase) -> void:
	night_time = maxi(new_phase - Phase.WAVE_1, 0) * TIMINGS.wave
	_set_phase(new_phase)


## Хост: колокол сразу начинает ночь. Что все живые в церкви, проверяет колокол.
func ring_bell() -> void:
	if multiplayer.is_server() and (phase == Phase.DAY or phase == Phase.DUSK):
		_set_phase.rpc(Phase.WAVE_1)


## Хост: закончить забег раньше времени или по поражению.
func finish(result: Outcome) -> void:
	if multiplayer.is_server() and phase != Phase.LOBBY and phase != Phase.RESULTS:
		_finish.rpc(result)


## Возврат в лобби. Каждый зовёт у себя, в том числе когда хост пропал.
func reset() -> void:
	phase = Phase.LOBBY
	outcome = Outcome.NONE
	phase_time = 0.0
	night_time = 0.0
	phase_changed.emit(phase)


func _advance() -> void:
	if phase == Phase.WAVE_3:
		finish(Outcome.VICTORY)
	else:
		_set_phase.rpc(phase + 1)


@rpc("authority", "call_local", "reliable")
func _setup_run(new_seed: int, enemy: int) -> void:
	run_seed = new_seed
	strong_enemy = enemy as StrongEnemy
	outcome = Outcome.NONE
	night_time = 0.0


@rpc("authority", "call_local", "reliable")
func _set_phase(new_phase: int) -> void:
	phase = new_phase as Phase
	phase_time = 0.0
	phase_changed.emit(phase)


@rpc("authority", "call_local", "reliable")
func _finish(result: int) -> void:
	outcome = result as Outcome
	phase = Phase.RESULTS
	phase_time = 0.0
	phase_changed.emit(phase)
	run_finished.emit(outcome)
