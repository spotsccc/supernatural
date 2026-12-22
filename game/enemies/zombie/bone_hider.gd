class_name BoneHider
extends SkeletonModifier3D
## Прячет часть тела: сжимает кость в точку, и кожа на ней стягивается туда же.
## Нужен, когда голову разнесло. Должен стоять после ragdoll, чтобы тот не вернул размер.

var bone: int = -1


func _process_modification_with_delta(_delta: float) -> void:
	var skeleton: Skeleton3D = get_skeleton()
	if skeleton == null or bone == -1:
		return
	var pose: Transform3D = skeleton.get_bone_global_pose(bone)
	pose.basis = pose.basis.orthonormalized().scaled(Vector3.ONE * 0.001)
	skeleton.set_bone_global_pose(bone, pose)
