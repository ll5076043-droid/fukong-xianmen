extends SceneTree
## v34 弟子动画测试：godot --headless --path . --script res://tests/v34_anim_test.gd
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
	SaveData.dir = "/tmp/v34-anim/"
	DirAccess.make_dir_recursive_absolute(SaveData.dir)
	var main: Node = load("res://main.gd").new()
	root.add_child(main)
	await process_frame
	var rt: GameRuntime = main.runtime
	ok("import", rt.import_game(FileAccess.get_file_as_string("res://tests/scen/s2_full.json")))
	rt.running = false
	rt.sim.step()
	main.go("sect")
	await frames(4)
	var sect: Node = main._cur
	sect.refresh_state()
	var anim: DiscipleAnim = sect.anim
	ok("anim_exists", anim != null)
	anim.paused = true
	var present: Array = rt.state["disciples"].filter(func(d): return not d.get("away", false))
	ok("brain_per_disciple", anim.count() == present.size(), "%d vs %d" % [anim.count(), present.size()])
	ok("instances_match", sect.disciple_instances() == present.size())
	# 模型：三档弟子各一个网格，两种材质以内
	for r in 3:
		var m := DiscipleAnim.robe_mesh(r)
		ok("mesh_%d" % r, m != null and m.get_surface_count() <= 2 and m.get_aabb().size.y > 1.3 and m.get_aabb().size.y < 1.8, str(m.get_aabb()))
	ok("sword_mesh", DiscipleAnim.sword_mesh().get_aabb().size.z > 1.0)
	# 不碰存档与随机数
	var snap: String = JSON.stringify(rt.state)
	var rng0: Variant = rt.sim.get("_seed") if "_seed" in rt.sim else null
	for i in 600:
		anim.advance(1.0 / 30.0)
	var on_land := 0
	for k in anim.brains:
		var pp: Vector3 = anim.brains[k]["pos"]
		if anim._land.has(Vector2i(int(round(pp.x / 2.0)), int(round(pp.z / 2.0)))):
			on_land += 1
	ok("all_on_land", on_land == anim.count(), "%d/%d" % [on_land, anim.count()])
	ok("state_untouched", JSON.stringify(rt.state) == snap)
	if rng0 != null:
		ok("rng_untouched", rt.sim.get("_seed") == rng0)
	# 差事分配
	var acts := {}
	for k in anim.brains:
		var a: String = anim.brains[k]["act"]
		acts[a] = int(acts.get(a, 0)) + 1
	print("acts ", acts)
	var nwork: int = present.filter(func(d): return str(d["job"]) == "work" and float(d.get("secl", 0)) <= 0).size()
	ok("work_assigned", int(acts.get("work", 0)) == nwork or nwork == 0, "%s vs %d" % [str(acts), nwork])
	# 20 秒后：执役弟子站到所属建筑旁边
	var near := 0
	var tot := 0
	for k in anim.brains:
		var br: Dictionary = anim.brains[k]
		if br["act"] != "work":
			continue
		tot += 1
		if str(br["mode"]) == "arrive" and ((br["pos"] as Vector3).distance_to(br["target"]) < 0.05 or br.has("carry_t")):  # v70 采药搬运离工位 1.4m
			near += 1
	ok("workers_arrived", tot == 0 or near == tot, "%d/%d" % [near, tot])
	# 姿态：干活弯腰 / 打坐压低浮起
	var seen_bow := false
	var seen_sit := false
	for k in anim.brains:
		var br2: Dictionary = anim.brains[k]
		var t: Transform3D = anim.pose(br2)
		if br2["mode"] == "arrive" and br2["act"] == "work":
			for q in 8:
				br2["phase"] = float(br2["phase"]) + 0.4
				if anim.pose(br2).basis.z.y < -0.05:
					seen_bow = true
		if br2["mode"] == "arrive" and (br2["act"] == "cult" or br2["act"] == "secl"):
			seen_sit = t.basis.get_scale().y < 0.85 and t.origin.y > (br2["pos"] as Vector3).y + 0.05
	ok("work_bows", seen_bow or tot == 0)
	# 强制一个修炼动作检查姿态
	var any_k: Variant = anim.brains.keys()[0]
	var b3: Dictionary = anim.brains[any_k]
	var keep := [b3["act"], b3["mode"]]
	b3["act"] = "cult"
	b3["mode"] = "arrive"
	var tc: Transform3D = anim.pose(b3)
	ok("cult_sits", tc.basis.get_scale().y < 0.85 * DiscipleAnim.SCALE and tc.origin.y > (b3["pos"] as Vector3).y + 0.05)
	# 走路：位置朝目标前进、高度贴地、有起伏
	b3["act"] = "idle"
	var start: Vector3 = b3["pos"]
	var tgt := start + Vector3(3, 0, 0)
	tgt.y = sect.ground(tgt.x, tgt.z)
	anim._occ = {}
	anim._land = {}
	anim._go(b3, tgt)
	ok("short_is_walk", b3["mode"] == "walk", str(b3["mode"]))
	anim.advance(0.5)
	var p1: Vector3 = b3["pos"]
	# R5 起按动作步幅配速（WALK_SPEED 1.05），0.5 秒约走 0.43 格
	ok("walk_moves", p1.distance_to(tgt) < start.distance_to(tgt) - 0.35)
	ok("walk_on_ground", absf(p1.y - sect.ground(p1.x, p1.z)) < 0.01)
	var ys := []
	for q in 6:
		b3["phase"] = float(b3["phase"]) + 0.3
		ys.append(anim.pose(b3).origin.y - p1.y)
	ok("walk_hops", ys.max() - ys.min() > 0.03, str(ys))
	# 跨岛 / 远距离：御剑
	b3["act"] = "secl"
	var far := start + Vector3(30, 0, 0)
	anim._go(b3, far)
	ok("far_is_fly", b3["mode"] == "fly")
	anim.advance(float(b3["fly_len"]) * 0.5)
	ok("fly_airborne", (b3["pos"] as Vector3).y > maxf(start.y, far.y) + 1.5, str(b3["pos"]))
	anim._write()
	ok("sword_shown", anim.flying_count() >= 1)
	for q in 200:
		anim._tick(b3, 0.05)
	ok("fly_lands", b3["mode"] == "arrive" and (b3["pos"] as Vector3).distance_to(far) < 0.01)
	anim._write()
	# 穿建筑改御剑
	var bb: Dictionary = rt.state["buildings"][0]
	anim.sync()
	var bc := Vector3(float(bb["x"]) * 2.0, 0, float(bb["z"]) * 2.0)
	var lt: Vector2i = sect._isl_tiles[0][0]
	ok("offisland_blocked", anim._blocked(Vector3(lt.x * 2.0, 0, lt.y * 2.0), Vector3(lt.x * 2.0 - 40.0, 0, lt.y * 2.0)))
	ok("blocked_detect", anim._blocked(bc + Vector3(-5, 0, 0.1), bc + Vector3(5, 0, 0.1)))
	b3["act"] = keep[0]
	# 外出：弟子消失；回来：重新出现
	var d0: Dictionary = present[0]
	var before: int = sect.disciple_instances()
	d0["away"] = true
	sect.refresh_state()
	ok("away_hidden", sect.disciple_instances() == before - 1)
	d0["away"] = false
	sect.refresh_state()
	ok("back_shown", sect.disciple_instances() == before)
	# 差事变化 -> 重新规划
	var d1: Dictionary = present[0]
	var k1 := float(d1["seed"])
	var old_job: String = d1["job"]
	d1["job"] = "cult" if old_job != "cult" else "idle"
	sect.refresh_state()
	# R5 多人错峰：一批人同时换岗时可能还在等动身，新差事记在 go_plan
	var planned: String = str(anim.brains[k1]["go_plan"]["act"]) if anim.brains[k1].has("go_plan") else str(anim.brains[k1]["act"])
	ok("job_replan", planned == ("cult" if old_job != "cult" else "idle") or float(d1.get("secl", 0)) > 0, str(anim.brains[k1]["act"]))
	d1["job"] = old_job
	# 绘制次数：3 档弟子 + 飞剑 + 灵光 = 至多 5 个 MultiMesh
	var mmc := 0
	for c in anim.get_children():
		if c is MultiMeshInstance3D:
			mmc += 1
	ok("five_multimeshes", mmc == 5, str(mmc))
	# 灵光粒子有上限
	for q in 400:
		anim._emit(Vector3.ZERO, Vector3.UP, Color.WHITE, 2.0)
	anim.advance(0.01)
	ok("spark_cap", anim._sparks.size() <= DiscipleAnim.SPARK_MAX)
	# vfx 用弟子当前位置
	ok("vfx_pos", sect.disciple_pos(d1).distance_to(anim.pos_of(k1)) < 0.001)
	anim.sync()
	var flies := 0
	var walks := 0
	var saved := {}
	for k in anim.brains:
		saved[k] = anim.brains[k]["act"]
		anim.brains[k]["act"] = "idle"
		anim.brains[k]["mode"] = "arrive"
		anim.brains[k]["wait"] = 0.0
	for i in 1800:
		anim.advance(1.0 / 30.0)
		for k in anim.brains:
			var md: String = anim.brains[k]["mode"]
			if md == "fly": flies += 1
			elif md == "walk": walks += 1
	print("mode_frames walk ", walks, " fly ", flies)
	ok("idle_wanders", walks > 0)
	# v76：五峰外扩后跨峰上工的路更长（超过 FAR 本来就御剑），只要求走路仍占相当比例
	ok("mostly_walks", walks * 3 >= flies, "%d/%d" % [walks, flies])
	for k in saved:
		anim.brains[k]["act"] = saved[k]
	# 性能：40 个弟子推进一帧的耗时
	var t0 := Time.get_ticks_usec()
	for q in 60:
		anim.advance(1.0 / 60.0)
	var us := float(Time.get_ticks_usec() - t0) / 60.0
	print("advance_us_per_frame ", us, " brains ", anim.count())
	ok("advance_cheap", us < 4000.0, str(us))
	print("V34 %d/%d" % [n - fails, n])
	if fails == 0:
		print("V34_ANIM_ALL_PASS")
	quit(0 if fails == 0 else 1)
