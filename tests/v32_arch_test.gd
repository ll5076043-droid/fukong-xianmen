extends SceneTree
## v32 程序化建筑 / 平滑岛面测试：godot --headless --path . --script res://tests/v32_arch_test.gd
const GLB_KEEP := ["field", "wood", "tree", "lamp", "pond", "beast"]
var fails := 0
var n := 0


func ok(name: String, c: bool, info := "") -> void:
	n += 1
	if c:
		print("PASS ", name)
	else:
		fails += 1
		print("FAIL ", name, " ", info)


func _init() -> void:
	call_deferred("run")


func run() -> void:
	SaveData.dir = "/tmp/v32-arch/"
	DirAccess.make_dir_recursive_absolute(SaveData.dir)
	var B: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/sect_data.json"))["B"]
	# 1 每种建筑都有模型（程序化或保留的自然物 GLB）
	var missing: Array = []
	for t in B:
		if not ArchGen.has(t) and not t in GLB_KEEP:
			missing.append(t)
	ok("every_type_has_model", missing.is_empty(), str(missing))
	# 2 每个程序化模型：能生成、最多 2 个材质面、尺寸贴合占地、底部贴地
	var t0 := Time.get_ticks_usec()
	var sigs := {}
	var bad: Array = []
	for k in ArchGen.KINDS:
		var s: float = float(B[k]["s"]) if B.has(k) else 1.0
		for tier in 3:
			var m: ArrayMesh = ArchGen.mesh(k, tier)
			var a := m.get_aabb()
			var w := maxf(a.size.x, a.size.z)
			if m.get_surface_count() < 1 or (m.get_surface_count() > 2 and not GlbKit.has(k)) or w > 2.0 * s + 0.15 or w < 0.45 * s or a.size.y < 0.3 or a.position.y < -0.06:
				bad.append("%s#%d w=%.2f h=%.2f y0=%.2f surf=%d" % [k, tier, w, a.size.y, a.position.y, m.get_surface_count()])
		var m0: ArrayMesh = ArchGen.mesh(k, 0)
		sigs["%d|%.2f|%.2f|%.2f" % [m0.surface_get_array_len(0), m0.get_aabb().size.x, m0.get_aabb().size.y, m0.get_aabb().size.z]] = k
	var gen_ms := (Time.get_ticks_usec() - t0) / 1000.0
	ok("arch_meshes_valid", bad.is_empty(), str(bad))
	ok("arch_one_model_per_type", sigs.size() == ArchGen.KINDS.size(), "%d/%d" % [sigs.size(), ArchGen.KINDS.size()])
	ok("arch_cached", ArchGen.mesh("hall", 1) == ArchGen.mesh("hall", 1))
	ok("arch_tier_differs", ArchGen.mesh("dorm", 0).surface_get_array_len(0) != ArchGen.mesh("dorm", 1).surface_get_array_len(0))
	ok("arch_generation_fast", gen_ms < 3000.0, "%.0fms" % gen_ms)
	ok("glow_surface_unshaded", ArchGen.mesh("array", 0).surface_get_material(1).shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED)
	ok("tier_of", ArchGen.tier_of(1) == 0 and ArchGen.tier_of(3) == 1 and ArchGen.tier_of(5) == 2)
	# 3 游戏内：建筑节点用的就是对应类型 / 档位的程序化模型，升级换档
	var main: Node = load("res://main.gd").new()
	root.add_child(main)
	await process_frame
	var rt: GameRuntime = main.runtime
	ok("import", rt.import_game(FileAccess.get_file_as_string("res://tests/scen/s2_full.json")))
	rt.running = false
	main.go("sect")
	for i in 4:
		await process_frame
	var sect: Node = main._cur
	sect.refresh_state()
	var live: Node = sect.get_node("LiveSect")
	var wrong: Array = []
	var arch_b: Dictionary = {}
	for b in rt.state["buildings"]:
		var node: MeshInstance3D = live.get_node_or_null("BuildingMesh_" + str(int(b["id"])))
		if node == null:
			wrong.append("missing %s" % b["type"])
			continue
		if ArchGen.has(b["type"]):
			# v77：部分建筑按编号换成实景模型（见 sect.gd variant_of）
			var gk: String = sect.get_script().variant_of(str(b["type"]), int(b["lvl"]), int(b["id"]))
			if arch_b.is_empty() and gk == "" and sect.get_script().variant_of(str(b["type"]), 5, int(b["id"])) == "":
				arch_b = b
			var want: Mesh = GlbKit.mesh(gk) if gk != "" else ArchGen.mesh(sect.get_script().arch_kind(str(b["type"]), int(b["id"])), ArchGen.tier_of(int(b["lvl"])))
			if node.mesh != want:
				wrong.append(b["type"])
			var p: Vector3 = node.position
			if absf(p.y - sect.ground(p.x, p.z)) > 0.01:
				wrong.append("float %s" % b["type"])
	ok("ingame_arch_meshes", wrong.is_empty() and not arch_b.is_empty(), str(wrong))
	if not arch_b.is_empty():
		var old_lvl := int(arch_b["lvl"])
		arch_b["lvl"] = 5
		sect.refresh_state()
		var node2: MeshInstance3D = live.get_node("BuildingMesh_" + str(int(arch_b["id"])))
		ok("level_up_switches_tier", node2.mesh == ArchGen.mesh(arch_b["type"], 2))
		arch_b["lvl"] = old_lvl
		sect.refresh_state()
	# 4 岛面：顶点色平滑过渡（同一三角形内颜色不全相同的面占多数）
	var isl: MeshInstance3D = null
	for c in live.get_node("Islands").get_children() if live.get_node("Islands").get_child_count() > 0 else []:
		if c is MeshInstance3D:
			isl = c
	if isl == null and live.get_node("Islands") is MeshInstance3D:
		isl = live.get_node("Islands")
	var smooth := 0
	var flat := 0
	if isl != null:
		var arr := isl.mesh.surface_get_arrays(0)
		var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var ns: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
		var cs: PackedColorArray = arr[Mesh.ARRAY_COLOR]
		for i in range(0, vs.size(), 3):
			if ns[i].y < 0.97:
				continue
			if cs[i].is_equal_approx(cs[i + 1]) and cs[i].is_equal_approx(cs[i + 2]):
				flat += 1
			else:
				smooth += 1
	ok("island_top_smooth_colors", isl != null and smooth > flat, "smooth=%d flat=%d" % [smooth, flat])
	print("V32_ARCH %d/%d" % [n - fails, n])
	print("V32_ARCH_ALL_PASS" if fails == 0 else "V32_ARCH_FAIL")
	AudioKit.quit_tree(self)
