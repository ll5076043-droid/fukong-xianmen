class_name WorldCore
extends RefCounted
## Native core queries/economy and validated world actions. No network or renderer.
var S: Dictionary
var W: Dictionary
var model: WorldState
var schemas: Dictionary
var defs: Dictionary
const IMPLEMENTED := ["faction.relation", "faction.declare_war", "faction.make_peace", "faction.ally", "faction.break_alliance", "faction.tribute", "faction.power", "faction.wealth", "region.transfer", "region.price_shock", "region.disaster", "region.prosperity", "player.res", "player.inv", "player.karma", "player.buff", "disciple.xp", "disciple.injure", "disciple.recruit", "disciple.expel", "world.tension", "chronicle.write"]
func _init(state: Dictionary, world: Dictionary, seed: int) -> void:
	S = state
	W = world
	model = WorldState.new(S, seed)
	defs = model.data
	schemas = JSON.parse_string(FileAccess.get_file_as_string("res://data/world_actions.json"))
static func js(v: Variant) -> String:
	if v is int or v is float:
		return str(int(v)) if v == floor(v) else str(v)
	return str(v)
static func is_player(v: Variant) -> bool:
	return v is String and v == "P"
static func same(a: Variant, b: Variant) -> bool:
	if (a is int or a is float) and (b is int or b is float):
		return a == b
	return typeof(a) == typeof(b) and a == b
func day() -> int:
	return int(floor(W["d"]))
func fname(f: Variant) -> String:
	if is_player(f):
		return "浮空仙门"
	if (f is int or f is float) and f >= 0 and f < defs["FAC"].size() and f == floor(f):
		return defs["FAC"][int(f)]["name"]
	return "无主"
func relation(a: Variant, b: Variant) -> float:
	if is_player(a):
		return W["fac"][int(b)]["rel"]["P"]
	return W["fac"][int(a)]["rel"]["P" if is_player(b) else str(int(b))]
func set_relation(a: Variant, b: Variant, v: float) -> void:
	var n := clampi(WorldState.jround(v), -100, 100)
	if is_player(a):
		W["fac"][int(b)]["rel"]["P"] = n
	elif is_player(b):
		W["fac"][int(a)]["rel"]["P"] = n
	else:
		W["fac"][int(a)]["rel"][str(int(b))] = n
		W["fac"][int(b)]["rel"][str(int(a))] = n
func war_of(a: Variant, b: Variant) -> Dictionary:
	for w in W["wars"]:
		if (same(w["a"], a) and same(w["b"], b)) or (same(w["a"], b) and same(w["b"], a)):
			return w
	return {}
func treaty(kind: String, a: Variant, b: Variant) -> Dictionary:
	for t in W["treaties"]:
		if t["t"] == kind and ((same(t["a"], a) and same(t["b"], b)) or (same(t["a"], b) and same(t["b"], a))):
			return t
	return {}
func regions_of(f: Variant) -> Array:
	return W["regions"].filter(func(r): return same(r["own"], f))
func chron(text: String, kind := "w") -> void:
	W["chron"].append({"d": day(), "t": text, "k": kind})
	if W["chron"].size() > 150:
		W["chron"] = W["chron"].slice(W["chron"].size() - 150)
func player_power() -> int:
	var p: float = S["level"] * 10.0 + W["buffs"]["def"]
	for d in S["disciples"]:
		if not d.get("away", false):
			p += [1, 3, 8, 20, 50, 120][int(d["realm"])] * (1.0 + 0.3 * minf(1.0, d["xp"] / SectSim.XP_NEED[int(d["realm"])]))
	for b in W["buffs"]["tmp"]:
		if b["k"] == "def":
			p += b["amt"]
	return WorldState.jround(p)
func power_of(f: Variant) -> float:
	return player_power() if is_player(f) else W["fac"][int(f)]["pow"]
func price(r: int, g: String) -> int:
	var region: Dictionary = W["regions"][r]
	var def: Dictionary = defs["REG"][r]
	var stock := maxf(5.0, WorldState.number(region["stock"][g]))
	var p: float = defs["GOODS"][g]["base"] * (1.45 if g in def["dem"] else 1.0) * (0.62 if g in def["prod"] else 1.0) * clampf(pow(model.eq_stock(r, g) / stock, 0.6), 0.35, 3.0) * (WorldState.number(region["shock"][g]) if WorldState.truth(region["shock"][g]) else 1.0)
	if WorldState.truth(region["war"]):
		p *= 1.35 if g in ["iron", "pill", "talis"] else 1.12
	return maxi(1, WorldState.jround(p))
func quote(r: int, g: String, qty: int, sell: bool) -> int:
	var stock: Variant = W["regions"][r]["stock"][g]
	var total := 0.0
	for i in maxi(0, qty):
		W["regions"][r]["stock"][g] = (stock + str(i) if stock is String else WorldState.number(stock) + i) if sell else maxf(5.0, WorldState.number(stock) - i)
		total += price(r, g) * (0.92 if sell else 1.0)
	W["regions"][r]["stock"][g] = stock
	return WorldState.jround(total)
func trade(r: int, g: String, qty: int, sell: bool) -> int:
	var value := quote(r, g, qty, sell)
	var stock: Variant = W["regions"][r]["stock"][g]
	W["regions"][r]["stock"][g] = (stock + str(qty) if stock is String else WorldState.number(stock) + qty) if sell else maxf(5.0, WorldState.number(stock) - qty)
	return value
func have(g: String) -> int:
	return int(floor(S["res"].get(g, 0))) if defs["GOODS"][g].get("res", false) else int(W["inv"].get(g, 0))
func add_good(g: String, n: int) -> void:
	var target: Dictionary = S["res"] if defs["GOODS"][g].get("res", false) else W["inv"]
	target[g] = maxf(0.0, target.get(g, 0) + n)
func check_param(def: Dictionary, v: Variant) -> Dictionary:
	var numeric := (v is int or v is float) and not v is bool
	match def["t"]:
		"fac", "facP":
			if def["t"] == "facP" and is_player(v):
				return {"v": v}
			return {"v": v} if numeric and is_finite(float(v)) and v == floor(v) and v >= 0 and v < W["fac"].size() else {"e": "势力编号无效"}
		"int":
			return {"v": v} if numeric and is_finite(float(v)) and v == floor(v) and v >= def["min"] and v <= def["max"] else {"e": "整数越界"}
		"num":
			return {"v": clampf(float(v), def["min"], def["max"])} if numeric and is_finite(float(v)) else {"e": "需要数值"}
		"enum":
			for allowed in def["v"]:
				if same(allowed, v):
					return {"v": v}
			return {"e": "取值不在允许范围"}
		"str":
			if not v is String or v.strip_edges().is_empty():
				return {"e": "需要文本"}
			return {"v": v.replace("<", "").replace(">", "").left(int(def["max"]))}
	return {"e": "未知参数类型"}
func supports(name: String) -> bool:
	return name in IMPLEMENTED
func act(name: String, params: Variant = {}, src := "rules") -> Dictionary:
	if not schemas.has(name):
		return {"ok": false, "err": "动作不在白名单：" + name}
	# Never acknowledge an unported action as success or mutate a partial state.
	if not supports(name):
		return {"ok": false, "err": "动作尚未迁移：" + name}
	if params == null:
		params = {}
	if not params is Dictionary:
		return {"ok": false, "err": "参数必须是对象"}
	var p := {}
	for k in schemas[name]["p"]:
		var result := check_param(schemas[name]["p"][k], params.get(k))
		if result.has("e"):
			return {"ok": false, "err": name + "." + k + "：" + result["e"]}
		p[k] = result["v"]
	if params.get("data") is Dictionary:
		p["data"] = params["data"]
	if not allowed(name, p):
		return {"ok": false, "err": name + "：当前局势不允许"}
	var text := execute(name, p)
	W["alog"].append({"d": snappedf(W["d"], 0.01), "a": name, "src": src if not src.is_empty() else "rules"})
	if W["alog"].size() > 40:
		W["alog"].pop_front()
	return {"ok": true, "txt": text}
func allowed(name: String, p: Dictionary) -> bool:
	match name:
		"faction.relation": return not same(p["a"], p["b"])
		"faction.declare_war": return not same(p["a"], p["b"]) and war_of(p["a"], p["b"]).is_empty() and treaty("truce", p["a"], p["b"]).is_empty() and treaty("hostage", p["a"], p["b"]).is_empty() and (is_player(p["a"]) or W["fac"][int(p["a"])]["alive"]) and (is_player(p["b"]) or W["fac"][int(p["b"])]["alive"])
		"faction.make_peace": return not war_of(p["a"], p["b"]).is_empty()
		"faction.ally": return not same(p["a"], p["b"]) and war_of(p["a"], p["b"]).is_empty() and treaty("ally", p["a"], p["b"]).is_empty()
		"faction.break_alliance": return not treaty("ally", p["a"], p["b"]).is_empty()
		"faction.tribute": return not same(p["from"], p["to"]) and treaty("tribute", p["from"], p["to"]).is_empty()
		"region.transfer":
			var r: Dictionary = W["regions"][int(p["r"])]
			return not same(r["own"], p["to"]) and not is_player(r["own"]) and (same(r["own"], -1) or not war_of(r["own"], p["to"]).is_empty()) and not defs["REG"][int(p["r"])].get("home", false)
		"disciple.recruit":
			var actions := SectActions.new(S, model.rnd)
			return S["disciples"].size() < actions.capacity()
		"disciple.expel": return S["disciples"].filter(func(d): return not d.get("away", false)).size() > 2
	return true
func execute(name: String, p: Dictionary) -> String:
	match name:
		"faction.relation":
			set_relation(p["a"], p["b"], relation(p["a"], p["b"]) + p["delta"])
			return fname(p["a"]) + "与" + fname(p["b"]) + "好感" + ("+" if p["delta"] >= 0 else "") + js(p["delta"])
		"faction.declare_war":
			var al := treaty("ally", p["a"], p["b"])
			if not al.is_empty(): W["treaties"].erase(al)
			W["wars"].append({"a": p["a"], "b": p["b"], "since": W["d"], "score": 0})
			set_relation(p["a"], p["b"], minf(relation(p["a"], p["b"]), -50.0))
			chron("⚔️ " + fname(p["a"]) + "向" + fname(p["b"]) + "宣战" + ("，昔日盟约撕毁" if not al.is_empty() else "") + "。", "war")
			return fname(p["a"]) + "向" + fname(p["b"]) + "宣战"
		"faction.make_peace":
			W["wars"].erase(war_of(p["a"], p["b"]))
			W["treaties"].append({"t": "truce", "a": p["a"], "b": p["b"], "until": W["d"] + p["days"]})
			for f in [p["a"], p["b"]]:
				if not is_player(f): W["fac"][int(f)]["weary"] = 0
			chron("🕊️ " + fname(p["a"]) + "与" + fname(p["b"]) + "罢兵言和，约定 " + DayClock.dur(WorldState.jround(p["days"])) + "内互不相犯。", "peace")
			return fname(p["a"]) + "与" + fname(p["b"]) + "停战"
		"faction.ally":
			W["treaties"].append({"t": "ally", "a": p["a"], "b": p["b"], "until": 0})
			set_relation(p["a"], p["b"], maxf(relation(p["a"], p["b"]), 55.0))
			chron("🤝 " + fname(p["a"]) + "与" + fname(p["b"]) + "歃血为盟。", "ally")
			return fname(p["a"]) + "与" + fname(p["b"]) + "结盟"
		"faction.break_alliance":
			W["treaties"].erase(treaty("ally", p["a"], p["b"]))
			set_relation(p["a"], p["b"], relation(p["a"], p["b"]) - 35.0)
			chron("💔 " + fname(p["a"]) + "背弃与" + fname(p["b"]) + "的盟约。", "war")
			return "盟约解除"
		"faction.tribute":
			W["treaties"].append({"t": "tribute", "a": p["from"], "b": p["to"], "from": p["from"], "to": p["to"], "amt": WorldState.jround(p["amt"]), "next": W["d"] + 3, "until": W["d"] + p["days"]})
			chron("📦 " + fname(p["from"]) + "向" + fname(p["to"]) + "称臣纳贡。", "ally")
			return fname(p["from"]) + "向" + fname(p["to"]) + "朝贡"
		"faction.power":
			W["fac"][int(p["f"])]["pow"] = maxf(5.0, W["fac"][int(p["f"])]["pow"] * (1.0 + p["pct"]))
			return fname(p["f"]) + "实力" + ("增长" if p["pct"] >= 0 else "受损")
		"faction.wealth":
			W["fac"][int(p["f"])]["wealth"] = maxf(0.0, W["fac"][int(p["f"])]["wealth"] + p["amt"])
			return fname(p["f"]) + "财富变动"
		"region.transfer":
			var r: Dictionary = W["regions"][int(p["r"])]
			var old: Variant = r["own"]
			r["own"] = p["to"]
			r["pros"] = maxf(20.0, r["pros"] - 12.0)
			chron("🏴 " + defs["REG"][int(p["r"])]["name"] + "易主：" + fname(old) + " → " + fname(p["to"]) + "。", "war")
			return defs["REG"][int(p["r"])]["name"] + "归" + fname(p["to"])
		"region.price_shock":
			var r: Dictionary = W["regions"][int(p["r"])]
			for g in (defs["GK"] if p["good"] == "*" else [p["good"]]): r["shock"][g] = clampf(r["shock"][g] * p["mul"], 0.3, 4.0)
			r["shockT"] = maxf(r["shockT"], W["d"] + p["days"])
			return defs["REG"][int(p["r"])]["name"] + "物价" + ("飞涨" if p["mul"] > 1 else "大跌")
		"region.disaster":
			var r: Dictionary = W["regions"][int(p["r"])]
			var label: String = {"flood": "洪灾", "drought": "大旱", "beast": "兽潮", "plague": "瘟疫"}[p["kind"]]
			r["dis"] = p["kind"]
			r["disT"] = W["d"] + 5
			r["pros"] = maxf(10.0, r["pros"] - 15.0)
			for g in ["herb", "wood", "pill"]: r["shock"][g] = clampf(r["shock"][g] * 1.5, 0.3, 4.0)
			r["shockT"] = maxf(r["shockT"], W["d"] + 6)
			chron("🌊 " + defs["REG"][int(p["r"])]["name"] + "遭" + label + "，民生凋敝，物价腾贵。", "dis")
			return defs["REG"][int(p["r"])]["name"] + label
		"region.prosperity":
			var r: Dictionary = W["regions"][int(p["r"])]
			r["pros"] = clampf(r["pros"] + p["delta"], 5.0, 100.0)
			return defs["REG"][int(p["r"])]["name"] + "繁荣" + ("+" if p["delta"] >= 0 else "") + js(p["delta"])
		"player.res":
			var cap: float = 600 * S["level"] + 400
			var amount := clampf(p["amt"], -cap * 2.0, cap)
			if p["res"] == "rep":
				amount = clampf(amount, -300, 300)
				S["rep"] = maxf(0.0, S["rep"] + amount)
			else: S["res"][p["res"]] = maxf(0.0, S["res"].get(p["res"], 0) + amount)
			return {"stone": "灵石", "wood": "灵木", "herb": "灵药", "pill": "灵丹", "qi": "灵气", "rep": "声望"}[p["res"]] + (" +" if amount >= 0 else " ") + str(WorldState.jround(amount))
		"player.inv":
			add_good(p["good"], WorldState.jround(p["amt"]))
			return defs["GOODS"][p["good"]]["n"] + (" +" if p["amt"] >= 0 else " ") + str(WorldState.jround(p["amt"]))
		"player.karma":
			W["karma"] = clampf(W["karma"] + p["delta"], -100, 100)
			return ("善缘 +" if p["delta"] >= 0 else "恶业 +") + js(abs(p["delta"]))
		"player.buff":
			if not p["days"]: W["buffs"][p["k"]] = W["buffs"].get(p["k"], 0) + p["amt"]
			else: W["buffs"]["tmp"].append({"k": p["k"], "amt": p["amt"], "until": W["d"] + p["days"]})
			return ("修炼" if p["k"] == "cult" else "守御") + (" +" if p["amt"] >= 0 else " ") + js(p["amt"]) + ("%" if p["k"] == "cult" else "") + ("（" + js(p["days"]) + " 日）" if p["days"] else "")
		"disciple.xp", "disciple.injure":
			var n := 0
			for d in S["disciples"]:
				if d.get("away", false) or (name == "disciple.injure" and d["secl"]): continue
				if n >= int(p["n"]): break
				n += 1
				if name == "disciple.xp": d["xp"] = clampf(d["xp"] + SectSim.XP_NEED[int(d["realm"])] * p["pct"], 0, SectSim.XP_NEED[int(d["realm"])])
				else:
					d["secl"] = WorldState.jround(p["days"] * 90)
					d["job"] = "secl"
			return str(n) + (" 名弟子修为" + ("精进" if p.get("pct", 0) >= 0 else "受损") if name == "disciple.xp" else " 名弟子负伤闭关")
		"disciple.recruit":
			var d := SaveData.make_disciple(model.rnd() * 10.0)
			d["realm"] = WorldState.jround(p["realm"])
			S["disciples"].append(d)
			return "新弟子" + d["name"] + "入门"
		"disciple.expel":
			for i in range(S["disciples"].size() - 1, -1, -1):
				if not S["disciples"][i].get("away", false):
					var d: Dictionary = S["disciples"].pop_at(i)
					return d["name"] + "被逐出山门"
		"world.tension":
			W["tension"] = clampf(W["tension"] + p["delta"], 0, 100)
			return "天道张力变化"
		"chronicle.write":
			chron("📜 " + p["text"], "tiandao")
			return "史官落笔"
	return ""
