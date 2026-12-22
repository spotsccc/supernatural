class_name PlantField
extends MultiMeshInstance3D
## Много одинаковых растений одним вызовом рисования. Места записаны здесь, а не в MultiMesh:
## при сборке без видеокарты Godot сохранил бы его пустым.

@export var mesh: Mesh
## По 12 чисел на растение: строки матрицы 3 × 4.
@export var places: PackedFloat32Array = []


func _ready() -> void:
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.mesh = mesh
	multi.instance_count = places.size() / 12
	multi.buffer = places
	multimesh = multi


static func pack(transforms: Array) -> PackedFloat32Array:
	var result := PackedFloat32Array()
	for t: Transform3D in transforms:
		result.append_array([
			t.basis.x.x, t.basis.y.x, t.basis.z.x, t.origin.x,
			t.basis.x.y, t.basis.y.y, t.basis.z.y, t.origin.y,
			t.basis.x.z, t.basis.y.z, t.basis.z.z, t.origin.z,
		])
	return result
