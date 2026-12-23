class_name WorldMissions
extends WorldEvents
## v91（owner 2026-12-23 批准）：名山历练。八州各一座名山 [名, 州, 经度, 纬度, 险峻, 山中所得]；
## 历练名山比寻常历练修为长得多（0.8 对 0.65），险峻越高越易负伤，归来带回山中灵材（1 + 险峻）与声望 2。
const MOUNTS := [["华山", 0, 110.08, 34.48, 3, "iron"], ["恒山", 1, 113.7, 39.67, 2, "tea"], ["崂山", 2, 120.6, 36.15, 3, "core"],
	["峨眉山", 3, 103.33, 29.52, 3, "pill"], ["云台山", 5, 119.3, 34.65, 1, "talis"], ["衡山", 6, 112.65, 27.25, 2, "herb"],
	["黄山", 7, 118.17, 30.13, 1, "tea"], ["泰山", 8, 117.1, 36.25, 2, "talis"]]
const MOUNT_XP := 0.8


func mount_of(m: Dictionary) -> Array:
	var i := int(m.get("mt", -1))
	return MOUNTS[i] if i >= 0 and i < MOUNTS.size() else []


func dest_name(m: Dictionary) -> String:
	var mt := mount_of(m)
	return str(mt[0]) if not mt.is_empty() else str(defs["REG"][int(m["r"])]["name"])


func _init(state: Dictionary, world: Dictionary, seed: int) -> void:
	super(state, world, seed)
	travel_dispatch = travel_event
func travel_event(m: Dictionary, id: String) -> void:
	if id == "recall": recall(int(m["id"]))
	else: queue_event(id, {"m": m["id"], "r": m["r"]})
func one_way(r: int) -> float:
	var def: Dictionary = defs["REG"][r]
	return maxf(0.35, Vector2(9, 7).length() / 70.0 if def.get("home", false) else Vector2(def["x"], def["z"]).length() / 70.0)
func can_kind(k: String, r: int) -> String:
	if r < 0 or r >= 9: return "地区编号无效"
	var reg: Dictionary = W["regions"][r]
	var sites: Array = defs["REG"][r]["sites"]
	match k:
		"trade":
			if r == 4: return "豫州是本宗所在，可直接在「坊市」买卖"
			if not "market" in sites and not "city" in sites and not "auction" in sites: return "此地没有坊市"
			if not is_player(reg["own"]) and not same(reg["own"], -1) and not war_of("P", reg["own"]).is_empty(): return "正与" + fname(reg["own"]) + "交战，商路断绝"
		"train": return "历练须远行他州" if r == 4 else ""
		"explore": return "此地没有秘境" if not "secret" in sites else ""
		"garrison":
			if not "vein" in sites: return "此地没有灵脉"
			if W["missions"].any(func(m): return m["k"] == "garrison" and m["r"] == r): return "已有弟子驻守"
			if not is_player(reg["own"]) and not same(reg["own"], -1) and not war_of("P", reg["own"]).is_empty(): return "交战中无法驻守"
		"envoy", "hostage", "support":
			if is_player(reg["own"]) or same(reg["own"], -1): return "此地没有可支援的势力" if k == "support" else "此地没有可出使的势力"
			var f := int(reg["own"])
			if not W["fac"][f]["alive"]: return "该势力已名存实亡"
			if k == "hostage":
				if not war_of("P", f).is_empty(): return "交战中无法互换质子"
				if relation(f, "P") < 20: return "好感需 ≥20 才肯交换质子"
				if not treaty("hostage", "P", f).is_empty(): return "质子尚在"
			if k == "support":
				if treaty("ally", "P", f).is_empty(): return "只能支援盟友"
				if ally_war(f).is_empty(): return fname(f) + "眼下没有战事"
				if W["missions"].any(func(m): return m["k"] == "support" and same(m["f"], f) and m["ph"] != "back"): return "已有弟子在此助阵"
		_: return "未知任务"
	return ""
func ally_war(f: int) -> Dictionary:
	if treaty("ally", "P", f).is_empty() or not W["fac"][f]["alive"]: return {}
	for w in W["wars"]:
		if (same(w["a"], f) or same(w["b"], f)) and not is_player(w["a"]) and not is_player(w["b"]): return w
	return {}
func dispatch(kind: String, r: int, options: Dictionary = {}) -> Dictionary:
	var why := can_kind(kind, r)
	if not why.is_empty(): return {"err": why}
	var d: Dictionary = {}
	if options.get("seed") != null: d = disciple(options["seed"])
	else:
		for entry in S["disciples"]:
			if not entry.get("away", false) and entry["secl"] <= 0:
				d = entry
				break
	if d.is_empty() or d.get("away", false) or d["secl"] > 0: return {"err": "没有空闲的弟子可派"}
	var m := {"id": W["nid"], "k": kind, "r": r, "seed": d["seed"], "dn": d["name"], "realm": d["realm"], "ph": "go", "p": 0.0, "dur": one_way(r), "st": 0.0, "enc": 0, "hurt": 0, "earn": 0}
	W["nid"] += 1
	if kind == "trade":
		var good: String = options.get("good", "")
		var qty := maxi(1, int(floor(options.get("qty", 0))))
		if not defs["GOODS"].has(good): return {"err": "请选择货物"}
		if defs["GOODS"][good].get("res", false):
			if have(good) < qty: return {"err": defs["GOODS"][good]["n"] + "不足"}
			m["cost"] = quote(4, good, qty, true)
			add_good(good, -qty)
		else:
			var cost := quote(4, good, qty, false)
			if S["res"]["stone"] < cost: return {"err": "灵石不足（需 " + str(cost) + "）"}
			S["res"]["stone"] -= cost
			trade(4, good, qty, false)
			m["cost"] = cost
		m["good"] = good
		m["qty"] = qty
		m["st"] = 0.15
	elif kind == "train":
		m["st"] = 1.0
		var mi := int(options.get("mt", -1))
		if mi >= 0 and mi < MOUNTS.size():
			if int(MOUNTS[mi][1]) != r: return {"err": "名山不在此州"}
			m["mt"] = mi
	elif kind == "explore": m["st"] = 0.8
	elif kind == "garrison": m["st"] = 1e9
	elif kind in ["envoy", "hostage"]:
		m["st"] = 0.3 if kind == "envoy" else 20.0
		m["f"] = W["regions"][r]["own"]
	elif kind == "support":
		var f := int(W["regions"][r]["own"])
		var w := ally_war(f)
		if w.is_empty(): return {"err": "盟友眼下没有战事"}
		m.merge({"f": f, "e": w["b"] if same(w["a"], f) else w["a"], "st": 3.0, "acc": 0.0, "wins": 0, "losses": 0}, true)
	W["missions"].append(m)
	d["away"] = true
	d["job"] = "away"
	return {"ok": true, "m": m}
func recall(id: int) -> bool:
	var m := mission(id)
	if m.is_empty(): return false
	if m["ph"] != "back" and m["k"] != "garrison": m["recalled"] = 1
	if m["ph"] == "go":
		m["ph"] = "back"
		m["p"] = 1 - m["p"]
	elif m["ph"] == "stay":
		m["ph"] = "back"
		m["p"] = 0
		stay_end(m, true)
	return true
func arrive(m: Dictionary) -> void:
	if m["k"] == "trade":
		var revenue := trade(int(m["r"]), m["good"], int(m["qty"]), true)
		S["res"]["stone"] += revenue
		m["earn"] = revenue - m["cost"]
		W["stats"]["trades"] += 1
		W["stats"]["profit"] += m["earn"]
		if m["earn"] >= 300: chron("💰 浮空仙门商队往" + defs["REG"][int(m["r"])]["name"] + "贩运" + defs["GOODS"][m["good"]]["n"] + "，获利 " + js(m["earn"]) + " 灵石。", "trade")
	elif m["k"] == "envoy":
		var f := int(m["f"])
		if W["fac"][f]["alive"]:
			var delta := model.ri(9, 15) + (4 if defs["FAC"][f]["trait"] == "ren" else 0) - (3 if defs["FAC"][f]["camp"] == "mo" else 0)
			act("faction.relation", {"a": f, "b": "P", "delta": delta}, "player")
			m["dl"] = delta
	elif m["k"] == "hostage":
		W["treaties"].append({"t": "hostage", "a": "P", "b": m["f"], "until": W["d"] + 20})
		act("faction.relation", {"a": m["f"], "b": "P", "delta": 25}, "player")
		chron("🤝 浮空仙门与" + fname(m["f"]) + "互换质子，" + DayClock.dur_cn(20, "二十日") + "内互不攻伐。", "ally")
func stay_end(m: Dictionary, early := false) -> void:
	if early and m["k"] != "garrison": return
	var r: Dictionary = defs["REG"][int(m["r"])]
	var d := disciple(m.get("seed", -1))
	if m["k"] == "train":
		var mt := mount_of(m)
		var hurt: bool = model.rnd() < (int(mt[4]) if not mt.is_empty() else r["danger"]) * 0.07
		if hurt: m["hurt"] = 1
		if not d.is_empty(): d["xp"] = minf(SectSim.XP_NEED[int(d["realm"])], d["xp"] + SectSim.XP_NEED[int(d["realm"])] * (0.3 if hurt else (MOUNT_XP if not mt.is_empty() else 0.65)))
		if not mt.is_empty():
			var q := 1 + int(mt[4])
			add_good(str(mt[5]), q)
			act("player.res", {"res": "rep", "amt": 2}, "rules")
			m["out"] = defs["GOODS"][str(mt[5])]["n"] + " " + str(q)
	elif m["k"] == "explore":
		var bonus := 2 if same(W.get("caveBonus"), m["r"]) else 1
		if bonus > 1: W["caveBonus"] = null
		var stone := model.ri(150, 380) * bonus
		S["res"]["stone"] += stone
		var good: String = pick(["core", "talis", "iron"])
		var amount := model.ri(1, 4) * bonus
		add_good(good, amount)
		var out := ["灵石 " + str(stone), defs["GOODS"][good]["n"] + " " + str(amount)]
		if model.rnd() < 0.15 * bonus:
			act("player.buff", {"k": "cult", "amt": 5, "days": 8}, "event")
			out.append("秘法感悟（修炼 +5%）")
		if model.rnd() < r["danger"] * 0.08:
			m["hurt"] = 1
			out.append("弟子负伤")
		m["out"] = "、".join(out)
		if bonus > 1: chron("🌀 浮空仙门弟子" + m["dn"] + "探得" + r["name"] + "上古洞府传承。", "ev")
	elif m["k"] == "hostage" and not d.is_empty(): d["xp"] = minf(SectSim.XP_NEED[int(d["realm"])], d["xp"] + SectSim.XP_NEED[int(d["realm"])] * 0.5)
func mission_home(m: Dictionary) -> void:
	var d := disciple(m.get("seed", -1))
	W["missions"].erase(m)
	W["stats"]["missions"] += 1
	if not d.is_empty():
		mission_history(m, d)
		d["away"] = false
		d["job"] = "idle"
		if m["hurt"]:
			d["secl"] = 180
			d["job"] = "secl"
func mission_history(m: Dictionary, d: Dictionary) -> void:
	var r: String = defs["REG"][int(m["r"])]["name"]
	var text := ""
	if m.get("recalled", 0) and m["k"] not in ["garrison", "support"]: text = defs["MKIND"][m["k"]]["n"] + "途中被召回（" + r + "）"
	elif m["k"] == "trade": text = "跑商至" + r + "，" + ("获利 " if m["earn"] >= 0 else "亏损 ") + js(abs(m["earn"])) + " 灵石"
	elif m["k"] == "train": text = "历练于" + dest_name(m) + ("，负伤而归" if m["hurt"] else "，修为大进") + ("，得" + m["out"] if m.get("out", "") else "")
	elif m["k"] == "explore": text = "探" + r + "秘境" + ("，得" + m["out"] if m.get("out", "") else "") + ("，负伤" if m["hurt"] and not "负伤" in m.get("out", "") else "")
	elif m["k"] == "garrison": text = "驻守" + r + "灵脉，产出灵石 " + js(m["earn"])
	elif m["k"] == "envoy": text = "出使" + fname(m["f"]) + ("，好感 +" + js(m["dl"]) if m.get("dl", 0) else "")
	elif m["k"] == "hostage": text = "入" + fname(m["f"]) + "为质" + ("，提前归来" if m.get("recalled", 0) else "期满归来")
	elif m["k"] == "support": text = "援" + fname(m["f"]) + "战" + fname(m["e"]) + "：" + js(m["wins"]) + " 胜 " + js(m["losses"]) + " 负" + ("，助其夺下" + m["took"] if m.get("took", "") else "")
	if not text.is_empty(): history(d, text)
func missions_step(delta: float) -> void:
	for m in W["missions"].duplicate():
		if m["ph"] == "go":
			m["p"] += delta / m["dur"]
			if not m["enc"] and m["p"] >= 0.5:
				m["enc"] = 1
				var danger: float = defs["REG"][int(m["r"])]["danger"]
				if model.rnd() <= 0.22 + danger * 0.06 + (0.15 if W["regions"][int(m["r"])]["war"] else 0):
					travel_event(m, pick(["road_bandit", "road_bandit", "road_help", "road_luck"] if danger >= 3 else ["road_bandit", "road_help", "road_luck", "road_luck"]))
			if m["p"] >= 1:
				m["p"] = 1
				m["ph"] = "stay"
				arrive(m)
		elif m["ph"] == "stay":
			m["st"] -= delta
			if m["st"] <= 0:
				stay_end(m)
				m["ph"] = "back"
				m["p"] = 0
		elif m["ph"] == "back":
			m["p"] += delta / m["dur"]
			if m["p"] >= 1: mission_home(m)
func world_tick() -> void:
	core_tick()
func advance_days(delta: float) -> void:
	while delta > 1e-6:
		var step := minf(0.05, delta)
		delta -= step
		W["d"] += step
		W["acc"] += step
		missions_step(step)
		while W["acc"] >= 0.25:
			W["acc"] -= 0.25
			world_tick()
			storyteller()
func event_weight(id: String) -> float:
	match id:
		"vein_dry", "cave", "caravan": return 1
		"beast_tide": return 1.5 if W["fac"][4]["alive"] else 1.0
		"thunder", "relic", "famine", "qi_tide": return 0.8
		"traitor": return 1.0 if S["disciples"].size() >= 4 else 0.0
		"mo_infil": return 1.0 if relation(2, "P") < 10 else 0.3
		"genius": return 1.0 if S["disciples"].size() < SectActions.new(S, model.rnd).capacity() else 0.1
		"heart_demon": return 3.0 if W["karma"] < -30 else 0.0
		"rescue": return 3.0 if W["karma"] > 30 and (W["fortune"] < 0.4 or W["wars"].any(func(w): return is_player(w["a"]) or is_player(w["b"]))) else 0.0
		"tournament": return 0.6 if W["fac"][0]["alive"] and war_of(0, "P").is_empty() else 0.0
		"betrayal":
			return 0.8 if W["fortune"] < 0.5 and W["treaties"].any(func(t): return t["t"] == "ally" and not is_player(t["a"]) and is_player(t["b"]) and defs["FAC"][int(t["a"])]["trait"] in ["jiao", "hao", "tan"]) else 0.0
	return 0.0
func storyteller() -> void:
	var remaining := []
	for c in W["chain"]:
		if W["d"] >= c["at"]: queue_event(c["id"], c["data"])
		else: remaining.append(c)
	W["chain"] = remaining
	if W["evq"].size() >= 3 or W["d"] < W["nextEv"]: return
	var pool := []
	var total := 0.0
	for id in event_defs:
		var e: Dictionary = event_defs[id]
		if e["chain"] or e["sys"]: continue
		var weight := event_weight(id)
		if weight <= 0: continue
		var fortune: float = W["fortune"]
		var mul: float = 0.4 + fortune * 1.6 if e["k"] == "jie" else (1.6 - fortune * 1.2 if e["k"] == "yuan" else (1.0 if e["k"] == "karma" else 0.9))
		var persona: String = W["ai"].get("persona", "wuqing")
		if persona == "jieshu": mul *= 1.5 if e["k"] == "jie" else (0.75 if e["k"] == "yuan" else 1.0)
		if persona == "cibei": mul *= (0.6 if fortune < 0.4 else 0.85) if e["k"] == "jie" else ((1.6 if fortune < 0.4 else 1.2) if e["k"] == "yuan" else 1.0)
		pool.append([id, weight * mul])
		total += weight * mul
	var roll := model.rnd() * total
	var selected: String = pool[0][0]
	for candidate in pool:
		roll -= candidate[1]
		if roll <= 0:
			selected = candidate[0]
			break
	queue_event(selected)
	W["nextEv"] = W["d"] + clampf(2.6 - W["tension"] / 60.0, 0.9, 2.6) * (0.8 + model.rnd() * 0.4)
