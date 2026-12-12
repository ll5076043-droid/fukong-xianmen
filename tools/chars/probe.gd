extends SceneTree
const SRC := "/workspace/work/assets/quat/x/ubc/Universal Base Characters[Standard]/Base Characters/Godot - UE/"
func _init() -> void:
	var doc := GLTFDocument.new()
	var st := GLTFState.new()
	print(doc.append_from_file(SRC + "Superhero_Male_FullBody.gltf", st))
	var root: Node = doc.generate_scene(st)
	var sk: Skeleton3D = root.find_children("*", "Skeleton3D", true, false)[0]
	print("skel path ", root.get_path_to(sk), " bones ", sk.get_bone_count())
	for b in ["root", "pelvis", "spine_01", "spine_03", "neck_01", "Head", "clavicle_l", "upperarm_l", "lowerarm_l", "hand_l", "thigh_l", "calf_l", "foot_l", "ball_l"]:
		var i := sk.find_bone(b)
		print(b, " ", sk.get_bone_global_rest(i).origin, " basisY ", sk.get_bone_global_rest(i).basis.y)
	for m in root.find_children("*", "MeshInstance3D", true, false):
		var mi := m as MeshInstance3D
		print("mesh ", mi.name, " ", mi.mesh.get_aabb(), " surf ", mi.mesh.get_surface_count(), " verts ", mi.mesh.surface_get_array_len(0), " skin ", mi.skin != null, " xf ", mi.transform.origin, " path ", root.get_path_to(mi))
	print("root xf ", (sk.get_parent() as Node3D).transform)
	quit()
