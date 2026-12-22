extends SceneTree
## v89：近圈石柱峰可开辟成可建造的峰；九州地图与宗门镜头可俯仰（第三人称）、宗门镜头范围扩大
var fails := 0
func ok(n: String, c: bool, info := "") -> void:
	print(("PASS " if c else "FAIL ") + n + ((" " + info) if info != "" else ""))
	if not c: fails += 1

func _init() -> void:
	run.call_deferred()

func run() -> void:
	var d := SectSim.load_data()
	var isl: Array = d["islands"]
	ok("pillar_islands", isl.size() >= 8, str(isl.size()))
	var cnt := {}
	var seen := {}
	var dup := false
	for t in d["tiles"]:
		var k := Vector2i(int(t[0]), int(t[1]))
		if seen.has(k): dup = true
		seen[k] = true
		cnt[int(t[2])] = int(cnt.get(int(t[2]), 0)) + 1
	ok("no_tile_overlap", not dup)
	var big := true
	for i in range(5, isl.size()):
		if int(cnt.get(i, 0)) < 80: big = false
		if not isl[i].get("pillar", false): big = false
	ok("pillar_tiles", big, str(cnt))
	ok("pillar_price", SectSim.isle_price(5)[0] > SectSim.isle_price(4)[0] and SectSim.isle_price(1) == [600, 150])
	# 存档、开辟、建造
	var rt := GameRuntime.new()
	root.add_child(rt)
	rt.start(2024)
	rt.running = false
	await process_frame
	var S: Dictionary = rt.state
	ok("owned_padded", S["owned"].size() == isl.size(), str(S["owned"].size()))
	var cmd := GameCommands.new(rt)
	var tile: Vector2i = rt.sim.isl_tiles[5][int(rt.sim.isl_tiles[5].size() / 2)]
	ok("locked_before", rt.actions.place_check("field", tile.x, tile.y) == "浮岛未开辟")
	S["res"]["stone"] = 200000.0
	S["rep"] = 50000.0
	var r := cmd.run("island", {"index": 5})
	ok("buy_pillar", bool(r["ok"]) and S["owned"][5], str(r))
	ok("buy_paid", absf(float(S["res"]["stone"]) - (200000.0 - SectSim.isle_price(5)[0])) < 0.5)
	ok("buy_again_no", not bool(cmd.run("island", {"index": 5})["ok"]))
	ok("bad_index", not bool(cmd.run("island", {"index": isl.size()})["ok"]))
	var free := ""
	for t in rt.sim.isl_tiles[5]:
		if rt.actions.place_check("field", t.x, t.y, -1, false) == "":
			free = "%d,%d" % [t.x, t.y]
			break
	ok("place_on_pillar", free != "", free)
	var zb := {"type": isl[5]["zone"][0], "x": tile.x, "z": tile.y}
	ok("pillar_zone", is_equal_approx(rt.sim.zone_mul(zb), 1.2))
	# 场景：石柱峰开辟后接灵桥，岛上可落地
	var sect: Node = load("res://scenes/sect.tscn").instantiate() if ResourceLoader.exists("res://scenes/sect.tscn") else (load("res://scenes/sect.gd") as GDScript).new()
	sect.set("runtime", rt)
	root.add_child(sect)
	await process_frame
	await process_frame
	if sect.has_method("refresh_state"): sect.refresh_state()
	await process_frame
	var c := Vector2.ZERO
	for t in rt.sim.isl_tiles[5]: c += Vector2(t.x, t.y) * 2.0
	c /= float(rt.sim.isl_tiles[5].size())
	var gy: float = sect.call("ground", c.x, c.y)
	ok("pillar_ground", absf(gy) < 6.0, str(gy))
	var pk: SectPeaks = sect.get("peaks")
	var owned_pk := 0
	for p in pk.peaks:
		if p.has("owned"): owned_pk += 1
	ok("peak_owned_flag", owned_pk == 1, str(owned_pk))
	var bi := sect.find_child("Bridges", true, false)
	ok("pillar_bridge", bi != null and int(bi.get_meta("bridge_count", 0)) >= 1)
	var cam := get_root().get_camera_3d() as Orbit
	ok("sect_cam_range", cam != null and cam.bound >= 170.0 and cam.tilt)
	if cam != null:
		var p0 := cam.pitch
		cam.tilt_by(10.0)
		for i in 60: cam._process_body(1.0 / 60.0)
		ok("sect_tilt", cam.pitch > p0 + 3.0, "%.1f -> %.1f" % [p0, cam.pitch])
	sect.queue_free()
	await process_frame
	# 九州地图：拉近后镜头放平（第三人称），双指竖拖可俯仰
	var map: Node = (load("res://scenes/map.gd") as GDScript).new()
	map.set("runtime", rt)
	root.add_child(map)
	await process_frame
	await process_frame
	var mc := get_root().get_camera_3d() as Orbit
	ok("map_cam", mc != null and mc.tilt and mc.auto_pitch and mc.min_d <= 45.0)
	if mc != null:
		ok("map_start_topdown", mc.pitch < -45.0, str(mc.pitch))
		mc.zoom_by(0.01)
		for i in 120: mc._process_body(1.0 / 60.0)
		ok("map_near_level", mc.pitch > -32.0, str(mc.pitch))
		var gy2: float = map.call("_gy", mc.global_position.x, mc.global_position.z)
		ok("map_above_ground", mc.global_position.y > gy2 + 1.0, "%.1f vs %.1f" % [mc.global_position.y, gy2])
		var ev := InputEventScreenTouch.new()
		ev.index = 0; ev.pressed = true; ev.position = Vector2(200, 600)
		mc.handle(ev)
		var ev2 := InputEventScreenTouch.new()
		ev2.index = 1; ev2.pressed = true; ev2.position = Vector2(340, 600)
		mc.handle(ev2)
		var dr := InputEventScreenDrag.new()
		dr.index = 0; dr.position = Vector2(200, 560); dr.relative = Vector2(0, -40)
		var t0 := mc.tilts
		mc.handle(dr)
		ok("map_two_finger_tilt", mc.tilts == t0 + 1)
	map.queue_free()
	rt.queue_free()
	await process_frame
	print("R23_PEAKS_ALL_PASS" if fails == 0 else "R23_PEAKS_FAIL %d" % fails)
	quit(1 if fails else 0)
