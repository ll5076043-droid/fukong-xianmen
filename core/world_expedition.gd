class_name WorldExpedition
extends WorldTourney
const ENCOUNTERS := {"beast": {"n": "妖兽巢穴", "ic": "🐺", "fight": 1.0, "wit": -0.05, "loot": {"herb": 14, "stone": 40}}, "array": {"n": "上古阵法", "ic": "🔯", "fight": 0.9, "wit": 0.15, "loot": {"qi": 60, "stone": 30}}, "vault": {"n": "前人宝库", "ic": "💰", "fight": 1.0, "wit": 0.15, "loot": {"stone": 90, "pill": 1}}, "rival": {"n": "他派探子", "ic": "🥷", "fight": 1.0, "wit": 0.0, "loot": {"stone": 60, "rep": 6}}, "spring": {"n": "灵泉洞天", "ic": "⛲", "fight": 1.2, "wit": 0.1, "loot": {"qi": 80, "herb": 10}}, "boss": {"n": "秘境守护者", "ic": "🐉", "fight": 1.0, "wit": 0.0, "loot": {"stone": 260, "pill": 4, "qi": 150, "rep": 30}}}
## v111：仙阶秘境深层。登第 k 重仙阶即开第 k 层深渊，守护者与遗宝各不相同；首通得遗宝（永久）
const DEEP := [{}, {"boss": "青霄古魂", "relic": "青霄玉简", "d": "修炼 +5%", "acts": [["player.buff", {"k": "cult", "amt": 5, "days": 0}]]},
	{"boss": "镇岳石灵", "relic": "镇岳鼎", "d": "守御 +30", "acts": [["player.buff", {"k": "def", "amt": 30, "days": 0}]]},
	{"boss": "太虚泉妖", "relic": "太虚灵泉", "d": "声望 +3000、灵丹 +60", "acts": [["player.res", {"res": "rep", "amt": 3000}], ["player.res", {"res": "pill", "amt": 60}]]},
	{"boss": "九幽火凰", "relic": "火凰羽", "d": "修炼 +5%", "acts": [["player.buff", {"k": "cult", "amt": 5, "days": 0}]]},
	{"boss": "玄武古甲", "relic": "玄武甲", "d": "守御 +40", "acts": [["player.buff", {"k": "def", "amt": 40, "days": 0}]]},
	{"boss": "斩魔剑魄", "relic": "斩魔剑", "d": "镇压魔劫胜算 +10%", "acts": []},
	{"boss": "星河蛟王", "relic": "星河图", "d": "修炼 +8%", "acts": [["player.buff", {"k": "cult", "amt": 8, "days": 0}]]},
	{"boss": "不灭金身", "relic": "金身舍利", "d": "守御 +60", "acts": [["player.buff", {"k": "def", "amt": 60, "days": 0}]]},
	{"boss": "上古仙帝残念", "relic": "仙帝遗蜕", "d": "修炼 +10%、守御 +80", "acts": [["player.buff", {"k": "cult", "amt": 10, "days": 0}], ["player.buff", {"k": "def", "amt": 80, "days": 0}]]}]
func deep_open() -> int:
	return 0 if JS_COMPAT else mini(DEEP.size() - 1, int(S.get("xj", 0)))
func deep_relics() -> Array:
	var x := ensure()
	if not x.get("deepRelic") is Array: x["deepRelic"] = []
	return x["deepRelic"]
## 存档读回来数字会变成小数，按整数比
func has_relic(k: int) -> bool:
	for v in deep_relics():
		if int(v) == k: return true
	return false
func exp_party() -> Array:
	var e: Variant = ensure()["exp"]
	if e == null: return []
	var party := []
	for seed in e["party"]:
		var d := disciple(seed)
		if not d.is_empty(): party.append(d)
	return party
func exp_start(seeds: Array, deep := 0) -> Dictionary:
	var x := ensure()
	if x["exp"] != null: return {"err": "已有远征队在秘境中"}
	if deep > deep_open(): return {"err": "登第 " + str(deep) + " 重仙阶后才开这层深渊"}
	var party := []
	for seed in seeds:
		var d := disciple(seed)
		if not d.is_empty() and not d.get("away", false) and d["secl"] <= 0: party.append(d)
	party = party.slice(0, 3)
	if party.is_empty(): return {"err": "请至少选择一名在宗、未闭关的弟子"}
	var fare := 60 if deep <= 0 else 1000 * deep
	if S["res"]["stone"] < fare: return {"err": "需要 " + str(fare) + " 灵石作为路资"}
	# v114：深渊要带灵药灵丹做补给
	if deep > 0 and (S["res"]["herb"] < 100 * deep or S["res"]["pill"] < 10 * deep): return {"err": "深渊补给不足：需灵药 " + str(100 * deep) + "、灵丹 " + str(10 * deep)}
	act("player.res", {"res": "stone", "amt": -fare}, "player")
	if deep > 0:
		S["res"]["herb"] -= 100 * deep
		S["res"]["pill"] -= 10 * deep
	var ids := []
	for d in party:
		d["away"] = true
		d["job"] = "away"
		ids.append(d["seed"])
	x["exp"] = {"party": ids, "floor": 1, "hp": 100, "loot": {"stone": 0, "herb": 0, "pill": 0, "qi": 0, "rep": 0}, "log": [], "seed": day() * 7 + x["expN"] * 13 + 1, "start": day()}
	if deep > 0: x["exp"]["deep"] = deep
	x["expN"] += 1
	return {"ok": true}
func exp_state() -> Variant:
	var e: Variant = ensure()["exp"]
	if e == null: return null
	var seed: float = fmod(abs(floor(e["seed"] + e["floor"] * 31)), 233279) + 1
	seed = fmod(seed * 9301 + 49297, 233280)
	var k: String = "boss" if e["floor"] == 5 else ENCOUNTERS.keys()[int(seed / 233280 * 5)]
	var enc: Dictionary = ENCOUNTERS[k]
	var power := 0.0
	var names := []
	for d in exp_party():
		power += disciple_power(d)
		names.append(d["name"])
	var difficulty: float = (12 + e["floor"] * 14) * (1.4 if k == "boss" else 1.0)
	var deep := int(e.get("deep", 0))
	var bn: String = enc["n"]
	if deep > 0:
		difficulty *= 1.0 + 1.0 * deep
		power *= 1.0 + 0.1 * float(S.get("xj", 0))
		if k == "boss": bn = DEEP[deep]["boss"]
	var out := {"floor": e["floor"], "max": 5, "hp": e["hp"], "loot": e["loot"].duplicate(), "log": e["log"].slice(-6), "enc": {"k": k, "n": bn, "ic": enc["ic"]}, "party": names, "pFight": WorldState.jround(chance(power * enc["fight"], difficulty) * 100), "pWit": WorldState.jround(clampf(chance(power, difficulty) + enc["wit"], 0.05, 0.95) * 100), "hard": ensure()["hard"]}
	if deep > 0: out["deep"] = deep
	return out
func exp_choose(mode: String) -> Dictionary:
	var e: Variant = ensure()["exp"]
	if e == null: return {"err": "没有进行中的远征"}
	if mode == "retreat": return exp_return(false)
	var state: Dictionary = exp_state()
	var enc: Dictionary = ENCOUNTERS[state["enc"]["k"]]
	var text: String
	if mode == "skip" and state["enc"]["k"] != "boss":
		e["hp"] = maxf(0, e["hp"] - 5)
		text = "第 " + js(e["floor"]) + " 层绕开" + enc["n"] + "（体力 -5）"
	else:
		var wit := mode == "wit"
		var probability: float = (state["pWit"] if wit else state["pFight"]) / 100.0
		var win := model.rnd() < probability
		var multiplier: float = (0.7 if wit else 1.0) * (1 + e["floor"] * 0.25) * (1.0 + 1.5 * int(e.get("deep", 0)))
		if win:
			for res in enc["loot"]: e["loot"][res] = e["loot"].get(res, 0) + WorldState.jround(enc["loot"][res] * multiplier)
			text = "第 " + js(e["floor"]) + " 层" + ("智取" if wit else "力战") + enc["n"] + "得手"
		else:
			var damage: int = 18 + int(e["floor"]) * 6
			e["hp"] = maxf(0, e["hp"] - damage)
			text = "第 " + js(e["floor"]) + " 层" + enc["n"] + "失利（体力 -" + str(damage) + "）"
		if state["enc"]["k"] == "boss" and win:
			e["log"].append(text)
			return exp_return(false, true)
	e["log"].append(text)
	if e["log"].size() > 12: e["log"].pop_front()
	if e["hp"] <= 0: return exp_return(true)
	if e["floor"] < 5: e["floor"] += 1
	return {"ok": true, "txt": text}
func exp_return(defeated: bool, cleared := false) -> Dictionary:
	var x := ensure()
	var e: Variant = x["exp"]
	if e == null: return {"err": "没有进行中的远征"}
	var party := exp_party()
	var out := []
	var fallen := ""
	if defeated:
		for res in e["loot"]: e["loot"][res] = floor(e["loot"][res] / 2.0)
		for d in party: act("disciple.wound", {"s": d["seed"], "days": 2}, "event")
		if x["hard"] and e["floor"] >= 3 and not party.is_empty() and model.rnd() < 0.35:
			var victim: Dictionary = pick(party)
			if act("disciple.fall", {"s": victim["seed"]}, "event")["ok"]: fallen = victim["name"]
	for d in party:
		if not S["disciples"].any(func(q): return is_same(q, d)): continue
		d["away"] = false
		if d["secl"] <= 0: d["job"] = "idle"
		var need: float = SectSim.XP_NEED[int(d["realm"])]
		d["xp"] = minf(need, d["xp"] + need * 0.05 * e["floor"])
		history(d, "秘境远征至第 " + js(e["floor"]) + " 层" + ("，斩杀守护者" if cleared else ("，负伤而归" if defeated else "")))
	for res in ["stone", "herb", "pill", "qi", "rep"]:
		if e["loot"][res] > 0:
			var result := act("player.res", {"res": res, "amt": e["loot"][res]}, "event")
			if result["ok"]: out.append(result["txt"])
	x["expBest"] = maxf(x["expBest"], 6 if cleared else e["floor"])
	var deep := int(e.get("deep", 0))
	var relic := ""
	if cleared and deep > 0 and not has_relic(deep):
		deep_relics().append(deep)
		for a in DEEP[deep]["acts"]:
			# 守御 / 修炼的永久加成超出天道动作的单次上限（30），直接记入
			if a[0] == "player.buff": W["buffs"][a[1]["k"]] = W["buffs"].get(a[1]["k"], 0) + a[1]["amt"]
			else: act(a[0], a[1], "event")
		relic = str(DEEP[deep]["relic"])
		chron("🏆 浮空仙门远征队斩杀深渊第 " + str(deep) + " 层" + str(DEEP[deep]["boss"]) + "，得遗宝「" + relic + "」（" + str(DEEP[deep]["d"]) + "）。", "ev")
	chron("🌀 秘境远征队" + ("斩杀秘境守护者，满载而归" if cleared else ("力竭败退于第 " + js(e["floor"]) + " 层" if defeated else "自第 " + js(e["floor"]) + " 层撤回")) + ("，" + fallen + "不幸陨落" if not fallen.is_empty() else "") + "。", "ev")
	x["exp"] = null
	var res := {"ok": true, "done": true, "cleared": cleared, "txt": ("得遗宝「" + relic + "」！" if relic != "" else "") + ("🐉 斩杀守护者！" if cleared else ("💥 远征队力竭败退。" if defeated else "🏃 远征队撤回。")) + (" 收获：" + "，".join(out) if not out.is_empty() else " 一无所获") + ("；" + fallen + "陨落" if not fallen.is_empty() else "")}
	if relic != "": res["relic"] = relic
	return res
