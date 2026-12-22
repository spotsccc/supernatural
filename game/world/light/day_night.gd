class_name DayNight
extends Node3D
## Время суток по фазам RunState: тёплый день, закат, с которым подступает Тьма, и чёрная ночь без луны.
## Считается у каждого игрока самостоятельно: фаза и её время у всех общие.

const DAY: LightMood = preload("res://game/world/light/day.tres")
const DUSK: LightMood = preload("res://game/world/light/dusk.tres")
const NIGHT: LightMood = preload("res://game/world/light/night.tres")
## Последняя часть дня, за которую свет успевает пожелтеть и подсказать, что пора в церковь.
const EVENING: float = 90.0
## Колокол начинает ночь сразу, но свет гаснет не рывком.
const NIGHTFALL: float = 6.0
const UPDATE_TIME: float = 0.1
## Глаза в тёмном доме привыкают за столько секунд, а на свету слепнут и отходят быстрее.
const EYES_OPEN_TIME: float = 2.5
const EYES_CLOSE_TIME: float = 0.8
## Во сколько раз светлее видит привыкший глаз.
const EYES_GAIN: float = 1.5
## Дымка улицы не должна висеть в комнатах серой пеленой.
const INDOOR_FOG: float = 0.1

## Что показано сейчас. Отсюда берут свет дома: HouseLight.
static var shown: LightMood

var _left: float = 0.0
var _shown: LightMood = DAY
var _eyes: float = 0.0  # 0 — привыкли к улице, 1 — к темноте дома
var _indoors: float = 0.0

@onready var _sun: DirectionalLight3D = $Sun
@onready var _world: WorldEnvironment = $WorldEnvironment
@onready var _veil: DarkVeil = $DarkVeil
@onready var _night_from: LightMood = DAY


func _ready() -> void:
	RunState.phase_changed.connect(_on_phase_changed)
	apply(_current())


func _exit_tree() -> void:
	shown = null


func _process(delta: float) -> void:
	_adapt_eyes(delta)
	_left -= delta
	if _left <= 0.0:
		_left = UPDATE_TIME
		apply(_current())


func _on_phase_changed(phase: RunState.Phase) -> void:
	if phase == RunState.Phase.WAVE_1:
		_night_from = _shown


func _current() -> LightMood:
	match RunState.phase:
		RunState.Phase.LOBBY:
			return DAY
		RunState.Phase.DAY:
			var evening: float = 1.0 - clampf(RunState.get_time_left() / EVENING, 0.0, 1.0)
			return LightMood.blend(DAY, DUSK, evening * 0.6)
		RunState.Phase.DUSK:
			var part: float = clampf(RunState.phase_time / RunState.TIMINGS.dusk, 0.0, 1.0)
			# Первая треть догорает закатом, дальше синеет до ночи.
			if part < 0.35:
				return LightMood.blend(DAY, DUSK, 0.6 + 0.4 * part / 0.35)
			# Сначала медленно, под конец Тьма накрывает быстро.
			return LightMood.blend(DUSK, NIGHT, pow((part - 0.35) / 0.65, 1.5))
		RunState.Phase.RESULTS:
			return DUSK if RunState.outcome == RunState.Outcome.VICTORY else NIGHT
	return LightMood.blend(_night_from, NIGHT, smoothstep(0.0, NIGHTFALL, RunState.night_time))


func apply(mood: LightMood) -> void:
	_shown = mood
	shown = mood
	_sun.visible = mood.light_energy > 0.001
	_sun.light_color = mood.light_color
	_sun.light_energy = mood.light_energy
	_sun.rotation = Vector3(deg_to_rad(-mood.light_height), deg_to_rad(mood.light_side), 0.0)
	var env: Environment = _world.environment
	env.ambient_light_color = mood.ambient_color
	env.ambient_light_energy = mood.ambient_energy
	env.fog_light_color = mood.fog_color
	_apply_eyes()
	env.adjustment_saturation = mood.saturation
	env.adjustment_contrast = mood.contrast
	var sky: ShaderMaterial = env.sky.sky_material
	sky.set_shader_parameter(&"top_color", mood.sky_top)
	sky.set_shader_parameter(&"horizon_color", mood.sky_horizon)
	sky.set_shader_parameter(&"cloud_color", mood.cloud_color)
	sky.set_shader_parameter(&"cloud_amount", mood.cloud_amount)
	sky.set_shader_parameter(&"disc_color", mood.disc_color)
	sky.set_shader_parameter(&"disc_size", mood.disc_size)
	sky.set_shader_parameter(&"stars", mood.stars)
	get_tree().set_group(IndoorAir.HOUSE_GROUP, &"ambient_color_energy", mood.house_energy)
	get_tree().set_group(IndoorAir.CHURCH_GROUP, &"ambient_color_energy", mood.church_energy)
	_veil.show_mood(mood)


## Шагнул в дом — сначала черно, потом проступают очертания. Вышел — на миг слепит.
func _adapt_eyes(delta: float) -> void:
	var camera: Camera3D = get_viewport().get_camera_3d()
	var is_indoors: bool = camera != null and House.find_at(get_tree(), camera.global_position) != null
	_indoors = move_toward(_indoors, float(is_indoors), delta / 0.3)
	_eyes = move_toward(_eyes, float(is_indoors), delta / (EYES_OPEN_TIME if is_indoors else EYES_CLOSE_TIME))
	_apply_eyes()


func _apply_eyes() -> void:
	var env: Environment = _world.environment
	env.tonemap_exposure = _shown.exposure * lerpf(1.0, EYES_GAIN, smoothstep(0.0, 1.0, _eyes))
	env.fog_density = _shown.fog_density * lerpf(1.0, INDOOR_FOG, _indoors)
