class_name WorldEvents
extends WorldRuntime
var realms: RefCounted = null   # v103：两界人事（core/realms.gd），游戏里由 GameRuntime 挂上；对拍旧版时为空
var event_defs: Dictionary
var bodies: Dictionary = {}
func _init(state: Dictionary, world: Dictionary, seed: int) -> void:
	super(state, world, seed)
	event_defs = JSON.parse_string(FileAccess.get_file_as_string("res://data/world_events.json"))
	event_dispatch = queue_event
	auction_dispatch = auction_open
func supports(name: String) -> bool:
	return name in ["event.spawn", "event.chain"] or super.supports(name)
func check_param(def: Dictionary, v: Variant) -> Dictionary:
	if def["t"] == "event": return {"v": v} if v is String and event_defs.has(v) else {"e": "未知事件"}
	return super.check_param(def, v)
func execute(name: String, p: Dictionary) -> String:
	if name == "event.spawn":
		queue_event(p["id"], p.get("data", {}))
		return "天道降下事件"
	if name == "event.chain":
		W["chain"].append({"id": p["id"], "at": W["d"] + p["inDays"], "data": p.get("data", {})})
		return "因果已种下"
	return super.execute(name, p)
func pc(power: float) -> Dictionary:
	var c := clampf(player_power() / (player_power() + power) * 1.15, 0.08, 0.95)
	return {"ok": model.rnd() < c, "ch": c}
func pick(items: Array) -> Variant:
	return items[int(model.rnd() * items.size())]
func option(label: String, actions: Array, need: Variant = null, result := "", hook := "") -> Dictionary:
	return {"l": label, "a": actions, "need": need, "result": result, "hook": hook}
func body(text: String, choices: Array, data: Dictionary = {}) -> Dictionary:
	return {"txt": text, "ch": choices, "data": data}
func mission(id: Variant) -> Dictionary:
	for m in W["missions"]:
		if same(m["id"], id): return m
	return {}
func build_body(id: String, data: Dictionary) -> Dictionary:
	var fixed: Variant = event_defs[id].get("body")
	if fixed is Dictionary: return fixed.duplicate(true)
	match id:
		"vein_revenge":
			var c := pc(W["fac"][2]["pow"] * 0.35)
			return body("血煞教察觉灵脉被夺，派出血衣卫前来讨还。", [option("开山门迎战（胜算约 " + str(WorldState.jround(c["ch"] * 100)) + "%）", [["player.res", {"res": "rep", "amt": 60}], ["faction.power", {"f": 2, "pct": -0.08}]] if c["ok"] else [["player.res", {"res": "stone", "amt": -400}], ["disciple.injure", {"n": 2, "days": 2}]], null, "击退血衣卫，声威大振" if c["ok"] else "不敌，宗门受损"), option("赔礼了事（-250 灵石）", [["player.res", {"res": "stone", "amt": -250}], ["faction.relation", {"a": 2, "b": "P", "delta": 10}]])])
		"beast_tide":
			var c := pc(40 + S["level"] * 12)
			return body("荆州万妖山方向兽吼震天，一股兽潮正向豫州涌来。", [option("全宗迎战（胜算约 " + str(WorldState.jround(c["ch"] * 100)) + "%）", [["player.res", {"res": "rep", "amt": 50}], ["player.inv", {"good": "core", "amt": 3}]] if c["ok"] else [["player.res", {"res": "stone", "amt": -200}], ["player.res", {"res": "wood", "amt": -80}], ["disciple.injure", {"n": 1, "days": 2}]], null, "斩妖无数，收获妖丹" if c["ok"] else "兽潮冲破外围，损失不小"), option("开启护山大阵硬扛（-200 灵气）", [["player.res", {"res": "qi", "amt": -200}]], {"qi": 200}), option("以秘术引兽潮转向徐州（恶业，商会好感 -15）", [["player.karma", {"delta": -12}], ["region.disaster", {"r": 5, "kind": "beast"}], ["faction.relation", {"a": 6, "b": "P", "delta": -15}]])])
		"thunder":
			var win := model.rnd() < 0.6
			return body("宗门上空劫云凝聚，有弟子感应天雷，欲借雷劫淬炼道体。", [option("令弟子引雷淬体（六成把握）", [["disciple.xp", {"n": 3, "pct": 0.6}]] if win else [["disciple.injure", {"n": 1, "days": 3}]], null, "雷劫过后，弟子修为大进" if win else "雷火伤身，弟子需闭关调养"), option("布阵导雷入灵脉（+250 灵气）", [["player.res", {"res": "qi", "amt": 250}]])])
		"traitor":
			var win := model.rnd() < 0.5
			return body("巡山弟子截获密信：门中有人私通血煞教，出卖宗门布防。", [option("废其修为，逐出山门", [["disciple.expel", {}], ["player.res", {"res": "rep", "amt": 20}]]), option("以德感化（善缘；五成会再犯）", [["player.karma", {"delta": 8}], ["disciple.xp", {"n": 1, "pct": 0.3}]] if win else [["player.karma", {"delta": 4}], ["player.res", {"res": "stone", "amt": -300}]], null, "叛徒痛哭悔过，誓死效忠" if win else "叛徒卷走灵石潜逃"), option("严刑拷问，顺藤摸瓜（恶业）", [["player.karma", {"delta": -8}], ["faction.relation", {"a": 2, "b": "P", "delta": -15}], ["faction.relation", {"a": 0, "b": "P", "delta": 8}], ["player.res", {"res": "stone", "amt": 200}]])])
		"mo_infil":
			var c := pc(W["fac"][2]["pow"] * 0.2)
			return body("豫州坊市接连有凡人失踪，疑有魔修潜伏吸人精血。", [option("派弟子清剿（胜算约 " + str(WorldState.jround(c["ch"] * 100)) + "%）", [["player.karma", {"delta": 10}], ["player.res", {"res": "rep", "amt": 40}], ["faction.relation", {"a": 2, "b": "P", "delta": -10}]] if c["ok"] else [["disciple.injure", {"n": 1, "days": 2}], ["region.prosperity", {"r": 4, "delta": -8}]], null, "魔修伏诛，百姓称颂" if c["ok"] else "魔修遁走，坊市人心惶惶"), option("收受魔修贿赂，睁一只眼闭一只眼（+400 灵石，恶业）", [["player.res", {"res": "stone", "amt": 400}], ["player.karma", {"delta": -15}], ["faction.relation", {"a": 2, "b": "P", "delta": 12}]]), option("上报天剑宗（天剑宗 +10，血煞教 -15）", [["faction.relation", {"a": 0, "b": "P", "delta": 10}], ["faction.relation", {"a": 2, "b": "P", "delta": -15}]])])
		"cave":
			var r: int = pick([0, 2, 3, 6, 8])
			var name: String = defs["REG"][r]["name"]
			return body(name + "山崩地裂，一座上古修士洞府显露，宝光冲霄。", [option("抢先派弟子探寻（下次去" + name + "探秘境收益翻倍）", [["event.chain", {"id": "cave_rival", "inDays": 1.5, "data": {"r": r}}]], null, "已记下洞府方位", "cave"), option("昭告天下，共探洞府（声望 +60，正道好感 +8）", [["player.res", {"res": "rep", "amt": 60}], ["faction.relation", {"a": 0, "b": "P", "delta": 8}], ["faction.relation", {"a": 1, "b": "P", "delta": 8}], ["player.karma", {"delta": 5}]]), option("把消息卖给万宝商会（+350 灵石）", [["player.res", {"res": "stone", "amt": 350}], ["faction.relation", {"a": 6, "b": "P", "delta": 6}]])], {"r": r})
		"cave_rival":
			var f: int = pick([0, 2, 3, 7])
			var c := pc(W["fac"][f]["pow"] * 0.3)
			return body(fname(f) + "也盯上了那座洞府，派人传话要你让路。", [option("寸步不让（胜算约 " + str(WorldState.jround(c["ch"] * 100)) + "%）", [["player.res", {"res": "stone", "amt": 500}], ["player.buff", {"k": "cult", "amt": 8, "days": 8}], ["faction.relation", {"a": f, "b": "P", "delta": -15}]] if c["ok"] else [["disciple.injure", {"n": 2, "days": 2}], ["faction.relation", {"a": f, "b": "P", "delta": -5}]], null, "夺得洞府传承" if c["ok"] else "铩羽而归"), option("让出洞府（" + fname(f) + "好感 +15）", [["faction.relation", {"a": f, "b": "P", "delta": 15}]])])
		"genius_test":
			var good := model.rnd() < 0.65
			return body("考验之中，少年舍身救下落崖的杂役弟子，心性无瑕。" if good else "考验之中，少年偷看了藏经阁禁书，似有隐情。", [option("收为真传（金丹期弟子）", [["disciple.recruit", {"realm": 2}], ["player.karma", {"delta": 3}]])] if good else [option("仍收为弟子（炼气期）", [["disciple.recruit", {"realm": 0}]]), option("逐其下山", [])])
		"relic":
			var n := model.ri(250, 500)
			return body("灵田深处翻出一口古鼎，鼎中封存着前人遗留的灵石与符箓。", [option("收入宗库（+" + str(n) + " 灵石，符箓 +4）", [["player.res", {"res": "stone", "amt": n}], ["player.inv", {"good": "talis", "amt": 4}]])])
		"caravan":
			var c := pc(35)
			return body("万宝商会一支商队在豫州边境遭劫修围攻，派人向你求救。", [option("出手相救（胜算约 " + str(WorldState.jround(c["ch"] * 100)) + "%，善缘）", [["player.karma", {"delta": 8}], ["faction.relation", {"a": 6, "b": "P", "delta": 12}], ["player.res", {"res": "stone", "amt": 200}]] if c["ok"] else [["player.karma", {"delta": 4}], ["disciple.injure", {"n": 1, "days": 2}]], null, "劫修溃散，商会重谢" if c["ok"] else "虽未能退敌，商会记下了这份情"), option("趁火打劫（+500 灵石，恶业，商会 -25）", [["player.res", {"res": "stone", "amt": 500}], ["player.karma", {"delta": -15}], ["faction.relation", {"a": 6, "b": "P", "delta": -25}]]), option("视而不见", [["faction.relation", {"a": 6, "b": "P", "delta": -4}]])])
		"tourney_result":
			var c := pc(W["fac"][0]["pow"] * 0.3)
			return body("论剑台上，浮空仙门弟子与九州天骄同台竞技。", [option("出战（胜算约 " + str(WorldState.jround(c["ch"] * 100)) + "%）", [["player.res", {"res": "rep", "amt": 150}], ["faction.relation", {"a": 0, "b": "P", "delta": 10}], ["disciple.xp", {"n": 2, "pct": 0.4}]] if c["ok"] else [["player.res", {"res": "rep", "amt": 20}], ["disciple.xp", {"n": 2, "pct": 0.15}]], null, "夺得魁首，名动九州" if c["ok"] else "虽败犹荣，弟子获益良多")])
		"ally_call":
			var f: int = int(data["f"])
			var e: int = int(data["e"])
			return body("盟友" + fname(f) + "与" + fname(e) + "交战正酣，遣使请浮空仙门出兵。", [option("出兵相助：向" + fname(e) + "宣战", [["faction.declare_war", {"a": "P", "b": e}], ["faction.relation", {"a": f, "b": "P", "delta": 15}]]), option("送去物资（-300 灵石，盟友 +8）", [["player.res", {"res": "stone", "amt": -300}], ["faction.relation", {"a": f, "b": "P", "delta": 8}], ["faction.power", {"f": f, "pct": 0.04}]], {"stone": 300}), option("按兵不动（盟友 -20）", [["faction.relation", {"a": f, "b": "P", "delta": -20}]])], data)
		"raid":
			var f: int = int(data["f"])
			var diff: float = W["fac"][f]["pow"] * 0.3 * (0.7 + model.rnd() * 0.5)
			var c := pc(diff)
			var choices := [option("开山门迎战（胜算约 " + str(WorldState.jround(c["ch"] * 100)) + "%）", [["player.res", {"res": "rep", "amt": 40}], ["faction.power", {"f": f, "pct": -0.06}]] if c["ok"] else [["player.res", {"res": "stone", "amt": -300}], ["disciple.injure", {"n": 2, "days": 2}], ["region.prosperity", {"r": 4, "delta": -6}]], null, "击退来犯之敌" if c["ok"] else "山门失守一角，损失惨重", "raid_win" if c["ok"] else "raid_lose"), option("献上灵石求和（-500 灵石）", [["player.res", {"res": "stone", "amt": -500}], ["faction.make_peace", {"a": "P", "b": f, "days": 8}]], {"stone": 500})]
			for t in W["treaties"]:
				if t["t"] == "ally" and (is_player(t["a"]) or is_player(t["b"])):
					var ally: int = int(t["b"] if is_player(t["a"]) else t["a"])
					if W["fac"][ally]["alive"]:
						choices.append(option("向盟友" + fname(ally) + "求援（盟友好感 -5，必胜）", [["faction.relation", {"a": ally, "b": "P", "delta": -5}], ["faction.power", {"f": f, "pct": -0.08}], ["player.res", {"res": "rep", "amt": 20}]]))
						break
			return body(fname(f) + "大军压境，" + defs["FAC"][f]["title"] + defs["FAC"][f]["leader"] + "扬言要踏平浮空仙门。", choices, data)
		"betrayal":
			var f := 0
			for t in W["treaties"]:
				if t["t"] == "ally" and (is_player(t["a"]) or is_player(t["b"])):
					f = int(t["b"] if is_player(t["a"]) else t["a"])
					break
			return body(defs["FAC"][f]["title"] + defs["FAC"][f]["leader"] + "见浮空仙门势弱，暗中撕毁盟约，扣下了你寄存在其处的物资。", [option("兴师问罪：向" + fname(f) + "宣战", [["faction.break_alliance", {"a": "P", "b": f}], ["faction.declare_war", {"a": "P", "b": f}]]), option("忍辱负重（声望 -50）", [["faction.break_alliance", {"a": "P", "b": f}], ["player.res", {"res": "rep", "amt": -50}]]), option("联络其宿敌（与其最大的敌人好感 +20）", [], null, "", "betrayal")], {"f": f})
		"road_bandit", "road_help", "road_luck", "garrison_raid":
			return travel_body(id, data)
	assert(false, "Missing event builder: " + id)
	return {}
func travel_body(id: String, data: Dictionary) -> Dictionary:
	var m := mission(data.get("m"))
	var name: String = m.get("dn", "弟子")
	var r: int = int(data["r"])
	var region: String = defs["REG"][r]["name"]
	if id == "road_help": return body(name + "途中遇到一位身受重伤的散修，奄奄一息。", [option("赠丹相救（-2 灵丹，善缘，散修联盟 +6）", [["player.res", {"res": "pill", "amt": -2}], ["player.karma", {"delta": 6}], ["faction.relation", {"a": 7, "b": "P", "delta": 6}]]), option("搜刮其储物袋（恶业）", [["player.res", {"res": "stone", "amt": 120}], ["player.karma", {"delta": -10}]]), option("赶路要紧", [])], data)
	if id == "road_luck": return body(name + "在山涧中发现一株百年灵芝，旁有灵兽守护。", [option("采之（+40 灵药）", [["player.res", {"res": "herb", "amt": 40}]]), option("留待灵兽，结一份善缘", [["player.karma", {"delta": 4}]])], data)
	var c := pc((25 + defs["REG"][r]["danger"] * 12) if id == "road_bandit" else (30 + defs["REG"][r]["danger"] * 10))
	var chance_text := str(WorldState.jround(c["ch"] * 100))
	if id == "road_bandit": return body(name + "行至" + region + "地界，被一伙劫修拦住去路。", [option("拔剑迎敌（胜算约 " + chance_text + "%）", [], null, "劫修伏诛，缴获灵石" if c["ok"] else "弟子负伤，仍坚持赶路", "bandit_win" if c["ok"] else "hurt"), option("交买路钱（-80 灵石）", [["player.res", {"res": "stone", "amt": -80}]]), option("绕道而行（行程延误）", [], null, "绕了远路", "delay")], data)
	return body(region + "战火蔓延，驻守灵脉的" + name + "遭到乱兵冲击。", [option("死守灵脉（胜算约 " + chance_text + "%）", [["player.res", {"res": "rep", "amt": 15}]] if c["ok"] else [], null, "灵脉无恙" if c["ok"] else "弟子负伤撤回", "" if c["ok"] else "hurt_recall"), option("撤回弟子", [], null, "弟子已启程返回", "recall")], data)
func queue_event(id: String, data: Dictionary = {}) -> Dictionary:
	if not event_defs.has(id): return {}
	var definition: Dictionary = event_defs[id]
	var b := build_body(id, data)
	if b.has("data") and b["data"].is_empty() and not data.is_empty(): b["data"] = data
	var choices := []
	for c in b["ch"]: choices.append({"l": c["l"], "need": c.get("need")})
	var ev := {"uid": W["nid"], "id": id, "t": definition["t"], "k": definition["k"], "txt": b["txt"], "data": b.get("data", data), "d": day(), "ch": choices}
	W["nid"] += 1
	bodies[int(ev["uid"])] = b
	W["evq"].append(ev)
	W["stats"]["events"] += 1
	W["tension"] = maxf(0, W["tension"] - (30 if definition["k"] == "jie" else 12))
	return ev
func resolve_event(uid: int, choice: int) -> Dictionary:
	var ev: Dictionary = {}
	for entry in W["evq"]:
		if int(entry["uid"]) == uid: ev = entry
	if ev.is_empty(): return {"ok": false, "err": "事件不存在"}
	if not bodies.has(uid):
		bodies[uid] = build_body(ev["id"], ev.get("data", {}))
		bodies[uid]["txt"] = ev["txt"]
	var b: Dictionary = bodies[uid]
	if choice < 0 or choice >= b["ch"].size(): return {"ok": false, "err": "选项不存在"}
	var c: Dictionary = b["ch"][choice]
	if c.get("need") is Dictionary:
		for k in c["need"]:
			if S["res"].get(k, 0) < c["need"][k]: return {"ok": false, "err": "资源不足"}
	W["evq"].erase(ev)
	prepare_choice(c, b.get("data", ev["data"]))
	var actions: Array = c.get("a", []).duplicate(true)
	var data: Dictionary = b.get("data", ev["data"])
	var hook: String = c.get("hook", "")
	var m := mission(data.get("m"))
	if hook == "cave": W["caveBonus"] = data["r"]
	if hook in ["raid_win", "raid_lose"]:
		var w := war_of("P", data["f"])
		if not w.is_empty(): w["score"] += (1 if is_player(w["a"]) else -1) * (3 if hook == "raid_win" else -3)
	if hook == "betrayal":
		var enemy := 0
		var low := 999.0
		for key in W["fac"][int(data["f"])]["rel"]:
			if key != "P" and W["fac"][int(data["f"])]["rel"][key] < low:
				low = W["fac"][int(data["f"])]["rel"][key]
				enemy = int(key)
		actions = [["faction.break_alliance", {"a": "P", "b": data["f"]}], ["faction.relation", {"a": enemy, "b": "P", "delta": 20}]]
	if hook == "bandit_win": actions = [["player.res", {"res": "rep", "amt": 10}], ["player.res", {"res": "stone", "amt": model.ri(60, 160)}]]
	if hook in ["hurt", "hurt_recall"] and not m.is_empty(): m["hurt"] = 1
	if hook == "delay" and not m.is_empty(): m["dur"] *= 1.25
	# Mission-return integration supplies travel_dispatch for recalls in the next layer.
	if hook in ["recall", "hurt_recall"] and not m.is_empty() and travel_dispatch.is_valid(): travel_dispatch.call(m, "recall")
	var out := []
	for action in actions:
		var r := act(action[0], action[1], "event")
		if r["ok"] and not r["txt"].is_empty(): out.append(r["txt"])
	# v103：两界人事（Realms）的好感、收徒等后续
	if hook == "rm" and realms != null: realms.call("apply", c, data)
	var result: String = c.get("result", "")
	if not event_defs[ev["id"]]["sys"] or ev["k"] != "lu":
		var regex := RegEx.new()
		regex.compile("^\\S+\\s")
		var title := regex.sub(ev["t"], "")
		regex.compile("（.*?）")
		var label := regex.sub(c["l"], "", true)
		chron("【" + {"jie": "劫", "yuan": "缘", "zhong": "事", "karma": "业", "lu": "途"}.get(ev["k"], "事") + "】" + title + "：" + label + ("，" + result if not result.is_empty() else "") + "。", "ev")
	bodies.erase(uid)
	return {"ok": true, "txt": (result + "；" if not result.is_empty() else "") + "，".join(out)}
func auction_open() -> Dictionary:
	var item: Dictionary = pick(defs["AUC_ITEMS"])
	var bidders := []
	for i in W["fac"].size():
		if W["fac"][i]["alive"] and W["fac"][i]["wealth"] > item["base"] * 0.6: bidders.append(i)
	# V8 small-array TimSort: reproduce original random-comparator consumption.
	if bidders.size() > 1:
		var run := 2
		var descending := model.rnd() < 0.5
		while run < bidders.size():
			var lower := model.rnd() < 0.5
			if lower != descending: break
			run += 1
		if descending:
			var head: Array = bidders.slice(0, run)
			head.reverse()
			for i in run: bidders[i] = head[i]
		for i in range(run, bidders.size()):
			var pivot: int = bidders[i]
			var left := 0
			var right := i
			while left < right:
				var middle: int = (left + right) / 2
				if model.rnd() < 0.5: right = middle
				else: left = middle + 1
			bidders.remove_at(i)
			bidders.insert(left, pivot)
	var offers := []
	for i in bidders.slice(0, 3): offers.append({"f": i, "val": WorldState.jround(minf(W["fac"][i]["wealth"] * 0.8, item["base"] * (0.8 + model.rnd() * 0.7)))})
	W["auc"]["cur"] = {"item": item["id"], "price": WorldState.jround(item["base"] * 0.6), "lead": -1, "bidders": offers, "open": W["d"]}
	return W["auc"]["cur"]
func auction_item() -> Dictionary:
	if not W["auc"].get("cur"): return {}
	for item in defs["AUC_ITEMS"]:
		if item["id"] == W["auc"]["cur"]["item"]: return item
	return {}
func auction_step() -> int:
	return maxi(20, WorldState.jround(W["auc"]["cur"]["price"] * 0.1 / 10) * 10)
func auction_bid() -> Dictionary:
	var c: Variant = W["auc"].get("cur")
	if c == null: return {"err": "没有进行中的拍卖"}
	var next: float = c["price"] if same(c["lead"], -1) else c["price"] + auction_step()
	if is_player(c["lead"]): return {"txt": "你已领先，无需再加价"}
	if S["res"]["stone"] < next: return {"err": "灵石不足"}
	c["price"] = next
	c["lead"] = "P"
	var rivals: Array = c["bidders"].filter(func(b): return b["val"] >= c["price"] + auction_step() and W["fac"][int(b["f"])]["wealth"] >= c["price"] + auction_step())
	if not rivals.is_empty():
		var rival: Dictionary = pick(rivals)
		c["price"] += auction_step()
		c["lead"] = rival["f"]
		return {"txt": fname(rival["f"]) + "加价至 " + js(c["price"])}
	return {"txt": "无人跟价，你暂时领先（" + js(c["price"]) + " 灵石）"}
func auction_close() -> Variant:
	var c: Variant = W["auc"].get("cur")
	if c == null: return null
	var item := auction_item()
	if not is_player(c["lead"]):
		var best: Dictionary = {}
		for b in c["bidders"]:
			if b["val"] >= c["price"] and (best.is_empty() or b["val"] > best["val"]): best = b
		if not best.is_empty(): c["lead"] = best["f"]
	var result: Dictionary
	if is_player(c["lead"]):
		S["res"]["stone"] -= c["price"]
		for action in item["acts"]: act(action[0], action[1], "player")
		W["stats"]["auctions"] += 1
		chron("🔨 浮空仙门以 " + js(c["price"]) + " 灵石拍得「" + item["n"] + "」。", "trade")
		result = {"win": true, "txt": "拍得「" + item["n"] + "」：" + item["d"]}
	elif not same(c["lead"], -1):
		W["fac"][int(c["lead"])]["wealth"] -= c["price"]
		W["fac"][int(c["lead"])]["pow"] *= 1.04
		chron("🔨 " + fname(c["lead"]) + "以 " + js(c["price"]) + " 灵石拍得「" + item["n"] + "」。", "trade")
		result = {"win": false, "txt": fname(c["lead"]) + "以 " + js(c["price"]) + " 灵石拍走「" + item["n"] + "」"}
	else: result = {"win": false, "txt": "「" + item["n"] + "」流拍"}
	W["auc"]["cur"] = null
	W["auc"]["next"] = day() + 8
	return result

func prepare_choice(_choice: Dictionary, _data: Dictionary) -> void:
	pass
