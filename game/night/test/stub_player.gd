class_name StubPlayer
extends CharacterBody3D
## Игрок-заглушка для проверки ночи: имеет инвентарь и флаги Vitals, принимает урон.


class StubVitals extends Node:
	var is_downed: bool = false
	var is_dead: bool = false


var health: float = 100.0
var vitals: StubVitals = StubVitals.new()
var inventory: Inventory = Inventory.new()


static func create(id: int, at: Vector3) -> StubPlayer:
	var player := StubPlayer.new()
	player.name = str(id)
	player.position = at
	return player


func _init() -> void:
	add_to_group(&"players")
	vitals.name = "Vitals"
	inventory.name = "Inventory"
	add_child(vitals)
	add_child(inventory)
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.35
	capsule.height = 1.8
	shape.shape = capsule
	shape.position.y = 0.9
	add_child(shape)


func apply_damage(info: DamageInfo) -> void:
	health -= info.get_total()
	if health <= 0.0:
		vitals.is_downed = true
