class_name TownNote
extends Interactable
## Записка: читается взглядом, брать её не нужно.

@export_multiline var text: String = ""


func _get_prompt(_player: Node3D) -> String:
	return text
