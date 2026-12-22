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
@export_group("Под крышей")
## Рассеянный свет внутри домов и в церкви. Уличный туда не попадает.
@export var house_energy: float = 0.05
@export var church_energy: float = 0.2
## Свет, который падает в дом через пролом в крыше.
@export var roof_light: float = 0.0
@export_group("Тьма")
## Сколько метров ей осталось до стен церкви и сколько света она съедает на метре.
@export var dark_distance: float = 150.0
@export var dark_density: float = 0.0
## За сколько метров Тьмы человек с фонариком ещё различает врага. Воздух в церковном зале чистый и не считается.
## Картинку это не меняет: по этому числу смотрят боты, иначе они стреляли бы туда, где игрок видит черноту.
@export var sight_distance: float = 150.0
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


func get_direction_to_light() -> Vector3:
	return Basis.from_euler(Vector3(deg_to_rad(-light_height), deg_to_rad(light_side), 0.0)).z


static func blend(a: LightMood, b: LightMood, weight: float) -> LightMood:
	var mood := LightMood.new()
	for property: Dictionary in mood.get_property_list():
		if property.usage & PROPERTY_USAGE_SCRIPT_VARIABLE and property.type in [TYPE_FLOAT, TYPE_COLOR]:
			mood.set(property.name, lerp(a.get(property.name), b.get(property.name), weight))
	return mood
