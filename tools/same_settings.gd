extends SceneTree
## Одинаковы ли по смыслу два файла настроек Godot (project.godot, .import): код выхода 0, если да.
## Редактор переписывает их в свой вид, и по байтам они отличаются без настоящих правок.
## godot --headless -s tools/same_settings.gd -- первый второй


func _init() -> void:
	var paths: PackedStringArray = OS.get_cmdline_user_args()
	var files: Array[ConfigFile] = [ConfigFile.new(), ConfigFile.new()]
	for i: int in 2:
		if files[i].load(paths[i]) != OK:
			quit(1)
			return
	quit(0 if _covers(files[0], files[1]) and _covers(files[1], files[0]) else 1)


func _covers(one: ConfigFile, other: ConfigFile) -> bool:
	for section: String in one.get_sections():
		for key: String in one.get_section_keys(section):
			if var_to_str(one.get_value(section, key)) != var_to_str(other.get_value(section, key)):
				return false
	return true
