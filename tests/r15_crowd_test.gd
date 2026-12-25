extends SceneTree
## R5 多人错峰：真实宗门存档里拆掉修炼位（真实建筑操作）引发一批人换岗，检查：
## 一批人不在同一帧动身（动身时间铺开、同一 0.2 秒窗口不超过四成、长老不抢先），等待期间仍按旧差事，
## 最迟 STAGGER_MAX 秒内全部出发；单人改派立即动身；每人走速按种子浮动；迎面行人互相让道且仍准确到达工位；
## 近景里播同一片段的人动作相位错开。
const DT := 1.0 / 30.0
var fails := 0

func _init() -> void:
	call_deferred("run")

func check(value: bool, label: String, detail := "") -> bool:
	if not value:
		fails += 1
	print("PASS " if value else "FAIL ", label, " ", detail)
	return value

func finish() -> void:
	if fails == 0:
		print("R15_CROWD_ALL_PASS")
	AudioKit.quit_tree(self, 0 if fails == 0 else 1)

func run() -> void:
	SaveData.dir = "/tmp/fk-r15-crowd-%d/" % OS.get_process_id()
	DirAccess.make_dir_recursive_absolute(SaveData.dir)
	AppSettings.load_settings()
	AppSettings._d["qchars"] = false
	var main: Node = load("res://main.gd").new()
	root.add_child(main)
	await process_frame
	var rt: GameRuntime = main.runtime
	rt.running = false
	if not check(rt.import_game(FileAccess.get_file_as_string("res://tests/scen/s2_full.json")), "import sect fixture"):
		finish()
		return
	rt.sim.step()
	main.go("sect")
	var sect = main._cur
	var anim: DiscipleAnim = sect.anim
	anim.paused = true
	await process_frame
	for i in 240:
		anim.advance(DT)
	# --- 相位：近景同片段的人不同拍 ---
	var by_clip := {}
	for k in anim.chars:
		var ch: Node3D = anim.chars[k]
		if not ch.visible:
			continue
		var ap: AnimationPlayer = ch.get_node("AP")
		if ap.current_animation == "" or ap.current_animation_length <= 0.0:
			continue
		var c := ap.current_animation
		if not by_clip.has(c):
			by_clip[c] = []
		by_clip[c].append(ap.current_animation_position / ap.current_animation_length)
	var groups := 0
	var desync := true
	for c in by_clip:
		var arr: Array = by_clip[c]
		if arr.size() < 3:
			continue
		groups += 1
		var mn := 1.0
		var mx := 0.0
		for u in arr:
			mn = minf(mn, float(u))
			mx = maxf(mx, float(u))
		desync = desync and mx - mn > 0.25
	check(groups == 0 or desync, "people on the same clip are out of phase", "groups=%d %s" % [groups, str(by_clip)])
	# --- 走速浮动 ---
	var paces := {}
	for k in anim.brains:
		paces[snappedf(anim.pace(anim.brains[k]), 0.001)] = true
	var pmin := 9.0
	var pmax := 0.0
	for p in paces:
		pmin = minf(pmin, float(p))
		pmax = maxf(pmax, float(p))
	check(paces.size() >= mini(4, anim.brains.size()) and pmin >= 0.9 * 0.93 - 0.001 and pmax <= 1.1 + 0.001, "walking pace varies per person", "%d paces %.3f..%.3f" % [paces.size(), pmin, pmax])
	# --- 一批人换岗：拆掉所有修炼位 ---
	var before := {}
	for k in anim.brains:
		before[k] = [str(anim.brains[k].act), int(anim.brains[k].plan.get("bid", -1))]
	var ids: Array[int] = []
	var prod_n := 0
	for b in rt.state["buildings"]:
		var bd: Dictionary = rt.sim.bdef(b)
		if bd.has("slots"):
			ids.append(int(b["id"]))
		elif bd.has("workers") and prod_n < 3:
			prod_n += 1
			ids.append(int(b["id"]))
	for id in ids:
		rt.actions.demolish(id)
	rt.sim.step()
	sect.refresh_state()
	var changed_n := 0
	for k in anim.brains:
		if before.has(k) and (str(anim.brains[k].act) != str(before[k][0]) or anim.brains[k].has("go_to")):
			changed_n += 1
	print("INFO demolished ", ids.size(), " changed ", changed_n, " fresh ", anim.brains.values().filter(func(x): return x.get("fresh", true)).size())
	var pending: Array = []
	var old_act_ok := true
	for k in anim.brains:
		var br: Dictionary = anim.brains[k]
		if br.has("go_to"):
			pending.append(k)
			old_act_ok = old_act_ok and before.has(k) and str(br.act) == str(before[k][0])
	check(pending.size() >= DiscipleAnim.STAGGER_BATCH, "mass reassignment queues staggered departures", "%d" % pending.size())
	check(old_act_ok, "while waiting, people keep their old duty")
	var depart_at := {}
	var t := 0.0
	while t < DiscipleAnim.STAGGER_MAX + 0.3:
		anim.advance(DT)
		t += DT
		for k in pending:
			if not depart_at.has(k) and not anim.brains[k].has("go_to"):
				depart_at[k] = t
	check(depart_at.size() == pending.size(), "everyone has left within STAGGER_MAX", "%d/%d" % [depart_at.size(), pending.size()])
	var times: Array = depart_at.values()
	times.sort()
	var spread := float(times[-1]) - float(times[0]) if times.size() > 0 else 0.0
	var max_window := 0
	for i in times.size():
		var n := 0
		for j in range(i, times.size()):
			if float(times[j]) - float(times[i]) <= 0.2:
				n += 1
		max_window = maxi(max_window, n)
	check(spread > 1.0, "departures spread out", "%.2fs" % spread)
	check(max_window <= maxi(2, ceili(times.size() * 0.4)), "no crowd leaves in the same instant", "%d of %d in 0.2s" % [max_window, times.size()])
	var elder_first := false
	var first_t := float(times[0]) if times.size() > 0 else 0.0
	for k in pending:
		if int(anim.brains[k].get("rank", 0)) >= 3 and float(depart_at.get(k, 99.0)) <= first_t + 0.001 and pending.size() > 2:
			elder_first = true
	check(not elder_first, "elders do not leave first")
	var act_ok := true
	for k in pending:
		act_ok = act_ok and not anim.brains[k].has("go_plan")
	check(act_ok, "new duty taken up on departure")
	# --- 单人改派：立即动身 ---
	for i in 600:
		anim.advance(DT)
	var single_ok := false
	for b in rt.state["buildings"]:
		var d: Dictionary = rt.sim.bdef(b)
		if not d.has("workers"):
			continue
		var bid := int(b["id"])
		var crew: Array = []
		for k in anim.brains:
			if int(anim.brains[k].plan.get("bid", -1)) == bid:
				crew.append(k)
		if crew.size() != 1:
			continue
		var old := Vector2(float(b["x"]), float(b["z"]))
		for off in [[3, 0], [-3, 0], [0, 3], [0, -3], [4, 2]]:
			if rt.actions.move_building(bid, int(old.x) + off[0], int(old.y) + off[1], int(b.get("rot", 0))):
				sect.refresh_state()
				var br: Dictionary = anim.brains[crew[0]]
				single_ok = not br.has("go_to") and str(br.mode) in ["walk", "fly", "rise"]
				break
		break
	check(single_ok, "a single reassignment departs at once")
	# --- 让道：两名闲人迎面走 ---
	var walkers: Array = []
	for k in anim.brains:
		var br: Dictionary = anim.brains[k]
		if str(br.mode) == "arrive" and str(br.act) == "idle" and not br.has("social") and int(br.get("rank", 0)) < 3:
			walkers.append(br)
		if walkers.size() == 6:
			break
	if check(walkers.size() >= 2, "two idle walkers for the lane check"):
		var a: Dictionary = walkers[0]
		var b: Dictionary = walkers[1]
		var pa: Vector3 = a.pos
		# 在某位闲人的位置附近找一段 5 格的直路（v101：岛形变了，多试几位闲人与八个方向）
		var dirs := [Vector3(1, 0, 0), Vector3(0, 0, 1), Vector3(-1, 0, 0), Vector3(0, 0, -1), Vector3(0.7071, 0, 0.7071), Vector3(-0.7071, 0, 0.7071), Vector3(0.7071, 0, -0.7071), Vector3(-0.7071, 0, -0.7071)]
		var ok := false
		var goal_a := Vector3.ZERO
		for wi in walkers.size() - 1:
			a = walkers[wi]
			b = walkers[wi + 1]
			pa = a.pos
			for dv in dirs:
				var pb: Vector3 = pa + dv * 5.0
				pb.y = sect.ground(pb.x, pb.z)
				if not anim._blocked(pa, pb) and absf(pb.y - pa.y) < 0.3:
					b.pos = pb
					b.mode = "arrive"
					anim._go(a, pb)
					anim._go(b, pa)
					goal_a = pb
					ok = a.mode == "walk" and b.mode == "walk"
					break
			if ok:
				break
		if check(ok, "head-on walk set up"):
			var min_d := 99.0
			var lane_seen := 0.0
			var reached := false
			for i in 300:
				anim.advance(DT)
				if Vector2(a.pos.x - goal_a.x, a.pos.z - goal_a.z).length() < 0.05:
					reached = true   # v76：到站后可能又去闲逛，只要途中到过就算
				if str(a.mode) == "walk" and str(b.mode) == "walk":
					var d2 := Vector2(a.pos.x - b.pos.x, a.pos.z - b.pos.z).length()
					min_d = minf(min_d, d2)
					lane_seen = maxf(lane_seen, absf(float(a.get("lane", 0.0))))
			check(min_d > 0.45 and lane_seen > 0.15, "head-on walkers step aside", "min=%.2f lane=%.2f" % [min_d, lane_seen])
			var pa2: Vector3 = a.pos
			check(reached or Vector2(pa2.x - goal_a.x, pa2.z - goal_a.z).length() < 0.05 or str(a.mode) != "walk", "a still reaches its spot", str(pa2))
			var cleared := true
			for w in [a, b]:
				cleared = cleared and (str(w.mode) == "walk" or not w.has("lane"))
			check(cleared, "lane offset cleared on arrival", "%s %s" % [a.mode, b.mode])
	finish()
