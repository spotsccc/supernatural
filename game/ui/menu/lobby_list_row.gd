class_name LobbyListRow
extends Button
## Одно лобби в списке поиска.

@onready var _count: Label = %Count


func setup(info: LobbyInfo) -> void:
	text = info.title
	_count.text = "%d/%d" % [info.players, Network.SETTINGS.max_players]
