class_name PlayerBodyStats
extends Resource
## Вид тела игрока: какие движения модели что показывают и на какую скорость они сняты.
## Чтобы сменить модель, достаточно поменять сцену и имена здесь, код останется прежним.

@export var model: PackedScene
## Роль → имя движения в модели. Роли перечислены в PlayerBody.
@export var clips: Dictionary[StringName, StringName] = {}
## Роль → скорость в м/с, при которой ноги не скользят. Нет в списке — движение идёт как снято.
@export var clip_speeds: Dictionary[StringName, float] = {}
## Цвета игроков по номеру слота.
@export var team_colors: Array[Color] = []
## Материал, который красим в цвет игрока. Если в модели его нет, подкрашиваем всё тело.
@export var team_material: String = "team"

@export_group("Руки и корпус")
## Насколько оружие у напарников ниже и ближе к телу, чем от первого лица: там оно висит у глаз.
@export var two_handed_shift: Vector3 = Vector3(0.0, -0.15, 0.17)
@export var one_handed_shift: Vector3 = Vector3(0.0, -0.17, 0.03)
@export var torch_shift: Vector3 = Vector3(-0.05, -0.12, 0.08)
## Какую часть наклона взгляда берёт на себя корпус. Остальное добирают голова и руки.
@export_range(0.0, 1.0) var torso_share: float = 0.45
## На сколько градусов корпус повёрнут боком, когда оружие держат двумя руками.
@export var two_handed_turn: float = 32.0
