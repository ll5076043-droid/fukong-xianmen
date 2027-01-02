extends SceneTree
## 重制 M4 压测后续：云下村子只画显示的屋子（visible_instance_count 截断，数目对得上 vil_shown）；
## 山石 / 灌木生成 LOD 并按 16 格分块（实例总数不变，近处仍是原网格的最细层）。
var fails := 0


func ok(name: String, c: bool, info := "") -> void:
	if not c:
		fails += 1
	print("PASS " if c else "FAIL ", name, " ", info)


func _init() -> void:
	call_deferred("run")


func chunk_sum(mi: MultiMeshInstance3D) -> int:
	var n := 0
	for c in mi.get_children():
		if c is MultiMeshInstance3D:
			n += (c as MultiMeshInstance3D).multimesh.instance_count
	return n


func has_lods(m: Mesh) -> bool:
	var d := RenderingServer.mesh_get_surface(m.get_rid(), 0)
	return not (d.get("lods", []) as Array).is_empty()


func run() -> void:
	SaveData.dir = "/tmp/r51-lod-%d/" % OS.get_process_id()
	DirAccess.make_dir_recursive_absolute(SaveData.dir)
	AppSettings.load_settings()
	var main: Node = load("res://main.gd").new()
	root.add_child(main)
	await process_frame
	var rt: GameRuntime = main.runtime
	rt.import_game(FileAccess.get_file_as_string("res://tests/scen/s2_full.json"))
	rt.running = false
	main.go("sect")
	for i in 3:
		await process_frame
	var sect: Node3D = main._cur
	var props: SectProps = sect.props
	# 山石：分块后总数 = 摆放数
	var rock_total := 0
	var all_lod := true
	var chunks := 0
	for mi in props.rock_vars:
		var m := mi as MultiMeshInstance3D
		rock_total += chunk_sum(m)
		chunks += m.get_child_count()
		all_lod = all_lod and has_lods(m.multimesh.mesh)
		ok("rock_parent_empty_" + str(m.name), m.multimesh.instance_count == 0)
	ok("rock_count_kept", rock_total == int(props.flora_counts.get("rock", -1)), "%d vs %s" % [rock_total, str(props.flora_counts.get("rock"))])
	ok("rock_chunks", chunks > props.rock_vars.size(), str(chunks))
	ok("rock_lods", all_lod and Flora.lod_made >= props.rock_vars.size(), "made %d" % Flora.lod_made)
	ok("shrub_count_kept", chunk_sum(props.shrubs) == int(props.flora_counts.get("shrub", -1)), "%d vs %s" % [chunk_sum(props.shrubs), str(props.flora_counts.get("shrub"))])
	ok("shrub_lods", has_lods(props.shrubs.multimesh.mesh))
	# LOD 0 就是原网格：面数不变
	var src: Mesh = Flora.rock_variants()[0]
	var dst: Mesh = (props.rock_vars[0] as MultiMeshInstance3D).multimesh.mesh
	var a := RenderingServer.mesh_get_surface(src.get_rid(), 0)
	var b := RenderingServer.mesh_get_surface(dst.get_rid(), 0)
	ok("lod0_full_detail", int(a.get("index_count", 0)) == int(b.get("index_count", -1)), "%s vs %s" % [str(a.get("index_count")), str(b.get("index_count"))])
	# 阴影设置沿用
	# owner 828619e4：小山石、灌木、草丛不投影
	var sh_ok := true
	var holders: Array = props.rock_vars.duplicate()
	holders.append(props.shrubs)
	holders.append(props.grass)
	for h in holders:
		for c in (h as Node).get_children():
			sh_ok = sh_ok and (c as GeometryInstance3D).cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ok("small_props_no_shadow", sh_ok)
	ok("pine_rocks_keep_shadow", props.pine_rocks.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	# 重新摆放不留旧块
	var before: int = (props.rock_vars[0] as Node).get_child_count()
	props.call("_fill_chunked", props.rock_vars[0], [])
	await process_frame
	ok("refill_clears", (props.rock_vars[0] as Node).get_child_count() == 0, "before %d" % before)
	# 村子：每套屋子只画显示的
	var ml: Mainland = sect.mainland
	var drawn := {"base": 0, "up": 0, "ruin": 0}
	var trimmed := true
	for key in ml.vil_mm:
		var mm: MultiMesh = ml.vil_mm[key]
		var st := str(key).split("|")[1]
		drawn[st] = int(drawn[st]) + mm.visible_instance_count
		trimmed = trimmed and mm.visible_instance_count >= 0 and mm.visible_instance_count <= mm.instance_count
	ok("vil_trimmed", trimmed)
	ok("vil_drawn_eq_shown", drawn == ml.vil_shown, "%s vs %s" % [str(drawn), str(ml.vil_shown)])
	var all_slots := 0
	for key in ml.vil_mm:
		all_slots += (ml.vil_mm[key] as MultiMesh).instance_count
	ok("vil_saved", int(drawn["base"]) + int(drawn["up"]) + int(drawn["ruin"]) < all_slots, "%s of %d" % [str(drawn), all_slots])
	# 切到全焚毁再切回：显示数随状态变、截断跟着走
	var st2 := {}
	for r in 12:
		st2[str(r)] = {"h": 1.0, "up": 0.0, "ru": 1.0}
	ml.apply_villages(st2)
	var d2 := 0
	for key in ml.vil_mm:
		if str(key).ends_with("|ruin"):
			d2 += (ml.vil_mm[key] as MultiMesh).visible_instance_count
	ok("vil_ruin_follow", d2 == int(ml.vil_shown["ruin"]) and d2 > 0, "%d vs %s" % [d2, str(ml.vil_shown)])
	ml.apply_villages({})
	_end()


func _end() -> void:
	if fails == 0:
		print("R51_PERF_LOD_ALL_PASS")
	AudioKit.quit_tree(self, 0 if fails == 0 else 1)
