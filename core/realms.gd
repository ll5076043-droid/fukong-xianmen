class_name Realms
extends RefCounted
## v103：两界互通——浮岛是修仙者的聚集地，大陆是凡人武者的聚集地。
## · 大陆每州有四方凡人势力（州府、武馆、车马行、商帮），各有掌事人；另有一批行走江湖的武者，
##   以及八方仙门各两位有名有姓的修士（首徒、长老）。每个人物两种性格，性格决定他会做什么、怎么说话。
## · 天道每半日从众人物里按性格与天道人格（太上无情 / 劫数 / 慈悲）随机挑人生事：
##   有的只在九州里自己发生（押运、收徒、结仇、比武、赶路），写进编年；
##   有的找上浮空仙门（求仙拜师、闯山门、供奉、妖兽袭村求援、商帮来货、凡间恩怨请调停、修士来访），成为待处理事件。
## · 云端天道（天机页）开着时，由模型按人物性格润色找上门的事件文字；不开时用规则模板。
## · 状态存在 W.x.rm（随世界存档）。新规则只在 not JS_COMPAT 时运行，自带随机数，不动世界原有的随机序列。

const STEP_DAYS := 0.5            # 天道每半日拨动一次
const KNOCK_GAP := 2.5            # 找上门的事件至少隔这么多日
const MAX_LOG := 60

## 性格：b 胆 g 贪 k 善 a 志 p 傲 c 静（0~1）
const TRAITS := {
	"haoshuang": {"n": "豪爽", "b": 0.8, "g": 0.3, "k": 0.6, "a": 0.5, "p": 0.5, "c": 0.3, "say": "爽朗"},
	"yinzhi": {"n": "阴狠", "b": 0.6, "g": 0.6, "k": 0.1, "a": 0.8, "p": 0.6, "c": 0.7, "say": "冷笑"},
	"tancai": {"n": "贪财", "b": 0.4, "g": 0.95, "k": 0.3, "a": 0.6, "p": 0.3, "c": 0.5, "say": "搓手"},
	"renhou": {"n": "仁厚", "b": 0.5, "g": 0.1, "k": 0.95, "a": 0.3, "p": 0.2, "c": 0.7, "say": "温声"},
	"haodou": {"n": "好斗", "b": 0.95, "g": 0.4, "k": 0.3, "a": 0.6, "p": 0.8, "c": 0.1, "say": "大笑"},
	"jinshen": {"n": "谨慎", "b": 0.2, "g": 0.4, "k": 0.5, "a": 0.4, "p": 0.3, "c": 0.9, "say": "低声"},
	"jiaoxia": {"n": "狡猾", "b": 0.5, "g": 0.8, "k": 0.3, "a": 0.7, "p": 0.4, "c": 0.6, "say": "眯眼"},
	"chiqing": {"n": "痴情", "b": 0.6, "g": 0.2, "k": 0.8, "a": 0.3, "p": 0.3, "c": 0.4, "say": "怔怔"},
	"aoman": {"n": "傲慢", "b": 0.7, "g": 0.5, "k": 0.2, "a": 0.8, "p": 0.95, "c": 0.4, "say": "斜眼"},
	"danbo": {"n": "淡泊", "b": 0.4, "g": 0.05, "k": 0.6, "a": 0.1, "p": 0.2, "c": 0.95, "say": "淡然"},
	"zhongyi": {"n": "忠义", "b": 0.8, "g": 0.2, "k": 0.7, "a": 0.4, "p": 0.5, "c": 0.6, "say": "抱拳"},
	"duoyi": {"n": "多疑", "b": 0.3, "g": 0.6, "k": 0.3, "a": 0.5, "p": 0.5, "c": 0.7, "say": "打量"},
	"yeyin": {"n": "野心勃勃", "b": 0.7, "g": 0.6, "k": 0.2, "a": 0.98, "p": 0.7, "c": 0.5, "say": "朗声"},
	"chizi": {"n": "赤诚", "b": 0.6, "g": 0.1, "k": 0.85, "a": 0.6, "p": 0.2, "c": 0.3, "say": "红着脸"},
}
const SURN := ["李", "王", "张", "刘", "陈", "杨", "赵", "黄", "周", "吴", "徐", "孙", "马", "朱", "胡", "郭", "何", "林", "罗", "高", "萧", "沈", "陆", "顾", "韩", "唐", "宋", "叶", "秦", "白", "苏", "柳", "燕", "段", "楚", "雷"]
const GIVEN := ["铁", "云", "远", "青", "山", "海", "峰", "飞", "啸", "鸣", "霜", "雪", "寒", "松", "竹", "石", "虎", "龙", "鹰", "长", "天", "明", "清", "风", "雨", "安", "平", "成", "守", "义", "仁", "春", "秋", "月", "星", "晴", "婉", "华", "玉", "瑶"]
const ORG_NAME := {
	"gov": ["州府"],
	"wu": ["铁拳武馆", "八极武馆", "伏虎武馆", "惊雷武馆", "长风武馆", "镇岳武馆", "太和武馆", "金刚武馆", "破山武馆"],
	"biao": ["镇远车马行", "威远车马行", "四海车马行", "长兴车马行", "龙门车马行", "顺风车马行", "神威车马行", "平安车马行", "万里车马行"],
	"shang": ["四海商帮", "晋源商帮", "云锦商帮", "通宝商帮", "盐铁商帮", "茶马商帮", "汇丰商帮", "海陵商帮", "广源商帮"],
}
const ROLE := {"gov": "知州", "wu": "馆主", "biao": "行主", "shang": "会首"}
const WANDER := [["游侠", "武"], ["刀客", "武"], ["剑客", "武"], ["拳师", "武"], ["女侠", "武"], ["猎户", "凡"], ["书生", "凡"], ["郎中", "凡"], ["说书人", "凡"], ["卖艺人", "武"]]
const CULT_ROLE := ["首徒", "长老"]

## 找上门的事件：t 标题；k 事件类别（yuan 机缘 / jie 劫 / karma 因果）
const KNOCK := {
	"rm_seek": {"t": "求仙拜师", "k": "yuan"},
	"rm_challenge": {"t": "闯山门", "k": "karma"},
	"rm_tribute": {"t": "凡间供奉", "k": "yuan"},
	"rm_beast": {"t": "妖兽袭村", "k": "jie"},
	"rm_trade": {"t": "商帮来货", "k": "yuan"},
	"rm_feud": {"t": "凡间恩怨", "k": "karma"},
	"rm_cult": {"t": "修士来访", "k": "karma"},
}

var rt: GameRuntime
var rng := RandomNumberGenerator.new()
var _acc := 0.0
var last_knock := ""             # 测试读数：最近一次找上门的事件 id
var narrated := 0                # 云端润色成功次数


func _init(runtime: GameRuntime) -> void:
	rt = runtime


static func enabled() -> bool:
	return not WorldExtended.JS_COMPAT


func w() -> WorldSystem:
	return rt.world


## 状态：W.x.rm = {v, seed, d, last_knock_d, npcs: {id: npc}, pw: {r: {k: power}}, log: []}
func st() -> Dictionary:
	var x: Dictionary = w().ensure()
	if not x.get("rm") is Dictionary or int((x["rm"] as Dictionary).get("v", 0)) != 1:
		x["rm"] = _fresh()
	return x["rm"]


func _fresh() -> Dictionary:
	var r := RandomNumberGenerator.new()
	r.seed = 9103
	var npcs := {}
	var pw := {}
	var defs: Dictionary = w().defs
	var used := {}
	for reg in defs["REG"]:
		var ri := int(reg["id"])
		var rn := str(reg["name"])
		pw[str(ri)] = {}
		for k in ["gov", "wu", "biao", "shang"]:
			var org: String = (rn + "州府") if k == "gov" else str((ORG_NAME[k] as Array)[ri % (ORG_NAME[k] as Array).size()])
			if k == "gov":
				org = rn.substr(0, 1) + "州府"
			pw[str(ri)][k] = {"org": org, "pow": 40 + r.randi_range(0, 40), "fav": r.randi_range(-10, 20)}
			var id := "m%d%s" % [ri, k]
			npcs[id] = _make(r, used, id, ROLE[k], org, "武" if k in ["wu", "biao"] else "凡", ri, -1, k)
	for i in 12:
		var wd: Array = WANDER[i % WANDER.size()]
		var id := "w%d" % i
		npcs[id] = _make(r, used, id, str(wd[0]), "江湖", str(wd[1]), r.randi_range(0, 8), -1, "wander")
	for f in defs["FAC"].size():
		var F: Dictionary = defs["FAC"][f]
		for j in 2:
			var id := "c%d_%d" % [f, j]
			npcs[id] = _make(r, used, id, CULT_ROLE[j], str(F["name"]), "修", int(F["home"]), f, "cult")
	return {"v": 1, "seed": 9103, "n": 0, "lk": -99.0, "npcs": npcs, "pw": pw, "log": []}


func _make(r: RandomNumberGenerator, used: Dictionary, id: String, role: String, org: String, cls: String, reg: int, f: int, kind: String) -> Dictionary:
	var nm := ""
	for t in 20:
		nm = str(SURN[r.randi_range(0, SURN.size() - 1)]) + str(GIVEN[r.randi_range(0, GIVEN.size() - 1)])
		if r.randf() < 0.55:
			nm += str(GIVEN[r.randi_range(0, GIVEN.size() - 1)])
		if not used.has(nm):
			break
	used[nm] = true
	var keys: Array = TRAITS.keys()
	var t1: String = keys[r.randi_range(0, keys.size() - 1)]
	var t2: String = t1
	while t2 == t1:
		t2 = keys[r.randi_range(0, keys.size() - 1)]
	return {"id": id, "n": nm, "role": role, "org": org, "cls": cls, "r": reg, "f": f, "kind": kind, "tr": [t1, t2],
		"fav": r.randi_range(-15, 20), "lvl": r.randi_range(1, 6) + (3 if cls == "修" else 0), "go": -1, "gt": 0.0, "last": -99.0}


## 两种性格合成的数值
static func val(n: Dictionary, k: String) -> float:
	var s := 0.0
	for t in n.get("tr", []):
		s += float((TRAITS.get(str(t), {}) as Dictionary).get(k, 0.5))
	return s / maxf(1.0, float((n.get("tr", []) as Array).size()))


static func traits_text(n: Dictionary) -> String:
	var a: Array = []
	for t in n.get("tr", []):
		a.append(str((TRAITS.get(str(t), {}) as Dictionary).get("n", "")))
	return "、".join(PackedStringArray(a))


# ---------------- v105：九州人口（单位：万人） ----------------

const POP_MIN := 5.0
const POP_MAX := 400.0

## 各州人口：旧档没有时按州情补上（城池 +40、坊市 +15、繁荣，妖兽之地少）
func pops() -> Dictionary:
	var s := st()
	if not s.get("pop") is Dictionary or (s["pop"] as Dictionary).size() != 9:
		var p := {}
		for reg in w().defs["REG"]:
			var ri := int(reg["id"])
			var sites: Array = reg.get("sites", [])
			var base := 55.0 + (40.0 if "city" in sites else 0.0) + (15.0 if "market" in sites else 0.0) - (12.0 if "beast" in sites else 0.0) - float(reg.get("danger", 1)) * 4.0
			base += (float(w().W["regions"][ri]["pros"]) - 50.0) * 0.6
			p[str(ri)] = snappedf(clampf(base, POP_MIN, POP_MAX), 0.1)
		s["pop"] = p
		s["popd"] = {}
	return s["pop"]


func pop(r: int) -> float:
	return float(pops().get(str(r), 60.0))


func total_pop() -> float:
	var t := 0.0
	for k in pops():
		t += float(pops()[k])
	return t


## 人口系数：100 万为常数 1（供奉、求仙者都按它放大缩小）
func pop_k(r: int) -> float:
	return clampf(pop(r) / 100.0, 0.4, 2.0)


func add_pop(r: int, delta: float) -> void:
	var p := pops()
	p[str(r)] = snappedf(clampf(float(p[str(r)]) + delta, POP_MIN, POP_MAX), 0.1)
	var pd: Dictionary = st().get("popd", {})
	pd[str(r)] = snappedf(float(pd.get(str(r), 0.0)) + delta, 0.1)
	st()["popd"] = pd


## 每日人口：繁荣涨、战火与灾害掉
func grow_pop() -> void:
	st()["popd"] = {}
	for r in w().W["regions"].size():
		var reg: Dictionary = w().W["regions"][r]
		var rate := 0.001 + (float(reg["pros"]) - 50.0) / 50.0 * 0.004 + 0.001 * float(palace_lvl(r))
		if WorldState.truth(reg["war"]):
			rate -= 0.015
		if str(reg.get("dis", "")) != "":
			rate -= 0.008
		var p := pop(r)
		# 人口太多时增长变慢
		if rate > 0.0:
			rate *= clampf(1.0 - p / POP_MAX, 0.0, 1.0)
		add_pop(r, p * rate)


# ---------------- v106：村镇兴衰（大陆村舍建成 / 翻新 / 焚毁比例） ----------------

func _bld_target(r: int) -> Dictionary:
	var reg: Dictionary = w().W["regions"][r]
	var p := pop(r)
	var pl := float(palace_lvl(r))
	return {"h": clampf(p / 150.0 + 0.1 * pl, 0.3, 1.0), "up": clampf(clampf((float(reg["pros"]) - 50.0) / 40.0, 0.0, 1.0) * clampf(p / 120.0, 0.0, 1.0) + 0.15 * pl, 0.0, 1.0)}


func settlements() -> Dictionary:
	var s := st()
	if not s.get("bld") is Dictionary or (s["bld"] as Dictionary).size() != 9:
		var b := {}
		for r in 9:
			var t := _bld_target(r)
			b[str(r)] = {"h": snappedf(float(t["h"]), 0.001), "up": snappedf(float(t["up"]), 0.001), "ru": 0.0}
		s["bld"] = b
	return s["bld"]


func settlement(r: int) -> Dictionary:
	return settlements()[str(r)]


func add_ruin(r: int, amt: float) -> void:
	var b := settlement(r)
	b["ru"] = snappedf(clampf(float(b["ru"]) + amt, 0.0, 0.8), 0.001)


## 每日：太平时盖新房、翻新；战火、灾害烧屋；太平又繁荣时重建
func grow_towns() -> void:
	for r in 9:
		var reg: Dictionary = w().W["regions"][r]
		var b := settlement(r)
		var t := _bld_target(r)
		var war := WorldState.truth(reg["war"])
		var dis := str(reg.get("dis", "")) != ""
		var h := float(b["h"])
		if h < float(t["h"]) and not war:
			h = minf(h + 0.02, float(t["h"]))
		elif h > float(t["h"]):
			h = maxf(h - 0.01, float(t["h"]))
		var up := float(b["up"])
		if up < float(t["up"]) and not war:
			up = minf(up + 0.015, float(t["up"]))
		elif up > float(t["up"]):
			up = maxf(up - 0.01, float(t["up"]))
		var ru := float(b["ru"])
		if war:
			ru += 0.06
		if dis:
			ru += 0.02
		if not war and not dis:
			ru -= 0.025 if float(reg["pros"]) >= 35.0 else 0.005
		b["h"] = snappedf(h, 0.001)
		b["up"] = snappedf(up, 0.001)
		b["ru"] = snappedf(clampf(ru, 0.0, 0.8), 0.001)


func town_word(r: int) -> String:
	var b := settlement(r)
	if float(b["ru"]) >= 0.3:
		return "村舍多遭焚毁，正待重建"
	if float(b["ru"]) >= 0.05:
		return "有村舍焚毁，乡民在重建"
	if float(b["up"]) > 0.7 and float(b["h"]) > 0.85:
		return "村落兴旺，已成市镇"
	if float(b["h"]) > float(_bld_target(r)["h"]) - 0.01 and float(b["up"]) >= float(_bld_target(r)["up"]) - 0.01:
		return "村落安稳"
	return "乡民在盖新房"


# ---------------- v107：赈济重建、州仙宫（后期的灵石木材去处） ----------------

const RELIEF_GAP := 3.0           # 同一州两次赈济至少隔几日
const PALACE_MAX := 3
const PALACE_COST := [{}, {"stone": 4000.0, "wood": 1500.0, "pill": 50.0}, {"stone": 7000.0, "wood": 2500.0, "pill": 100.0}, {"stone": 12000.0, "wood": 4000.0, "pill": 180.0}]
const PALACE_LV := 4              # 宗门几阶起可修


func relief_cost() -> Dictionary:
	return {"stone": 300.0 + 100.0 * float(rt.state["level"]), "wood": 150.0}


func relief_block(r: int) -> String:
	if not enabled():
		return "旧版规则下不可用"
	var t := float((st().get("relT", {}) as Dictionary).get(str(r), -INF))
	if float(w().W["d"]) < t:
		return "刚赈济过，%d 日后可再赈" % int(ceil(t - float(w().W["d"])))
	if not rt.sim.can_pay(relief_cost()):
		return "灵石或木材不足"
	return ""


## 赈济重建：焚毁 -0.3、繁荣 +8、人口 +1.5%、当地四势好感 +6、善业 +1
func relief(r: int) -> Dictionary:
	var why := relief_block(r)
	if why != "":
		return {"ok": false, "text": why}
	rt.sim.pay(relief_cost())
	var rl: Dictionary = st().get("relT", {})
	rl[str(r)] = float(w().W["d"]) + RELIEF_GAP
	st()["relT"] = rl
	var b := settlement(r)
	b["ru"] = snappedf(maxf(0.0, float(b["ru"]) - 0.3), 0.001)
	add_pop(r, pop(r) * 0.015)
	w().act("region.prosperity", {"r": r, "delta": 8}, "rules")
	w().act("player.karma", {"delta": 1}, "rules")
	for k in ["gov", "wu", "biao", "shang"]:
		if (st()["pw"][str(r)] as Dictionary).has(k):
			var pp: Dictionary = st()["pw"][str(r)][k]
			pp["fav"] = clampi(int(pp["fav"]) + 6, -100, 100)
	note("浮空仙门开仓赈济%s，乡民重修屋舍，四方感念。" % reg_name(r), r)
	return {"ok": true, "text": "已赈济%s：焚毁屋舍重建、繁荣 +8、当地凡间好感 +6" % reg_name(r)}


func palaces() -> Dictionary:
	if not st().get("pal") is Dictionary:
		st()["pal"] = {}
	return st()["pal"]


func palace_lvl(r: int) -> int:
	if not enabled():
		return 0
	return int(palaces().get(str(r), 0))


func palace_block(r: int) -> String:
	if not enabled():
		return "旧版规则下不可用"
	if int(rt.state["level"]) < PALACE_LV:
		return "宗门 %d 阶起可修州仙宫" % PALACE_LV
	if not WorldCore.is_player(w().W["regions"][r]["own"]):
		return "只能在本宗领地修建"
	if palace_lvl(r) >= PALACE_MAX:
		return "已是最高级"
	if WorldState.truth(w().W["regions"][r]["war"]):
		return "战火之中无法动工"
	if not rt.sim.can_pay(PALACE_COST[palace_lvl(r) + 1]):
		return "资源不足"
	return ""


## 州仙宫（三级）：每级 每日声望 +10、本州供奉 +50%、村镇更兴旺、人口增长 +0.1%/日
func build_palace(r: int) -> Dictionary:
	var why := palace_block(r)
	if why != "":
		return {"ok": false, "text": why}
	var lv := palace_lvl(r) + 1
	rt.sim.pay(PALACE_COST[lv])
	palaces()[str(r)] = lv
	note("浮空仙门在%s修起%s级州仙宫，香火鼎盛。" % [reg_name(r), ["", "一", "二", "三"][lv]], r)
	return {"ok": true, "text": "%s州仙宫升至 %d 级" % [reg_name(r), lv]}


# ---------------- v111：飞升弟子下界开分宗 ----------------

const FZ_MAX_LV := 3
const FZ_COST := [{}, {"stone": 5000.0, "wood": 2000.0, "herb": 300.0}, {"stone": 8000.0, "pill": 120.0, "herb": 600.0}, {"stone": 14000.0, "pill": 220.0, "herb": 1200.0}]
const FZ_REALM := 4               # 弟子几重境界起可下界开宗


func branches() -> Dictionary:
	if not st().get("fz") is Dictionary:
		st()["fz"] = {}
	return st()["fz"]


func branch_lvl(r: int) -> int:
	var b: Variant = branches().get(str(r))
	return int(b["lv"]) if b is Dictionary else 0


## 分宗数上限：1 + 仙阶 / 3（九重时 4 座）
func branch_max() -> int:
	return 1 + rt.sim.xj() / 3


func branch_cands() -> Array:
	var out: Array = []
	for d in rt.state["disciples"]:
		if int(d["realm"]) >= FZ_REALM and not d.get("away", false) and float(d.get("secl", 0)) <= 0.0:
			out.append(d)
	return out


func branch_block(r: int) -> String:
	if WorldExtended.JS_COMPAT:
		return "旧版规则下不可用"
	if not bool(rt.state.get("ascended", false)):
		return "举宗飞升后可开分宗"
	if r < 0 or r >= w().W["regions"].size() or defs_home(r):
		return "本宗所在州无需分宗"
	if branch_lvl(r) > 0:
		return "此州已有分宗"
	if branches().size() >= branch_max():
		return "分宗已满 %d 座（仙阶每三重多一座）" % branch_max()
	if branch_cands().is_empty():
		return "需一名第 %d 重境界以上、在宗未闭关的弟子" % (FZ_REALM + 1)
	if not rt.sim.can_pay(FZ_COST[1]):
		return "灵石、灵木或灵药不足"
	return ""


func found_branch(r: int) -> Dictionary:
	var why := branch_block(r)
	if why != "":
		return {"ok": false, "text": why}
	var c := branch_cands()
	c.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["realm"]) > int(b["realm"]) or (int(a["realm"]) == int(b["realm"]) and float(a["xp"]) > float(b["xp"])))
	var d: Dictionary = c[0]
	rt.sim.pay(FZ_COST[1])
	rt.state["disciples"].erase(d)
	branches()[str(r)] = {"lead": str(d["name"]), "realm": int(d["realm"]), "lv": 1, "d0": float(w().W["d"])}
	note("浮空仙门%s奉命下界，于%s开立分宗，广收门徒。" % [str(d["name"]), reg_name(r)], r)
	return {"ok": true, "text": "%s下界，%s分宗落成" % [str(d["name"]), reg_name(r)]}


func branch_up_block(r: int) -> String:
	var lv := branch_lvl(r)
	if lv <= 0:
		return "此州没有分宗"
	if lv >= FZ_MAX_LV:
		return "分宗已至 %d 级" % FZ_MAX_LV
	if not rt.sim.can_pay(FZ_COST[lv + 1]):
		return "资源不足"
	return ""


func upgrade_branch(r: int) -> Dictionary:
	var why := branch_up_block(r)
	if why != "":
		return {"ok": false, "text": why}
	var lv := branch_lvl(r) + 1
	rt.sim.pay(FZ_COST[lv])
	branches()[str(r)]["lv"] = lv
	note("浮空仙门%s分宗扩建殿宇，门下弟子日众。" % reg_name(r), r)
	return {"ok": true, "text": "%s分宗升至 %d 级" % [reg_name(r), lv]}


## 分宗每日：供奉灵石（与州供奉合计、受仓储上限）、修缮本州村舍；二级起繁荣 +1；每 12 日向本宗荐一名弟子
func branch_daily() -> int:
	var stone := 0
	var d := int(floor(float(w().W["d"])))
	for k in branches():
		var r := int(k)
		var b: Dictionary = branches()[k]
		var lv := int(b["lv"])
		stone += int(round(120.0 * float(lv) * pop_k(r)))
		var sb := settlement(r)
		sb["ru"] = snappedf(maxf(0.0, float(sb["ru"]) - 0.02 * float(lv)), 0.001)
		if lv >= 2:
			w().act("region.prosperity", {"r": r, "delta": 1}, "rules")
		if (d - int(b["d0"])) > 0 and (d - int(b["d0"])) % 12 == 0:
			var res: Dictionary = w().act("disciple.recruit", {"realm": mini(2, lv)}, "rules")
			if bool(res.get("ok", false)):
				note("%s分宗荐一名资质上佳的门徒上山。" % reg_name(r), r, false)
	st()["fz_trib"] = stone
	return stone


# ---------------- v108：域外魔劫（飞升之后） ----------------

const MJ_FIRST := 8.0             # 飞升后几日第一次来
const MJ_GAP := [10.0, 16.0]      # 两次之间隔几日
const MJ_STAY := 8.0              # 不镇压，魔潮几日后自己退去


func mj() -> Dictionary:
	if not st().get("mj") is Dictionary:
		st()["mj"] = {"n": 0, "t": -1.0, "r": -1, "str": 0.0, "d0": 0.0}
	return st()["mj"]


## 正在肆虐的州，没有返回 -1
func mojie_at() -> int:
	if not enabled():
		return -1
	return int(mj().get("r", -1))


func mojie_power() -> float:
	return 600.0 + 260.0 * float(mj()["n"])


## v111：魔劫三型。tian 天魔（攻城焚村，硬碰硬）/ xin 心魔（侵扰宗门弟子修为，靠弟子道心与善业）/ yao 域外妖兽（每两日窜一州，要盟友合围）
const MJ_KIND := {
	"tian": {"n": "天魔劫", "d": "天魔攻城焚村：每日人口 -1.2%、繁荣 -3，本州停交供奉。", "how": "镇压看宗门战力。"},
	"xin": {"n": "心魔劫", "d": "心魔借本州怨气侵入仙门：在宗弟子每日修为 -3%，本州人口 -0.4%。", "how": "破心魔看在宗弟子修为与善业，耗灵药。"},
	"yao": {"n": "域外妖兽", "d": "妖兽每两日窜入邻州，所过之处人口 -1%、繁荣 -2。", "how": "围猎看宗门战力加盟友合围，耗灵木。"},
}


func mojie_kind() -> String:
	return str(mj().get("k", "tian"))


func suppress_cost() -> Dictionary:
	var n := float(mj()["n"])
	match mojie_kind():
		"xin": return {"herb": 200.0 + 60.0 * n, "stone": 400.0 + 100.0 * n}
		"yao": return {"wood": 300.0 + 80.0 * n, "stone": 600.0 + 150.0 * n}
	return {"pill": 30.0 + 10.0 * n, "stone": 800.0 + 200.0 * n}


## 在宗弟子道心：修为最高的六人战力之和
func disciple_heart() -> float:
	var ps: Array = []
	for d in rt.state["disciples"]:
		if not d.get("away", false):
			ps.append(WorldExtended.disciple_power(d))
	ps.sort()
	ps.reverse()
	var tot := 0.0
	for i in mini(6, ps.size()):
		tot += float(ps[i])
	return tot


## v114：镇魔法宝是否在效
func zhenmo_on() -> bool:
	return float(rt.state.get("zm_until", 0.0)) > float(w().W["d"])


func ally_power() -> float:
	var tot := 0.0
	for i in w().W["fac"].size():
		var f: Dictionary = w().W["fac"][i]
		if bool(f.get("alive", false)) and not w().treaty("ally", "P", i).is_empty():
			tot += float(f.get("pow", 0.0))
	return tot


func suppress_chance() -> float:
	var r := mojie_at()
	var bonus := 1.0 + 0.15 * float(rt.sim.xj()) + 0.1 * float(deep_relic(6)) + (0.15 if zhenmo_on() else 0.0)
	var bl := branch_lvl(r) if r >= 0 else 0
	bonus += 0.1 * float(bl)
	var n := float(mj()["n"])
	match mojie_kind():
		"xin":
			var karma := clampf(float(w().W.get("karma", 0.0)) / 100.0, -0.5, 0.5)
			return WorldExtended.chance(disciple_heart() * bonus * (1.0 + karma), 150.0 + 60.0 * n)
		"yao":
			return WorldExtended.chance((float(w().player_power()) + 0.4 * ally_power()) * bonus, mojie_power() * 1.1)
	return WorldExtended.chance(float(w().player_power()) * bonus, mojie_power())


## 秘境深层遗宝（第 k 层首通），有则 1
func deep_relic(k: int) -> int:
	return 1 if w().has_relic(k) else 0


func _near_region(r: int) -> int:
	var R: Array = w().defs["REG"]
	var best := -1
	var bd := INF
	for i in R.size():
		if i == r or bool(defs_home(i)):
			continue
		var dd := Vector2(float(R[i]["x"]) - float(R[r]["x"]), float(R[i]["z"]) - float(R[r]["z"])).length() * rng.randf_range(0.8, 1.25)
		if dd < bd:
			bd = dd
			best = i
	return best


func mojie_daily() -> void:
	if not bool(rt.state.get("ascended", false)):
		return
	var m := mj()
	var d := float(w().W["d"])
	if float(m["t"]) < 0.0:
		m["t"] = d + MJ_FIRST
	var r := int(m["r"])
	if r >= 0:
		var b := settlement(r)
		# v111：本州有分宗，焚毁减半
		var half := 0.5 if branch_lvl(r) > 0 else 1.0
		match mojie_kind():
			"xin":
				b["ru"] = snappedf(minf(1.0, float(b["ru"]) + 0.02 * half), 0.001)
				add_pop(r, -pop(r) * 0.004 * half)
				for dd in rt.state["disciples"]:
					if not dd.get("away", false):
						var need: float = SectSim.XP_NEED[int(dd["realm"])]
						dd["xp"] = maxf(0.0, float(dd["xp"]) - need * 0.03)
			"yao":
				b["ru"] = snappedf(minf(1.0, float(b["ru"]) + 0.04 * half), 0.001)
				add_pop(r, -pop(r) * 0.01 * half)
				w().act("region.prosperity", {"r": r, "delta": -2}, "rules")
				if d - float(m.get("mv", m["d0"])) >= 2.0:
					var to := _near_region(r)
					if to >= 0:
						note("域外妖兽啸聚出%s，窜入%s。" % [reg_name(r), reg_name(to)], to)
						m["r"] = to
						m["mv"] = d
			_:
				b["ru"] = snappedf(minf(1.0, float(b["ru"]) + 0.06 * half), 0.001)
				add_pop(r, -pop(r) * 0.012 * half)
				w().act("region.prosperity", {"r": r, "delta": -3}, "rules")
		if d - float(m["d0"]) >= MJ_STAY:
			note("域外魔潮在%s肆虐多日后退去，留下满目焦土。" % reg_name(r), r)
			_mojie_end(d)
		return
	if d >= float(m["t"]):
		var list: Array = []
		for i in w().W["regions"].size():
			if not bool(defs_home(i)):
				list.append(i)
		r = int(list[rng.randi() % list.size()])
		m["r"] = r
		m["str"] = mojie_power()
		m["d0"] = d
		m["mv"] = d
		# v111：头一回总是天魔；之后三型轮换里随机，不连着两次同型
		var k := "tian"
		if int(m["n"]) > 0 and not WorldExtended.JS_COMPAT:
			var ks: Array = ["tian", "xin", "yao"]
			ks.erase(str(m.get("k", "tian")))
			k = str(ks[rng.randi() % ks.size()])
		m["k"] = k
		match k:
			"xin": note("天裂一线，心魔借%s百姓怨气潜入仙门，弟子夜不能寐！" % reg_name(r), r)
			"yao": note("天裂一线，域外妖兽自裂口扑入%s，群兽噬人！" % reg_name(r), r)
			_: note("天裂一线，域外魔潮涌入%s！村镇起火，百姓奔逃。" % reg_name(r), r)


func defs_home(r: int) -> bool:
	return bool(w().defs["REG"][r].get("home", false))


func _mojie_end(d: float) -> void:
	var m := mj()
	m["r"] = -1
	m["win"] = -1
	m["n"] = int(m["n"]) + 1
	m["t"] = d + rng.randf_range(float(MJ_GAP[0]), float(MJ_GAP[1]))


func suppress_block() -> String:
	if mojie_at() < 0:
		return "眼下没有魔劫"
	if not rt.sim.can_pay(suppress_cost()):
		return "灵丹或灵石不足"
	return ""


## 镇压魔劫：按胜算一战。胜：声望、灵丹回补、善业；败：资源照付，本州再被烧一轮
func suppress() -> Dictionary:
	var why := suppress_block()
	if why != "":
		return {"ok": false, "text": why}
	var r := mojie_at()
	var n := int(mj()["n"])
	rt.sim.pay(suppress_cost())
	var k := mojie_kind()
	if rng.randf() < suppress_chance():
		var rep := 600 + 150 * n
		var extra := ""
		match k:
			"xin":
				rep = 400 + 100 * n
				w().act("player.res", {"res": "rep", "amt": rep}, "rules")
				w().act("player.karma", {"delta": 3}, "rules")
				w().act("player.buff", {"k": "cult", "amt": 5, "days": 10}, "rules")
				extra = "，全宗修炼 +5%（10 日）"
				note("浮空仙门诸弟子闭关守心，心魔无所凭依，自%s散去。" % reg_name(r), r)
			"yao":
				rep = 400 + 100 * n
				w().act("player.res", {"res": "rep", "amt": rep}, "rules")
				w().act("player.res", {"res": "stone", "amt": 800 + 200 * n}, "rules")
				w().act("player.inv", {"good": "core", "amt": 4 + n}, "rules")
				extra = "，妖丹 +%d" % (4 + n)
				note("浮空仙门会同盟友合围%s，域外妖兽尽数伏诛。" % reg_name(r), r)
			_:
				w().act("player.res", {"res": "rep", "amt": rep}, "rules")
				w().act("player.res", {"res": "pill", "amt": 20 + 5 * n}, "rules")
				w().act("player.karma", {"delta": 2}, "rules")
				note("浮空仙门弟子御剑而下，斩尽%s魔潮，天裂合拢。" % reg_name(r), r)
		_mojie_end(float(w().W["d"]))
		mj()["win"] = r
		return {"ok": true, "text": "%s已平：声望 +%d%s，第 %d 次魔劫" % [str(MJ_KIND[k]["n"]), rep, extra, n + 1]}
	var b := settlement(r)
	b["ru"] = snappedf(minf(1.0, float(b["ru"]) + 0.05), 0.001)
	note("浮空仙门镇压%s%s失利，魔焰更盛。" % [reg_name(r), str(MJ_KIND[k]["n"])], r)
	return {"ok": true, "text": "镇压失利，%s仍在%s肆虐" % [str(MJ_KIND[k]["n"]), reg_name(r)]}


func npc(id: String) -> Dictionary:
	return (st()["npcs"] as Dictionary).get(id, {})


func npcs_in(r: int) -> Array:
	var out: Array = []
	for id in st()["npcs"]:
		var n: Dictionary = st()["npcs"][id]
		if int(n["r"]) == r and int(n.get("go", -1)) < 0:
			out.append(n)
	return out


func full_name(n: Dictionary) -> String:
	return "%s%s%s" % [str(n["org"]) if str(n["org"]) != "江湖" else "", str(n["role"]), str(n["n"])]


func reg_name(r: int) -> String:
	return str(w().defs["REG"][r]["name"])


## 记进江湖近闻；to_chron 时也写进九州编年（编年只留 150 条，州中小事不全写，免得挤掉大事）
func note(text: String, r := -1, to_chron := true) -> void:
	var s := st()
	(s["log"] as Array).append({"d": w().day(), "t": text, "r": r})
	if (s["log"] as Array).size() > MAX_LOG:
		s["log"] = (s["log"] as Array).slice((s["log"] as Array).size() - MAX_LOG)
	if to_chron:
		w().chron(text, "npc")


## 人物连同所在：「雍州府知州朱天」本身带州名就不再加；否则「梁州的游侠王啸」
func who_at(n: Dictionary, r: int) -> String:
	var fn := full_name(n)
	var rn := reg_name(r)
	return fn if fn.begins_with(rn.substr(0, 1)) else rn + "的" + fn


# ---------------- 天道拨动 ----------------

func frame(days: float) -> void:
	if not enabled() or rt == null or rt.world == null:
		return
	_acc += days
	while _acc >= STEP_DAYS:
		_acc -= STEP_DAYS
		step()


func persona() -> String:
	return str((w().W.get("ai", {}) as Dictionary).get("persona", "wuqing"))


## 天道拨动一次：赶路的人往前走；挑一人自己生事；隔一阵挑一人找上门
func step() -> void:
	var s := st()
	s["n"] = int(s.get("n", 0)) + 1
	rng.seed = int(s["seed"]) * 7919 + int(s["n"]) * 104729
	var W: Dictionary = w().W
	var d := float(W["d"])
	# 赶路
	for id in s["npcs"]:
		var n: Dictionary = s["npcs"][id]
		if int(n.get("go", -1)) >= 0:
			n["gt"] = float(n.get("gt", 0.0)) + STEP_DAYS
			if float(n["gt"]) >= 1.5:
				n["r"] = int(n["go"])
				n["go"] = -1
				n["gt"] = 0.0
	# v104：每日凡间供奉（本宗领地）
	if int(floor(d)) > int(s.get("pd", -1)):
		s["pd"] = int(floor(d))
		grow_pop()
		grow_towns()
		pay_tribute()
		mojie_daily()
	# 州中自己生事（不找上门）
	var who := _pick(func(n: Dictionary) -> float: return 1.0 if int(n.get("go", -1)) < 0 else 0.0)
	if not who.is_empty():
		_act(who)
	# 找上门：隔 KNOCK_GAP 日以上、待办事件不满
	if d - float(s["lk"]) >= KNOCK_GAP and (W["evq"] as Array).size() < 3:
		var mood := {"wuqing": 0.28, "jieshu": 0.36, "cibei": 0.32}.get(persona(), 0.3) as float
		if rng.randf() < mood:
			if knock():
				s["lk"] = d


## 按权重随机挑一人
func _pick(weight: Callable) -> Dictionary:
	var tot := 0.0
	var list: Array = []
	for id in st()["npcs"]:
		var n: Dictionary = st()["npcs"][id]
		var wv := float(weight.call(n))
		if wv > 0.0:
			list.append([n, wv])
			tot += wv
	if tot <= 0.0:
		return {}
	var x := rng.randf() * tot
	for e in list:
		x -= float(e[1])
		if x <= 0.0:
			return e[0]
	return list[list.size() - 1][0]


## 一个人在九州里按性格做件事（写编年，改凡人势力与好感，不找上门）
func _act(n: Dictionary) -> void:
	var r := int(n["r"])
	var rn := reg_name(r)
	var nm := str(n["n"])
	var reg: Dictionary = w().W["regions"][r]
	var at_war := WorldState.truth(reg["war"])
	var opts: Array = []   # [权重, 文本, 回调]
	var b := val(n, "b")
	var g := val(n, "g")
	var k := val(n, "k")
	var a := val(n, "a")
	var p := val(n, "p")
	var pw: Dictionary = st()["pw"][str(r)]
	match str(n["kind"]):
		"biao":
			opts.append([0.6 + b, "%s%s押一趟货出%s" % [str(n["org"]), nm, rn], func() -> void: _pw(r, "biao", 2)])
			if at_war:
				opts.append([0.5 + b, "%s战火连天，%s%s硬闯敌营护住货车" % [rn, str(n["org"]), nm], func() -> void: _pw(r, "biao", 4)])
		"wu":
			opts.append([0.5 + a, "%s%s开馆收徒，%s少年争相拜师" % [str(n["org"]), nm, rn], func() -> void: _pw(r, "wu", 3)])
			opts.append([b * p, "%s%s登门挑战邻馆，连胜三阵" % [str(n["org"]), nm], func() -> void: _pw(r, "wu", 2)])
		"gov":
			opts.append([0.4 + g, "%s知州%s加征钱粮" % [rn, nm], func() -> void: _pw2(r, "gov", 2, "shang", -2)])
			opts.append([0.3 + k, "%s知州%s开仓赈济" % [rn, nm], func() -> void: _pw_pros(r, "gov", -1, 2)])
		"shang":
			opts.append([0.5 + g, "%s%s囤货居奇，%s物价上扬" % [str(n["org"]), nm, rn], func() -> void: _pw(r, "shang", 3)])
			opts.append([0.3 + k, "%s%s修桥铺路，商旅称便" % [str(n["org"]), nm], func() -> void: _pw_pros(r, "shang", 1, 1)])
		"wander":
			var to := rng.randi_range(0, 8)
			if to != r:
				opts.append([0.6 + a, "%s%s离开%s，往%s去了" % [str(n["role"]), nm, rn, reg_name(to)], func() -> void: _travel(n, to)])
			opts.append([b * (1.0 - k) + 0.1, "%s%s在%s酒肆与人斗殴" % [str(n["role"]), nm, rn], func() -> void: pass])
			opts.append([k, "%s%s在%s路见不平，救下一车百姓" % [str(n["role"]), nm, rn], func() -> void: w().act("region.prosperity", {"r": r, "delta": 1}, "rules")])
		"cult":
			var F: String = str(n["org"])
			opts.append([0.4 + a, "%s%s%s闭关参悟，修为又进一层" % [F, str(n["role"]), nm], func() -> void: n["lvl"] = mini(12, int(n["lvl"]) + 1)])
			opts.append([p * b, "%s%s%s下山到%s，凡人武者望风而拜" % [F, str(n["role"]), nm, rn], func() -> void: _pw(r, "wu", -1)])
	if opts.is_empty():
		return
	var tot := 0.0
	for o in opts:
		tot += float(o[0])
	var x := rng.randf() * tot
	for o in opts:
		x -= float(o[0])
		if x <= 0.0:
			(o[2] as Callable).call()
			note(str(o[1]) + "。", r, rng.randf() < 0.35)
			n["last"] = float(w().W["d"])
			return


func _pw(r: int, k: String, delta: int) -> void:
	var p: Dictionary = st()["pw"][str(r)][k]
	p["pow"] = clampi(int(p["pow"]) + delta, 5, 100)


func _pw2(r: int, k1: String, d1: int, k2: String, d2: int) -> void:
	_pw(r, k1, d1)
	_pw(r, k2, d2)


func _pw_pros(r: int, k: String, d: int, pros: int) -> void:
	_pw(r, k, d)
	w().act("region.prosperity", {"r": r, "delta": pros}, "rules")


func _travel(n: Dictionary, to: int) -> void:
	n["go"] = to
	n["gt"] = 0.0


func _fav(n: Dictionary, delta: int) -> void:
	n["fav"] = clampi(int(n["fav"]) + delta, -100, 100)
	# 掌事人的好恶带动他那一方势力（一半）
	var k := str(n.get("kind", ""))
	if k in ["gov", "wu", "biao", "shang"]:
		var p: Dictionary = st()["pw"][str(int(n["r"]))][k]
		p["fav"] = clampi(int(p["fav"]) + int(round(float(delta) * 0.5)), -100, 100)


# ---------------- v104：凡间供奉 ----------------

const TRIB_K := 0.2               # 每方势力每日供奉 = 势 × 好感% × TRIB_K
const UNREST := -30               # 四方平均好感低于此：不交供奉，州中不宁（繁荣 -1/日）

## 某州今日应交的供奉（本宗领地才有）；返回 {stone, unrest, parts:[[org, amt]]}
func tribute_of(r: int) -> Dictionary:
	var out := {"stone": 0, "unrest": false, "parts": []}
	if not WorldCore.is_player(w().W["regions"][r]["own"]):
		return out
	var pw: Dictionary = st()["pw"].get(str(r), {})
	var tot := 0.0
	var fav_sum := 0
	for k in ["gov", "wu", "biao", "shang"]:
		if not pw.has(k):
			continue
		var p: Dictionary = pw[k]
		fav_sum += int(p["fav"])
		var amt := float(p["pow"]) * float(maxi(0, int(p["fav"]))) / 100.0 * TRIB_K
		if WorldState.truth(w().W["regions"][r]["war"]):
			amt *= 0.5
		(out["parts"] as Array).append([str(p["org"]), int(round(amt))])
		tot += amt
	if float(fav_sum) / 4.0 < float(UNREST):
		out["unrest"] = true
		return out
	if mojie_at() == r:
		(out["parts"] as Array).append(["魔劫肆虐", 0])
		return out
	out["stone"] = int(round(tot * pop_k(r) * (1.0 + 0.5 * float(palace_lvl(r)))))
	return out


func pay_tribute() -> void:
	var S: Dictionary = rt.state
	var total := 0
	for r in w().W["regions"].size():
		var t := tribute_of(r)
		if bool(t["unrest"]):
			w().act("region.prosperity", {"r": r, "delta": -1}, "rules")
			if rng.randf() < 0.25:
				note("%s凡间四方怨声载道，拒交仙门供奉。" % reg_name(r), r)
			continue
		total += int(t["stone"])
	total += branch_daily()
	# v114：与仓储上限一致（原来没乘仙阶加成，登阶后供奉仍按旧上限截断）
	var cap := int(rt.sim.res_cap("stone")) - int(S["res"]["stone"])
	var raw := total
	total = clampi(total, 0, maxi(0, cap))
	# v107：库满装不下的供奉折成声望（5 灵石 1 点），不再白白浪费
	var over := raw - total
	st()["trib_over"] = over
	if over >= 5:
		w().act("player.res", {"res": "rep", "amt": over / 5}, "rules")
	# 州仙宫：每座每级每日声望 +10
	var prep := 0
	for k in palaces():
		prep += 10 * int(palaces()[k])
	if prep > 0:
		w().act("player.res", {"res": "rep", "amt": prep}, "rules")
	st()["trib"] = total
	st()["trib_sum"] = int(st().get("trib_sum", 0)) + total
	if total > 0:
		w().act("player.res", {"res": "stone", "amt": total}, "rules")


# ---------------- 找上门的事件 ----------------

## 按性格与天道人格挑一个人、一种事，排进待办事件。返回是否排上
func knock() -> bool:
	var per := persona()
	var cand: Array = []   # [权重, 事件 id, npc]
	var W: Dictionary = w().W
	for id in st()["npcs"]:
		var n: Dictionary = st()["npcs"][id]
		if int(n.get("go", -1)) >= 0:
			continue
		var b := val(n, "b")
		var g := val(n, "g")
		var k := val(n, "k")
		var a := val(n, "a")
		var p := val(n, "p")
		var r := int(n["r"])
		var own: Variant = W["regions"][r]["own"]
		var mine := WorldCore.is_player(own)
		match str(n["kind"]):
			"wander":
				cand.append([a * (1.2 if per == "cibei" else 0.8) * pop_k(r), "rm_seek", n])
				cand.append([b * p * (1.4 if per == "jieshu" else 0.8), "rm_challenge", n])
			"wu", "biao":
				cand.append([b * p * (1.3 if per == "jieshu" else 0.7), "rm_challenge", n])
				cand.append([a * 0.4 * pop_k(r), "rm_seek", n])
				cand.append([(0.5 + float(W["regions"][r].get("danger", 1)) * 0.0) * (1.4 if per == "jieshu" else 0.8) * 0.5, "rm_beast", n])
			"gov":
				cand.append([(0.9 if mine else 0.25) * (0.5 + k) * (1.3 if per == "cibei" else 0.9), "rm_tribute", n])
				cand.append([(0.4 + 0.2 * float(w().defs["REG"][r]["danger"])) * (1.5 if per == "jieshu" else 0.8), "rm_beast", n])
				cand.append([0.35 * (1.0 - k + 0.3), "rm_feud", n])
			"shang":
				cand.append([g * (1.0 if per != "jieshu" else 0.6), "rm_trade", n])
				cand.append([(0.6 if mine else 0.15) * k, "rm_tribute", n])
			"cult":
				if bool(W["fac"][int(n["f"])].get("alive", false)):
					cand.append([0.55 * (0.5 + p + b * 0.5) * (1.3 if per == "jieshu" else 0.9), "rm_cult", n])
	var tot := 0.0
	for c in cand:
		tot += float(c[0])
	if tot <= 0.0:
		return false
	var x := rng.randf() * tot
	var pick: Array = cand[cand.size() - 1]
	for c in cand:
		x -= float(c[0])
		if x <= 0.0:
			pick = c
			break
	return queue(str(pick[1]), pick[2])


func ensure_defs() -> void:
	var ed: Dictionary = w().event_defs
	for id in KNOCK:
		if not ed.has(id):
			ed[id] = {"k": KNOCK[id]["k"], "t": str(KNOCK[id]["t"]), "chain": false, "sys": true}


## 排进待办事件（事件文字由 build_body 按人物性格写）
func queue(id: String, n: Dictionary) -> bool:
	if not KNOCK.has(id):
		return false
	ensure_defs()
	var data := {"npc": str(n["id"]), "r": int(n["r"])}
	if id == "rm_feud":
		var other := _rival(n)
		if other.is_empty():
			return false
		data["o"] = str(other["id"])
	if id == "rm_trade":
		var goods: Array = w().defs["GK"]
		data["g"] = str(goods[rng.randi_range(0, goods.size() - 1)])
		data["q"] = rng.randi_range(4, 10)
	if id == "rm_challenge":
		data["win"] = rng.randf()
	var ev: Dictionary = w().queue_event(id, data)
	if ev.is_empty():
		return false
	last_knock = id
	n["last"] = float(w().W["d"])
	_narrate(ev, n)
	return true


func _rival(n: Dictionary) -> Dictionary:
	for k in ["biao", "wu", "shang"]:
		var id := "m%d%s" % [int(n["r"]), k]
		if id != str(n["id"]) and st()["npcs"].has(id):
			return st()["npcs"][id]
	return {}


## 人物说话：按性格的口吻
func voice(n: Dictionary) -> String:
	var t: Dictionary = TRAITS.get(str((n["tr"] as Array)[0]), {})
	return str(t.get("say", ""))


func opt(label: String, acts: Array, hook: Dictionary = {}, need: Variant = null) -> Dictionary:
	var c := {"l": label, "a": acts, "hook": "rm", "rm": hook}
	if need != null:
		c["need"] = need
	return c


## 事件正文与选项（WorldVisits.build_body 遇到 rm_ 开头的事件交给这里）
func build_body(id: String, data: Dictionary) -> Dictionary:
	var n := npc(str(data.get("npc", "")))
	if n.is_empty():
		return {"txt": "（来人已离去）", "ch": [opt("知道了", [])], "data": data}
	var r := int(data.get("r", n["r"]))
	var rn := reg_name(r)
	var who := full_name(n)
	var at := who_at(n, r)
	var tt := traits_text(n)
	var vo := voice(n)
	var txt := ""
	var ch: Array = []
	var nid := str(n["id"])
	match id:
		"rm_seek":
			txt = "%s（%s）跋涉万里来到山门外，%s道：「久闻仙门大名，愿入门下，执帚洒扫亦无怨。」" % [at, tt, vo]
			ch = [opt("收入门下（新弟子入门，带着他的性格）", [["disciple.recruit", {"realm": 0}]], {"npc": nid, "join": true}),
				opt("赐一枚灵丹，劝他回去好生习武（-2 灵丹）", [["player.res", {"res": "pill", "amt": -2}], ["player.res", {"res": "rep", "amt": 10}]], {"npc": nid, "fav": 15}, {"pill": 2}),
				opt("拒之门外", [], {"npc": nid, "fav": -12})]
		"rm_challenge":
			var proud := val(n, "p") > 0.6
			txt = "%s（%s）独身闯到山门前，%s道：「%s」" % [at, tt, vo, "听说仙门弟子个个了得，今日倒要领教！" if proud else "久仰仙门武学，斗胆求教一二。"]
			var win := float(data.get("win", 0.5)) < clampf(0.45 + float(w().player_power()) / 400.0 - float(n["lvl"]) * 0.03, 0.2, 0.9)
			ch = [opt("派弟子下场切磋", [["disciple.xp", {"n": 1, "pct": 0.12}]] + ([["player.res", {"res": "rep", "amt": 25}]] if win else [["player.res", {"res": "rep", "amt": -10}]]),
					{"npc": nid, "fav": 10 if win else -5, "say": ("弟子三招之内制住来人，%s心服口服。" if win else "来人技高一筹，%s扬长而去。") % str(n["n"])}),
				opt("以礼相待，奉茶送客（-60 灵石）", [["player.res", {"res": "stone", "amt": -60}]], {"npc": nid, "fav": 12}, {"stone": 60}),
				opt("护山大阵驱逐", [["player.res", {"res": "rep", "amt": 5}]], {"npc": nid, "fav": -15})]
		"rm_tribute":
			var amt := 60 + int(st()["pw"][str(r)][str(n["kind"])]["pow"]) * 2 if st()["pw"][str(r)].has(str(n["kind"])) else 100
			txt = "%s（%s）率众送来供奉 %d 灵石，%s道：「仙门庇佑一方，%s百姓感念。」" % [at, tt, amt, vo, rn]
			ch = [opt("收下供奉（+%d 灵石）" % amt, [["player.res", {"res": "stone", "amt": amt}]], {"npc": nid, "fav": 3}),
				opt("免了今年供奉，回赠符箓（声望 +15）", [["player.res", {"res": "rep", "amt": 15}]], {"npc": nid, "fav": 18, "pw": [r, str(n["kind"]), 3]})]
		"rm_beast":
			txt = "%s山中妖兽下山，连毁三村（州中人口 %.1f 万）。%s（%s）冒死赶来求援，%s道：「凡人刀剑伤不得妖物，求仙长救命！」" % [rn, pop(r), at, tt, "咬牙" if val(n, "p") > 0.6 else "颤声"]
			ch = [opt("派弟子下山除妖（弟子受历练，可能负伤；声望 +40）", [["disciple.xp", {"n": 2, "pct": 0.15}], ["disciple.injure", {"n": 1, "days": 2}], ["player.res", {"res": "rep", "amt": 40}], ["region.prosperity", {"r": r, "delta": 3}]], {"npc": nid, "fav": 22, "regfav": 6}),
				opt("赠驱妖符箓（-100 灵石）", [["player.res", {"res": "stone", "amt": -100}], ["region.prosperity", {"r": r, "delta": 1}]], {"npc": nid, "fav": 8, "pop": [r, -pop(r) * 0.01]}, {"stone": 100}),
				opt("凡间之事，与仙门无涉（州中人口折损）", [["region.prosperity", {"r": r, "delta": -4}]], {"npc": nid, "fav": -14, "regfav": -4, "pop": [r, -pop(r) * 0.03]})]
		"rm_trade":
			var g := str(data.get("g", "herb"))
			var q := int(data.get("q", 6))
			var GD: Dictionary = w().defs["GOODS"][g]
			var greed := val(n, "g")
			var cost := int(round(float(w().price(4, g)) * float(q) * lerpf(0.7, 1.05, greed)))
			txt = "%s（%s）带来一批%s×%d，%s道：「仙门要的好货，%d 灵石全数奉上%s。」" % [at, tt, str(GD["n"]), q, vo, cost, "，货真价实" if greed < 0.6 else "，过了这村可没这店"]
			var acts: Array = [["player.res", {"res": "stone", "amt": -cost}]]
			if GD.get("res", false) and str(g) in ["herb", "wood", "pill"]:
				acts.append(["player.res", {"res": g, "amt": q}])
			else:
				acts.append(["player.inv", {"good": g, "amt": q}])
			ch = [opt("买下（-%d 灵石）" % cost, acts, {"npc": nid, "fav": 6, "pw": [r, "shang", 2]}, {"stone": cost}),
				opt("不要了", [], {"npc": nid, "fav": -3})]
		"rm_feud":
			var o := npc(str(data.get("o", "")))
			var on := full_name(o) if not o.is_empty() else "对头"
			txt = "%s（%s）与%s结下死仇，两家弟子当街械斗。%s上山求仙门主持公道。" % [at, tt, on, str(n["n"])]
			ch = [opt("出面调停（声望 +10）", [["player.res", {"res": "rep", "amt": 10}]], {"npc": nid, "fav": 8, "o": str(data.get("o", "")), "ofav": 8}),
				opt("替%s出头" % str(n["n"]), [], {"npc": nid, "fav": 22, "o": str(data.get("o", "")), "ofav": -22}),
				opt("凡人恩怨，各安天命", [], {"npc": nid, "fav": -6})]
		"rm_cult":
			var f := int(n["f"])
			var p := val(n, "p")
			var kk := val(n, "k")
			if p > 0.65:
				txt = "%s（%s）御剑而来，%s道：「贵宗新起，不知斤两，%s特来讨教。」" % [who, tt, vo, str(n["n"])]
				ch = [opt("派最强的弟子应战", [["disciple.xp", {"n": 1, "pct": 0.2}], ["player.res", {"res": "rep", "amt": 20}], ["faction.relation", {"a": f, "b": "P", "delta": -3}]], {"npc": nid, "fav": 6}),
					opt("以茶代战，论道一番", [["faction.relation", {"a": f, "b": "P", "delta": 4}]], {"npc": nid, "fav": 4})]
			elif kk > 0.6:
				txt = "%s（%s）携礼来访，%s道：「两派比邻，理当常来常往。」" % [who, tt, vo]
				ch = [opt("收下礼物，回赠灵茶（灵丹 +3）", [["player.res", {"res": "pill", "amt": 3}], ["faction.relation", {"a": f, "b": "P", "delta": 6}]], {"npc": nid, "fav": 10}),
					opt("婉拒", [], {"npc": nid, "fav": -4})]
			else:
				txt = "%s（%s）路过山门，%s四下张望，似在打探本宗虚实。" % [who, tt, vo]
				ch = [opt("请他进来喝茶，看住他（-40 灵石）", [["player.res", {"res": "stone", "amt": -40}]], {"npc": nid, "fav": 5}, {"stone": 40}),
					opt("下逐客令", [["faction.relation", {"a": f, "b": "P", "delta": -5}]], {"npc": nid, "fav": -10})]
	return {"txt": txt, "ch": ch, "data": data}


## 选项生效后的人事变化（resolve_event 的 hook "rm"）
func apply(c: Dictionary, data: Dictionary) -> void:
	var h: Dictionary = c.get("rm", {})
	var n := npc(str(h.get("npc", data.get("npc", ""))))
	if n.is_empty():
		return
	if h.has("fav"):
		_fav(n, int(h["fav"]))
	if h.has("o"):
		var o := npc(str(h["o"]))
		if not o.is_empty():
			_fav(o, int(h.get("ofav", 0)))
	if h.has("pw"):
		var pv: Array = h["pw"]
		if st()["pw"][str(int(pv[0]))].has(str(pv[1])):
			_pw(int(pv[0]), str(pv[1]), int(pv[2]))
	if h.has("regfav"):
		for k in ["gov", "wu", "biao", "shang"]:
			var p: Dictionary = st()["pw"][str(int(n["r"]))][k]
			p["fav"] = clampi(int(p["fav"]) + int(h["regfav"]), -100, 100)
	if h.has("say"):
		note(str(h["say"]))
	if h.has("pop"):
		var pp: Array = h["pop"]
		add_pop(int(pp[0]), float(pp[1]))
		# 妖兽毁村：人口折损越重，烧的屋越多
		if float(pp[1]) < 0.0:
			add_ruin(int(pp[0]), clampf(-float(pp[1]) / maxf(pop(int(pp[0])), 1.0) * 5.0, 0.03, 0.2))
	if bool(h.get("join", false)):
		# 新弟子就是这位求仙者：改名、记下出身与性格；江湖上换一个人顶他的位置
		var ds: Array = rt.state["disciples"]
		if not ds.is_empty():
			var d: Dictionary = ds[ds.size() - 1]
			d["name"] = str(n["n"])
			d["from"] = int(n["r"])
			var pr: Dictionary = w().profile(d)
			pr["p"] = traits_text(n)
			pr["o"] = reg_name(int(n["r"])) + ("江湖" if str(n["kind"]) == "wander" else str(n["org"])) + str(n["role"])
			w().history(d, "离开%s，拜入浮空仙门" % reg_name(int(n["r"])))
			note("%s的%s%s拜入浮空仙门。" % [reg_name(int(n["r"])), str(n["role"]), str(n["n"])])
		var used := {}
		for id in st()["npcs"]:
			used[str(st()["npcs"][id]["n"])] = true
		var r2 := RandomNumberGenerator.new()
		r2.seed = int(st()["n"]) * 31 + 7
		st()["npcs"][str(n["id"])] = _make(r2, used, str(n["id"]), str(n["role"]), str(n["org"]), str(n["cls"]), int(n["r"]), int(n["f"]), str(n["kind"]))


## 云端天道开着时，让模型按人物性格重写事件文字（不改选项和数值）
func _narrate(ev: Dictionary, n: Dictionary) -> void:
	var ai: AiController = rt.ai
	if ai == null or not ai.is_ready() or not ai.can("npc"):
		return
	var sys := "#task=npc_event\n你是修仙沙盒游戏《浮空仙门》的天道说书人。把下面这件找上浮空仙门的事改写得更生动，符合人物身份与性格，半文半白，≤90字，保留事情本身和人物原话的意思，不要增加任何资源数字或新条件。只输出 JSON：{\"text\":\"…\"}"
	var user := "人物：%s，%s，性格%s。\n原文：%s" % [full_name(n), "凡人" if str(n["cls"]) == "凡" else ("武者" if str(n["cls"]) == "武" else "修士"), traits_text(n), str(ev.get("txt", ""))]
	var r: Dictionary = await ai.call_json([{"role": "system", "content": sys}, {"role": "user", "content": user}], {"maxTokens": 260},
		func(o: Dictionary) -> bool: return o.has("text") and str(o["text"]).length() >= 8)
	if not r.get("ok", false):
		return
	var text := AiController.clip(str(r["o"]["text"]), 140)
	for e in w().W["evq"]:
		if int(e["uid"]) == int(ev["uid"]):
			e["txt"] = text
			if w().bodies.has(int(ev["uid"])):
				w().bodies[int(ev["uid"])]["txt"] = text
			narrated += 1


# ---------------- 给画面和界面用 ----------------

## 正在赶路的人：[{n, from, to, t}]
func travelers() -> Array:
	var out: Array = []
	for id in st()["npcs"]:
		var n: Dictionary = st()["npcs"][id]
		if int(n.get("go", -1)) >= 0:
			out.append({"n": n, "from": int(n["r"]), "to": int(n["go"]), "t": clampf(float(n.get("gt", 0.0)) / 1.5, 0.0, 1.0)})
	return out


## 待办里找上门的人物（画面：候在山门外）
func knocking() -> Array:
	var out: Array = []
	for e in w().W["evq"]:
		if str(e.get("id", "")).begins_with("rm_"):
			var n := npc(str((e.get("data", {}) as Dictionary).get("npc", "")))
			if not n.is_empty():
				out.append({"n": n, "ev": str(e["id"]), "uid": int(e["uid"])})
	return out
