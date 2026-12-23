class_name WorldRuntime
extends WorldExtended
## Core quarter-day simulation. Full event/UI composition is layered above this class.
var event_dispatch: Callable
var auction_dispatch: Callable
var travel_dispatch: Callable
func queue_world_event(id: String, payload: Dictionary) -> void:
	assert(event_dispatch.is_valid(), "World event builder must be bound before event-bearing simulation")
	event_dispatch.call(id, payload)
func rule_moves() -> Array:
	var out := []
	for i in W["fac"].size():
		var f: Dictionary = W["fac"][i]
		if not f["alive"]: continue
		var def: Dictionary = defs["FAC"][i]
		var ag: float = defs["TRAIT"][def["trait"]]["ag"]
		var wars: Array = W["wars"].filter(func(w): return same(w["a"], i) or same(w["b"], i))
		for w in wars:
			var other: Variant = w["b"] if same(w["a"], i) else w["a"]
			if (f["weary"] > 5 and model.rnd() < 0.25 + f["weary"] * 0.03) or (f["pow"] < power_of(other) * 0.45 and model.rnd() < 0.3):
				if not is_player(other): out.append(["faction.make_peace", {"a": i, "b": other, "days": model.ri(6, 14)}])
		if wars.is_empty() and model.rnd() < ag * 0.3:
			var target := -1
			var best := 0.0
			for j in W["fac"].size():
				var other: Dictionary = W["fac"][j]
				if j == i or not other["alive"]: continue
				var rel: float = f["rel"][str(j)]
				var score: float = (-rel - 35) + (f["pow"] / other["pow"] - 1) * 40
				if rel < -30 and f["pow"] > other["pow"] * (1.15 - ag * 0.35) and score > best:
					best = score
					target = j
			if target >= 0: out.append(["faction.declare_war", {"a": i, "b": target}])
			elif f["rel"]["P"] < -55 and f["pow"] > player_power() * 1.3 and model.rnd() < 0.35: out.append(["faction.declare_war", {"a": i, "b": "P"}])
		if model.rnd() < 0.12:
			for j in W["fac"].size():
				if j > i and W["fac"][j]["alive"] and f["rel"][str(j)] > 55 and treaty("ally", i, j).is_empty() and war_of(i, j).is_empty() and model.rnd() < 0.5: out.append(["faction.ally", {"a": i, "b": j}])
		var j := model.ri(0, 7)
		if j != i:
			var target: float = defs["CAMP_REL"][def["camp"]][defs["FAC"][j]["camp"]]
			var current: float = f["rel"][str(j)]
			if absf(current - target) > 8 and war_of(i, j).is_empty(): out.append(["faction.relation", {"a": i, "b": j, "delta": model.ri(1, 4) if current < target else -model.ri(1, 4)}])
		if f["rel"]["P"] < defs["PREL0"][def["camp"]] - 10 and model.rnd() < 0.3: out.append(["faction.relation", {"a": i, "b": "P", "delta": 1}])
	# Native equivalent of world-war's ruleExtra; only actions are emitted here.
	for w in W["wars"]:
		if not is_player(w["a"]) and not is_player(w["b"]): continue
		var f: int = int(w["b"] if is_player(w["a"]) else w["a"])
		if not W["fac"][f]["alive"] or W["fac"][f]["pow"] < player_power() * 0.4: continue
		var ag: float = defs["TRAIT"][defs["FAC"][f]["trait"]].get("ag", 0.5)
		if model.rnd() < 0.15 + ag * 0.2:
			var own: Array = regions_of("P").filter(func(r): return not defs["REG"][int(r["id"])].get("home", false))
			var branches: Array = own.filter(func(r): return ensure()["br"].has(js(r["id"])))
			var target: int = branches[0]["id"] if not branches.is_empty() else (own[0]["id"] if not own.is_empty() else 4)
			out.append(["war.assault", {"f": f, "r": target}])
	return out
func daily_core() -> void:
	for move in rule_moves(): act(move[0], move[1], "rules")
	var rank := 0
	for f in W["fac"]:
		if f["alive"] and f["pow"] > player_power(): rank += 1
	var trend := clampf((S["res"]["stone"] - W["lastStone"]) / maxf(200, W["lastStone"]), -1, 1)
	W["lastStone"] = S["res"]["stone"]
	var player_war: bool = W["wars"].any(func(w): return is_player(w["a"]) or is_player(w["b"]))
	W["fortune"] = clampf(0.6 * (1.0 - rank / 7.0) + 0.4 * (trend * 0.5 + 0.5) - (0.25 if player_war else 0.0), 0, 1)
	W["tension"] = clampf(W["tension"] + (4 + W["fortune"] * 4) * (1.4 if W["ai"].get("persona") == "jieshu" else 1.0), 0, 100)
	if W.get("auc") and not W["auc"].get("cur") and day() >= W["auc"]["next"]:
		assert(auction_dispatch.is_valid(), "Auction builder must be bound")
		auction_dispatch.call()
	for w in W["wars"]:
		if (is_player(w["a"]) or is_player(w["b"])) and model.rnd() < 0.45: queue_world_event("raid", {"f": w["b"] if is_player(w["a"]) else w["a"]})
	for t in W["treaties"]:
		if t["t"] != "ally" or (not is_player(t["a"]) and not is_player(t["b"])): continue
		var ally: Variant = t["b"] if is_player(t["a"]) else t["a"]
		var wars: Array = W["wars"].filter(func(w): return (same(w["a"], ally) or same(w["b"], ally)) and not is_player(w["a"]) and not is_player(w["b"]))
		if not wars.is_empty() and model.rnd() < 0.2 and not W["evq"].any(func(e): return e["id"] == "ally_call"):
			queue_world_event("ally_call", {"f": ally, "e": wars[0]["b"] if same(wars[0]["a"], ally) else wars[0]["a"]})
func core_tick() -> void:
	W["tickN"] += 1
	for i in W["regions"].size():
		var r: Dictionary = W["regions"][i]
		for g in defs["GK"]:
			var equilibrium: float = model.eq_stock(i, g) * (r["pros"] / 50.0 * 0.4 + 0.6)
			r["stock"][g] += (equilibrium - r["stock"][g]) * 0.06 + (model.rnd() - 0.5) * 3
			r["stock"][g] = maxf(5, r["stock"][g])
			if W["d"] > r["shockT"]: r["shock"][g] += (1 - r["shock"][g]) * 0.12
		if WorldState.truth(r["dis"]) and W["d"] > r["disT"]: r["dis"] = ""
		r["pros"] = clampf(r["pros"] + (-0.6 if WorldState.truth(r["war"]) else 0.15) + (-0.4 if WorldState.truth(r["dis"]) else 0), 5, 100)
		r["war"] = 0
	for w in W["wars"].duplicate():
		var ra := war_power(w["a"], w["b"]) * (0.7 + model.rnd() * 0.6)
		var rb := war_power(w["b"], w["a"]) * (0.7 + model.rnd() * 0.6)
		var win: Variant = w["a"] if ra >= rb else w["b"]
		var lose: Variant = w["b"] if same(win, w["a"]) else w["a"]
		w["score"] += 1 if same(win, w["a"]) else -1
		for f in [w["a"], w["b"]]:
			if is_player(f): continue
			var faction: Dictionary = W["fac"][int(f)]
			faction["pow"] = maxf(5, faction["pow"] * (0.985 if same(f, lose) else 0.995))
			faction["weary"] += 0.25
			faction["wealth"] = maxf(0, faction["wealth"] - 3)
		var fronts: Array = [] if is_player(lose) else regions_of(lose).filter(func(r): return not defs["REG"][int(r["id"])].get("home", false))
		var winners: Array = [W["regions"][4]] if is_player(win) else regions_of(win)
		if not fronts.is_empty(): fronts[0]["war"] = 1
		if not winners.is_empty(): winners[0]["war"] = 1
		if is_player(lose) or is_player(win): W["regions"][4]["war"] = 1
		if absf(w["score"]) >= 8 and not fronts.is_empty() and not is_player(win) and model.rnd() < 0.5:
			act("region.transfer", {"r": fronts[0]["id"], "to": win}, "rules")
			w["score"] = 0
		if not is_player(lose) and W["fac"][int(lose)]["pow"] < 12 and regions_of(lose).is_empty() and W["fac"][int(lose)]["alive"]:
			W["fac"][int(lose)]["alive"] = false
			chron("🥀 " + fname(lose) + "元气尽丧，门人星散，自此名存实亡。", "war")
			W["wars"].erase(w)
	for i in W["fac"].size():
		var f: Dictionary = W["fac"][i]
		if not f["alive"]:
			if model.rnd() < 0.01 and f["pow"] >= 10:
				f["alive"] = true
				chron("🌱 " + fname(i) + "残部重聚，东山再起。")
			f["pow"] = minf(40, f["pow"] + 0.2)
			continue
		var regions := regions_of(i)
		var prosperity := 0.0
		for r in regions: prosperity += r["pros"]
		f["wealth"] += prosperity / 50.0 * 4.0 + (6 if i == 6 else 0)
		var cap: float = 40 + regions.size() * 45 + f["wealth"] * 0.04
		f["pow"] += (cap - f["pow"]) * 0.01
		f["wealth"] = minf(f["wealth"], 5000)
		if not W["wars"].any(func(w): return same(w["a"], i) or same(w["b"], i)): f["weary"] = maxf(0, f["weary"] - 0.3)
		if f["pow"] < cap * 0.4 and model.rnd() < 0.01: chron("📉 " + fname(i) + "内斗不休，日渐式微。")
	for t in W["treaties"].duplicate():
		if t["t"] == "tribute" and W["d"] >= t["next"]:
			t["next"] += 3
			if is_player(t["from"]):
				if S["res"]["stone"] >= t["amt"]: S["res"]["stone"] -= t["amt"]
				else: set_relation(t["to"], "P", relation(t["to"], "P") - 15)
			else:
				var f: Dictionary = W["fac"][int(t["from"])]
				var amount := minf(f["wealth"], t["amt"])
				f["wealth"] -= amount
				if is_player(t["to"]): S["res"]["stone"] += amount
				else: W["fac"][int(t["to"])]["wealth"] += amount
		if WorldState.truth(t["until"]) and W["d"] >= t["until"]:
			W["treaties"].erase(t)
			if t["t"] == "truce": chron("⌛ " + fname(t["a"]) + "与" + fname(t["b"]) + "的停战期满。")
			if t["t"] == "tribute": chron("⌛ " + fname(t["from"]) + "对" + fname(t["to"]) + "的朝贡期满。")
	W["buffs"]["tmp"] = W["buffs"]["tmp"].filter(func(b): return b["until"] > W["d"])
	contracts_tick()
	if day() != W["lastDay"]:
		W["lastDay"] = day()
		daily_core()
	for m in W["missions"]:
		if m["k"] != "garrison" or m["ph"] != "stay": continue
		var r: Dictionary = W["regions"][int(m["r"])]
		if WorldState.truth(r["war"]) and model.rnd() < 0.08:
			if travel_dispatch.is_valid(): travel_dispatch.call(m, "garrison_raid")
		else:
			S["res"]["stone"] += 12
			S["res"]["qi"] = minf(S["res"]["qi"] + 6, 99999)
			m["earn"] = m.get("earn", 0) + 12
			if not is_player(r["own"]) and not same(r["own"], -1) and treaty("ally", "P", r["own"]).is_empty() and model.rnd() < 0.1: set_relation(r["own"], "P", relation(r["own"], "P") - 1)
func contracts_tick() -> void:
	for c in W["contracts"].duplicate():
		if W["d"] >= c["next"]:
			c["next"] += c["every"]
			if have(c["good"]) >= c["qty"]:
				add_good(c["good"], -int(c["qty"]))
				S["res"]["stone"] += c["pay"]
				c["done"] += 1
				set_relation(c["f"], "P", relation(c["f"], "P") + 2)
			else: break_contract(c, "未能按期交付")
		if c in W["contracts"] and W["d"] >= c["until"]:
			W["contracts"].erase(c)
			set_relation(c["f"], "P", relation(c["f"], "P") + 8)
			chron("📑 浮空仙门与" + fname(c["f"]) + "的" + defs["GOODS"][c["good"]]["n"] + "契约圆满履约。", "trade")
func break_contract(c: Dictionary, why: String) -> void:
	if not c in W["contracts"]: return
	W["contracts"].erase(c)
	set_relation(c["f"], "P", relation(c["f"], "P") - 25)
	S["rep"] = maxf(0, S["rep"] - 40)
	chron("📑 浮空仙门" + why + "，违背与" + fname(c["f"]) + "的契约，信誉受损。", "trade")
func contract_offer(f: int) -> Dictionary:
	var pool: Array = defs["REG"][int(defs["FAC"][f]["home"])]["dem"].filter(func(g): return defs["GOODS"].has(g))
	var good: String = pool[int(model.rnd() * pool.size())] if not pool.is_empty() else "herb"
	var qty := model.ri(3, 6) if defs["GOODS"][good]["base"] > 30 else model.ri(15, 30)
	return {"f": f, "good": good, "qty": qty, "pay": WorldState.jround(defs["GOODS"][good]["base"] * qty * 1.3), "every": 4, "days": 24}
func sign_contract(o: Dictionary) -> void:
	W["contracts"].append({"id": W["nid"], "f": o["f"], "good": o["good"], "qty": o["qty"], "pay": o["pay"], "every": o["every"], "next": W["d"] + o["every"], "until": W["d"] + o["days"], "done": 0})
	W["nid"] += 1
	set_relation(o["f"], "P", relation(o["f"], "P") + 5)
	chron("📑 浮空仙门与" + fname(o["f"]) + "签订" + defs["GOODS"][o["good"]]["n"] + "供货契约。", "trade")
## v90（owner 2026-12-23 批准）：分舵每日产当州特产（该州 prod 货物轮流），数量 = 分舵等级，有弟子驻守再 +1；战火中减半（向下取整，至少 0）
func branch_special_qty(r: int) -> int:
	var b: Dictionary = ensure()["br"].get(js(r), {})
	if b.is_empty():
		return 0
	var q := int(b["lvl"]) + (1 if garrisoned(r) else 0)
	if WorldState.truth(W["regions"][r]["war"]):
		q = q / 2
	return q


func garrisoned(r: int) -> bool:
	for m in W["missions"]:
		if m["k"] == "garrison" and int(m["r"]) == r and m["ph"] == "stay":
			return true
	return false


func branch_special(r: int, b: Dictionary) -> void:
	var prod: Array = defs["REG"][r].get("prod", [])
	if prod.is_empty():
		return
	var q := branch_special_qty(r)
	if q <= 0:
		return
	var g: String = prod[int(W["d"]) % prod.size()]
	add_good(g, q)
	b["spec"] = int(b.get("spec", 0)) + q


func branch_daily() -> void:
	var x := ensure()
	for key in x["br"].keys():
		var b: Dictionary = x["br"][key]
		var r: Dictionary = W["regions"][int(key)]
		if not is_player(r["own"]):
			x["br"].erase(key)
			continue
		var factor: float = b["lvl"] * (0.5 + r["pros"] / 100.0) * (0.5 if WorldState.truth(r["war"]) else 1.0)
		var stone := maxf(0, minf(WorldState.jround(30 * factor), 2000 + 2500 * S["level"] - S["res"]["stone"]))
		var herb := maxf(0, minf(WorldState.jround(10 * factor), 400 + 400 * S["level"] - S["res"]["herb"]))
		if stone: act("player.res", {"res": "stone", "amt": stone}, "rules")
		if herb: act("player.res", {"res": "herb", "amt": herb}, "rules")
		if b["lvl"] >= 2: act("player.res", {"res": "rep", "amt": b["lvl"]}, "rules")
		b["earn"] = b.get("earn", 0) + stone
		if not JS_COMPAT:
			branch_special(int(key), b)
	for key in x["vas"].keys():
		if treaty("tribute", int(key), "P").is_empty():
			x["vas"].erase(key)
			chron("⌛ " + fname(int(key)) + "的称臣之期已满。")
	if not x["protect"]:
		for w in W["wars"]:
			if not (is_player(w["a"]) or is_player(w["b"])) or pscore(w) > -8: continue
			var own: Array = regions_of("P").filter(func(r): return not defs["REG"][int(r["id"])].get("home", false))
			if not own.is_empty() and model.rnd() < 0.5:
				act("region.lose", {"r": own[0]["id"], "to": w["b"] if is_player(w["a"]) else w["a"]}, "rules")
				w["score"] = 0
