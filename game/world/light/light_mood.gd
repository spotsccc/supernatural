class_name LightMood
extends Resource
## Свет и воздух одного времени суток. Три файла: day, dusk, night. DayNight переливает один в другой.

@export_group("Солнце или луна")
@export var light_color: Color = Color.WHITE
@export var light_energy: float = 1.0
## Высота над горизонтом и сторона света, в градусах.
@export var light_height: float = 35.0
@export var light_side: float = 60.0
@export_group("Рассеянный свет")
@export var ambient_color: Color = Color.WHITE
@export var ambient_energy: float = 1.0
@export_group("Туман")
@export var fog_color: Color = Color.WHITE
@export var fog_density: float = 0.005
@export_group("Небо")
@export var sky_top: Color = Color.WHITE
@export var sky_horizon: Color = Color.WHITE
@export var cloud_color: Color = Color.WHITE
@export var cloud_amount: float = 0.5
@export var disc_color: Color = Color.WHITE
@export var disc_size: float = 0.03
@export var stars: float = 0.0
@export_group("Картинка")
@export var exposure: float = 1.0
@export var saturation: float = 1.0
@export var contrast: float = 1.0


static func blend(a: LightMood, b: LightMood, weight: float) -> LightMood:
	var mood := LightMood.new()
	for property: Dictionary in mood.get_property_list():
		if property.usage & PROPERTY_USAGE_SCRIPT_VARIABLE and property.type in [TYPE_FLOAT, TYPE_COLOR]:
			mood.set(property.name, lerp(a.get(property.name), b.get(property.name), weight))
	return mood
