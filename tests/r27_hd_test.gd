extends SceneTree
## v94：弟子换成自绑骨架的 mint.gg 古装人物；长老、掌门仍用旧模型
var fails := 0
func ok(n: String, c: bool, info := "") -> void:
	print(("PASS " if c else "FAIL ") + n + ((" " + info) if info != "" else ""))
	if not c: fails += 1

func _init() -> void:
	run.call_deferred()

func run() -> void:
	ok("assets", DiscipleAnim.char_assets())
	for g in 2:
		var ch := DiscipleAnim.instantiate_character(g)
		root.add_child(ch)
		var sk := ch.get_node("Armature/Skeleton3D") as Skeleton3D
		var robe := sk.get_node_or_null("Robe") as MeshInstance3D
		ok("hd_%d" % g, bool(ch.get_meta("hd", false)) and robe != null and robe.skin != null)
		ok("one_part_%d" % g, sk.get_node_or_null("Body") == null and sk.get_node_or_null("Hair") == null)
		var tris := robe.mesh.get_faces().size() / 3 if robe != null else 0
		ok("detail_%d" % g, tris > 15000 and tris < 40000, str(tris))
		ok("bones_%d" % g, sk.get_bone_count() == 65 and sk.find_bone("pelvis") >= 0)
		# 绑定数与骨骼一致，权重有效
		var a: Array = robe.mesh.surface_get_arrays(0)
		var w: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]
		var bad := 0
		for i in range(0, w.size(), 4):
			var s := w[i] + w[i + 1] + w[i + 2] + w[i + 3]
			if absf(s - 1.0) > 0.01:
				bad += 1
		ok("weights_%d" % g, bad == 0 and robe.skin.get_bind_count() == 65, str(bad))
		# 播放走路后网格包围盒合理（不炸开）
		var ap := AnimationPlayer.new()
		ch.add_child(ap)
		ap.add_animation_library("", load("res://models/chars/anims.res"))
		ap.play("Walk_Loop")
		ap.seek(0.5, true)
		await process_frame
		var hb := sk.get_bone_global_pose(sk.find_bone("Head")).origin
		ok("pose_%d" % g, hb.y > 1.2 and hb.y < 1.8, str(hb))
		# 配色参数照旧可设
		CharDress.dress(ch, 0.37, g, 1)
		ok("dress_no_bun_%d" % g, sk.get_node_or_null("Dress_Hair") == null)
		ch.queue_free()
	# v95：实拍山石变体；长老换新模型并有银发参数
	ok("rock_variants", Flora.rock_variants().size() >= 6, str(Flora.rock_variants().size()))
	var el := SectElders.new()
	root.add_child(el)
	var eld := el.make_elder(0)
	root.add_child(eld)
	var er := eld.find_children("Robe", "MeshInstance3D", true, false)
	ok("elder_hd", bool(eld.get_meta("hd", false)) and not er.is_empty() and float((er[0] as GeometryInstance3D).get_instance_shader_parameter("silver")) > 0.5)
	ok("elder_beard", not eld.find_children("Beard", "MeshInstance3D", true, false).is_empty())
	eld.queue_free()
	var old := DiscipleAnim.instantiate_character(0, false)
	ok("legacy", old.get_node_or_null("Armature/Skeleton3D/Hair") != null and not bool(old.get_meta("hd", false)))
	old.free()
	await process_frame
	print("R27_HD_ALL_PASS" if fails == 0 else "R27_HD_FAIL %d" % fails)
	quit(1 if fails else 0)
