class_name FootGroundPost
extends SkeletonModifier3D
## FootGround 的后半段：排在 LegIK 之后，把脚掌朝向还原成动画朝向。

var src: FootGround


func _process_modification_with_delta(_delta: float) -> void:
	var sk := get_skeleton()
	if sk != null and src != null:
		src.align_feet(sk)
