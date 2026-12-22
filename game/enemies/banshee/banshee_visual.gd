class_name BansheeVisual
extends Node3D
## Внешний вид банши. Анимации двигают blend shape "mad" и "burn",
## а этот скрипт передаёт их значения в шейдер. Скрипт не трогает игровую логику.

const SHADER: Shader = preload("banshee.gdshader")
const MAD_FACE: Texture2D = preload("banshee_face_mad.png")

var _mesh: MeshInstance3D
var _mad: int
var _burn: int
var _materials: Array[ShaderMaterial] = []


func _ready() -> void:
	_mesh = find_children("*", "MeshInstance3D", true, false)[0]
	_mad = _mesh.find_blend_shape_by_name("mad")
	_burn = _mesh.find_blend_shape_by_name("burn")
	for i in _mesh.mesh.get_surface_count():
		var source := _mesh.mesh.surface_get_material(i) as BaseMaterial3D
		var material := ShaderMaterial.new()
		material.shader = SHADER
		material.set_shader_parameter("albedo_tex", source.albedo_texture)
		if source.normal_texture:
			material.set_shader_parameter("normal_tex", source.normal_texture)
			material.set_shader_parameter("has_normal", true)
		if source.resource_name == "banshee_face":
			material.set_shader_parameter("mad_tex", MAD_FACE)
			material.set_shader_parameter("has_mad", true)
		_mesh.set_surface_override_material(i, material)
		_materials.append(material)


func _process(_delta: float) -> void:
	for material in _materials:
		material.set_shader_parameter("mad", _mesh.get_blend_shape_value(_mad))
		material.set_shader_parameter("burn", _mesh.get_blend_shape_value(_burn))
