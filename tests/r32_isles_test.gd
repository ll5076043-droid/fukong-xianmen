extends SceneTree
## v101：无浮桥、浅岛底、各岛地貌；升阶拓岛二选一；本宗场景不摆他方浮岛；传送观摩；八方势力建筑服饰各异
var fails := 0
func ok(n: String, c: bool, info := "") -> void:
	print(("PASS " if c else "FAIL ") + n + ((" " + info) if info != "" else ""))
	if not c: fails += 1

func _init() -> void:
	run.call_deferred()

func run() -> void:
	# 岛底深度：半径 20 格（40 米）的岛，岛底不超过 20 米
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	IslandGen.build_into(st, IslandGen.blob(20), 5.0, 1.0, 2)
	var m := st.commit()
	var lo := 0.0
	for v in m.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
		lo = minf(lo, (v as Vector3).y)
	ok("shallow_underside", lo > -22.0 and lo < -5.0, str(lo))
	ok("themes", IslandGen.THEMES.size() == 8 and SectSim.isle_theme(0) == 0 and SectSim.isle_theme(2) != SectSim.isle_theme(3))
	# 势力外观
	ok("eight_looks", FactionLook.LOOKS.size() == 8)
	var mains := {}
	var gates := {}
	var hats := {}
	var robes := {}
	var all_ok := true
	for f in 8:
		var L := FactionLook.of(f)
		mains[str(L["main"][0])] = true
		gates[str(L["gate"][0])] = true
		hats[str(L["hat"])] = true
		robes[(L["robe"][0] as Color).to_html()] = true
		for k in FactionLook.kinds(f):
			if not GlbKit.has(k):
				all_ok = false
				print("  missing ", k)
	ok("looks_distinct", mains.size() == 8 and gates.size() == 8 and hats.size() == 8 and robes.size() == 8)
	ok("look_models", all_ok)
	# 升阶拓岛
	var rt := GameRuntime.new()
	root.add_child(rt)
	rt.start(2024)
	rt.running = false
	await process_frame
	var S: Dictionary = rt.state
	var cmd := GameCommands.new(rt)
	ok("no_pick_yet", not bool(cmd.run("pick_isle", {})["ok"]))
	S["res"]["stone"] = 9e6
	S["res"]["wood"] = 9e6
	S["res"]["pill"] = 9e6
	S["res"]["herb"] = 9e6
	S["rep"] = 9e6
	var r := cmd.run("level", {})
	ok("level_up", bool(r["ok"]) and rt.sim.isle_picks() == 1, str(r))
	var nl := rt.sim.next_locked()
	r = cmd.run("pick_isle", {})
	ok("unlock_isle", bool(r["ok"]) and S["owned"][nl] and rt.sim.isle_picks() == 0, str(r))
	cmd.run("level", {})
	var n0: int = rt.sim.isl_tiles[0].size()
	r = cmd.run("grow_isle", {"index": 0})
	var n1: int = rt.sim.isl_tiles[0].size()
	ok("grow_isle", bool(r["ok"]) and n1 > n0 and rt.sim.grow_rings(0) == 1 and (S["xt"] as Array).size() == n1 - n0, "%d -> %d %s" % [n0, n1, str(r)])
	var clash := false
	for t in S["xt"]:
		var k := Vector2i(int(t[0]), int(t[1]))
		for j in rt.sim.isl_tiles.size():
			if j != 0 and k in rt.sim.isl_tiles[j]:
				clash = true
	ok("grow_no_clash", not clash)
	ok("grow_needs_pick", not bool(cmd.run("grow_isle", {"index": 0})["ok"]))
	ok("grow_locked_no", rt.sim.pick_grow(rt.sim.next_locked()) != "")
	# 扩出的地块读档后还在
	var sim2 := SectSim.new(S, 1, SectSim.load_data())
	ok("grow_persist", sim2.isl_tiles[0].size() == n1)
	rt.queue_free()
	# 场景：本宗无浮桥、无他方浮岛；传送观摩
	SaveData.dir = "/tmp/r32-test/"
	DirAccess.make_dir_recursive_absolute(SaveData.dir)
	AppSettings.setv("perf_hud", false)
	var main: Node = load("res://main.gd").new()
	root.add_child(main)
	await process_frame
	var mrt: GameRuntime = main.runtime
	mrt.import_game(FileAccess.get_file_as_string("res://tests/scen/s2_full.json"))
	mrt.running = false
	main.go("sect")
	for i in 10:
		await process_frame
	var sect: Node = main._cur
	ok("no_bridges", sect.find_child("Bridges", true, false) == null and sect.find_child("PeakBridges", true, false) == null)
	ok("no_other_isles", sect.get("world_isles") == null and sect.find_child("WorldIsles", true, false) == null and sect.find_child("IsleTraffic", true, false) == null)
	ok("isle_decor", sect.find_child("IsleDecor", true, false) != null)
	main.go("visit:7")
	for i in 10:
		await process_frame
	var v: Node = main._cur
	var slots := {}
	for b in v.buildings:
		slots[str(b["slot"])] = true
	ok("visit_built", v.get("region") == 7 and slots.has("main") and slots.has("gate") and slots.has("side") and slots.has("tower"), str(slots))
	ok("visit_fac", int(v.get("fac")) == 1, str(v.get("fac")))   # 扬州 = 玄女宫故地
	ok("visit_people", v.find_child("Visitor", true, false) != null and (v.npcs as Array).size() >= 8)
	var npc: Node = (v.npcs as Array)[0]["node"]
	ok("visit_dress", int(npc.get_meta("fac", -1)) == 1 and npc.find_child("Dress_Hat", true, false) != null)
	ok("visit_hud_hidden", not main.ui.hud.visible)
	var p0: Vector3 = v.walker.position
	for i in 40:
		v._process(0.1)
	ok("visit_walks", (v.walker.position as Vector3).distance_to(p0) > 2.0, str((v.walker.position as Vector3).distance_to(p0)))
	v.leave_requested.emit()
	for i in 4:
		await process_frame
	ok("visit_back", main._which == "map" and main.ui.hud.visible)
	print("R32_ISLES_ALL_PASS" if fails == 0 else "R32_ISLES_FAIL %d" % fails)
	quit()
