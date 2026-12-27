class_name WorldVisits
extends WorldScripts
func _init(state: Dictionary, world: Dictionary, seed: int) -> void:
	super(state, world, seed)
	for entry in [["x_visit", "🏛️ 贵客来访", true], ["d_rift", "🍂 同门反目", true], ["d_quarrel", "🥊 同门争功", false]]:
		event_defs[entry[0]] = {"k": "zhong", "t": entry[1], "sys": entry[2], "chain": false}
func visit_foe(f: int) -> Variant:
	for w in W["wars"]:
		if (same(w["a"], f) or same(w["b"], f)) and not is_player(w["a"]) and not is_player(w["b"]): return w["b"] if same(w["a"], f) else w["a"]
	return null
func visit_kind(f: int) -> String:
	var rel := relation(f, "P")
	if rel <= -25: return "provoke"
	if visit_foe(f) != null and rel >= 10: return "aid"
	if rel >= 50 and treaty("ally", f, "P").is_empty(): return "marry"
	if defs["FAC"][f]["camp"] == "shang" or (rel < 30 and model.rnd() < 0.5): return "trade"
	return "greet"
func visit_memory(f: int, text: String) -> void:
	var logs: Dictionary = ensure()["visit"]["log"]
	if not logs.has(str(f)): logs[str(f)] = []
	logs[str(f)].append(str(DayClock.vd(day())) + "日" + text)
	while logs[str(f)].size() > 4: logs[str(f)].pop_front()
func visit_option(label: String, actions: Array, memory: String, need: Variant = null, extra := "") -> Dictionary:
	var c := option(label, actions, need, "", "visit")
	c["memory"] = memory
	c["extra"] = extra
	return c
func visit_daily(force := false, kind := "", faction := -1) -> void:
	var x := ensure()
	if not force and (day() < x["visit"]["next"] or W["evq"].size() >= 3): return
	x["visit"]["next"] = day() + model.ri(9, 15)
	x["visit"]["n"] += 1
	var candidates := []
	for i in W["fac"].size():
		if W["fac"][i]["alive"] and war_of("P", i).is_empty(): candidates.append(i)
	if candidates.is_empty(): return
	var f: int = faction if faction in candidates else pick(candidates)
	var k: String = kind if kind in ["aid", "provoke", "marry", "trade", "greet"] else visit_kind(f)
	var data := {"f": f, "k": k}
	if k == "aid":
		data["e"] = visit_foe(f)
		if data["e"] == null: data["k"] = "greet"
	queue_event("x_visit", data)
func build_body(id: String, data: Dictionary) -> Dictionary:
	if id in ["d_rift", "d_quarrel"]: return grudge_body(id, data)
	if id.begins_with("rm_") and realms != null: return realms.call("build_body", id, data)
	if id != "x_visit": return super.build_body(id, data)
	var f := int(data["f"])
	var definition: Dictionary = defs["FAC"][f]
	var rel := relation(f, "P")
	var kind: String = data.get("k", "provoke" if rel <= -25 else "greet")
	if not kind in ["aid", "provoke", "marry", "trade", "greet"]: kind = "provoke" if rel <= -25 else "greet"
	data["k"] = kind
	if kind == "aid" and data.get("e") == null:
		data["e"] = visit_foe(f)
		if data["e"] == null:
			kind = "greet"
			data["k"] = kind
	var choices := []
	match kind:
		"provoke":
			choices = [visit_option("献上 300 灵石平息怒气（好感 +15）", [["player.res", {"res": "stone", "amt": -300}], ["faction.relation", {"a": f, "b": "P", "delta": 15}]], "收下赔礼", {"stone": 300}), visit_option("严词拒绝（好感 -10，天道张力 +10）", [["faction.relation", {"a": f, "b": "P", "delta": -10}], ["world.tension", {"delta": 10}]], "被严词拒绝")]
		"aid":
			choices = [visit_option("出兵相助：向" + fname(data["e"]) + "宣战（好感 +15）", [["faction.declare_war", {"a": "P", "b": data["e"]}], ["faction.relation", {"a": f, "b": "P", "delta": 15}]], "宗主答应出兵讨伐" + fname(data["e"])), visit_option("送去军资（-250 灵石，好感 +8，对方实力 +4%）", [["player.res", {"res": "stone", "amt": -250}], ["faction.relation", {"a": f, "b": "P", "delta": 8}], ["faction.power", {"f": f, "pct": 0.04}]], "收到军资援助", {"stone": 250})]
		"marry":
			choices = [visit_option("应允联姻（结为同盟，好感 +10）", [["faction.ally", {"a": "P", "b": f}], ["faction.relation", {"a": f, "b": "P", "delta": 10}]], "两派约为秦晋之好", null, "marry"), visit_option("婉言谢绝（好感 -5）", [["faction.relation", {"a": f, "b": "P", "delta": -5}]], "求亲被婉拒")]
		"trade":
			var offer := contract_offer(f)
			if not data.has("of"): data["of"] = offer
			var o: Dictionary = data["of"]
			choices = [visit_option("签订供货契约（每 " + js(o["every"]) + " 日交 " + defs["GOODS"][o["good"]]["n"] + "×" + js(o["qty"]) + " → " + js(o["pay"]) + " 灵石）", [], "与宗主签下供货契约", null, "contract"), visit_option("高价收购本宗灵药（-40 灵药，+" + str(WorldState.jround(price(4, "herb") * 40 * 1.3)) + " 灵石）", [], "从本宗收走一批灵药", {"herb": 40}, "herbs")]
		_:
			choices = [visit_option("设宴款待（-150 灵石，好感 +12）", [["player.res", {"res": "stone", "amt": -150}], ["faction.relation", {"a": f, "b": "P", "delta": 12}]], "受到盛情款待", {"stone": 150}), visit_option("论道切磋（2 名弟子修为精进，好感 +4）", [["disciple.xp", {"n": 2, "pct": 0.15}], ["faction.relation", {"a": f, "b": "P", "delta": 4}]], "与本宗弟子论道")]
			if rel >= 45 and treaty("ally", f, "P").is_empty() and war_of("P", f).is_empty(): choices.append(visit_option("缔结盟约", [["faction.ally", {"a": "P", "b": f}]], "歃血为盟"))
	choices.append(visit_option("闭门谢客（好感 -6）", [["faction.relation", {"a": f, "b": "P", "delta": -6}]], "吃了闭门羹"))
	var mood: String = {"provoke": "面色不善，带着一队" + ("魔修" if definition["camp"] == "mo" else "护卫") + "兴师问罪而来", "aid": "风尘仆仆，为与" + (fname(data["e"]) if data.get("e") != null else "强敌") + "之战前来求援", "marry": "携厚礼而来，欲与浮空仙门结为秦晋之好", "trade": "带着账房先生前来，想谈一笔买卖", "greet": "携礼而来，言辞亲厚" if rel >= 45 else "亲临山门，似有所图"}[kind]
	var logs: Array = ensure()["visit"]["log"].get(str(f), [])
	return body(definition["title"] + definition["leader"] + "（" + fname(f) + "，好感 " + js(rel) + "）" + mood + "。" + ("（上次来访：" + logs[-1] + "）" if not logs.is_empty() else ""), choices, data)
func prepare_choice(c: Dictionary, data: Dictionary) -> void:
	super.prepare_choice(c, data)
	if c.get("hook") != "visit": return
	var f := int(data["f"])
	visit_memory(f, c["memory"])
	match c.get("extra", ""):
		"marry":
			var ds: Array = S["disciples"].filter(func(d): return not d.get("away", false))
			if not ds.is_empty(): history(ds[-1], "奉宗主之命与" + fname(f) + "联姻")
		"contract": sign_contract(data["of"])
		"herbs": c["a"] = [["player.res", {"res": "herb", "amt": -40}], ["player.res", {"res": "stone", "amt": WorldState.jround(price(4, "herb") * 40 * 1.3)}], ["faction.relation", {"a": f, "b": "P", "delta": 3}]]
func grudge_body(id: String, data: Dictionary) -> Dictionary:
	if id == "d_quarrel":
		if data.get("a") == null:
			var ds: Array = S["disciples"].filter(func(d): return not d.get("away", false))
			var a: Dictionary = pick(ds)
			var b: Dictionary = pick(ds.filter(func(d): return not is_same(a, d)))
			data["a"] = a["seed"]
			data["b"] = b["seed"]
		var a := disciple(data["a"])
		var b := disciple(data["b"])
		var an: String = a.get("name", "弟子甲")
		var bn: String = b.get("name", "弟子乙")
		return body(an + "与" + bn + "为一份宗门功劳争执不下，在演武场当众动起手来。", [option("判" + an + "有理（" + bn + "怀恨在心）", [["disciple.grudge", {"a": data["b"], "b": data["a"], "delta": 30}], ["player.res", {"res": "rep", "amt": 5}]]), option("各打五十大板（两人都有怨气，门规严明，声望 +10）", [["disciple.grudge", {"a": data["a"], "b": data["b"], "delta": 12}], ["player.res", {"res": "rep", "amt": 10}]]), option("设宴化解（-150 灵石，怨气 -15）", [["player.res", {"res": "stone", "amt": -150}], ["disciple.grudge", {"a": data["a"], "b": data["b"], "delta": -15}]], {"stone": 150})], data)
	var a := disciple(data["s"])
	var b := disciple(data["o"])
	if data.get("mode") == null:
		var hf: Variant = hostile_faction()
		if hf == -1: hf = null
		data["mode"] = "enemy" if hf != null and model.rnd() < 0.5 else "leave"
		data["hf"] = hf
	var g := 0
	if not a.is_empty() and not b.is_empty(): g = WorldState.jround(profile(a)["b"].get(dkey(b), {}).get("g", 0))
	return body(a.get("name", "弟子") + "与宿敌" + b.get("name", "宿敌") + "积怨已深（怨气 " + str(g) + "），扬言「有他无我」，已收拾行囊准备下山。", [option("设宴调解（-200 灵石，怨气 -40）", [["player.res", {"res": "stone", "amt": -200}], ["disciple.grudge", {"a": data["s"], "b": data["o"], "delta": -40}]], {"stone": 200}), option("赐丹安抚（-6 灵丹，怨气 -25）", [["player.res", {"res": "pill", "amt": -6}], ["disciple.grudge", {"a": data["s"], "b": data["o"], "delta": -25}]], {"pill": 6}), option("任其离去" + ("（恐将投奔" + fname(data["hf"]) + "）" if data["mode"] == "enemy" and data["hf"] != null else ""), [["disciple.defect", {"s": data["s"], "mode": data["mode"]}]])], data)
func event_weight(id: String) -> float:
	if id == "d_quarrel": return 0.5 if S["disciples"].filter(func(d): return not d.get("away", false)).size() >= 3 else 0.0
	return super.event_weight(id)
func world_tick() -> void:
	var before: float = ensure()["lastDay"]
	core_tick()
	end_landless_wars()
	var x := ensure()
	exp_keep()
	if day() != x["lastDay"]:
		x["lastDay"] = day()
		branch_daily()
		bonds_daily()
		tourney_daily()
		visit_daily()
		script_daily()
		ach_daily()
	war_state()
	support_tick(0.25)
	track_wars()
	if x["lastDay"] != before:
		grudge_daily()
		trend_daily()
