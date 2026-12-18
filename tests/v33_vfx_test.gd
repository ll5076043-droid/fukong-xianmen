extends SceneTree
## v33 事件特效 / 天气氛围测试：godot --headless --path . --script res://tests/v33_vfx_test.gd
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
	SaveData.dir = "/tmp/v33-vfx/"
	DirAccess.make_dir_recursive_absolute(SaveData.dir)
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
	var vfx: SectVfx = sect.vfx
	ok("vfx_exists", vfx != null)
	ok("no_fx_on_enter", vfx.fired.is_empty(), str(vfx.fired))
	var res_before: Dictionary = rt.state["res"].duplicate(true)
	# 建成
	var b0: Dictionary = rt.state["buildings"][0]
	var nb: Dictionary = b0.duplicate(true)
	nb["id"] = 99999
	rt.state["buildings"].append(nb)
	sect.refresh_state()
	ok("build_fx", vfx.fired.get("build", 0) == 1 and vfx.active > 0, str(vfx.fired))
	await frames(2)
	var node: Node3D = sect.get_node("LiveSect").get_node("BuildingMesh_99999")
	ok("build_pop_scaling", node.scale.y < 1.2 * _full_k(sect, rt, nb) and node.scale.y > 0.0)
	# 升级
	nb["lvl"] = int(nb["lvl"]) + 1
	sect.refresh_state()
	ok("upgrade_fx", vfx.fired.get("upgrade", 0) == 1, str(vfx.fired))
	# 拆除
	rt.state["buildings"].pop_back()
	sect.refresh_state()
	ok("dust_fx", vfx.fired.get("dust", 0) == 1, str(vfx.fired))
	# 弟子突破 / 天劫
	var d0: Dictionary
	for d in rt.state["disciples"]:
		if not d.get("away", false):
			d0 = d
			break
	var r0 := int(d0["realm"])
	d0["realm"] = 1
	sect.refresh_state()
	vfx.fired.erase("breakthrough")
	d0["realm"] = 2
	sect.refresh_state()
	ok("breakthrough_fx", vfx.fired.get("breakthrough", 0) == 1, str(vfx.fired))
	d0["realm"] = 3
	sect.refresh_state()
	ok("tribulation_fx", vfx.fired.get("tribulation", 0) == 1, str(vfx.fired))
	d0["realm"] = r0
	# 突破失败 / 宗门升阶
	rt.state["stats"]["fail"] = int(rt.state["stats"].get("fail", 0)) + 1
	sect.refresh_state()
	ok("fail_fx", vfx.fired.get("fail", 0) == 1, str(vfx.fired))
	rt.state["level"] = int(rt.state["level"]) + 1
	sect.refresh_state()
	ok("sect_level_fx", vfx.fired.get("sect_level", 0) == 1, str(vfx.fired))
	rt.state["level"] = int(rt.state["level"]) - 1
	sect.refresh_state()
	ok("no_fx_on_level_down", vfx.fired.get("sect_level", 0) == 1)
	# 上限：一次塞很多也不会超过 MAX_ACTIVE（先等升阶特效放完）
	var tw0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - tw0 < 2600:
		await process_frame
	for i in 30:
		vfx.fx_upgrade(Vector3.ZERO, 1.0)
	ok("active_capped", vfx.active <= SectVfx.MAX_ACTIVE + 4, str(vfx.active))
	# 天劫里的落雷和收尾光柱是延时触发的，等它们放完
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 7000:
		await process_frame
	ok("tribulation_finished_with_pillar", vfx.fired.get("breakthrough", 0) >= 2, str(vfx.fired))
	ok("all_fx_freed", vfx.active == 0, str(vfx.active))
	var left := 0
	for c in vfx.get_children():
		if c != vfx.motes and c != vfx.mist and c != vfx.lanterns and c != vfx.fireflies:
			left += 1
	ok("no_leftover_nodes", left == 0, str(left))
	ok("pop_restored", absf(sect.get_node("LiveSect").get_node("BuildingMesh_" + str(int(b0["id"]))).scale.y - _full_k(sect, rt, b0)) < 0.01)
	ok("sim_untouched", rt.state["res"] == res_before)
	# 天气：雷雨天关灵气微光、开低雾、远处落雷
	rt.state["wx"] = "storm"
	vfx._t = 0.999
	await frames(3)
	ok("storm_motes_off", not vfx.motes.emitting)
	ok("storm_mist_on", vfx.mist.emitting)
	vfx._bolt_t = 0.0
	await frames(2)
	ok("storm_ambient_bolt", vfx.fired.get("ambient_bolt", 0) >= 1, str(vfx.fired))
	rt.state["wx"] = "clear"
	vfx._t = 0.999
	await frames(3)
	ok("clear_motes_on", vfx.motes.emitting and not vfx.mist.emitting)
	ok("amount_low", SectVfx.amount_for("low", 60) == 30 and SectVfx.amount_for("high", 60) == 90)
	print("V33_VFX %d/%d" % [n - fails, n])
	print("V33_VFX_ALL_PASS" if fails == 0 else "V33_VFX_FAIL")
	AudioKit.quit_tree(self)


## 建成后的目标缩放（v77 起部分建筑换成实景模型，按占地放大）
func _full_k(sect: Node, rt: GameRuntime, b: Dictionary) -> float:
	var lk := 1.0 + 0.08 * (float(b["lvl"]) - 1.0)
	if sect.get_script().variant_of(str(b["type"]), int(b["lvl"]), int(b["id"])) != "":
		return float(rt.sim.B[b["type"]]["s"]) * sect.get_script().VAR_W * lk
	return lk
