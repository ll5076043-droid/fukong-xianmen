class_name WorldExtended
extends WorldCore
## Native world-ext/world-war actions. Rendering and UI are intentionally separate.
const EXTRA := ["region.occupy", "war.siege", "branch.build", "branch.upgrade", "faction.vassal", "region.lose", "disciple.wound", "disciple.fall", "disciple.grudge", "disciple.defect", "war.assault", "war.support"]
const BR_COST := [0, 800, 1600, 3200]
func _init(state: Dictionary, world: Dictionary, seed: int) -> void:
	super(state, world, seed)
	schemas.merge(JSON.parse_string(FileAccess.get_file_as_string("res://data/world_extended_actions.json")), true)
func supports(name: String) -> bool:
	return name in EXTRA or super.supports(name)
func ensure() -> Dictionary:
	var d := day()
	var n := {"v": 1, "br": {}, "vas": {}, "protect": true, "hard": false, "tour": {"next": d + 24, "n": 0, "rank": [], "champ": 0, "open": false, "last": ""}, "visit": {"next": d + 9, "n": 0, "log": {}}, "sc": {"id": "", "stage": 0, "next": d + 40, "done": [], "flags": {}}, "exp": null, "expBest": 0, "expN": 0, "prof": {}, "ach": {}, "seen": {}, "lastDay": d}
	if not JS_COMPAT: n["scd"] = {}
	if not W.get("x") is Dictionary:
		W["x"] = n
		return W["x"]
	var x: Dictionary = W["x"]
	for k in n:
		if not x.has(k) or (x[k] == null and k != "exp"): x[k] = n[k]
	for k in ["br", "vas", "prof", "ach", "seen"] + ([] if JS_COMPAT else ["scd"]):
		if not x[k] is Dictionary: x[k] = {}
	for k in ["tour", "visit", "sc"]:
		if not x[k] is Dictionary: x[k] = n[k]
	if not x["tour"].get("rank") is Array: x["tour"]["rank"] = []
	if not x["visit"].get("log") is Dictionary: x["visit"]["log"] = {}
	if not x["sc"].get("done") is Array: x["sc"]["done"] = []
	if not x["sc"].get("flags") is Dictionary: x["sc"]["flags"] = {}
	for key in x["br"].keys():
		var b: Variant = x["br"][key]
		var text: String = str(key)
		if not text.is_valid_int() or int(text) < 0 or int(text) > 8 or not b is Dictionary or not is_player(W["regions"][int(text)]["own"]): x["br"].erase(key)
		else: b["lvl"] = clampi(int(b.get("lvl", 0)), 1, 3)
	for key in x["vas"].keys():
		if not str(key).is_valid_int() or int(key) < 0 or int(key) >= defs["FAC"].size(): x["vas"].erase(key)
	x["protect"] = not (x["protect"] is bool and x["protect"] == false)
	x["hard"] = WorldState.truth(x["hard"])
	if WorldState.truth(x["exp"]) and (not x["exp"] is Dictionary or not x["exp"].get("party") is Array or x["exp"]["party"].is_empty()): x["exp"] = null
	return x
func war_state() -> Dictionary:
	var x := ensure()
	if not x.get("ww") is Dictionary: x["ww"] = {}
	var w: Dictionary = x["ww"]
	for k in ["wr", "dfl"]:
		if not w.get(k) is Array: w[k] = []
	if not w.get("left") is Dictionary: w["left"] = {}
	w["dfl"] = w["dfl"].filter(func(v): return (v is float or v is int) and is_finite(float(v)))
	return w
static func dkey(d: Dictionary) -> String:
	return "d" + str(WorldState.jround(d["seed"] * 1e6))
func disciple(seed: float) -> Dictionary:
	for d in S["disciples"]:
		if absf(d["seed"] - seed) < 1e-9: return d
	return {}
static func disciple_power(d: Dictionary) -> float:
	return (d["realm"] + 1) * 12.0 * (1.0 + 0.3 * minf(1.0, d["xp"] / SectSim.XP_NEED[int(d["realm"])]))
static func chance(power: float, difficulty: float) -> float:
	return clampf(power / (power + difficulty) * 1.25, 0.08, 0.92)
func pscore(w: Dictionary) -> float:
	return w["score"] if is_player(w["a"]) else -w["score"]
func profile(d: Dictionary) -> Dictionary:
	var x := ensure()
	var key := dkey(d)
	if not x["prof"].get(key) is Dictionary:
		var seed := int(absf(floor(d["seed"] * 1e5))) % 233279 + 1
		var choices := []
		for i in 3:
			seed = (seed * 9301 + 49297) % 233280
			choices.append(int(float(seed) / 233280.0 * 8))
		x["prof"][key] = {"p": ["沉静", "执着", "豪爽", "谨慎", "孤傲", "温厚", "机敏", "痴剑"][choices[0]], "o": ["云州孤儿", "世家旁支", "山野灵童", "游历散修", "落魄王孙", "药农之子", "渔家少年", "前朝遗孤"][choices[1]], "a": ["登临大道", "守护宗门", "重振家声", "寻回故人", "炼出九转金丹", "剑问九州", "游遍名山", "报血海深仇"][choices[2]], "m": "", "b": {}, "h": [], "n": d["name"]}
	var p: Dictionary = x["prof"][key]
	if not p.get("h") is Array: p["h"] = []
	if not p.get("b") is Dictionary: p["b"] = {}
	p["n"] = d["name"]
	return p
func history(d: Dictionary, text: String) -> void:
	var p := profile(d)
	p["h"].append(str(DayClock.vd(day())) + "日 " + text)
	if p["h"].size() > 8: p["h"].pop_front()
func defect_block(d: Dictionary) -> String:
	var w := war_state()
	if d.is_empty(): return "弟子不存在"
	if d.get("away", false): return "弟子外出中"
	if S["disciples"].size() < 4: return "宗门弟子过少"
	var strongest: Dictionary = S["disciples"][0]
	for other in S["disciples"]:
		if other["realm"] > strongest["realm"] or (other["realm"] == strongest["realm"] and disciple_power(other) > disciple_power(strongest)): strongest = other
	if is_same(d, strongest): return "宗门最强弟子不会叛离"
	if not w["dfl"].is_empty() and day() - w["dfl"].max() < 20: return "近期已有弟子离去"
	if w["dfl"].filter(func(t): return day() - t < 60).size() >= 2: return "叛离已达上限"
	return ""
func hostile_faction() -> int:
	var best := -1
	var value := -20.0
	for i in W["fac"].size():
		var f: Dictionary = W["fac"][i]
		if f["alive"] and f["rel"]["P"] < value:
			value = f["rel"]["P"]
			best = i
	return best
## v64 一统九州：宗门阶位决定能治理几州；攻都城更难；同一州攻城有间隔
## 与 three.js 版逐帧对拍的测试会打开它，回到旧规则
static var JS_COMPAT := false
const GOV_CAP := [0, 1, 3, 5, 7, 9]
const SIEGE_GAP := 0.5
const SCORE_TAKE := 6.0
const SCORE_CAPITAL := 10.0
func owned_count() -> int:
	var n := 0
	for r in W["regions"]:
		if is_player(r["own"]): n += 1
	return n
func gov_cap() -> int:
	return int(GOV_CAP[clampi(int(S["level"]), 0, GOV_CAP.size() - 1)])
## 该州是不是某个势力的都城（返回势力 id，不是返回 -1）
func capital_of(r: int) -> int:
	for f in defs["FAC"]:
		if int(f["home"]) == r: return int(f["id"])
	return -1
## v64.1 群雄合纵：我方每多一州，守军按我方战力加成（三州起每州 +20%，封顶 140%）
const ALLY_STEP := 0.2
const ALLY_MAX := 1.4
func coalition() -> float:
	if JS_COMPAT: return 0.0
	return clampf(ALLY_STEP * float(owned_count() - 2), 0.0, ALLY_MAX)
func siege_defense(r: int) -> float:
	var f: Variant = W["regions"][r]["own"]
	if is_player(f) or same(f, -1): return 0.0
	var base: float = W["fac"][int(f)]["pow"] * (0.8 if not JS_COMPAT and capital_of(r) == int(f) else 0.45)
	return base + coalition() * player_power()
## 战事日结时的实力：与我方交战的势力加上合纵援军
func war_power(f: Variant, enemy: Variant) -> float:
	var p := power_of(f)
	if not is_player(f) and is_player(enemy): p += coalition() * player_power()
	return p
func siege_chance(r: int) -> float:
	return chance(player_power(), siege_defense(r))
## 占到六州时天下合纵：其余势力实力 x1.3，对我方好感 -20（只触发一次）
func coalition_rise() -> void:
	if JS_COMPAT or owned_count() < 6: return
	var x := ensure()
	if x.get("coal", false): return
	x["coal"] = true
	for i in W["fac"].size():
		var f: Dictionary = W["fac"][i]
		if not f["alive"] or x["vas"].has(js(i)) or regions_of(i).is_empty(): continue
		f["pow"] = f["pow"] * 1.3
		f["rel"]["P"] = maxf(-100.0, f["rel"]["P"] - 20.0)
	chron("群雄合纵：浮空仙门已据六州，余下诸派歃血为盟，共抗仙门。", "war")
func siege_ready(r: int) -> bool:
	return JS_COMPAT or W["d"] >= float(ensure().get("scd", {}).get(js(r), -INF))
func siege_wait(r: int) -> float:
	if JS_COMPAT: return 0.0
	return maxf(0.0, float(ensure().get("scd", {}).get(js(r), -INF)) - W["d"])
## 占领不了的原因（空字符串 = 可以）
func occupy_block(r: int) -> String:
	var reg: Dictionary = W["regions"][r]
	if defs["REG"][r].get("home", false) or is_player(reg["own"]): return "已是我方领地"
	if JS_COMPAT:
		if same(reg["own"], -1): return ""
		var w0 := war_of("P", reg["own"])
		return "" if not w0.is_empty() and pscore(w0) >= 6 else "x"
	if owned_count() >= gov_cap(): return "宗门 %d 阶最多治理 %d 州，升阶后可再扩" % [int(S["level"]), gov_cap()]
	if same(reg["own"], -1): return ""
	var w := war_of("P", reg["own"])
	if w.is_empty(): return "需先向" + fname(reg["own"]) + "宣战"
	var need := SCORE_CAPITAL if capital_of(r) == int(reg["own"]) else SCORE_TAKE
	if pscore(w) < need: return "战局需达到 %d（当前 %.0f）" % [int(need), pscore(w)]
	return ""
func allowed(name: String, p: Dictionary) -> bool:
	match name:
		"region.occupy":
			return occupy_block(int(p["r"])) == ""
		"war.siege":
			var r: Dictionary = W["regions"][int(p["r"])]
			return not is_player(r["own"]) and not same(r["own"], -1) and not war_of("P", r["own"]).is_empty() and not defs["REG"][int(p["r"])].get("home", false) and siege_ready(int(p["r"]))
		"branch.build": return is_player(W["regions"][int(p["r"])]["own"]) and not defs["REG"][int(p["r"])].get("home", false) and not ensure()["br"].has(js(p["r"])) and S["res"]["stone"] >= 800
		"branch.upgrade":
			var b: Dictionary = ensure()["br"].get(js(p["r"]), {})
			return not b.is_empty() and b["lvl"] < 3 and is_player(W["regions"][int(p["r"])]["own"]) and S["res"]["stone"] >= BR_COST[int(b["lvl"]) + 1]
		"faction.vassal":
			var f: Dictionary = W["fac"][int(p["f"])]
			var w := war_of("P", p["f"])
			return f["alive"] and not w.is_empty() and (f["pow"] < player_power() * 0.6 or pscore(w) >= 8) and not ensure()["vas"].has(js(p["f"]))
		"region.lose": return is_player(W["regions"][int(p["r"])]["own"]) and not defs["REG"][int(p["r"])].get("home", false) and not ensure()["protect"] and not war_of("P", p["to"]).is_empty()
		"disciple.wound": return not disciple(p["s"]).is_empty()
		"disciple.fall": return ensure()["hard"] and not disciple(p["s"]).is_empty() and S["disciples"].size() > 1
		"disciple.grudge":
			var a := disciple(p["a"])
			var b := disciple(p["b"])
			return not a.is_empty() and not b.is_empty() and not is_same(a, b)
		"disciple.defect": return defect_block(disciple(p["s"])).is_empty()
		"war.assault": return W["fac"][int(p["f"])]["alive"] and not war_of("P", p["f"]).is_empty() and is_player(W["regions"][int(p["r"])]["own"])
		"war.support":
			var d := disciple(p["s"])
			return not d.is_empty() and d.get("away", false) and not treaty("ally", "P", p["f"]).is_empty() and not war_of(p["f"], p["e"]).is_empty() and W["fac"][int(p["f"])]["alive"]
	return super.allowed(name, p)
func execute(name: String, p: Dictionary) -> String:
	match name:
		"region.occupy":
			var r: Dictionary = W["regions"][int(p["r"])]
			var old: Variant = r["own"]
			var w := {} if same(old, -1) else war_of("P", old)
			r["own"] = "P"
			r["pros"] = maxf(20, r["pros"] - 10)
			if not w.is_empty(): w["score"] = 0
			coalition_rise()
			chron("🏯 浮空仙门占领" + defs["REG"][int(p["r"])]["name"] + ("" if same(old, -1) else "，" + fname(old) + "败退") + "。", "war")
			return "占领" + defs["REG"][int(p["r"])]["name"]
		"war.siege":
			var r: Dictionary = W["regions"][int(p["r"])]
			var f: Variant = r["own"]
			var w := war_of("P", f)
			var c := siege_chance(int(p["r"]))
			if not JS_COMPAT: ensure()["scd"][js(p["r"])] = W["d"] + SIEGE_GAP
			var win := model.rnd() < c
			w["score"] += (1 if is_player(w["a"]) else -1) * (3 if win else -2)
			r["war"] = 1
			r["pros"] = maxf(5, r["pros"] - 4)
			if win: W["fac"][int(f)]["pow"] = maxf(5, W["fac"][int(f)]["pow"] * 0.95)
			chron("⚔️ 浮空仙门兵临" + defs["REG"][int(p["r"])]["name"] + "，" + fname(f) + "守军溃退。" if win else "⚔️ 浮空仙门攻打" + defs["REG"][int(p["r"])]["name"] + "受挫。", "war")
			ensure()["lastSiege"] = {"r": p["r"], "win": win, "c": WorldState.jround(c * 100), "d": day()}
			return "攻势得手，战局 +3" if win else "攻势受挫，战局 -2"
		"branch.build":
			S["res"]["stone"] -= 800
			ensure()["br"][js(p["r"])] = {"lvl": 1, "since": day(), "earn": 0}
			chron("🏮 浮空仙门在" + defs["REG"][int(p["r"])]["name"] + "开设分舵。")
			return defs["REG"][int(p["r"])]["name"] + "分舵落成"
		"branch.upgrade":
			var b: Dictionary = ensure()["br"][js(p["r"])]
			S["res"]["stone"] -= BR_COST[int(b["lvl"]) + 1]
			b["lvl"] += 1
			return defs["REG"][int(p["r"])]["name"] + "分舵扩建至 " + js(b["lvl"]) + " 级"
		"faction.vassal":
			W["wars"].erase(war_of("P", p["f"]))
			var amount := WorldState.jround(clampf(40 + W["fac"][int(p["f"])]["pow"] * 0.5, 40, 200))
			W["treaties"].append({"t": "truce", "a": "P", "b": p["f"], "until": W["d"] + 60})
			W["treaties"].append({"t": "tribute", "a": p["f"], "b": "P", "from": p["f"], "to": "P", "amt": amount, "next": W["d"] + 3, "until": W["d"] + 60})
			W["fac"][int(p["f"])]["rel"]["P"] = maxf(W["fac"][int(p["f"])]["rel"]["P"], -10)
			ensure()["vas"][js(p["f"])] = {"since": day(), "amt": amount}
			chron("🙇 " + fname(p["f"]) + "向浮空仙门称臣，每" + DayClock.dur_cn(3, "三日") + "纳贡灵石 " + str(amount) + "。", "ally")
			return fname(p["f"]) + "成为附庸"
		"region.lose":
			W["regions"][int(p["r"])]["own"] = p["to"]
			ensure()["br"].erase(js(p["r"]))
			chron("🏴 浮空仙门失守" + defs["REG"][int(p["r"])]["name"] + "，" + fname(p["to"]) + "入主。", "war")
			return "失守" + defs["REG"][int(p["r"])]["name"]
		"disciple.wound":
			var d := disciple(p["s"])
			d["secl"] = maxi(int(d["secl"]), WorldState.jround(p["days"] * 90))
			d["job"] = "secl"
			history(d, "负伤闭关 " + DayClock.dur(WorldState.jround(p["days"])))
			return d["name"] + "负伤闭关"
		"disciple.fall":
			var d := disciple(p["s"])
			var pf: Dictionary = ensure()["prof"].get(dkey(d), {})
			S["disciples"].erase(d)
			if not pf.is_empty(): pf["fallen"] = day()
			chron("🕯️ " + d["name"] + "陨落于秘境，宗门上下缟素" + DayClock.dur_cn(3, "三日") + "。", "ev")
			return d["name"] + "陨落"
		"disciple.grudge": return grudge(disciple(p["a"]), disciple(p["b"]), WorldState.jround(p["delta"]))
		"disciple.defect": return defect(disciple(p["s"]), p["mode"])
		"war.assault": return assault(int(p["f"]), int(p["r"]))
		"war.support": return support(int(p["f"]), int(p["e"]), disciple(p["s"]))
	return super.execute(name, p)
func grudge(a: Dictionary, b: Dictionary, delta: int) -> String:
	var pa := profile(a)
	var pb := profile(b)
	var ka := dkey(a)
	var kb := dkey(b)
	var ba: Dictionary = pa["b"].get(kb, {})
	var bb: Dictionary = pb["b"].get(ka, {})
	var names: String = a["name"] + "与" + b["name"]
	if ba.is_empty() or bb.is_empty():
		if delta <= 0: return names + "本无恩怨"
		if pa["b"].size() >= 4 or pb["b"].size() >= 4: return names + "心生嫌隙"
		pa["b"][kb] = {"k": "suidi", "v": 20, "g": delta}
		pb["b"][ka] = {"k": "suidi", "v": 20, "g": delta}
		history(a, "与" + b["name"] + "结怨")
		history(b, "与" + a["name"] + "结怨")
		return names + "结下梁子"
	if ba["k"] != "suidi":
		if delta <= 0:
			ba["v"] = minf(100, ba["v"] - delta)
			bb["v"] = ba["v"]
			return names + "情谊更深"
		ba["v"] -= delta
		bb["v"] = ba["v"]
		if ba["v"] > 0: return names + "生了芥蒂"
		for bond in [ba, bb]:
			bond["k"] = "suidi"
			bond["v"] = 20
			bond["g"] = mini(100, delta)
		history(a, "与" + b["name"] + "反目成仇")
		history(b, "与" + a["name"] + "反目成仇")
		return names + "反目成仇"
	var value := clampi(ba.get("g", 0) + delta, 0, 100)
	ba["g"] = value
	bb["g"] = value
	if delta < 0 and value == 0 and ba["v"] >= 20:
		for bond in [ba, bb]:
			bond["k"] = "zhiji"
			bond["v"] = 20
			bond.erase("g")
		history(a, "与" + b["name"] + "化敌为友")
		history(b, "与" + a["name"] + "化敌为友")
		return names + "化敌为友"
	return names + "怨气" + (" +" if delta >= 0 else " ") + str(delta)
func defect(d: Dictionary, mode: String) -> String:
	var st := war_state()
	var pf := profile(d)
	var to := hostile_faction() if mode == "enemy" else -1
	S["disciples"].erase(d)
	st["dfl"].append(day())
	st["dfl"] = st["dfl"].slice(maxi(0, st["dfl"].size() - 6))
	if to >= 0:
		W["fac"][to]["pow"] *= 1.0 + minf(0.05, 0.01 * (d["realm"] + 1))
		act("faction.relation", {"a": to, "b": "P", "delta": -5}, "rules")
		history(d, "叛出师门，投奔" + fname(to))
		pf["left"] = {"d": day(), "to": to}
		chron("🗡️ " + d["name"] + "叛出浮空仙门，投奔" + fname(to) + "。", "war")
	else:
		history(d, "负气出走，下山而去")
		pf["left"] = {"d": day(), "to": -1}
		chron("🍂 " + d["name"] + "与同门积怨难解，负气出走。", "ev")
	st["left"][dkey(d)] = {"n": d["name"], "d": day(), "to": to}
	return d["name"] + ("投奔" + fname(to) if to >= 0 else "出走")
func assault(f: int, region: int) -> String:
	var x := ensure()
	var r: Dictionary = W["regions"][region]
	var w := war_of("P", f)
	var faction: Dictionary = W["fac"][f]
	var b: Dictionary = x["br"].get(str(region), {})
	var home: bool = defs["REG"][region].get("home", false)
	var garrison := 0
	for m in W["missions"]:
		if m["k"] == "garrison" and m["r"] == region and m["ph"] == "stay": garrison = 20
	var defense := player_power() + garrison + (int(b["lvl"]) * 10 if not b.is_empty() else 0) + (20 if home else 0)
	var win := model.rnd() < chance(faction["pow"] * 0.35, defense)
	var signum := 1 if same(w["a"], f) else -1
	var text: String
	r["war"] = 1
	if win:
		w["score"] += signum * 2
		r["pros"] = maxf(5, r["pros"] - 5)
		var loot := mini(int(floor(S["res"]["stone"])), 40 + (int(b["lvl"]) * 30 if not b.is_empty() else 0))
		if loot > 0: act("player.res", {"res": "stone", "amt": -loot}, "rules")
		text = fname(f) + "进犯" + defs["REG"][region]["name"] + "得手" + ("，掠走灵石 " + str(loot) if loot > 0 else "")
		if not x["protect"] and not b.is_empty() and b["lvl"] > 1:
			b["lvl"] -= 1
			text += "，分舵被毁一层"
		if not x["protect"] and not home and pscore(w) <= -6:
			if act("region.lose", {"r": region, "to": f}, "rules")["ok"]:
				w["score"] = 0
				text += "，" + defs["REG"][region]["name"] + "失守"
	else:
		w["score"] -= signum * 2
		faction["pow"] = maxf(5, faction["pow"] * 0.97)
		text = fname(f) + "进犯" + defs["REG"][region]["name"] + "，被浮空仙门击退"
	chron("⚔️ " + text + "。", "war")
	return text
func war_log(w: Dictionary, text: String) -> void:
	if not w.get("id"):
		w["id"] = W["nid"]
		W["nid"] += 1
	if not w.get("lg") is Array: w["lg"] = []
	if not w.get("tr") is Array: w["tr"] = []
	if w.get("since") == null: w["since"] = W["d"]
	w["lg"].append({"d": day(), "t": text.left(80)})
	if w["lg"].size() > 30: w["lg"].pop_front()
func support(f: int, enemy: int, d: Dictionary) -> String:
	var w := war_of(f, enemy)
	var ef: Dictionary = W["fac"][enemy]
	var win := model.rnd() < chance(disciple_power(d) * 2 + player_power() * 0.2, ef["pow"] * 0.3)
	var signum := 1 if same(w["a"], f) else -1
	var mission: Dictionary = {}
	for m in W["missions"]:
		if m["k"] == "support" and absf(m["seed"] - d["seed"]) < 1e-9:
			mission = m
			break
	var text: String
	if win:
		w["score"] += signum * 3
		ef["pow"] = maxf(5, ef["pow"] * 0.96)
		act("faction.relation", {"a": f, "b": "P", "delta": 3}, "player")
		if not mission.is_empty(): mission["wins"] = int(mission.get("wins", 0)) + 1
		text = "浮空仙门弟子" + d["name"] + "助阵" + fname(f) + "，击溃" + fname(enemy) + "前锋（盟友战局 +3）"
	else:
		w["score"] -= signum
		if not mission.is_empty():
			mission["losses"] = int(mission.get("losses", 0)) + 1
			mission["hurt"] = 1
		text = "浮空仙门弟子" + d["name"] + "助阵" + fname(f) + "受挫负伤（盟友战局 -1）"
	war_log(w, text)
	var front: Dictionary = {}
	for r in regions_of(enemy):
		if not defs["REG"][int(r["id"])].get("home", false):
			front = r
			break
	if not front.is_empty(): front["war"] = 1
	if (w["score"] if same(w["a"], f) else -w["score"]) >= 8 and not front.is_empty():
		if act("region.transfer", {"r": front["id"], "to": f}, "rules")["ok"]:
			w["score"] = 0
			if not mission.is_empty(): mission["took"] = defs["REG"][int(front["id"])]["name"]
			text += "，" + fname(f) + "乘势夺下" + defs["REG"][int(front["id"])]["name"]
	return text


## v107：失尽疆土的势力（还没覆灭）与谁交战都自动罢兵——不再让豫州永远挂着战火
func end_landless_wars() -> int:
	if JS_COMPAT:
		return 0
	var n := 0
	for w in W["wars"].duplicate():
		for f in [w["a"], w["b"]]:
			if is_player(f):
				continue
			if regions_of(f).is_empty():
				var other: Variant = w["b"] if same(f, w["a"]) else w["a"]
				W["wars"].erase(w)
				set_relation(f, other, maxf(relation(f, other), -30.0))
				chron("🕊 " + fname(f) + "失尽疆土，残部遁入深山，与" + fname(other) + "罢兵。", "war")
				n += 1
				break
	return n

