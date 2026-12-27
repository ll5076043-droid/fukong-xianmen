extends SceneTree
## v111 飞升后期：魔劫三型（天魔 / 心魔 / 域外妖兽）、飞升弟子下界开分宗、仙阶秘境深层与遗宝、存档往返。
var fails := 0
var n := 0


func ok(name: String, c: bool, info := "") -> void:
	n += 1
	if c:
		print("PASS ", name, " ", info)
	else:
		fails += 1
		print("FAIL ", name, " ", info)


func _init() -> void:
	run.call_deferred()


func run() -> void:
	SaveData.dir = "/tmp/r37-test/"
	DirAccess.make_dir_recursive_absolute(SaveData.dir)
	var rt := GameRuntime.new()
	root.add_child(rt)
	rt.start()
	rt.import_game(FileAccess.get_file_as_string("res://tests/scen/s2_full.json"))
	rt.running = false
	await process_frame
	var R: Realms = rt.realms
	var w: WorldSystem = rt.world
	var S: Dictionary = rt.state
	var cmds := GameCommands.new(rt)
	S["ascended"] = true
	for k in ["stone", "wood", "herb", "pill"]:
		S["res"][k] = 1.0e6
	# ---- 魔劫三型
	var m := R.mj()
	m["n"] = 1
	m["k"] = "tian"
	m["r"] = -1
	m["t"] = float(w.W["d"])
	R.mojie_daily()
	ok("mj_spawn_typed", R.mojie_at() >= 0 and R.mojie_kind() in ["xin", "yao"], R.mojie_kind())
	# 心魔：在宗弟子修为掉
	m["k"] = "xin"
	m["d0"] = float(w.W["d"])
	var d0: Dictionary = {}
	for d in S["disciples"]:
		if not d.get("away", false):
			d["xp"] = SectSim.XP_NEED[int(d["realm"])] * 0.5
			d0 = d
			break
	var xp0 := float(d0["xp"])
	R.mojie_daily()
	ok("xin_drains_xp", float(d0["xp"]) < xp0, "%.1f -> %.1f" % [xp0, float(d0["xp"])])
	ok("xin_cost_herb", R.suppress_cost().has("herb") and not R.suppress_cost().has("pill"), str(R.suppress_cost()))
	var cx := R.suppress_chance()
	ok("xin_chance", cx > 0.0 and cx < 1.0, str(cx))
	# 妖兽：两日后窜州
	m["k"] = "yao"
	var r0 := R.mojie_at()
	m["mv"] = float(w.W["d"]) - 2.0
	R.mojie_daily()
	ok("yao_moves", R.mojie_at() >= 0 and R.mojie_at() != r0 and not R.defs_home(R.mojie_at()), "%d -> %d" % [r0, R.mojie_at()])
	ok("yao_cost_wood", R.suppress_cost().has("wood"), str(R.suppress_cost()))
	# 镇压直到成功（给足战力），各型奖励
	var def0 := float(w.W["buffs"]["def"])
	w.W["buffs"]["def"] = 3000.0
	var got := {}
	for k in ["tian", "xin", "yao"]:
		var tries := 0
		while tries < 30:
			tries += 1
			m["r"] = 1 if not R.defs_home(1) else 2
			m["k"] = k
			m["d0"] = float(w.W["d"])
			var res: Dictionary = cmds.run("suppress", {})
			if R.mojie_at() < 0:
				got[k] = str(res.get("txt", ""))
				break
	w.W["buffs"]["def"] = def0
	ok("suppress_all_kinds", got.size() == 3 and str(got.get("xin", "")).contains("心魔") and str(got.get("yao", "")).contains("妖丹"), str(got))
	# ---- 分宗
	var reg := -1
	for i in w.W["regions"].size():
		if not R.defs_home(i):
			reg = i
			break
	S["disciples"][0]["realm"] = 4
	S["disciples"][0]["away"] = false
	S["disciples"][0]["secl"] = 0
	var nd: int = S["disciples"].size()
	var fb: Dictionary = cmds.run("branch", {"r": reg})
	ok("branch_found", bool(fb.get("ok", false)) and R.branch_lvl(reg) == 1 and S["disciples"].size() == nd - 1, str(fb))
	ok("branch_max", R.branch_block(reg + 1 if not R.defs_home(reg + 1) else reg + 2).contains("已满"), R.branch_block(reg + 1))
	var bs := R.branch_daily()
	ok("branch_tribute", bs > 0, str(bs))
	var ub: Dictionary = cmds.run("branch_up", {"r": reg})
	ok("branch_up", bool(ub.get("ok", false)) and R.branch_lvl(reg) == 2, str(ub))
	m["r"] = reg
	m["k"] = "tian"
	w.W["buffs"]["def"] = 600.0
	var withb := R.suppress_chance()
	R.branches()[str(reg)]["lv"] = 0
	var nob := R.suppress_chance()
	R.branches()[str(reg)]["lv"] = 2
	w.W["buffs"]["def"] = def0
	ok("branch_helps_suppress", withb > nob, "%.3f > %.3f" % [withb, nob])
	m["r"] = -1
	# ---- 仙阶秘境深层
	S["xj"] = 2
	ok("deep_open", w.deep_open() == 2)
	var seeds: Array = []
	for d in S["disciples"]:
		if seeds.size() < 3 and not d.get("away", false) and float(d.get("secl", 0)) <= 0.0:
			d["realm"] = 5
			d["xp"] = SectSim.XP_NEED[5]
			seeds.append(d["seed"])
	ok("deep_locked", w.exp_start(seeds, 3).has("err"))
	var cleared := false
	var relic := ""
	for run_i in 25:
		var st0 := float(S["res"]["stone"])
		var es: Dictionary = w.exp_start(seeds, 1)
		if es.has("err"):
			ok("deep_start", false, str(es))
			break
		if run_i == 0:
			ok("deep_fare", is_equal_approx(st0 - float(S["res"]["stone"]), 1000.0), str(st0 - float(S["res"]["stone"])))
			var es2: Dictionary = w.exp_state()
			ok("deep_state", int(es2["deep"]) == 1, str(es2.get("deep")))
		var out: Dictionary = {}
		for f in 12:
			var stx: Variant = w.exp_state()
			if stx == null:
				break
			if int(stx["floor"]) == 5 and run_i == 0 and f < 6:
				ok("deep_boss_name", str(stx["enc"]["n"]) == str(WorldExpedition.DEEP[1]["boss"]), str(stx["enc"]["n"]))
			out = w.exp_choose("fight")
			if bool(out.get("done", false)):
				break
		if bool(out.get("cleared", false)):
			cleared = true
			relic = str(out.get("relic", ""))
			break
	var cult0 := float(w.W["buffs"]["cult"])
	ok("deep_relic", cleared and relic == "青冥玉简" and w.deep_relics().has(1), relic)
	# 再通一次不再给
	# ---- 存档往返
	R.mj()["k"] = "yao"
	var raw := rt.export_game()
	var rt2 := GameRuntime.new()
	root.add_child(rt2)
	rt2.start()
	rt2.import_game(raw)
	rt2.running = false
	ok("save_roundtrip", rt2.realms.branch_lvl(reg) == 2 and rt2.realms.mojie_kind() == "yao" and rt2.world.has_relic(1), "%d %s" % [rt2.realms.branch_lvl(reg), rt2.realms.mojie_kind()])
	print("cult buff ", cult0)
	print("R37_LATE_SUMMARY %d / %d" % [n - fails, n])
	if fails == 0:
		print("R37_LATE_ALL_PASS")
	quit(0 if fails == 0 else 1)
