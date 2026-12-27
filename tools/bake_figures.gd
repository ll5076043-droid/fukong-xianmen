extends SceneTree
## v102：大陆远景人物与马匹的烘焙（models/mainland/fig_*.res）。
## 云下大陆上的行军、商队、村民、御剑弟子都是 MultiMesh：同一套弟子骨架人物摆好姿势后在 CPU 上蒙皮成静态网格，
## 再按部位写顶点色（道袍处 alpha=1，运行时按势力换袍色；腰带 alpha=0.5 换滚边色），减面到约千面以内。
## 马匹用 Quaternius Horse_White（CC0），原模型本就是平涂材质，直接取材质色作顶点色。
## 用法：godot --headless --path . --script tools/bake_figures.gd
const OUT := "res://models/mainland/"
const HORSE := "/workspace/work/assets/quat/animals/Horse_White.glb"
const SKIN := Color(0.93, 0.78, 0.66, 0.0)
const HAIR := Color(0.07, 0.06, 0.06, 0.0)
const SHOE := Color(0.16, 0.12, 0.10, 0.0)
const STEEL := Color(0.72, 0.75, 0.80, 0.0)


func _init() -> void:
	call_deferred("run")


func run() -> void:
	DiscipleAnim.char_assets()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var n := 0
	if OS.get_environment("ONLY") == "wolf":
		n += _wolf()
		print("BAKE_FIGURES_DONE ", n)
		quit()
		return
	# 步行四帧（男/女）、站立、御剑站姿、持兵器站立（围城）
	for g in 2:
		var ch: Node3D = DiscipleAnim.instantiate_character(g, false)
		root.add_child(ch)
		var ap := AnimationPlayer.new()
		ch.add_child(ap)
		ap.add_animation_library("", DiscipleAnim._char_lib)
		CharDress.accessorize(ch, g, 0, true, 1, Color(0.8, 0.7, 0.4))
		await process_frame
		var walk := DiscipleAnim._char_lib.get_animation("Walk_Loop")
		for f in 4:
			n += int(_save(_pose(ch, ap, "Walk_Loop", walk.length * float(f) / 4.0), "fig_walk%d_%d" % [g, f]))
		n += int(_save(_pose(ch, ap, "Idle_Loop", 0.3), "fig_idle_%d" % g))
		n += int(_save(_pose(ch, ap, "Sword_Idle", 0.2), "fig_guard_%d" % g))
		n += int(_save(_pose(ch, ap, "Spell_Simple_Idle_Loop", 0.4), "fig_fly_%d" % g))
		ch.queue_free()
	n += _horse()
	n += _wolf()
	print("BAKE_FIGURES_DONE ", n)
	quit()


func _save(m: ArrayMesh, nm: String) -> bool:
	if m == null:
		print("FAIL ", nm)
		return false
	var e := ResourceSaver.save(m, OUT + nm + ".res", ResourceSaver.FLAG_COMPRESS)
	print(nm, " tris=", _tris(m), " aabb=", m.get_aabb())
	return e == OK


func _tris(m: Mesh) -> int:
	var t := 0
	for s in m.get_surface_count():
		var il: int = m.surface_get_array_index_len(s)
		t += (il if il > 0 else m.surface_get_array_len(s)) / 3
	return t


func _pose(ch: Node3D, ap: AnimationPlayer, clip: String, t: float) -> ArrayMesh:
	ap.play(clip)
	ap.seek(t, true)
	ap.advance(0.0)
	var sk := ch.get_node("Armature/Skeleton3D") as Skeleton3D
	if sk.has_method("force_update_all_bone_transforms"):
		sk.call("force_update_all_bone_transforms")
	var inv := ch.global_transform.affine_inverse()
	var sk_x := inv * sk.global_transform
	var P := PackedVector3Array()
	var Nn := PackedVector3Array()
	var C := PackedColorArray()
	var I := PackedInt32Array()
	for mi in ch.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		var nm := str(m.name)
		var par := str(m.get_parent().name)
		if par == "Dress_Hat" or nm == "Eyebrows":
			continue
		var col := Color(1, 1, 1, 0)
		match nm:
			"Body": col = SKIN
			"Eyes": col = HAIR
			"Hair": col = HAIR
			"Shoes": col = SHOE
			"Robe": col = Color(1, 1, 1, 1)
		if par == "Dress_Hair": col = HAIR
		elif par == "Dress_Sword": col = STEEL
		elif par == "Dress_Belt": col = Color(1, 1, 1, 0.5)
		for s in m.mesh.get_surface_count():
			var a: Array = m.mesh.surface_get_arrays(s)
			var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
			var nr: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
			var base := P.size()
			if m.skin != null:
				var skin := m.skin
				var bones: PackedInt32Array = a[Mesh.ARRAY_BONES]
				var wts: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]
				var per: int = bones.size() / v.size()
				var mats: Array[Transform3D] = []
				for j in skin.get_bind_count():
					var bi := skin.get_bind_bone(j)
					if bi < 0:
						bi = sk.find_bone(skin.get_bind_name(j))
					mats.append(sk_x * sk.get_bone_global_pose(bi) * skin.get_bind_pose(j))
				for k in v.size():
					var acc := Vector3.ZERO
					var accn := Vector3.ZERO
					var wsum := 0.0
					for q in per:
						var w := wts[k * per + q]
						if w <= 0.0:
							continue
						var M: Transform3D = mats[bones[k * per + q]]
						acc += (M * v[k]) * w
						accn += (M.basis * nr[k]) * w
						wsum += w
					if wsum > 0.0:
						acc /= wsum
					P.append(acc)
					Nn.append(accn.normalized())
			else:
				var att := m.get_parent() as BoneAttachment3D
				var X := inv * m.global_transform
				if att != null:
					X = sk_x * sk.get_bone_global_pose(sk.find_bone(att.bone_name)) * m.transform
				for k in v.size():
					P.append(X * v[k])
					Nn.append((X.basis * nr[k]).normalized())
			var vc: Variant = a[Mesh.ARRAY_COLOR]
			for k in v.size():
				if col.a == 0.0 and vc is PackedColorArray and (vc as PackedColorArray).size() == v.size() and par.begins_with("Dress_") and par != "Dress_Hair":
					var cc: Color = (vc as PackedColorArray)[k]
					C.append(Color(cc.r, cc.g, cc.b, 0.0))
				else:
					C.append(col)
			var idx: Variant = a[Mesh.ARRAY_INDEX]
			if idx is PackedInt32Array and (idx as PackedInt32Array).size() > 0:
				for x in idx:
					I.append(base + x)
			else:
				for k in v.size():
					I.append(base + k)
	return _decimate(P, Nn, C, I, 900)


## ImporterMesh 生成 LOD，取面数最接近 target 的一级
func _decimate(P: PackedVector3Array, Nn: PackedVector3Array, C: PackedColorArray, I: PackedInt32Array, target: int) -> ArrayMesh:
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = P
	arr[Mesh.ARRAY_NORMAL] = Nn
	arr[Mesh.ARRAY_COLOR] = C
	arr[Mesh.ARRAY_INDEX] = I
	var im := ImporterMesh.new()
	im.add_surface(Mesh.PRIMITIVE_TRIANGLES, arr)
	im.generate_lods(25.0, 60.0, [])
	var best: PackedInt32Array = I
	for l in im.get_surface_lod_count(0):
		var li: PackedInt32Array = im.get_surface_lod_indices(0, l)
		if li.size() / 3 >= target * 0.6:
			best = li
	var out := []
	out.resize(Mesh.ARRAY_MAX)
	out[Mesh.ARRAY_VERTEX] = P
	out[Mesh.ARRAY_NORMAL] = Nn
	out[Mesh.ARRAY_COLOR] = C
	out[Mesh.ARRAY_INDEX] = best
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, out)
	return am


func _horse() -> int:
	if not FileAccess.file_exists(HORSE):
		print("FAIL horse missing")
		return 0
	var doc := GLTFDocument.new()
	var st := GLTFState.new()
	if doc.append_from_file(HORSE, st) != OK:
		print("FAIL horse load")
		return 0
	var h: Node3D = doc.generate_scene(st)
	root.add_child(h)
	var ap := h.find_child("AnimationPlayer", true, false) as AnimationPlayer
	var clip := ""
	for c in ap.get_animation_list():
		if str(c).to_lower().contains("walk"):
			clip = str(c)
			break
	print("horse clips ", ap.get_animation_list(), " use ", clip)
	var L := ap.get_animation(clip).length
	var n := 0
	for f in 4:
		ap.play(clip)
		ap.seek(L * float(f) / 4.0, true)
		ap.advance(0.0)
		n += int(_save(_pose_generic(h), "horse_walk%d" % f))
	return n


## v109：域外魔潮里的魔狼（宗门护山狼同一模型 models/beasts/wolf.glb，Quaternius CC0），奔跑四帧；颜色运行时由魔物着色器压暗
func _wolf() -> int:
	var ps := load("res://models/beasts/wolf.glb") as PackedScene
	if ps == null:
		print("FAIL wolf load")
		return 0
	var h: Node3D = ps.instantiate()
	root.add_child(h)
	var ap := h.find_child("AnimationPlayer", true, false) as AnimationPlayer
	var clip := ""
	for want in ["gallop", "run", "walk"]:
		for c in ap.get_animation_list():
			if clip == "" and str(c).to_lower().contains(want):
				clip = str(c)
	print("wolf clips ", ap.get_animation_list(), " use ", clip)
	var L := ap.get_animation(clip).length
	var n := 0
	_keep_col = true
	_height = 1.1
	for f in 4:
		ap.play(clip)
		ap.seek(L * float(f) / 4.0, true)
		ap.advance(0.0)
		n += int(_save(_pose_generic(h), "mo_wolf%d" % f))
	_keep_col = false
	_height = 1.6
	h.queue_free()
	return n


var _keep_col := false
var _height := 1.6


func _pose_generic(h: Node3D) -> ArrayMesh:
	var inv := h.global_transform.affine_inverse()
	var P := PackedVector3Array()
	var Nn := PackedVector3Array()
	var C := PackedColorArray()
	var I := PackedInt32Array()
	for mi in h.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		var sk := m.get_node_or_null(m.skeleton) as Skeleton3D
		var sk_x := inv * sk.global_transform if sk != null else Transform3D()
		for s in m.mesh.get_surface_count():
			var a: Array = m.mesh.surface_get_arrays(s)
			var mat := m.get_active_material(s) as BaseMaterial3D
			var col := mat.albedo_color if mat != null else Color(0.8, 0.8, 0.8)
			# 白马太显眼：浅色毛皮改栗色，鬃毛、蹄子保持深色
			if col.get_luminance() > 0.6 and not _keep_col:
				col = Color(0.50, 0.33, 0.20)
			col.a = 0.0
			var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
			var nr: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
			var base := P.size()
			if m.skin != null and sk != null:
				var bones: PackedInt32Array = a[Mesh.ARRAY_BONES]
				var wts: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]
				var per: int = bones.size() / v.size()
				var mats: Array[Transform3D] = []
				for j in m.skin.get_bind_count():
					var bi := m.skin.get_bind_bone(j)
					if bi < 0:
						bi = sk.find_bone(m.skin.get_bind_name(j))
					mats.append(sk_x * sk.get_bone_global_pose(bi) * m.skin.get_bind_pose(j))
				for k in v.size():
					var acc := Vector3.ZERO
					var accn := Vector3.ZERO
					var ws := 0.0
					for q in per:
						var w := wts[k * per + q]
						if w <= 0.0:
							continue
						acc += (mats[bones[k * per + q]] * v[k]) * w
						accn += (mats[bones[k * per + q]].basis * nr[k]) * w
						ws += w
					P.append(acc / maxf(ws, 1e-5))
					Nn.append(accn.normalized())
			else:
				var X := inv * m.global_transform
				for k in v.size():
					P.append(X * v[k])
					Nn.append((X.basis * nr[k]).normalized())
			for k in v.size():
				C.append(col)
			var idx: Variant = a[Mesh.ARRAY_INDEX]
			if idx is PackedInt32Array and (idx as PackedInt32Array).size() > 0:
				for x in idx:
					I.append(base + x)
			else:
				for k in v.size():
					I.append(base + k)
	# 马高约 1.6 米：归一到站在原点
	var bb := AABB()
	for i in P.size():
		bb = AABB(P[i], Vector3.ZERO) if i == 0 else bb.expand(P[i])
	var s := _height / maxf(bb.size.y, 0.01)
	for i in P.size():
		P[i] = Vector3(P[i].x - bb.get_center().x, P[i].y - bb.position.y, P[i].z - bb.get_center().z) * s
	return _decimate(P, Nn, C, I, 1200)
