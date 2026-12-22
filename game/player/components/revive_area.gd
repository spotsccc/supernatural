class_name ReviveArea
extends Interactable
## Область вокруг лежачего игрока: напарник держит на ней кнопку и поднимает его.

@onready var player: Player = owner as Player


func _ready() -> void:
	hold_time = player.stats.revive_time


func _get_prompt(by: Node3D) -> String:
	return "Поднять напарника" if by != player and player.vitals.is_downed else ""


func _interact(by: Node3D) -> void:
	player.vitals.revive(by.name.to_int())
