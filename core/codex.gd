class_name Codex
extends RefCounted
## 4b 图鉴与宗门志数据层：纯数据构建，UI 只负责渲染（便于 headless 测试）。
## 数据全部来自既有状态，不新增任何存档字段。

const ACH := [
	["ax1", "中轴成势", "主峰中轴：山门、钟鼓楼、灵官殿、藏经阁各就其位"],
	["zc1", "真传之选", "首位真传弟子入住洞府"],
	["bg1", "论剑台上", "举办一次宗门大比"],
	["df1", "守山有功", "首次赢下守山之战"],
	["df10", "万兽辟易", "累计斩杀灵兽 100 头"],
	["b10", "初具规模", "建筑达到 10 座"],
	["d8", "人丁兴旺", "弟子达到 8 人"],
	["r2", "金丹大道", "有弟子修至金丹"],
	["r5", "渡劫飞升", "有弟子修至渡劫"],
	["isl3", "开疆拓土", "拥有 3 座浮岛"],
	["exp3", "秘境行者", "完成 3 次秘境探索"],
	["orb10", "拾光者", "拾得 10 道灵光"],
	["alc5", "丹道大家", "炼丹房升至 5 级"],
	["shield", "固若金汤", "建成护山大阵"],
	["asc", "举宗飞升", "全宗飞升"],
	["u3", "三州归一", "占据三州之地（含本宗豫州）"],
	["u6", "六州归心", "占据六州之地"],
	["u9", "一统九州", "九州尽归浮空仙门"],
	["xj3", "仙阶三重", "登上第三重仙阶"],
	["mj1", "初平魔劫", "首次平定域外魔劫"],
	["fz1", "开枝散叶", "遣弟子下界开第一座分宗"],
	["dp3", "深渊探幽", "首通仙阶深渊第三层"],
	["dp6", "深渊破障", "首通仙阶深渊第六层"],
	["xj9", "九重仙阶", "登上第九重仙阶"],
	["dp9", "深渊尽头", "首通仙阶深渊第九层"],
	["tm", "飞升天门", "九重仙阶、九件遗宝、分宗开满"]
]
const REALM_NAMES := ["练气", "筑基", "金丹", "元婴", "化神", "渡劫"]
const SECT_EVENTS := {
	"ausp": "天降祥瑞", "beast": "灵兽潮", "wander": "游方散修",
	"realm": "秘境现世", "merchant": "云游商人",
}
const YEAR_DAYS := 360
const JOBS := {"idle": "待命", "work": "执役", "cult": "修炼", "secl": "闭关", "away": "外出"}


static func year_of(day: int) -> int:
	return int((DayClock.vd(day) - 1) / float(YEAR_DAYS)) + 1   # v75：按可见日（6 分钟一天）分年


static func build(rt) -> Dictionary:
	var S: Dictionary = rt.state
	var w = rt.world
	# ---- 建筑图鉴：全量建筑类型 + 已建状态 ----
	var B: Dictionary = rt.sim.B
	var built := {}
	for b in S["buildings"]:
		var ty := str(b["type"])
		if not built.has(ty):
			built[ty] = {"n": 0, "lvl": 0}
		built[ty]["n"] = int(built[ty]["n"]) + 1
		built[ty]["lvl"] = maxi(int(built[ty]["lvl"]), int(b["lvl"]))
	var buildings: Array = []
	for ty in B:
		buildings.append({
			"id": ty, "name": str(B[ty].get("name", ty)),
			"built": built.has(ty),
			"n": int(built[ty]["n"]) if built.has(ty) else 0,
			"lvl": int(built[ty]["lvl"]) if built.has(ty) else 0,
			"unique": bool(B[ty].get("unique", false)),
		})
	# ---- 弟子图鉴：在宗（含外出/闭关） ----
	var disciples: Array = []
	for d in S["disciples"]:
		disciples.append({
			"name": str(d.get("name", "?")),
			"realm": clampi(int(d.get("realm", 0)), 0, REALM_NAMES.size() - 1),
			"status": _dstatus(d),
		})
	# ---- 弟子图鉴：陨落/出走（prof 留痕：fallen=day，left={d,to}） ----
	var prof: Dictionary = w.ensure().get("prof", {})
	var departed: Array = []
	for k in prof:
		var p: Variant = prof[k]
		if typeof(p) != TYPE_DICTIONARY:
			continue
		if p.has("fallen"):
			departed.append({"name": str(p.get("n", "?")), "kind": "fallen",
				"day": int(p["fallen"]), "to": ""})
		elif p.has("left"):
			var lf: Dictionary = p["left"]
			var to := int(lf.get("to", -1))
			departed.append({"name": str(p.get("n", "?")), "kind": "left",
				"day": int(lf.get("d", 0)), "to": w.fname(to) if to >= 0 else "未知之地"})
	departed.sort_custom(func(a, b): return int(a["day"]) < int(b["day"]))
	# ---- 事件图鉴：九州（world_events.json 全量）+ 宗门随机事件 ----
	var pend := {}
	for ev in w.W.get("evq", []):
		pend[str(ev.get("id", ""))] = true
	var sched := {}
	for c in w.W.get("chain", []):
		sched[str(c.get("id", ""))] = true
	var wevents: Array = []
	for id in w.event_defs:
		wevents.append({
			"id": id, "t": str(w.event_defs[id].get("t", id)),
			"st": "待处理" if pend.has(id) else ("已排期" if sched.has(id) else "未触发"),
		})
	wevents.sort_custom(func(a, b): return str(a["t"]) < str(b["t"]))
	var sevents: Array = []
	for id in SECT_EVENTS:
		var on := false
		for e in rt.sim.event_payloads:
			if str(e.get("id", "")) == id:
				on = true
				break
		sevents.append({"id": id, "t": SECT_EVENTS[id], "st": "待处理" if on else "未触发"})
	# ---- 成就（15 项，键与 SectSim._ach_tests 对齐） ----
	var ach: Dictionary = S["ach"]
	var achievements: Array = []
	var got_n := 0
	for a in ACH:
		var got: bool = ach.get(a[0], 0) != 0
		if got:
			got_n += 1
		achievements.append({"id": a[0], "name": a[1], "desc": a[2], "got": got})
	# ---- 宗门志：编年史按年分组（360 日 / 年） ----
	var chron: Array = w.W.get("chron", []).duplicate()
	chron.sort_custom(func(a, b): return int(a.get("d", 0)) < int(b.get("d", 0)))
	var years: Array = []
	var cur := {}
	for e in chron:
		var y := year_of(int(e.get("d", 0)))
		if cur.is_empty() or int(cur["y"]) != y:
			cur = {"y": y, "entries": []}
			years.append(cur)
		cur["entries"].append(e)
	return {
		"buildings": buildings, "disciples": disciples, "departed": departed,
		"wevents": wevents, "sevents": sevents, "achievements": achievements,
		"ach_count": got_n, "years": years, "chron_total": chron.size(),
	}


static func _dstatus(d: Dictionary) -> String:
	if bool(d.get("away", false)):
		return "外出"
	if float(d.get("secl", 0.0)) > 0.0:
		return "闭关"
	return JOBS.get(str(d.get("job", "idle")), str(d.get("job", "idle")))
