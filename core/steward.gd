class_name Steward
extends RefCounted
## v122 执事代管（店主 2026-12-29 批准的小切片）：三条可单独开关的规则，默认全关，只在线时每个游戏秒检查一次。
##   edict   灵机满 100 → 按当前律令发动天衍共鸣
##   promote 有弟子满足晋升条件、付完费用后灵石 / 灵丹仍不低于储备线 → 晋升（每秒最多一人，费用与手动相同）
##   recipe  灵丹到上限 → 换「聚灵炼丹」；灵丹低于上限一半 → 换回原丹方
## 不买东西、不派遣、不外交、不建造；离线结算不代管；不改任何数值。每次动作写进编年史。
## 状态存在 S["steward"]（随 gx 存档；旧档没有 = 全关）。

const RULES := ["edict", "promote", "recipe"]
const RULE_NAMES := {"edict": "律令自动发动", "promote": "自动晋升弟子", "recipe": "丹方自动切换"}
const DEF_RESERVE := {"stone": 1000, "pill": 20}
const QI_RECIPE := 1
const RANKS := ["杂役", "外门", "内门", "真传"]


static func st(S: Dictionary) -> Dictionary:
	var v: Variant = S.get("steward")
	if not (v is Dictionary):
		v = {}
		S["steward"] = v
	var d: Dictionary = v
	if not (d.get("on") is Dictionary):
		d["on"] = {}
	if not (d.get("res") is Dictionary):
		d["res"] = DEF_RESERVE.duplicate()
	for k in DEF_RESERVE:
		if not d["res"].has(k):
			d["res"][k] = DEF_RESERVE[k]
	if not d.has("base"):
		d["base"] = -1
	return d


static func is_on(S: Dictionary, rule: String) -> bool:
	var v: Variant = S.get("steward")
	return v is Dictionary and v.get("on") is Dictionary and bool(v["on"].get(rule, false))


static func any_on(S: Dictionary) -> bool:
	for r in RULES:
		if is_on(S, r):
			return true
	return false


static func set_rule(S: Dictionary, rule: String, on: bool) -> void:
	if not rule in RULES:
		return
	var d := st(S)
	d["on"][rule] = on
	if rule == "recipe" and not on and int(d["base"]) >= 0:
		S["recipe"] = int(d["base"])   # 关掉时换回玩家原来的丹方
		d["base"] = -1


static func set_reserve(S: Dictionary, k: String, v: int) -> void:
	if not DEF_RESERVE.has(k):
		return
	st(S)["res"][k] = maxi(0, v)


## 每个游戏秒调用一次；返回这一秒做了的事（已写进编年史）
static func tick(rt: GameRuntime) -> Array:
	var S: Dictionary = rt.state
	var done: Array = []
	if not any_on(S):
		return done
	var d := st(S)
	if is_on(S, "edict") and float(S["edict"]["charge"]) >= 100.0:
		var r: Dictionary = rt.commands().run("pulse", {})
		if r.get("ok", false):
			done.append("发动天衍共鸣（%s）" % {"growth": "生发律", "insight": "问道律", "ward": "镇域律"}.get(str(S["edict"]["mode"]), ""))
	if is_on(S, "promote"):
		var line := _promote_one(rt, d)
		if line != "":
			done.append(line)
	if is_on(S, "recipe"):
		var cap: float = rt.sim.res_cap("pill")
		var pill := float(S["res"]["pill"])
		if pill >= cap - 0.5 and int(S["recipe"]) != QI_RECIPE:
			d["base"] = int(S["recipe"])
			S["recipe"] = QI_RECIPE
			done.append("灵丹已满，丹方换成聚灵炼丹")
		elif pill < cap * 0.5 and int(d["base"]) >= 0 and int(S["recipe"]) == QI_RECIPE:
			S["recipe"] = int(d["base"])
			d["base"] = -1
			done.append("灵丹回落，丹方换回%s" % ["基础炼丹", "聚灵炼丹", "凝元炼丹"][clampi(int(S["recipe"]), 0, 2)])
	for line in done:
		rt.world.chron("执事代管：" + str(line), "ev")
	return done


static func _promote_one(rt: GameRuntime, d: Dictionary) -> String:
	var S: Dictionary = rt.state
	var res: Dictionary = d["res"]
	for i in S["disciples"].size():
		var p: Dictionary = rt.actions.promotion(i)
		if p.is_empty() or not p["ok"]:
			continue
		var cost: Dictionary = p["cost"]
		var fine := true
		for k in cost:
			var keep := float(res.get(k, 0))
			if float(S["res"].get(k, 0.0)) - float(cost[k]) < keep:
				fine = false
		if not fine:
			continue
		var dis: Dictionary = S["disciples"][i]
		var from := int(dis["rank"])
		if rt.actions.promote(i).get("ok", false):
			var parts: Array = []
			for k in cost:
				parts.append("%s -%d" % [{"stone": "灵石", "pill": "灵丹"}.get(k, k), int(cost[k])])
			return "晋升 %s 为%s弟子（%s）" % [str(dis.get("name", "弟子")), RANKS[mini(from + 1, 3)], "、".join(parts)]
	return ""
