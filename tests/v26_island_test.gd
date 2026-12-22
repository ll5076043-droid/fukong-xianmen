extends SceneTree
## v26 浮岛与景物测试：godot --headless --path . --script res://tests/v26_island_test.gd
var main: Node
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


static func ground_of(tris: PackedVector3Array, x: float, z: float) -> float:
	var best := -INF
	for t in range(0, tris.size(), 3):
		var a := tris[t]
		var b := tris[t + 1]
		var c := tris[t + 2]
		var d := (b.z - c.z) * (a.x - c.x) + (c.x - b.x) * (a.z - c.z)
		if absf(d) < 1e-6:
			continue
		var w1 := ((b.z - c.z) * (x - c.x) + (c.x - b.x) * (z - c.z)) / d
		var w2 := ((c.z - a.z) * (x - c.x) + (a.x - c.x) * (z - c.z)) / d
		var w3 := 1.0 - w1 - w2
		if w1 >= 0.0 and w2 >= 0.0 and w3 >= 0.0:
			best = maxf(best, w1 * a.y + w2 * b.y + w3 * c.y)
	return best


func run() -> void:
	var data := SectSim.load_data()
	var by := {}
	for t in data["tiles"]:
		var i := int(t[2])
		if not by.has(i):
			by[i] = []
		by[i].append(Vector2i(int(t[0]), int(t[1])))
	# 1 每座岛的岛面覆盖全部地块、高度接近 0、法线朝上
	for i in by:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var r: Dictionary = IslandGen.build_into(st, by[i], 11.0 + i * 5.0)
		var tris: PackedVector3Array = r["top_tris"]
		ok("isl%d_top_tri_count" % i, tris.size() == by[i].size() * 6, str(tris.size()))
		var covered := true
		var flat := true
		for t in by[i]:
			var g := ground_of(tris, t.x * 2.0, t.y * 2.0)
			if g == -INF:
				covered = false
			elif absf(g) > 0.55:
				flat = false
		ok("isl%d_every_tile_on_ground" % i, covered)
		ok("isl%d_ground_near_zero" % i, flat)
		ok("isl%d_rim" % i, (r["rim"] as PackedVector3Array).size() > 8)
		var arr := st.commit_to_arrays()
		var nrm: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
		var vtx: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		ok("isl%d_first_face_up" % i, nrm[0].y > 0.9)
		var lowest := 0.0
		for v in vtx:
			lowest = minf(lowest, v.y)
		ok("isl%d_has_underside" % i, lowest < -4.0, str(lowest))
		var st2 := SurfaceTool.new()
		st2.begin(Mesh.PRIMITIVE_TRIANGLES)
		IslandGen.build_into(st2, by[i], 11.0 + i * 5.0)
		ok("isl%d_deterministic" % i, st2.commit_to_arrays()[Mesh.ARRAY_VERTEX] == vtx)
	# 2 场景：全开局面（5 岛）有 4 座灵桥、花草、瀑布、远景；不消耗游戏随机数
	SaveData.dir = "/tmp/v26-island/"
	DirAccess.make_dir_recursive_absolute(SaveData.dir)
	main = load("res://main.gd").new()
	root.add_child(main)
	await process_frame
	main.runtime.running = false
	ok("import_full", main.runtime.import_game(FileAccess.get_file_as_string("res://tests/scen/s2_full.json")))
	main.runtime.running = false
	var rn0: int = main.runtime.sim.rng_n
	main.go("sect")
	for k in 6:
		await process_frame
	var sect: Node = main._cur
	var live: Node = sect.get_node("LiveSect")
	ok("rng_untouched", main.runtime.sim.rng_n == rn0, "%d -> %d" % [rn0, main.runtime.sim.rng_n])
	ok("islands_node", live.get_node_or_null("Islands") != null)
	var br: Node = live.get_node_or_null("Bridges")
	var owned := 0
	for o in main.runtime.state["owned"]:
		if o:
			owned += 1
	ok("bridges_connect_all", br != null and int(br.get_meta("bridge_count")) == owned - 1, str(owned))
	ok("waterfall", live.get_node_or_null("Waterfall") != null)
	var flora: MultiMeshInstance3D = live.get_node_or_null("RimFlora")
	ok("rim_flora", flora != null and flora.multimesh.instance_count > 40)
	var sc: SectScenery = sect.scenery
	ok("scenery_counts", sc.isles.multimesh.instance_count == SectScenery.ISLE_N and sc.cranes.multimesh.instance_count == 5 and sc.clouds.multimesh.instance_count == 14)
	sc.apply_quality("low")
	ok("scenery_low_halves", sc.isles.multimesh.visible_instance_count == mini(5, SectScenery.ISLE_N) and sc.clouds.multimesh.visible_instance_count == 7)
	sc.apply_quality("medium")
	ok("scenery_medium_all", sc.isles.multimesh.visible_instance_count == -1)
	var allon := true
	for b in main.runtime.state["buildings"]:
		var p: Vector3 = sect._points[int(b["id"])]
		if absf(p.y - 2.0) > 0.5:
			allon = false
	ok("buildings_on_ground", allon)
	# 3 新局（只有主峰）没有桥
	ok("import_early", main.runtime.import_game(FileAccess.get_file_as_string("res://tests/scen/s3_early.json")))
	main.runtime.running = false
	main.go("sect")
	for k in 4:
		await process_frame
	ok("no_bridge_single_island", main._cur.get_node("LiveSect").get_node_or_null("Bridges") == null)
	print("V26_ISLAND_SUMMARY %d / %d" % [n - fails, n])
	if fails == 0:
		print("V26_ISLAND_ALL_PASS")
	AudioKit.quit_tree(self, 0 if fails == 0 else 1)
