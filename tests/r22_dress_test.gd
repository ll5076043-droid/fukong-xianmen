extends SceneTree
## v80 弟子装扮：godot --headless -s tests/r22_dress_test.gd
var fails := 0


func ok(name: String, c: bool, info := "") -> void:
	if c:
		print("PASS ", name)
	else:
		fails += 1
		print("FAIL ", name, " ", info)


func _init() -> void:
	call_deferred("run")


func run() -> void:
	DiscipleAnim.HD = false   # v94：此测试检查旧模型的分部件结构
	# 选择是确定的，而且 40 个种子里样式要够多
	var looks := {}
	var hairs := {}
	var swords := 0
	for i in 40:
		var key := 0.137 + float(i) * 1.618
		var a := CharDress.pick(key, i % 2, 1)
		var b := CharDress.pick(key, i % 2, 1)
		if a != b: ok("deterministic", false, str(key))
		looks["%d/%d/%d/%d" % [a["pal"], a["pat"], a["hair"], a["belt"]]] = true
		hairs["%d/%d" % [i % 2, a["hair"]]] = true
		if a["sword"]: swords += 1
		if a["height"] < 0.95 or a["height"] > 1.05: ok("height_range", false, str(a["height"]))
	ok("many_looks", looks.size() >= 25, str(looks.size()))
	ok("all_hair_styles", hairs.size() == 8, str(hairs.keys()))
	ok("some_swords", swords >= 5 and swords <= 25, str(swords))
	# 每种发式 / 佩饰都能生成网格
	var bad := []
	for g in 2:
		for s in CharDress.HAIR_STYLES:
			var m := CharDress._hair_mesh(g, s, Color(0.3, 0.4, 0.6))
			if (m == null or m.get_surface_count() == 0) and not (g == 1 and s == 0): bad.append("hair%d_%d" % [g, s])
			elif m != null and m.get_aabb().size.length() > 0.8: bad.append("big hair%d_%d" % [g, s])
		for k in [1, 2]:
			if CharDress._belt_mesh(k, g) == null: bad.append("belt%d_%d" % [k, g])
	if CharDress._sword_mesh() == null: bad.append("sword")
	ok("meshes", bad.is_empty(), str(bad))
	# 穿戴到真角色上：挂件在对应骨骼下，晋升后重做不重复
	var ch := DiscipleAnim.instantiate_character(0)
	root.add_child(ch)
	var key := 0.0
	for i in 200:
		key = 0.31 + float(i) * 0.77
		var p := CharDress.pick(key, 0, 1)
		if p["sword"] and int(p["belt"]) > 0: break
	CharDress.dress(ch, key, 0, 1)
	var sk := ch.get_node("Armature/Skeleton3D")
	ok("hair_attached", sk.get_node_or_null("Dress_Hair") != null and (sk.get_node("Dress_Hair") as BoneAttachment3D).bone_name == "Head")
	ok("sword_attached", sk.get_node_or_null("Dress_Sword") != null)
	ok("belt_attached", sk.get_node_or_null("Dress_Belt") != null)
	CharDress.dress(ch, key, 0, 2)
	await process_frame
	var n := 0
	for c in sk.get_children():
		if str(c.name).begins_with("Dress_Hair"): n += 1
	ok("redress_no_dupes", n == 1, str(n))
	var robe := ch.find_child("Robe", true, false) as GeometryInstance3D
	ok("pattern_set", robe.get_instance_shader_parameter("pattern") != null)
	# 发髻在头顶附近（角色空间 y 1.7~1.9）
	var hm := (sk.get_node("Dress_Hair/Mesh") as MeshInstance3D)
	var hb: AABB = hm.global_transform * hm.mesh.get_aabb()
	ok("hair_on_head", hb.get_center().y > 1.6 and hb.get_center().y < 1.95, str(hb))
	# v81：长老只戴冠；新增建筑款式都有烘焙网格
	var ch2 := DiscipleAnim.instantiate_character(0)
	root.add_child(ch2)
	CharDress.accessorize(ch2, 0, 4, false, 2, Color(0.5, 0.5, 0.5), 1)
	var sk2 := ch2.get_node("Armature/Skeleton3D")
	ok("elder_crown", sk2.get_node_or_null("Dress_Hair") != null and sk2.get_node_or_null("Dress_Sword") == null and sk2.get_node_or_null("Dress_Belt") != null)
	var SV: GDScript = load("res://scenes/sect.gd")
	var miss := []
	for k in SV.VARIANTS:
		for lv in range(1, 11):
			for id in 8:
				var gk: String = SV.variant_of(k, lv, id)
				if gk != "" and not ResourceLoader.exists(GlbKit.BAKED_DIR + gk + ".res"): miss.append(gk)
	ok("variants_baked", miss.is_empty(), str(miss))
	# v84：发色
	var hc := {}
	for i in 60:
		hc[CharDress.pick(float(i) * 1.37 + 0.11, i % 2, 0)["hcol"]] = true
	ok("hair_colours", hc.size() >= 4, str(hc.keys()))
	ok("hair_shader", (load("res://models/chars/mat_locks.tres") as ShaderMaterial).shader.code.contains("hair_tint"))
	# v82：建筑换色
	ok("tint_parts", BuildTint.part_of("temple_age3_roof") == 0 and BuildTint.part_of("house_age2_plaster") == 1 and BuildTint.part_of("Red_Dark") == 2 and BuildTint.part_of("Beam") == -1)
	var tinted := 0
	var tlooks := {}
	for id in 12:
		var mi := MeshInstance3D.new()
		mi.mesh = GlbKit.mesh("sh_temple_age3")
		tinted += BuildTint.apply(mi, id)
		tlooks[BuildTint.pick(id)] = true
		mi.free()
	ok("tint_applies", tinted > 0, str(tinted))
	ok("tint_varies", tlooks.size() >= 6, str(tlooks.size()))
	ok("komainu", GlbKit.has("sf_komainu"))
	var pm := MeshInstance3D.new()
	pm.mesh = ArchGen.mesh("dorm", 0)
	var hit := -1
	for id in 30:
		if BuildTint.pick(id).x != 0:
			hit = id
			break
	BuildTint.apply_inst(pm, hit)
	var rt: Variant = pm.get_instance_shader_parameter("roof_tint")
	ok("proc_tint", rt is Vector3 and (rt as Vector3) != Vector3.ONE, str(rt))
	pm.free()
	print("R22_DRESS_ALL_PASS" if fails == 0 else "R22_DRESS_FAIL %d" % fails)
	quit()
