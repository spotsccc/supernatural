class_name DarkVeil
extends MeshInstance3D
## Показывает подступающую Тьму. Где она сейчас и насколько густа, говорит LightMood.
## Место зала берёт у церкви, без церкви на карте Тьмы нет.

var _hall: ReflectionProbe


func show_mood(mood: LightMood) -> void:
	if not is_instance_valid(_hall):
		_hall = get_tree().get_first_node_in_group(IndoorAir.CHURCH_GROUP) as ReflectionProbe
	visible = _hall != null and mood.dark_density > 0.001
	if not visible:
		return
	var veil: ShaderMaterial = material_override
	veil.set_shader_parameter(&"to_hall", Projection(_hall.global_transform.affine_inverse()))
	veil.set_shader_parameter(&"hall_half", Vector2(_hall.size.x, _hall.size.z) * 0.5)
	veil.set_shader_parameter(&"distance_left", mood.dark_distance)
	veil.set_shader_parameter(&"density", mood.dark_density)
