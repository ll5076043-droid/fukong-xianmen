extends SceneTree
## 自动试玩：从新档开始，贪心机器人按“能做就做”推进，记录进度节奏
var rt: GameRuntime
var cmds: GameCommands
var PRIO := ["mine","field","wood","dorm","tree","pond","forge","array","crystal","alchemy","train","chuangong","cave","library","market","bell","corridor","beast","merit","shanmen","law","lingguan","arena","resonance","mystic","tele","shield","pillar","ancestor","gate"]
var log_lines: Array = []

func _init() -> void:
	call_deferred("run")

func L(s: String) -> void:
	print(s); log_lines.append(s)

func try_build() -> String:
	var counts := {}
	for b in rt.state["buildings"]:
		counts[b["type"]] = int(counts.get(b["type"], 0)) + 1
	var want := {"mine":4,"field":3,"wood":3,"dorm":4,"tree":3,"pond":2,"forge":2,"array":2,"crystal":2,"alchemy":2}
	for k in PRIO:
		if not rt.sim.B.has(k): continue
		var def: Dictionary = rt.sim.B[k]
		if int(def["lvl"]) > int(rt.state["level"]): continue
		if int(counts.get(k, 0)) >= int(want.get(k, 1)): continue
		if not rt.sim.can_pay(def.get("cost", {})): continue
		for t in rt.sim.tile_isl.keys():
			if rt.actions.place_check(k, t.x, t.y) == "":
				rt.actions.place(k, t.x, t.y)
				return k
		return ""
	return ""

func run() -> void:
	SaveData.dir = "/tmp/bot-play/"
	DirAccess.make_dir_recursive_absolute(SaveData.dir)
	for f in DirAccess.get_files_at(SaveData.dir): DirAccess.remove_absolute(SaveData.dir + f)
	rt = GameRuntime.new()
	root.add_child(rt)
	rt.running = false
	rt.start(2024, SaveData.new_state())
	cmds = GameCommands.new(rt)
	var hours := float(OS.get_environment("HOURS")) if OS.get_environment("HOURS") != "" else 4.0
	var total := int(hours * 3600.0)
	var lv_t := {1: 0}
	var built := {}
	var capped := {}
	var idle := 0
	var evs := 0
	var deep_runs := 0
	var deep_stat := {}
	var fabao := 0
	var upg := 0
	var sieges := 0
	var unified_logged := false
	var max_realm_t := {}
	for sec in total:
		rt.sim.step()
		var d_b := float(rt.world.W["d"])
		rt.world.frame(1.0, 1)
		if rt.realms != null:
			rt.realms.frame(float(rt.world.W["d"]) - d_b)
		var acted := false
		if sec % 2 == 0:
			if rt.actions.upgrade_sect() == "":
				lv_t[int(rt.state["level"])] = sec; acted = true
				L("t=%5dm 宗门升到 %d 阶  rep=%d" % [sec/60, int(rt.state["level"]), int(rt.state["rep"])])
			for i in [1,2,3,4]:
				if bool(cmds.run("island", {"index": i}).get("ok", false)):
					L("t=%5dm 开辟浮岛 %d" % [sec/60, i]); acted = true
			if bool(rt.actions.recruit().get("ok", false)): acted = true
			for i in rt.state["disciples"].size():
				if bool(rt.actions.promote(i).get("ok", false)): acted = true
			var k := try_build()
			if k != "":
				built[k] = int(built.get(k, 0)) + 1; acted = true
				if int(built[k]) == 1: L("t=%5dm 首建 %s" % [sec/60, rt.sim.B[k]["name"]])
			if OS.get_environment("UPG") == "1" and not acted:
				var best: Dictionary = {}
				var bc := INF
				for b in rt.state["buildings"]:
					if int(b["lvl"]) >= SectSim.MAXLVL or not rt.sim.B[b["type"]].has("cost"): continue
					var c: Dictionary = rt.sim.up_cost(b["type"], b["lvl"])
					var tot := 0.0
					for kk in c: tot += float(c[kk])
					if tot < bc: bc = tot; best = b
				if not best.is_empty() and rt.sim.upgrade(best) == "":
					acted = true; upg += 1
			if int(rt.state["level"]) >= 5 and not bool(rt.state.get("ascended", false)) and bool(cmds.run("ascend", {}).get("ok", false)):
				L("t=%5dm 举宗飞升" % [sec/60])
			if OS.get_environment("WAR") == "1" and int(rt.state["level"]) >= 2:
				var w := rt.world
				for r in 9:
					if w.allowed("region.occupy", {"r": r}):
						w.act("region.occupy", {"r": r}, "player"); acted = true
						L("t=%5dm 占领 %s，现有 %d 州" % [sec/60, w.defs["REG"][r]["name"], w.owned_count()])
				var at_war := false
				for r in 9:
					var own: Variant = w.W["regions"][r]["own"]
					if WorldCore.is_player(own) or str(own) == "-1": continue
					if not w.war_of("P", own).is_empty():
						at_war = true
						if w.allowed("war.siege", {"r": r}) and float(rt.state["res"]["stone"]) >= 80.0:
							w.siege(r); sieges += 1; acted = true
				if not at_war and w.owned_count() < w.gov_cap():
					var best := -1
					var bp := INF
					for f in w.W["fac"].size():
						if not bool(w.W["fac"][f]["alive"]) or w.regions_of(f).is_empty(): continue
						if float(w.W["fac"][f]["pow"]) < bp and w.allowed("faction.declare_war", {"a": "P", "b": f}): bp = float(w.W["fac"][f]["pow"]); best = f
					if best >= 0:
						cmds.run("diplomacy", {"kind": "war", "f": best})
						L("t=%5dm 向 %s 宣战（实力 %d，我方战力 %d）" % [sec/60, w.fname(best), int(bp), w.player_power()])
				if rt.state.has("unified") and not unified_logged:
					unified_logged = true
					L("t=%5dm 一统九州！" % [sec/60])
			var mk0: String = rt.realms.mojie_kind() if rt.realms != null else ""
			if rt.realms != null and rt.realms.mojie_at() >= 0 and bool(cmds.run("suppress", {}).get("ok", false)):
				L("t=%5dm 镇压%s -> %s 已平 %d" % [sec/60, mk0, "平" if rt.realms.mojie_at() < 0 else "未平", int(rt.realms.mj()["n"])])
				acted = true
			if not acted and bool(cmds.run("xianjie", {}).get("ok", false)):
				L("t=%5dm 登第 %d 重仙阶" % [sec/60, rt.sim.xj()])
				acted = true
			# v111：分宗、仙阶深渊
			if rt.realms != null and not acted:
				for r in 9:
					if rt.realms.branch_lvl(r) == 0 and rt.realms.branch_block(r) == "" and bool(cmds.run("branch", {"r": r}).get("ok", false)):
						acted = true
						L("t=%5dm %s开分宗（共 %d）" % [sec/60, rt.world.defs["REG"][r]["name"], rt.realms.branches().size()])
						break
					if rt.realms.branch_lvl(r) > 0 and bool(cmds.run("branch_up", {"r": r}).get("ok", false)):
						acted = true
						break
			if not acted and rt.world.ensure()["exp"] == null and rt.world.deep_open() > 0:
				var dk := 0
				for kd in range(1, rt.world.deep_open() + 1):
					if not rt.world.has_relic(kd):
						dk = kd
						break
				if dk > 0:
					var sd: Array = []
					var cand: Array = rt.state["disciples"].filter(func(q): return not q.get("away", false) and float(q.get("secl", 0)) <= 0.0)
					cand.sort_custom(func(a, b): return int(a["realm"]) > int(b["realm"]))
					for q in cand.slice(0, 3): sd.append(q["seed"])
					if not sd.is_empty() and not rt.world.exp_start(sd, dk).has("err"):
						var ou: Dictionary = {}
						for f in 12:
							if rt.world.exp_state() == null: break
							ou = rt.world.exp_choose("fight")
							if bool(ou.get("done", false)): break
						deep_runs += 1
						var dsk := str(dk)
						deep_stat[dsk] = [int(deep_stat.get(dsk, [0, 0])[0]) + 1, int(deep_stat.get(dsk, [0, 0])[1]) + (1 if bool(ou.get("cleared", false)) else 0)]
						if bool(ou.get("cleared", false)):
							L("t=%5dm 深渊第 %d 层通关，遗宝 %s" % [sec/60, dk, str(ou.get("relic", ""))])
						acted = true
			# v114：灵药快满时炼法宝（魔劫在时炼镇魔，否则护山）
			if not acted and float(rt.state["res"]["herb"]) >= rt.sim.res_cap("herb") * 0.9:
				var fk := "zhen" if rt.realms != null and rt.realms.mojie_at() >= 0 else "hu"
				if bool(cmds.run("fabao", {"kind": fk}).get("ok", false)):
					fabao += 1
					acted = true
			if rt.realms != null and not acted:
				for r in 9:
					if bool(cmds.run("palace", {"r": r}).get("ok", false)):
						acted = true
						L("t=%5dm %s州仙宫 %d 级" % [sec/60, rt.world.defs["REG"][r]["name"], rt.realms.palace_lvl(r)])
						break
					if float(rt.realms.settlement(r)["ru"]) > 0.2 and bool(cmds.run("relief", {"r": r}).get("ok", false)):
						acted = true
						break
			for ev in rt.world.W["evq"].duplicate():
				var r: Dictionary = rt.world.resolve_event(int(ev["uid"]), 0)
				if bool(r.get("ok", false)): evs += 1
			if not acted: idle += 1
		for k in ["stone","wood","herb","pill","qi"]:
			if float(rt.state["res"].get(k,0)) >= rt.sim.res_cap(k) - 0.5:
				capped[k] = int(capped.get(k,0)) + 1
		for d in rt.state["disciples"]:
			var r := int(d["realm"])
			if not max_realm_t.has(r):
				max_realm_t[r] = sec
				L("t=%5dm 首位弟子达境界 %d" % [sec/60, r])
		if sec % 1800 == 0 and sec > 0:
			var s := rt.state
			if rt.realms != null:
				var R: Realms = rt.realms
				var rus := []
				for r in 9:
					rus.append(snappedf(float(R.settlement(r)["ru"]), 0.01))
				L("        两界: 人口%.0f万 昨日供奉%d 石 ruin=%s 累计供奉%d" % [R.total_pop(), int(R.st().get("trib", 0)), str(rus), int(R.st().get("trib_sum", 0))])
			L("t=%5dm 日%d 阶%d rep=%d 弟子%d 建筑%d 石%d 木%d 药%d 丹%d 灵气%d" % [sec/60, int(s["day"]), int(s["level"]), int(s["rep"]), s["disciples"].size(), s["buildings"].size(), int(s["res"]["stone"]), int(s["res"]["wood"]), int(s["res"].get("herb",0)), int(s["res"].get("pill",0)), int(s["res"].get("qi",0))])
	L("SUMMARY level_times(min)=%s" % str(lv_t.keys().map(func(k): return "%d:%d" % [k, int(lv_t[k])/60])))
	L("SUMMARY idle_checks=%d/%d events_resolved=%d upgrades=%d" % [idle, total/2, evs, upg])
	L("SUMMARY capped_secs=%s" % str(capped))
	L("SUMMARY realm_first(min)=%s" % str(max_realm_t.keys().map(func(k): return "%d:%d" % [k, int(max_realm_t[k])/60])))
	L("SUMMARY unify owned=%d sieges=%d unified=%s ach=%s" % [rt.world.owned_count(), sieges, str(rt.state.get("unified", "no")), str(rt.state["ach"].keys())])
	for r in 9:
		var rg: Dictionary = rt.world.W["regions"][r]
		L("SUMMARY reg %d %s own=%s war=%s dis=%s pros=%s" % [r, rt.world.defs["REG"][r]["name"], str(rg["own"]), str(rg["war"]), str(rg["dis"]), str(rg["pros"])])
	L("SUMMARY wars=%d palaces=%s wood_bought=%d xj=%d mj=%s" % [rt.world.W["wars"].size(), str(rt.realms.palaces() if rt.realms else {}), int(rt.state["stats"].get("bought", 0)), rt.sim.xj(), str(rt.realms.mj() if rt.realms else {})])
	L("SUMMARY late: branches=%s deep_runs=%d relics=%s deep_stat(tries,clears)=%s fabao=%d ach=%s tianmen=%s" % [str(rt.realms.branches() if rt.realms else {}), deep_runs, str(rt.world.deep_relics()), str(deep_stat), fabao, str(rt.state["ach"].keys()), str(rt.state.get("tianmen", "no"))])
	L("SUMMARY world: wars=%d missions=%d day=%d" % [rt.world.W["wars"].size(), rt.world.W["missions"].size(), int(rt.state["day"])])
	var f := FileAccess.open("/tmp/bot_play.txt", FileAccess.WRITE); f.store_string("\n".join(log_lines)); f.close()
	print("BOT_DONE")
	quit()
