class_name Hitbox
extends StaticBody3D
## Хитбокс одной части тела. Висит на кости (через BoneAttachment3D) и двигается вместе с ней.
## Хитбоксы лежат прямо в сцене зомби: Model/Armature/Skeleton3D/Hitbox_<часть>/Box.
## Их можно двигать и менять размер формы в редакторе.
## Пули попадают в него, а он передаёт урон своему врагу с множителем группы.
## Оружию не нужно знать про хитбоксы: у хитбокса те же методы, что у самой цели.
##
## Хитбоксов много (16), а групп урона мало (7), как в Source/CS: множитель задаётся
## на группу, а не на каждый бокс. Имя конкретного бокса (part) остаётся для будущих
## реакций: попал в голень — хромает, в кисть — оторвало руку.

## Слой физики хитбоксов (слой 3). Его видит только луч выстрела, с игроками и миром
## хитбокс не сталкивается. В сцене у хитбоксов стоит collision_layer = 4 — это он и есть.
const LAYER: int = 1 << 2

enum Group { HEAD, CHEST, STOMACH, LEFT_ARM, RIGHT_ARM, LEFT_LEG, RIGHT_LEG }

## Одна таблица множителей урона на группу. Шея входит в группу головы.
const MULTIPLIER: Dictionary[Group, float] = {
	Group.HEAD: 2.0,
	Group.CHEST: 1.0,
	Group.STOMACH: 1.0,
	Group.LEFT_ARM: 0.75,
	Group.RIGHT_ARM: 0.75,
	Group.LEFT_LEG: 0.75,
	Group.RIGHT_LEG: 0.75,
}

## Отладка: печатать и показывать точку попадания с именем бокса и группы.
static var debug_hits: bool = false

## Группа урона этого бокса.
@export var group: Group = Group.HEAD
## Кому передавать урон. Заполняет ZombieBody при запуске.
var owner_enemy: Node
## Имя части тела: Hitbox_LeftShin → LeftShin.
var part: StringName:
	get: return StringName(String(get_parent().name).trim_prefix("Hitbox_"))


func get_multiplier() -> float:
	return MULTIPLIER[group]


## true — пуле здесь не во что попасть: исключи этот хитбокс из луча и веди луч дальше.
func lets_through(is_blessed: bool) -> bool:
	return owner_enemy is Enemy and (owner_enemy as Enemy).lets_through(is_blessed)


## Пули этого оружия вязнут в нём без вреда.
func absorbs(source: DamageInfo.Source) -> bool:
	return owner_enemy is Enemy and (owner_enemy as Enemy).absorbs(source)


## Удар или пуля по этой части тела. Враг получает урон уже с множителем.
func apply_damage(info: DamageInfo) -> void:
	info.multiplier = get_multiplier()
	if debug_hits:
		_show_debug_hit(info.point, info.get_total())
	if owner_enemy.has_method(&"apply_damage"):
		owner_enemy.call(&"apply_damage", info)
	else:
		owner_enemy.call(&"take_hit", info.get_total(), info.point, info.direction)


## Старый вход для сцен съёмки. Новый код зовёт apply_damage.
func take_hit(amount: int, point: Vector3, direction: Vector3) -> void:
	var damage: int = roundi(amount * get_multiplier())
	if debug_hits:
		_show_debug_hit(point, damage)
	owner_enemy.call(&"take_hit", damage, point, direction)


func take_damage(amount: int) -> void:
	owner_enemy.call(&"take_damage", roundi(amount * get_multiplier()))


func is_alive() -> bool:
	return owner_enemy.call(&"is_alive")


func _show_debug_hit(point: Vector3, damage: int) -> void:
	var group_name: String = Group.keys()[group]
	print("[попадание] ", part, " (", group_name, ", x", get_multiplier(), ") урон ", damage, " @ ", point)
	# Красная точка и подпись в месте попадания, исчезают через 2 секунды.
	var marker := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.02
	sphere.height = 0.04
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = Color.RED
	material.no_depth_test = true
	sphere.material = material
	marker.mesh = sphere
	var label := Label3D.new()
	label.text = "%s (%s)" % [part, group_name]
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.font_size = 24
	label.pixel_size = 0.002
	label.position.y = 0.06
	marker.add_child(label)
	get_tree().current_scene.add_child(marker)
	marker.global_position = point
	get_tree().create_timer(2.0).timeout.connect(marker.queue_free)
