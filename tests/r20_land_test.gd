extends SceneTree
## v77：九州大地（烘焙地形、远景林、八座城池换旗）、实景建筑轮换
var fails := 0
func ok(n: String, c: bool, info := "") -> void:
	print(("PASS " if c else "FAIL ") + n + ((" " + info) if info != "" else ""))
	if not c: fails += 1

func _init() -> void:
	run.call_deferred()

func run() -> void:
	ok("baked_land", ResourceLoader.exists(Mainland.BAKED_LAND))
	ok("baked_forest", ResourceLoader.exists(Mainland.BAKED_FOREST))
	var rt := GameRuntime.new()
	root.add_child(rt)
	rt.start(2024)
	rt.running = false
	await process_frame
	var t0 := Time.get_ticks_msec()
	var ml := Mainland.new()
	ml.runtime = rt
	root.add_child(ml)
	var ms := Time.get_ticks_msec() - t0
	ok("fast_load", ms < 2500, str(ms) + " ms")
	var land: ArrayMesh = ml.terrain.mesh
	var tris := (land.surface_get_arrays(0)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
	ok("land_tris", tris == (Mainland.N - 1) * (Mainland.N - 1) * 2, str(tris))
	var ab := land.get_aabb()
	ok("land_below_clouds", ab.end.y < -40.0, str(ab.end.y))
	ok("land_wide", ab.size.x > 2000.0)
	# 烘焙与现算一致（抽查几处高度）
	var vs: PackedVector3Array = land.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var same := true
	for i in [0, 777, 14000, vs.size() - 1]:
		var v: Vector3 = vs[i]
		if absf(ml.height(v.x, v.z) - v.y) > 0.05: same = false
	ok("bake_matches", same)
	# v85：真实地理：宗门正下方（豫州）是陆地，东边远处是海（黄海）
	ok("geo_home_land", Geo.height_m(0, 0) > 0.0, str(Geo.height_m(0, 0)))
	ok("geo_east_sea", Geo.height_m(900, 100) < 0.0, str(Geo.height_m(900, 100)))
	ok("geo_tibet_high", Geo.height_m(-1200, 300) > 2500.0, str(Geo.height_m(-1200, 300)))
	var dir_ok := true
	for r in 9:
		if r == WorldIsles.HOME: continue
		var il := WorldIsles.isle_layout(r, rt.world.defs["REG"])
		var g := (Geo.zhou_km(r) - Geo.zhou_km(WorldIsles.HOME)).normalized()
		if Vector2(il.x, il.z).normalized().dot(g) < 0.99: dir_ok = false
	ok("isles_real_dir", dir_ok)
	var MapS: GDScript = load("res://scenes/map.gd")
	var cs: Array = MapS.get("CENTERS")
	ok("map_centers_geo", cs.size() == 9 and (cs[0] as Vector2).length() < 0.01 and (cs[1] as Vector2).distance_to(Geo.zhou_km(1) * float(MapS.get_script_constant_map()["S"])) < 0.01)
	ok("geo_rivers", Geo.rivers(20000.0).size() >= 2, str(Geo.rivers(20000.0).size()))
	ok("villages", ml.village_count >= 60, str(ml.village_count))
	ok("temples", ml.temple_count >= 20, str(ml.temple_count))
	var lmat := ml.terrain.mesh.surface_get_material(0) as ShaderMaterial
	ok("land_tex", lmat != null and lmat.get_shader_parameter("macro_n") != null and lmat.get_shader_parameter("grass_a") != null)   # v101：近处叠实拍草地岩石
	ok("village_grove", ml.grove_n > 200, str(ml.grove_n))
	var pk := SectPeaks.new()
	root.add_child(pk)
	pk.setup(SectSim.load_data(), Vector3(-2, 0, 0), PackedVector3Array([Vector3(22, 0, 0), Vector3(-26, 0, 0), Vector3(0, 0, 24), Vector3(0, 0, -26)]))
	ok("sect_peaks", pk.peaks.size() >= 9, str(pk.peaks.size()))
	ok("peak_no_bridges", pk.bridge_count == 0 and pk.find_child("PeakBridges", true, false) == null, str(pk.bridge_count))   # v101：不再架索桥
	ok("map_geo_names", (MapS.get_script_constant_map()["GEO_NAMES"] as Array).size() >= 15)
	ok("pine_assets", Flora.real_tree(Flora.PINE, 0, 2) != null and Flora.real_tree(Flora.PINE, 1, 2) != null and Mainland.impostor_mesh(0) != null)
	ok("forest", ml.forest != null and ml.forest_n > 500 and ml.forest.get_child_count() > 8, str(ml.forest_n))
	var tm := Mainland.far_tree_mesh()
	var tt := (tm.surface_get_arrays(0)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3 if tm.surface_get_arrays(0)[Mesh.ARRAY_INDEX] != null else (tm.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3
	ok("far_tree_cheap", tt < 400, str(tt))
	ok("eight_cities", ml.cities.size() == 8)
	var all_palace := true
	for r in ml.cities:
		var n: Node3D = ml.cities[r]["node"]
		if n.get_node_or_null("g_palace") == null: all_palace = false
		if Vector2(n.position.x, n.position.z).distance_to(Geo.zhou_km(int(r))) > 1.0: all_palace = false
	ok("city_palace", all_palace)
	rt.world.W["regions"][0]["own"] = "P"
	ml.sync()
	ok("city_reflag", (ml.cities[0]["flag_mat"] as StandardMaterial3D).albedo_color.is_equal_approx(WorldIsles.PLAYER_COL))
	# 实景建筑
	for k in ["g_palace", "g_tower", "g_paifang", "g_courtyard", "g_house", "g_estate", "g_painter", "g_store", "g_teahouse", "g_gatehouse"]:
		var m := GlbKit.mesh(k)
		ok("glb_" + k, m != null and absf(maxf(m.get_aabb().size.x, m.get_aabb().size.z) - 1.0) < 0.02 and absf(m.get_aabb().position.y) < 0.02)
	# 弟子居舍三种轮换；主殿到第三档换楼阁
	var SectView: GDScript = load("res://scenes/sect.gd")
	# 重制 M2：弟子舍改为自制三款，按编号轮换（不再走实景模型）
	var vs3 := {}
	for id in 6:
		vs3[SectView.arch_kind("dorm", id)] = true
	ok("dorm_variety", vs3.size() == 3 and SectView.variant_of("dorm", 1, 0) == "", str(vs3.keys()))
	# 重制 M1-C：主殿改用自制分模块殿宇（ArchGen），各档都不走 GLB 轮换
	ok("hall_low", SectView.variant_of("hall", 1, 0) == "")
	ok("hall_mid", SectView.variant_of("hall", 3, 0) == "")
	ok("hall_high", SectView.variant_of("hall", 6, 0) == "")
	# 重制 M2：藏经阁改用自制三款，不再走 GLB 轮换
	ok("lib_proc", SectView.variant_of("library", 3, 0) == "" and SectView.arch_kind("library", 0) == "library0")
	ok("lib_age", SectView.variant_of("library", 9, 1) == "" and SectView.arch_kind("library", 1) == "library1")
	ok("field_proc", SectView.variant_of("field", 5, 1) == "x_field")   # v98：灵田也用实景模型
	# 所有轮换用到的模型都在
	var missing := []
	for k in SectView.VARIANTS:
		for lv in [1, 5, 9]:
			for id in 6:
				var g: String = SectView.variant_of(k, lv, id)
				var raw: Array = SectView.VARIANTS[k]
				if raw[id % raw.size()] != "" and g == "": missing.append("%s/%d/%d" % [k, lv, id])
	ok("variants_exist", missing.is_empty(), str(missing))
	# 八州大岛用实景模型
	var wi := WorldIsles.new()
	wi.runtime = rt
	root.add_child(wi)
	await process_frame
	var glb_n := 0
	for r in wi.isles:
		for c in (wi.isles[r]["node"] as Node3D).get_node("Body").get_children():
			if c.name.begins_with("B_"): glb_n += 1
	ok("isle_glb", glb_n >= 8 * 4, str(glb_n))
	rt.queue_free()
	await process_frame
	print("R20_LAND_ALL_PASS" if fails == 0 else "R20_LAND_FAIL %d" % fails)
	quit(1 if fails else 0)
