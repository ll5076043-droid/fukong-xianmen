extends SceneTree
## R2 地形与植被测试：godot --headless --path . --script res://tests/r2_terrain_test.gd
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
	SaveData.dir = "/tmp/r2-terrain/"
	DirAccess.make_dir_recursive_absolute(SaveData.dir)
	AppSettings.setv("quality", "medium")
	# 材质与贴图
	var im := DetailMat.island()
	ok("terrain_shader", im.shader != null and im.shader.resource_path.ends_with("terrain.gdshader"))
	for k in ["grass_a", "grass_n", "ground_a", "rock_a", "rock_n", "dirt_a", "dirt_n"]:
		ok("tex_" + k, im.get_shader_parameter(k) is Texture2D)
	# 自建树
	for kind in [Flora.BLOSSOM, Flora.GREEN]:
		var tm := Flora.tree_mesh(kind, 0)
		ok("tree_%d_surfaces" % kind, tm.get_surface_count() >= 2)  # v74：真实树 树干/枝/叶 3–4 个面
		var tris := 0
		for s in tm.get_surface_count():
			tris += (tm.surface_get_arrays(s)[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3
		ok("tree_%d_budget" % kind, tris > 300 and tris < 60000, str(tris))
		var ab := tm.get_aabb()
		ok("tree_%d_size" % kind, ab.size.y > 3.0 and ab.size.y < 8.0, str(ab))
		ok("tree_%d_cached" % kind, Flora.tree_mesh(kind, 0) == tm)
	# 实拍模型
	for e in [["grass_medium_01", "mid_b"], ["fern_02", "fern_02_a"], ["shrub_02", "shrub_02_b"], ["rock_moss_set_02", "rock10"]]:
		var m := Flora.scan_mesh(e[0], e[1])
		ok("scan_" + str(e[1]), m != null and m.get_surface_count() >= 1)
	# 宗门场景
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
	var snap := JSON.stringify(rt.state)
	var pr: SectProps = sect.props
	print("INFO flora=", pr.flora_counts)
	ok("path_mask", sect.path_mask_tex != null and im.get_shader_parameter("path_mask") == sect.path_mask_tex)
	# 大殿位置一定在土路 / 石板上
	var hall: Dictionary = {}
	for b in rt.state["buildings"]:
		if b["type"] == "hall":
			hall = b
	var hs := float(rt.sim.B["hall"]["s"])
	var hc := Vector3((float(hall["x"]) + (hs - 1.0) * 0.5) * 2.0, 0, (float(hall["z"]) + (hs - 1.0) * 0.5) * 2.0)
	ok("path_under_hall", sect.path_at(hc.x, hc.z) > 0.5, str(sect.path_at(hc.x, hc.z)))
	ok("grass_count", int(pr.flora_counts.get("grass", 0)) > 30 and _grass_n(pr) == int(pr.flora_counts["grass"]))
	ok("green_trees", pr.green_pos.size() >= 1 and pr.green_trees.multimesh.instance_count == pr.green_pos.size())
	ok("rocks", int(pr.flora_counts.get("rock", 0)) >= 1)
	# 草不长在石板路上；灌木、石头不压建筑
	var occ := {}
	for b in rt.state["buildings"]:
		var s := int(rt.sim.B[b["type"]]["s"])
		for i in s:
			for j in s:
				occ[Vector2i(int(b["x"]) + i, int(b["z"]) + j)] = 1
	var bad_g := 0
	for xf in pr.flora_xf["grass"]:
		var o: Vector3 = (xf as Transform3D).origin
		if sect.path_at(o.x, o.z) > 0.31:
			bad_g += 1
	ok("grass_off_paths", bad_g == 0, str(bad_g))
	var bad_o := 0
	var pts: Array = []
	for xf in pr.flora_xf["shrub"] + pr.flora_xf["rock"]:
		pts.append((xf as Transform3D).origin)
	for gp in pr.green_pos:
		pts.append(gp[0])
	for o in pts:
		if occ.has(SectProps.tile_of(o)):
			bad_o += 1
	ok("no_flora_on_buildings", bad_o == 0, str(bad_o))
	# 确定性
	var before := str(pr.flora_counts) + str(pr.green_pos)
	sect.refresh_state()
	await frames(2)
	pr.rebuild(sect._rims, sect._cens)
	ok("deterministic", before == str(pr.flora_counts) + str(pr.green_pos))
	# 低画质：草减到三分之一、羊齿隐藏、地形不采样
	AppSettings.setv("quality", "low")
	pr.apply_quality("low")
	DetailMat.set_quality("low")
	ok("low_grass", _grass_vis(pr) == _grass_third(pr) and not pr.ferns.visible)
	ok("low_terrain", float(im.get_shader_parameter("detail_on")) == 0.0)
	AppSettings.setv("quality", "medium")
	pr.apply_quality("medium")
	DetailMat.set_quality("medium")
	ok("medium_back", _grass_vis(pr) == -1 and pr.ferns.visible)
	ok("save_untouched", JSON.stringify(rt.state) == snap)
	print("R2 %d/%d" % [n - fails, n])
	if fails == 0:
		print("R2_TERRAIN_ALL_PASS")
	quit(0 if fails == 0 else 1)


## 重制 M4：草丛按块分成近 / 远两层（远层 = 全部摆放，密度由远层 visible_instance_count 控制）
func _grass_n(pr: SectProps) -> int:
	var n := 0
	for c in pr.grass_far:
		n += (c as MultiMeshInstance3D).multimesh.instance_count
	return n


func _grass_third(pr: SectProps) -> int:
	var n := 0
	for c in pr.grass_far:
		n += (c as MultiMeshInstance3D).multimesh.instance_count / 3
	return n


## 全部块都不限（-1）返回 -1，否则返回可见总数
func _grass_vis(pr: SectProps) -> int:
	var n := 0
	var all_free := true
	for c in pr.grass_far:
		var mm := (c as MultiMeshInstance3D).multimesh
		if mm.visible_instance_count < 0:
			n += mm.instance_count
		else:
			all_free = false
			n += mm.visible_instance_count
	return -1 if all_free else n
