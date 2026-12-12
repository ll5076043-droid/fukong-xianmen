extends SceneTree
## v31 卡顿修复测试：godot --headless --path . --script res://tests/v31_perf_test.gd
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


func brute(sect: Node, x: float, z: float) -> float:
	var tris: PackedVector3Array = sect._tris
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
	return best if best > -INF else 0.0


func run() -> void:
	SaveData.dir = "/tmp/v31-perf/"
	DirAccess.make_dir_recursive_absolute(SaveData.dir)
	main = load("res://main.gd").new()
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
	var rb0: int = sect.rebuild_count
	var b0: Dictionary = rt.state["buildings"][0]
	var bm0: Node = live.get_node("BuildingMesh_" + str(int(b0["id"])))
	var isl0: Node = live.get_node("Islands")
	# 1 灵光出现 / 消失：不重建地形、不重建建筑
	rt.sim.spawn_orb()
	var uid := int(rt.sim.orb_payloads.back()["uid"])
	var t := Time.get_ticks_usec()
	sect.refresh_state()
	var orb_us := Time.get_ticks_usec() - t
	ok("orb_node_added", live.get_node_or_null("Orb_" + str(uid)) != null)
	ok("orb_no_terrain_rebuild", sect.rebuild_count == rb0 and live.get_node_or_null("Islands") == isl0)
	ok("orb_building_kept", live.get_node_or_null("BuildingMesh_" + str(int(b0["id"]))) == bm0)
	ok("orb_refresh_fast", orb_us < 8000, str(orb_us) + "us")
	ok("orb_pick_point", sect._orb_points.has(uid))
	rt.sim.orb_payloads.pop_back()
	sect.refresh_state()
	ok("orb_node_removed", live.get_node_or_null("Orb_" + str(uid)) == null and not sect._orb_points.has(uid))
	# 2 弟子外出：只改 MultiMesh 实例数
	var before: int = sect.disciple_instances()
	var d0: Dictionary
	for d in rt.state["disciples"]:
		if not d.get("away", false):
			d0 = d
			break
	d0["away"] = true
	sect.refresh_state()
	ok("disciple_away_instances", sect.disciple_instances() == before - 1, "%d -> %d" % [before, sect.disciple_instances()])
	ok("disciple_meta", int(live.get_meta("disciple_count")) == before - 1)
	ok("disciple_no_terrain_rebuild", sect.rebuild_count == rb0)
	d0["away"] = false
	sect.refresh_state()
	ok("disciple_back", sect.disciple_instances() == before)
	# 3 改一座建筑：只换这一座
	var b1: Dictionary = rt.state["buildings"][1]
	var bm1: Node = live.get_node("BuildingMesh_" + str(int(b1["id"])))
	b1["lvl"] = int(b1["lvl"]) + 1
	sect.refresh_state()
	var bm1n: Node = live.get_node_or_null("BuildingMesh_" + str(int(b1["id"])))
	ok("building_upgrade_replaced", bm1n != null and bm1n != bm1)
	ok("building_other_kept", live.get_node_or_null("BuildingMesh_" + str(int(b0["id"]))) == bm0)
	ok("building_count_meta", int(live.get_meta("building_count")) == rt.state["buildings"].size())
	b1["lvl"] = int(b1["lvl"]) - 1
	sect.refresh_state()
	# 4 网格索引的地面高度与逐个三角形求交完全一致
	var same := true
	var info := ""
	var rng := RandomNumberGenerator.new()
	rng.seed = 31
	for i in 300:
		var x := rng.randf_range(-70, 70)
		var z := rng.randf_range(-70, 70)
		var g1: float = sect.ground(x, z)
		var g2 := brute(sect, x, z)
		if absf(g1 - g2) > 1e-4:
			same = false
			info = "%f,%f: %f vs %f" % [x, z, g1, g2]
			break
	ok("ground_grid_matches_bruteforce", same, info)
	# 5 HUD：灵石小涨、买得起的状态不变时不重建卡片
	var hud: GameHud = main.ui.hud
	hud.collapsed = false
	hud._cards_sig = ""
	hud.refresh()
	var c0: Node = hud.cards_box.get_child(0) if hud.cards_box.get_child_count() > 0 else null
	rt.state["res"]["stone"] = float(rt.state["res"]["stone"]) + 13.0
	hud.refresh()
	ok("hud_cards_kept_on_small_change", c0 != null and hud.cards_box.get_child(0) == c0)
	rt.state["res"]["stone"] = 0.0
	hud.refresh()
	ok("hud_cards_rebuilt_on_afford_change", hud.cards_box.get_child_count() > 0 and hud.cards_box.get_child(0) != c0)
	# 5b 事件横幅被撑高后会收回到内容高度
	rt.sim.event_payloads.append({"uid": 9191, "id": "realm", "n": 1})
	hud.banner.size = Vector2(hud.banner.size.x, 600)
	hud.refresh()
	ok("banner_height_shrinks", not hud.banner.visible or hud.banner.size.y <= hud.banner.get_combined_minimum_size().y + 4.0, str(hud.banner.size.y))
	# 6 界面通知只在游戏秒推进时发出
	rt.running = true
	rt.state["speed"] = 1
	var cnt := [0]
	rt.state_changed.connect(func(): cnt[0] += 1)
	for i in 60:
		rt._process(1.0 / 60.0)
	rt.running = false
	ok("state_changed_per_second", cnt[0] >= 1 and cnt[0] <= 2, str(cnt[0]))
	# 7 静态数据只解析一次
	ok("load_data_cached", is_same(SectSim.load_data(), SectSim.load_data()))
	# 8 帧率上限与画质
	AppSettings.setv("fps", 45)
	ok("fps_clamp", AppSettings.fps_cap() == 60)
	AppSettings.setv("fps", 30)
	ok("fps_30", AppSettings.fps_cap() == 30)
	AppSettings.setv("fps", 60)
	sect.sky_look.apply_quality("medium")
	ok("medium_scale", is_equal_approx(root.scaling_3d_scale, 1.0) and Engine.max_fps == 60)
	sect.sky_look.apply_quality("low")
	ok("low_scale", is_equal_approx(root.scaling_3d_scale, 0.75))
	sect.sky_look.apply_quality("medium")
	ok("sea_noise_texture", sect.sky_look._sea_mat.get_shader_parameter("noise_tex") is NoiseTexture2D)
	ok("perf_hud_mounted", main.get_node_or_null("PerfHud") != null)
	print("V31_PERF_SUMMARY %d / %d" % [n - fails, n])
	if fails == 0:
		print("V31_PERF_ALL_PASS")
	AudioKit.quit_tree(self)
