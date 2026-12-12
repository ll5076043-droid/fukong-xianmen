extends SceneTree
## v36 小景测试：godot --headless --path . --script res://tests/v36_props_test.gd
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


func frames(k: int) -> void:
	for i in k:
		await process_frame


func run() -> void:
	SaveData.dir = "/tmp/v36-props/"
	DirAccess.make_dir_recursive_absolute(SaveData.dir)
	AppSettings.setv("quality", "medium")
	var main: Node = load("res://main.gd").new()
	root.add_child(main)
	await process_frame
	var rt: GameRuntime = main.runtime
	ok("import", rt.import_game(FileAccess.get_file_as_string("res://tests/scen/s2_full.json")))
	rt.running = false
	main.go("sect")
	await frames(4)
	var sect: Node = main._cur
	sect.refresh_state()
	var pr: SectProps = sect.props
	ok("props_exists", pr != null)
	var snap := JSON.stringify(rt.state)
	print("INFO lanterns=%d trees=%d vines=%d censer=%s" % [pr.lantern_pos.size(), pr.tree_pos.size(), pr.vine_count, str(pr.censer_pos)])
	ok("lanterns", pr.lantern_pos.size() >= 2 and pr.lanterns.multimesh.instance_count == pr.lantern_pos.size())
	ok("censer", pr.censer_pos != Vector3.INF and pr.censer.visible)
	ok("trees", pr.tree_pos.size() >= 3 and pr.trees.multimesh.instance_count == pr.tree_pos.size())
	ok("vines", pr.vine_count > 0)
	# 香炉在大殿正前方
	var hall: Dictionary = {}
	for b in rt.state["buildings"]:
		if b["type"] == "hall":
			hall = b
			break
	var s := float(rt.sim.B["hall"]["s"])
	var hc := Vector3((float(hall["x"]) + (s - 1.0) * 0.5) * 2.0, 0, (float(hall["z"]) + (s - 1.0) * 0.5) * 2.0)
	var dv := Vector2(pr.censer_pos.x - hc.x, pr.censer_pos.z - hc.z).length()
	ok("censer_near_hall", dv > s and dv < s + 4.0, str(dv))
	# 树不压建筑、不在桥头、都在陆地上，彼此不挨着
	var occ := {}
	for b in rt.state["buildings"]:
		var bs := int(rt.sim.B.get(b["type"], {}).get("s", 1))
		for i in range(-1, bs + 1):
			for j in range(-1, bs + 1):
				occ[Vector2i(int(b["x"]) + i, int(b["z"]) + j)] = 1
	var bad := 0
	var off_land := 0
	var by_bridge := 0
	for tp in pr.tree_pos:
		var t := SectProps.tile_of(tp[0])
		if occ.has(t):
			bad += 1
		var on := false
		for isl in sect._isl_tiles:
			if rt.state["owned"][int(isl)] and t in sect._isl_tiles[isl]:
				on = true
		if not on:
			off_land += 1
		for bp in sect._bridge_pts:
			if Vector2(tp[0].x - bp.x, tp[0].z - bp.z).length() < 3.0:
				by_bridge += 1
	ok("trees_clear_of_buildings", bad == 0, str(bad))
	ok("trees_on_land", off_land == 0, str(off_land))
	ok("trees_not_on_bridge", by_bridge == 0, str(by_bridge))
	var y_ok := true
	for tp in pr.tree_pos:
		if absf(float(tp[0].y) - float(sect.ground(tp[0].x, tp[0].z))) > 0.01:
			y_ok = false
	ok("trees_on_ground", y_ok)
	# 弟子绕开树和香炉
	var all_in := true
	for t in pr.tiles:
		if not sect.anim._occ.has(t):
			all_in = false
	ok("disciples_avoid_props", all_in and pr.tiles.size() >= pr.tree_pos.size())
	# 确定性：重建后位置一样
	var before := str(pr.tree_pos) + str(pr.lantern_pos) + str(pr.censer_pos)
	pr.rebuild(sect._rims, sect._cens)
	ok("deterministic", before == str(pr.tree_pos) + str(pr.lantern_pos) + str(pr.censer_pos))
	# 画质
	ok("medium_fx_on", pr.smoke.emitting and pr.petals.emitting)
	AppSettings.setv("quality", "low")
	pr.apply_quality("low")
	ok("low_fx_off", not pr.smoke.emitting and not pr.petals.emitting and not pr.smoke.visible)
	ok("low_fewer_trees", pr.trees.multimesh.visible_instance_count <= 4)
	AppSettings.setv("quality", "medium")
	pr.apply_quality("medium")
	ok("medium_back", pr.petals.emitting and pr.trees.multimesh.visible_instance_count == -1)
	# 模型规格
	ok("lantern_mesh", SectProps.lantern_mesh().get_surface_count() == 2 and SectProps.lantern_mesh().get_aabb().size.y > 1.0)
	ok("censer_mesh", SectProps.censer_mesh().get_surface_count() == 2)
	ok("tree_mesh", SectProps.tree_mesh().get_surface_count() == 2 and SectProps.tree_mesh().get_aabb().size.y > 2.5)  # R2：枝干 + 花簇两个面
	ok("petal_points", pr.petals.emission_points.size() == pr.tree_pos.size() * 3)
	# 新建筑后重摆：在一棵树的位置盖房，树要让开
	var t0: Vector2i = SectProps.tile_of(pr.tree_pos[0][0])
	rt.state["buildings"].append({"id": 99901, "type": "dorm", "x": t0.x, "z": t0.y, "lvl": 1, "rot": 0})
	sect.refresh_state()
	var moved := true
	for tp in pr.tree_pos:
		if SectProps.tile_of(tp[0]) == t0:
			moved = false
	ok("rebuild_on_build", moved)
	rt.state["buildings"].pop_back()
	sect.refresh_state()
	ok("save_untouched", JSON.stringify(rt.state) == snap)
	print("V36 %d/%d" % [n - fails, n])
	if fails == 0:
		print("V36_PROPS_ALL_PASS")
	quit(0 if fails == 0 else 1)
