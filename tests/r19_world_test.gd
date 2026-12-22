extends SceneTree
## v76：五峰外扩、八州浮空大岛（换旗）、岛间御剑往来（任务、来访、势力往来、交战）
var fails := 0
func ok(n: String, c: bool, info := "") -> void:
	print(("PASS " if c else "FAIL ") + n + ((" " + info) if info != "" else ""))
	if not c: fails += 1

func _init() -> void:
	run.call_deferred()

func run() -> void:
	# 地块：对照模式原样 516 块；正常模式外扩且五峰之间留出空当
	WorldExtended.JS_COMPAT = true
	var t_js: int = SectSim.load_data()["tiles"].size()
	WorldExtended.JS_COMPAT = false
	var tiles: Array = SectSim.load_data()["tiles"]
	ok("tiles_js_same", t_js == 516, str(t_js))
	ok("tiles_grown", tiles.size() > 1300, str(tiles.size()))
	var seen := {}
	var dup := false
	var by := {}
	for t in tiles:
		var k := Vector2i(int(t[0]), int(t[1]))
		if seen.has(k): dup = true
		seen[k] = int(t[2])
		if not by.has(int(t[2])): by[int(t[2])] = []
		by[int(t[2])].append(k)
	ok("tiles_unique", not dup)
	var min_gap := 999.0
	for i in by:
		for j in by:
			if int(j) <= int(i): continue
			for a in by[i]:
				for b in by[j]:
					min_gap = minf(min_gap, Vector2(a - b).length())
	ok("peaks_apart", min_gap >= 3.0, "%.1f" % min_gap)
	var main_n: int = by[0].size()
	ok("main_bigger", main_n > 253 + 100, str(main_n))
	# 运行时
	var rt := GameRuntime.new()
	root.add_child(rt)
	rt.start(2024)
	rt.running = false
	await process_frame
	var wi := WorldIsles.new()
	wi.runtime = rt
	root.add_child(wi)
	await process_frame
	ok("eight_isles", wi.isles.size() == 8)
	ok("no_home_isle", not wi.isles.has(WorldIsles.HOME))
	var far_ok := true
	for r in wi.isles:
		var p: Vector3 = wi.isles[r]["base"]
		var d := Vector2(p.x, p.z).length()
		if d < WorldIsles.R_MIN - 1.0 or d > WorldIsles.R_MAX + 1.0: far_ok = false
	ok("isle_ring", far_ok)
	var ys := true
	for r in wi.isles:
		var lb: Label3D = wi.isles[r]["label"]
		if lb.text.find(" · ") < 0: ys = false
	ok("labels", ys)
	# 青州（2）原是青丘狐族（3）的；改归本宗后换旗与名字
	var r2: int = 2
	ok("fac_isle", wi.isle_of_faction(3) == r2, str(wi.isle_of_faction(3)))
	var c0: Color = (wi.isles[r2]["flag_mat"] as StandardMaterial3D).albedo_color
	rt.world.W["regions"][r2]["own"] = "P"
	wi.sync()
	var c1: Color = (wi.isles[r2]["flag_mat"] as StandardMaterial3D).albedo_color
	ok("reflag", c1.is_equal_approx(WorldIsles.PLAYER_COL) and not c0.is_equal_approx(c1))
	ok("relabel", (wi.isles[r2]["label"] as Label3D).text.ends_with("浮空仙门"))
	ok("lost_home", wi.isle_of_faction(3) == -1)
	rt.world.W["regions"][r2]["own"] = 3
	wi.sync()
	# 往来
	var tf := IsleTraffic.new()
	tf.runtime = rt
	tf.isles = wi
	root.add_child(tf)
	await process_frame
	ok("pool", tf.flyers.size() == IsleTraffic.POOL)
	var W: Dictionary = rt.world.W
	W["missions"].append({"id": 9901, "k": "explore", "r": 0, "seed": 1})
	tf._watch()
	ok("mission_out", tf.log_kinds.has("mission_out"))
	W["missions"] = W["missions"].filter(func(m): return int(m["id"]) != 9901)
	tf._watch()
	ok("mission_back", tf.log_kinds.has("mission_back"))
	W["evq"].append({"uid": 9902, "id": "x_visit", "data": {"f": 0, "k": "greet"}, "t": "", "txt": ""})
	tf._watch()
	ok("visit_in", tf.log_kinds.has("visit_in"))
	W["evq"] = W["evq"].filter(func(e): return int(e["uid"]) != 9902)
	tf._watch()
	ok("visit_out", tf.log_kinds.has("visit_out"))
	var before := tf.launched
	for i in 6:
		tf.ambient()
	ok("ambient", tf.launched > before, str(tf.launched - before))
	# 飞行：弧线最高点高过两端；到达后回池
	var f: Dictionary = tf.flyers[0]
	var mid: Vector3 = tf.path_at(f, 0.5)
	ok("arc", mid.y > maxf((f["a"] as Vector3).y, (f["b"] as Vector3).y))
	tf._next_amb = 1e9
	for i in 600:
		tf._process(0.05)
	ok("lands", tf.busy_count() == 0, str(tf.busy_count()))
	rt.queue_free()
	await process_frame
	print("R19_WORLD_ALL_PASS" if fails == 0 else "R19_WORLD_FAIL %d" % fails)
	quit(1 if fails else 0)
