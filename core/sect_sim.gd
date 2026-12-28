class_name SectSim
extends RefCounted
## 宗门每秒循环（对应 game.js 的 simTick + edictTick + SC.tick + XF.sim 灵潮 + checkAch + dayTick）。
## 与 JS 逐条对照移植：同样的遍历顺序、同样的随机数调用次序，便于用 mulberry32 做逐位对照。
## 画面相关（网格、特效、提示条、弹窗）不在这里；随机事件只记录事件 id，等待玩家选择的结果留给 2e。

const XP_NEED := [12.0, 40.0, 150.0, 400.0, 1000.0, 2400.0]
const PILL_NEED := [0.0, 1.0, 2.0, 3.0, 5.0, 10.0]
const QI_NEED := [0.0, 8.0, 40.0, 120.0, 400.0, 1200.0]
const REP_GAIN := [5.0, 15.0, 40.0, 100.0, 250.0, 600.0]
const BREAK_P := [0.95, 0.85, 0.7, 0.55, 0.4, 0.3]
const FAIL_XP := 0.4
const SECL_T := 24.0
const REALM_TOP := 5
const RECIPES := [{"pill": 0.25, "herb": 0.4, "stone": 0.0, "qi": 0.0}, {"pill": 0.10, "herb": 0.4, "stone": 0.3, "qi": 1.2}, {"pill": 0.10, "herb": 0.4, "stone": 0.5, "qi": 0.0}]
const SECT := [null, {"rep": 0.0, "cap": 6}, {"rep": 60.0, "cost": {"stone": 300.0, "wood": 120.0}, "cap": 8},
	{"rep": 300.0, "cost": {"stone": 1000.0, "wood": 400.0, "pill": 10.0}, "cap": 10},
	{"rep": 900.0, "cost": {"stone": 3000.0, "wood": 1200.0, "pill": 40.0}, "cap": 12},
	{"rep": 2400.0, "cost": {"stone": 8000.0, "wood": 3000.0, "pill": 120.0}, "cap": 15}]
const ROOT_IDS := ["jin", "mu", "shui", "huo", "tu", "yi"]
const RCULT := [0.85, 1.0, 1.25, 1.6]
const ZONES := [["hall", "shanmen", "bell", "lingguan", "merit", "law"], ["field", "wood", "mine", "dorm", "market"],
	["alchemy", "forge", "crystal", "beast"], ["train", "library", "chuangong", "cave", "array", "corridor", "arena"],
	["ancestor", "mystic", "pond", "tele"]]
const WX_POOL := ["clear", "clear", "mist", "rain", "snow", "storm"]
## v73：天气轮换间隔（秒）。原版 45 秒一换太频繁；抽签池与概率不变，只是每种天气持续更久（期望占比不变）。
## 三.js 对照测试（JS_COMPAT）仍按 45。
const WX_EVERY := 150
const MAXLVL := 5
const ISLE_COST := [0, 600, 1500, 3500, 8000]
const ISLE_REP := [0, 150, 600, 1600, 3500]


## v101：各岛地貌（IslandGen.THEMES）：主峰青草，剑隐山岩，丹霞红土，观星霜雪，云栈竹翠；石柱峰依次花海、湖泽、金秋……
const ISLE_THEMES := [0, 1, 2, 3, 4, 5, 6, 7, 4, 2, 3, 1, 5]


static func isle_theme(i: int) -> int:
	return ISLE_THEMES[i % ISLE_THEMES.size()]


## 开辟第 i 座峰的 [灵石, 声望]（原五峰按旧价；v89 石柱峰的价写在 islands 里）
static func isle_price(i: int) -> Array:
	if i < ISLE_COST.size():
		return [ISLE_COST[i], ISLE_REP[i]]
	var isl: Dictionary = load_data()["islands"][i]
	return [int(isl.get("cost", 99999)), int(isl.get("rep", 99999))]

var B: Dictionary
var tile_isl: Dictionary = {}       # Vector2i -> 岛序号
var zones: Array = []               # 每岛的增益建筑（ZONES + v89 石柱峰）
var isl_tiles: Array = []           # 每岛的地块列表
var S: Dictionary
var rng: Mulberry32
var rng_n := 0
var event_payloads: Array = []
var orb_payloads: Array = []
var payload_id := 1
var events: Array = []              # [tickN, 事件 id]


static var _data_cache: Dictionary = {}


## v31：静态数据只解析一次（原来每次调用都从磁盘读 + 解析 JSON，HUD 每 0.5 秒调好几次）。数据只读，调用方不得修改。
static func load_data(path := "res://data/sect_data.json") -> Dictionary:
	# v76：五座峰外扩一圈地块（主峰 3 格、其余 2 格），岛更大；三.js 对照测试（JS_COMPAT）仍用原始地块
	var key := path + ("|js" if WorldExtended.JS_COMPAT else "|v76")
	if not _data_cache.has(key):
		var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
		if not WorldExtended.JS_COMPAT and d.has("tiles"):
			d["tiles"] = grow_tiles(d["tiles"])
			# v89：近圈石柱峰作为可开辟的峰（序号 5 起），owner 2026-12-23 批准
			for e in SectPeaks.extra_islands(d):
				var id: int = d["islands"].size()
				d["islands"].append({"id": id, "name": e["name"], "cx": e["cx"], "cz": e["cz"], "pillar": true, "zone": e["zone"], "cost": e["cost"], "rep": e["rep"]})
				var tl: Array = []
				for t in e["tiles"]:
					tl.append(Vector2i(int(t[0]), int(t[1])))
				# v101：峰更大后外沿偶有格心落在岛面外的拐角格，按实际岛面筛掉
				for m in prune_cover(tl, [], 11.0 + id * 5.0):
					d["tiles"].append([m.x, m.y, id])
		_data_cache[key] = d
	return _data_cache[key]


## v101：tiles（Vector2i）里格心落在实际岛面（IslandGen 抹圆抖动后）之外的格去掉；keep 里的格不动
static func prune_cover(tiles: Array, keep: Array, seed: float) -> Array:
	var cur: Array = tiles.duplicate()
	var kp := {}
	for k in keep:
		kp[k] = true
	for it in 4:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var tris: PackedVector3Array = IslandGen.build_into(st, cur, seed)["top_tris"]
		var out: Array = []
		for m in cur:
			if kp.has(m) or IslandGen.ground_at(tris, m.x * 2.0, m.y * 2.0) != -INF:
				out.append(m)
		if out.size() == cur.size():
			return out
		cur = out
	return cur


const GROW_R := [9, 7, 7, 7, 7]   # v86b：主峰外扩 9 格、其余 4 格（owner 2026-12-22 批准扩大宗门）；v101 其余四峰 7 格（owner 2026-12-26：每个浮岛要够大）
const GROW_GAP := 6.0
static var _orig_cache: Dictionary = {}


static func orig_has(tiles: Array, m: Vector2i) -> bool:
	if _orig_cache.is_empty():
		for t in tiles:
			_orig_cache[Vector2i(int(t[0]), int(t[1]))] = true
	return _orig_cache.has(m)


## 每座峰向外长 GROW_R 格；新格归最近的峰，离别的峰原始地块不足 GROW_GAP 格的不要（留出桥的空当）；外圈按噪声参差。
static func grow_tiles(tiles: Array) -> Array:
	var by: Dictionary = {}
	var taken: Dictionary = {}
	for t in tiles:
		var i := int(t[2])
		if not by.has(i):
			by[i] = []
		by[i].append(Vector2i(int(t[0]), int(t[1])))
		taken[Vector2i(int(t[0]), int(t[1]))] = i
	var out: Array = tiles.duplicate(true)
	var cand: Dictionary = {}   # Vector2i -> [island, dist]
	for i in by:
		var R: int = GROW_R[mini(int(i), GROW_R.size() - 1)]
		for k in by[i]:
			for dx in range(-R, R + 1):
				for dz in range(-R, R + 1):
					var m := Vector2i(k.x + dx, k.y + dz)
					if taken.has(m):
						continue
					var dd := sqrt(float(dx * dx + dz * dz))
					if dd > float(R) + 0.3:
						continue
					if not cand.has(m) or float(cand[m][1]) > dd:
						cand[m] = [int(i), dd]
	var valid: Dictionary = {}
	var keys := cand.keys()
	keys.sort_custom(func(a, b): return a.x < b.x or (a.x == b.x and a.y < b.y))
	for m in keys:
		var i: int = cand[m][0]
		var dd: float = cand[m][1]
		var ok := true
		for j in by:
			if int(j) == i:
				continue
			for k in by[j]:
				if absf(k.x - m.x) < GROW_GAP and absf(k.y - m.y) < GROW_GAP and Vector2(k - m).length() < GROW_GAP:
					ok = false
					break
			if not ok:
				break
		if not ok:
			continue
		valid[m] = i
		if dd > 1.5 and IslandGen.h2(m.x, m.y, 7.0) > 0.72:
			continue
		taken[m] = i
	# v86b：外扩更大后，两座峰新长的格子可能互相挨近；离别的峰不足 3 格的新格都去掉（留出桥的空当）
	var near: Array = []
	for m in taken:
		if orig_has(tiles, m):
			continue
		for dx in range(-2, 3):
			for dz in range(-2, 3):
				var k: Vector2i = m + Vector2i(dx, dz)
				if taken.has(k) and taken[k] != taken[m] and Vector2(dx, dz).length() < 3.0:
					near.append(m)
	for m in near:
		taken.erase(m)
	# 修边：去掉孤尖和一格宽的细条（崖边抹圆后格心会落在岛外）；三面被围的凹口补齐
	var orth := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
	var orig := {}
	for t in tiles:
		orig[Vector2i(int(t[0]), int(t[1]))] = true
	for it in 4:
		var drop: Array = []
		var add: Array = []
		for m in taken:
			if orig.has(m):
				continue
			var hit: Array = []
			for o in orth:
				hit.append(taken.get(m + o, -1) == taken[m])
			var nb := hit.count(true)
			# 孤尖（≤1 面）或一格宽的细条（只有相对两面）去掉；拐角（相邻两面）保留
			if nb <= 1 or (nb == 2 and ((hit[0] and hit[1]) or (hit[2] and hit[3]))):
				drop.append(m)
		for m in drop:
			taken.erase(m)
		for m in valid:
			if taken.has(m):
				continue
			var i2: int = valid[m]
			var nb2 := 0
			for o in orth:
				if taken.get(m + o, -1) == i2:
					nb2 += 1
			if nb2 >= 3 and not drop.has(m):
				add.append([m, i2])
		for e in add:
			taken[e[0]] = e[1]
		if drop.is_empty() and add.is_empty():
			break
	# 崖边抹圆 + 抖动后，个别外凸拐角格的格心会落到岛面外：按实际岛面三角形再筛一遍（只查新长出的拐角格）
	for it in 2:
		var isl: Dictionary = {}
		for m in taken:
			var ii: int = taken[m]
			if not isl.has(ii):
				isl[ii] = []
			isl[ii].append(m)
		var gone := 0
		for ii in isl:
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			var tris: PackedVector3Array = IslandGen.build_into(st, isl[ii], 11.0 + ii * 5.0)["top_tris"]
			for m in isl[ii]:
				if orig.has(m):
					continue
				var nb := 0
				for o in orth:
					if taken.get(m + o, -1) == ii:
						nb += 1
				if nb >= 4:
					continue
				if IslandGen.ground_at(tris, m.x * 2.0, m.y * 2.0) == -INF:
					taken.erase(m)
					gone += 1
		if gone == 0:
			break
	var keys2 := taken.keys()
	keys2.sort_custom(func(a, b): return a.x < b.x or (a.x == b.x and a.y < b.y))
	for m in keys2:
		if not orig.has(m):
			out.append([m.x, m.y, int(taken[m])])
	return out


func _init(state: Dictionary, seed: int, data: Dictionary) -> void:
	S = state
	B = data["B"]
	for i in data["islands"].size():
		isl_tiles.append([])
	for t in data["tiles"]:
		var k := Vector2i(int(t[0]), int(t[1]))
		tile_isl[k] = int(t[2])
		isl_tiles[int(t[2])].append(k)
	# v101：升阶扩岛新长出的地块（存档里）
	for t in S.get("xt", []):
		var k := Vector2i(int(t[0]), int(t[1]))
		if tile_isl.has(k) or int(t[2]) >= isl_tiles.size():
			continue
		tile_isl[k] = int(t[2])
		isl_tiles[int(t[2])].append(k)
	for isl in data["islands"]:
		zones.append(isl.get("zone", ZONES[int(isl["id"])] if int(isl["id"]) < ZONES.size() else []))
	# v89：旧存档只有五座峰的开辟状态，补齐新加的石柱峰（未开辟）
	if S.has("owned") and S["owned"] is Array:
		while S["owned"].size() < data["islands"].size():
			S["owned"].append(false)
	rng = Mulberry32.new(seed)
	for k in ["_tide", "_tideMul", "_orbs"]:
		assert(S.has(k), "运行时字段缺失：" + k)


func rnd() -> float:
	rng_n += 1
	return rng.next()


static func jround(x: float) -> float:
	return floor(x + 0.5)


static func mult(l: float) -> float:
	return 1.0 + 0.75 * (l - 1.0)


func bdef(b: Dictionary) -> Dictionary:
	return B[b["type"]]


func isl_of(b: Dictionary) -> int:
	return tile_isl.get(Vector2i(int(b["x"]), int(b["z"])), 0)


func cnt(t: String) -> int:
	var n := 0
	for b in S["buildings"]:
		if b["type"] == t:
			n += 1
	return n


func zone_mul(b: Dictionary) -> float:
	var i := isl_of(b)
	return 1.2 if i < zones.size() and b["type"] in zones[i] else 1.0


func lord_of(i: int) -> bool:
	for d in S["disciples"]:
		if int(d["peak"]) == i and int(d["rank"]) >= 2:
			return true
	return false


func b_mul(b: Dictionary) -> float:
	return zone_mul(b) * (1.15 if lord_of(isl_of(b)) else 1.0)


func _ctr(b: Dictionary) -> Vector2:
	var s := float(bdef(b).get("s", 1))
	return Vector2(float(b["x"]) + s / 2.0, float(b["z"]) + s / 2.0)


## 主峰中轴（SC.axis）
func axis() -> Dictionary:
	var r := {"score": 0, "full": false}
	var m: Array = S["buildings"].filter(func(b): return isl_of(b) == 0)
	var h: Variant = null
	for b in m:
		if b["type"] == "hall":
			h = b
			break
	if h == null:
		return r
	var hc := _ctr(h)
	if absf(hc.x) > 1.01:
		return r
	var on := func(t: String, test: Callable) -> bool:
		for b in m:
			if b["type"] == t:
				var c := _ctr(b)
				if absf(c.x) <= 1.01 and test.call(c):
					return true
		return false
	var lgz := hc.y
	for b in m:
		if b["type"] == "lingguan":
			lgz = _ctr(b).y
			break
	var lingguan := 1 if on.call("lingguan", func(c): return c.y > hc.y + 1.0) else 0
	var shanmen := 1 if on.call("shanmen", func(c): return c.y > hc.y + 1.0 and c.y > lgz) else 0
	var library := 1 if on.call("library", func(c): return c.y < hc.y - 1.0) else 0
	var bl: Array = []
	for b in m:
		if b["type"] == "bell":
			bl.append(_ctr(b))
	var bell := 0
	for a in bl:
		if a.x < 0.0 and a.y > hc.y:
			for c in bl:
				if c.x > 0.0 and c.y > hc.y and absf(a.x + c.x) <= 1.01 and absf(a.y - c.y) <= 1.01:
					bell = 1
	r["score"] = shanmen + lingguan + library + bell
	r["full"] = r["score"] == 4
	return r


func pb_bonus(a: Dictionary) -> float:
	return a["score"] * 0.03 + (0.05 if a["full"] else 0.0)


func root_of(d: Dictionary) -> int:
	var h := int(floor(d["seed"] * 911.0))
	return 5 if h % 11 == 0 else h % 5


func affinity(d: Dictionary, root: Variant) -> float:
	var r := root_of(d)
	if r == 5:
		return 1.3
	return 1.5 if root != null and ROOT_IDS[r] == root else 1.0


func brk_bonus() -> float:
	var lv := 0.0
	for b in S["buildings"]:
		if b["type"] == "library":
			lv = maxf(lv, float(b["lvl"]))
	return lv * 0.06 + (0.12 if int(S["recipe"]) == 2 else 0.0) + (0.06 if S["wx"] == "storm" else 0.0)


func qi_cap() -> float:
	var c: float = 300.0 + 150.0 * float(S["level"])
	for b in S["buildings"]:
		var d := bdef(b)
		if d.has("qicap"):
			c += d["qicap"] * mult(b["lvl"])
	return jround(c)


func res_cap(k: String) -> float:
	var L: float = S["level"]
	var m := 1.0 if WorldExtended.JS_COMPAT else 1.0 + 0.2 * float(xj())
	match k:
		"stone": return (2000.0 + 2500.0 * L) * m
		"wood": return (1000.0 + 1000.0 * L) * m
		"herb": return (400.0 + 400.0 * L) * m
		"pill": return (100.0 + 150.0 * L) * m
	return INF


## v108：飞升后的九重仙阶。每重耗大半仓储与声望，仓储上限 +20%、全宗产出 +10%、镇压魔劫的战力 +15%
const XJ_MAX := 9


func xj() -> int:
	return int(S.get("xj", 0))


func xj_cost() -> Dictionary:
	var c := {}
	for k in ["stone", "wood", "herb"]:
		c[k] = floorf(res_cap(k) * 0.8)
	c["pill"] = floorf(res_cap("pill") * 0.6)
	return c


func xj_rep() -> float:
	return 10000.0 * float(xj() + 1)


func xj_block() -> String:
	if WorldExtended.JS_COMPAT:
		return "旧版规则下不可用"
	if not bool(S["ascended"]):
		return "举宗飞升后可登仙阶"
	if xj() >= XJ_MAX:
		return "九重仙阶已满"
	if float(S["rep"]) < xj_rep():
		return "声望不足"
	if not can_pay(xj_cost()):
		return "仓储不足"
	return ""


func xj_up() -> String:
	var why := xj_block()
	if why != "":
		return why
	pay(xj_cost())
	S["rep"] = float(S["rep"]) - xj_rep()
	S["xj"] = xj() + 1
	return ""


## v114：突破到某境界所需的宗门阶位（化神 4、渡劫 5，其余不限）
static func realm_gate(realm: int) -> int:
	return {4: 4, 5: 5}.get(realm, 0)


## v114：炼器房炼制法宝（后期灵药 / 灵木的日常出口）。hu 护山法宝：守御 +30（10 日）；zhen 镇魔法宝：10 日内镇压魔劫胜算 +15%
const FABAO := {"hu": {"n": "护山法宝", "d": "守御 +30，持续 10 日"}, "zhen": {"n": "镇魔法宝", "d": "10 日内镇压魔劫胜算 +15%"}}


func fabao_cost(kind: String) -> Dictionary:
	var k := float(S["level"]) * (1.0 + 0.5 * float(xj()))
	var c := {"herb": floorf(120.0 * k), "wood": floorf(120.0 * k)}
	if kind == "zhen":
		c["pill"] = floorf(10.0 * k)
	return c


func fabao_block(kind: String) -> String:
	if WorldExtended.JS_COMPAT:
		return "旧版规则下不可用"
	if not FABAO.has(kind):
		return "没有这种法宝"
	if cnt("forge") <= 0:
		return "需先建炼器房"
	if not can_pay(fabao_cost(kind)):
		return "灵药或灵木不足"
	return ""


func _nx() -> Variant:
	var l := int(S["level"]) + 1
	return SECT[l] if l < SECT.size() else null


func mkt_keep() -> float:
	var nx: Variant = _nx()
	return maxf(200.0, nx["cost"]["stone"] if nx != null and nx.has("cost") and S["rep"] >= nx["rep"] else 0.0)


func pill_reserve() -> float:
	var nx: Variant = _nx()
	if nx != null and nx.has("cost") and nx["cost"].has("pill") and S["rep"] >= nx["rep"]:
		return nx["cost"]["pill"]
	return 0.0


func edict_harmony() -> float:
	var isl := {}
	for b in S["buildings"]:
		isl[isl_of(b)] = 1
	return minf(1.0, 0.18 * isl.size() + 0.04 * axis()["score"] + (0.08 if S["disciples"].size() >= 6 else 0.0))


func set_wx(id: String, sec := 0.0) -> void:
	S["wx"] = id
	S["wxT"] = sec


func spawn_orb() -> void:
	var own: Array = []
	for i in S["owned"].size():
		if S["owned"][i]:
			own.append(i)
	if own.is_empty():
		return
	var isl: int = own[int(rnd() * own.size())]
	var occ := _occupied()
	var free := 0
	for k in isl_tiles[isl]:
		if not occ.has(k):
			free += 1
	if free == 0:
		return
	var tile_index := int(rnd() * free)
	var free_tiles: Array = isl_tiles[isl].filter(func(tile): return not occ.has(tile))
	orb_payloads.append({"uid": payload_id, "tile": free_tiles[tile_index], "ttl": 75.0})
	payload_id += 1
	S["_orbs"] += 1


var _occ_cache: Dictionary = {}
var _occ_n := -1


func _occupied() -> Dictionary:
	if _occ_n == S["buildings"].size():
		return _occ_cache
	_occ_cache = {}
	for b in S["buildings"]:
		var s := int(bdef(b).get("s", 1))
		for i in s:
			for j in s:
				_occ_cache[Vector2i(int(b["x"]) + i, int(b["z"]) + j)] = 1
	_occ_n = S["buildings"].size()
	return _occ_cache


func random_event() -> void:
	var pool := ["ausp", "beast", "wander", "realm", "merchant"]
	if S["level"] >= 2:
		pool.append("beast")
	if S["wx"] == "storm":
		pool.append("beast")
	var id: String = pool[int(rnd() * pool.size())]
	events.append([int(S["tickN"]), id])
	var payload := {"uid": payload_id, "id": id, "n": S["disciples"].size()}
	payload_id += 1
	if id == "ausp":
		payload["gold"] = 60 + int(jround(rnd() * 20)) * S["disciples"].size()
	elif id == "realm" and cnt("mystic") > 0:
		S["res"]["pill"] += 2.0 + int(rnd() * 5.0)
		return
	event_payloads.append(payload)


func day_tick(dt: float) -> void:
	S["t"] += dt / 90.0
	if S["t"] >= 1.0:
		S["t"] -= 1.0
		S["day"] += 1


func step() -> void:
	day_tick(1.0)
	sim_tick()
	edict_tick()


func sim_tick() -> void:
	exploration_tick()
	var act: Array = S["disciples"].filter(func(d): return not d.get("away", false))
	var n := act.size()
	var need := 0.0
	var slots := 0.0
	var boost := 0.0
	for b in S["buildings"]:
		var d := bdef(b)
		if d.has("prod") and d.has("workers"):
			need += d["workers"]
		if d.has("slots"):
			slots += d["slots"] + (b["lvl"] - 1.0)
		if d.has("boost"):
			boost += d["boost"] * mult(b["lvl"]) * zone_mul(b)
	var eff := minf(1.0, n / need) if need > 0.0 else 1.0
	var rate := {"stone": 0.0, "wood": 0.0, "pill": 0.0, "qi": 0.1 * S["level"], "herb": 0.0}
	var use := {"wood": 0.0, "herb": 0.0, "stone": 0.0}
	var tr := {"wood": 0.0, "pill": 0.0, "qi": 0.0}
	var tr_use := 0.0
	var tr_m := 0.0
	var wk: Array = S["disciples"].filter(func(d): return not d["secl"] and not d.get("away", false))
	var wi := 0
	for b in S["buildings"]:
		var d := bdef(b)
		var m: float = mult(b["lvl"]) * (eff if d.has("workers") else 1.0)
		var prod: Variant = d.get("prod")
		var us: Variant = d.get("use")
		if b["type"] == "alchemy":
			var rc: Dictionary = RECIPES[int(S["recipe"])]
			prod = {"pill": rc["pill"], "qi": rc["qi"]}
			us = {"herb": rc["herb"], "stone": rc["stone"]}
		if d.has("workers"):
			var sm := 0.0
			for q in int(d["workers"]):
				if wi < wk.size():
					var dd: Dictionary = wk[wi]
					sm += affinity(dd, d.get("root")) * (1.15 if int(dd["rank"]) == 0 else 1.0)
				wi += 1
			m = mult(b["lvl"]) * sm / d["workers"]
		m *= b_mul(b)
		if d.has("trade"):
			var t: Dictionary = d["trade"]
			tr_m += m
			tr_use += t["stone"] * m
			tr["wood"] += t["wood"] * m
			tr["pill"] += t["pill"] * m
			tr["qi"] += t["qi"] * m
		if prod == null:
			continue
		for k in prod:
			rate[k] += prod[k] * m
		if us != null:
			for k2 in us:
				use[k2] += us[k2] * m
	var pb := 1.0
	for b in S["buildings"]:
		var d := bdef(b)
		if d.has("prodBoost"):
			pb += d["prodBoost"] * mult(b["lvl"])
	var ax := axis()
	pb += pb_bonus(ax)
	if pb > 1.0:
		for k in rate:
			rate[k] *= pb
		for k in tr:
			tr[k] *= pb
	if S["wx"] == "rain":
		rate["qi"] *= 1.5
		tr["qi"] *= 1.5
	if S["wx"] == "snow":
		boost += 0.2
	boost += 0.1 if ax["full"] else 0.0
	var ratio := 1.0
	for u in use:
		if use[u] > 0.0:
			ratio = minf(ratio, S["res"][u] / use[u])
	if S["ascended"]:
		for k in rate:
			rate[k] *= 1.5 * (1.0 + 0.1 * float(xj()))
	var res: Dictionary = S["res"]
	var trr := minf(1.0, maxf(0.0, res["stone"] - mkt_keep()) / tr_use) if tr_use > 0.0 else 0.0
	if tr_m > 0.0:
		var sell_h := minf(0.6 * tr_m, maxf(0.0, res["herb"] - 0.8 * res_cap("herb")))
		var sell_w := minf(0.5 * tr_m, maxf(0.0, res["wood"] - 0.8 * res_cap("wood")))
		res["herb"] -= sell_h
		res["wood"] -= sell_w
		rate["stone"] += sell_h * 2.0 + sell_w * 1.2
		S["stats"]["sold"] = S["stats"].get("sold", 0.0) + sell_h + sell_w
		# v107：木材不够升阶（或不到三成仓储）时，坊市用富余灵石买木（1.5 灵石换 1 木）
		if not WorldExtended.JS_COMPAT:
			var nx2: Variant = _nx()
			var want := 0.3 * res_cap("wood")
			if nx2 != null and nx2.has("cost"):
				want = maxf(want, float(nx2["cost"].get("wood", 0.0)))
			var spare: float = float(res["stone"]) - mkt_keep() - 200.0
			if res["wood"] < want and spare > 0.0:
				var buy: float = minf(minf(0.5 * tr_m, want - float(res["wood"])), spare / 1.5)
				res["stone"] -= buy * 1.5
				rate["wood"] += buy
				S["stats"]["bought"] = S["stats"].get("bought", 0.0) + buy
	var prev := {"stone": res["stone"], "wood": res["wood"], "herb": res["herb"], "pill": res["pill"]}
	res["wood"] = maxf(0.0, res["wood"] + (rate["wood"] - use["wood"] * ratio + tr["wood"] * trr))
	res["stone"] = maxf(0.0, res["stone"] + rate["stone"] - tr_use * trr)
	res["qi"] += rate["qi"] + tr["qi"] * trr
	res["pill"] += rate["pill"] * ratio + tr["pill"] * trr
	var qc := qi_cap()
	if res["qi"] > qc:
		res["qi"] = qc
	res["herb"] = maxf(0.0, res["herb"] + (rate["herb"] - use["herb"] * ratio))
	for k in ["stone", "wood", "herb", "pill"]:
		var c := res_cap(k)
		if res[k] > c and res[k] > prev[k]:
			res[k] = maxf(prev[k], c)
	S["eff"] = eff
	S["need"] = need
	S["slots"] = slots
	S["ratio"] = ratio
	# v27：和 game.js 一样记下每秒速率（S.rates，含净值），只给界面显示用；不入存档、不碰随机数
	var rr := rate.duplicate()
	rr["herbNet"] = rate["herb"] - use["herb"] * ratio
	rr["woodNet"] = rate["wood"] - use["wood"] * ratio + tr["wood"] * trr
	rr["stoneNet"] = rate["stone"] - tr_use * trr
	S["rates"] = rr
	var work := minf(n, need)
	var cult := minf(n - work, slots)
	var bb := brk_bonus()
	var fail_mul := 0.5 if cnt("ancestor") > 0 else 1.0
	var secl_mul := 0.5 if cnt("law") > 0 else 1.0
	for i in n:
		var d2: Dictionary = act[i]
		if d2["secl"] > 0:
			d2["secl"] -= 1
			d2["job"] = "secl"
			continue
		var job := "work" if i < work else ("cult" if i < work + cult else "idle")
		d2["job"] = job
		if job != "cult":
			continue
		var rl := int(d2["realm"])
		if rl >= REALM_TOP:
			continue
		d2["xp"] += 1.0 * (1.0 + boost) * (1.0 + d2["comp"] / 100.0) * S["_tideMul"] * RCULT[int(d2["rank"])]
		# v114：化神要宗门 4 阶、渡劫要 5 阶（旧版规则不卡）
		if d2["xp"] >= XP_NEED[rl] and not WorldExtended.JS_COMPAT and int(S["level"]) < realm_gate(rl + 1):
			d2["xp"] = XP_NEED[rl]
			continue
		if d2["xp"] >= XP_NEED[rl]:
			var pn: float = PILL_NEED[rl]
			var qn: float = QI_NEED[rl]
			if res["pill"] - pill_reserve() >= pn and res["qi"] >= qn:
				var pr := clampf(BREAK_P[rl + 1] + bb + d2["bone"] / 100.0 + d2.get("nb", 0) * 0.1, 0.05, 0.98)
				var ex := minf(3.0, maxf(0.0, floor(res["pill"] - pill_reserve() - pn))) if pr < 0.9 else 0.0
				res["pill"] -= pn + ex
				res["qi"] -= qn
				pr = minf(0.98, pr + ex * 0.08)
				if rnd() < pr:
					d2["nb"] = 0
					d2["realm"] = rl + 1
					d2["xp"] = 0.0
					S["rep"] += REP_GAIN[rl]
					S["stats"]["break"] = S["stats"].get("break", 0) + 1
				else:
					d2["xp"] = floor(XP_NEED[rl] * (1.0 - FAIL_XP * fail_mul))
					d2["secl"] = jround(SECL_T * secl_mul)
					S["stats"]["fail"] = S["stats"].get("fail", 0) + 1
					d2["job"] = "secl"
					d2["nb"] = d2.get("nb", 0) + 1
			else:
				d2["xp"] = XP_NEED[rl]
	S["work"] = work
	S["cult"] = cult
	S["tickN"] = int(S["tickN"]) + 1
	var tick := int(S["tickN"])
	if tick % 15 == 0:
		var teles := {}
		for b in S["buildings"]:
			if b["type"] == "tele" and tile_isl.has(Vector2i(int(b["x"]), int(b["z"]))):
				teles[isl_of(b)] = b
		var isls: Array = teles.keys()
		isls.sort()
		if isls.size() >= 2:
			var idle: Array = S["disciples"].filter(func(d): return d["job"] == "idle" and not d["secl"])
			if not idle.is_empty():
				var d3: Dictionary = idle[0]
				for q in isls:
					if q != int(d3["isl"]):
						d3["isl"] = q
						rnd()
						rnd()
						break
	S["evT"] -= 1.0
	if S["evT"] <= 0.0:
		S["evT"] = 70.0 + rnd() * 60.0
		if S["day"] >= 2:
			random_event()
	if S["wxT"] > 0.0:
		S["wxT"] -= 1.0
		if S["wxT"] <= 0.0:
			set_wx("clear")
	elif tick % (45 if WorldExtended.JS_COMPAT else WX_EVERY) == 0:
		var wp := WX_POOL.duplicate()
		if S["level"] < 2:
			wp.pop_back()
		set_wx(wp[int(rnd() * wp.size())])
	if tick == 3 and S["wx"] == "clear":
		set_wx("rain", 70.0)
	if (tick == 2 or tick % 18 == 5) and S["_orbs"] < 3:
		spawn_orb()
	tide_tick()
	sc_tick(ax)
	check_ach()


func tide_tick() -> void:
	var td: Dictionary = S["_tide"]
	if td["on"]:
		td["t"] -= 1
		if int(td["t"]) % 3 == 0 and S["_orbs"] < 9:
			spawn_orb()
		if td["t"] <= 0:
			td["on"] = 0
			S["_tideMul"] = 1.0
			td["next"] = 240 + int(rnd() * 120.0)
	else:
		td["next"] -= 1
		if td["next"] <= 0 and S["day"] >= 1:
			td["on"] = 1
			td["t"] = 45
			S["_tideMul"] = 2.0


func sc_tick(_ax_before: Dictionary) -> void:
	var sc: Dictionary = S["sc"]
	if sc.get("bigT", 0) > 0:
		sc["bigT"] -= 1
	var a := axis()
	if a["full"] and not sc.get("axFull", 0):
		sc["axFull"] = 1
	if not a["full"]:
		sc["axFull"] = 0
	var n := int(S["tickN"])
	for b in S["buildings"]:
		if b["type"] == "shanmen" and n % 20 == 0:
			S["rep"] += b["lvl"]
		if b["type"] == "ancestor" and n % 15 == 0:
			S["rep"] += b["lvl"]
	if a["full"] and n % 10 == 0:
		S["rep"] += 1.0
	if sc.get("day") != S["day"]:
		var first: bool = sc.get("day") == null
		sc["day"] = S["day"]
		var bells := mini(2, cnt("bell"))
		if not first and bells:
			var k := 0.03 * bells
			for d in S["disciples"]:
				if not d.get("away", false) and d["realm"] < REALM_TOP:
					var need: float = XP_NEED[int(d["realm"])]
					d["xp"] = minf(need, d["xp"] + need * k)


func _ach_tests() -> Array:
	var ds: Array = S["disciples"]
	var st: Dictionary = S["stats"]
	return [
		["ax1", axis()["full"], {"stone": 800.0, "rep": 120.0}],
		["zc1", ds.any(func(d): return int(d["rank"]) >= 3), {"pill": 8.0, "rep": 60.0}],
		["bg1", st.get("big", 0) >= 1, {"stone": 300.0, "rep": 40.0}],
		["df1", st.get("def", 0) >= 1, {"stone": 300.0, "rep": 30.0}],
		["df10", st.get("kill", 0) >= 100, {"pill": 10.0, "rep": 150.0}],
		["b10", S["buildings"].size() >= 10, {"stone": 200.0, "rep": 20.0}],
		["d8", ds.size() >= 8, {"pill": 5.0}],
		["r2", ds.any(func(d): return d["realm"] >= 2), {"stone": 500.0, "rep": 100.0}],
		["r5", ds.any(func(d): return d["realm"] >= 5), {"pill": 30.0, "rep": 300.0}],
		["isl3", S["owned"].filter(func(x): return x).size() >= 3, {"stone": 1000.0}],
		["exp3", st.get("exp", 0) >= 3, {"pill": 10.0}],
		["orb10", st.get("orb", 0) >= 10, {"stone": 300.0}],
		["alc5", S["buildings"].any(func(b): return b["type"] == "alchemy" and b["lvl"] >= 5), {"pill": 20.0}],
		["shield", cnt("shield") > 0, {"rep": 150.0}],
		["asc", bool(S["ascended"]), {}],
		["u3", owned_regions() >= 3, {"stone": 1500.0, "rep": 200.0}],
		["u6", owned_regions() >= 6, {"pill": 60.0, "rep": 600.0}],
		["u9", owned_regions() >= 9, {"rep": 2000.0}]] + _late_ach()


## v114：飞升后的目标（旧版规则下没有）
func _late_ach() -> Array:
	if WorldExtended.JS_COMPAT:
		return []
	var w: Variant = S.get("_world")
	var x: Dictionary = w.get("x", {}) if w is Dictionary and w.get("x") is Dictionary else {}
	var rm: Dictionary = x.get("rm", {}) if x.get("rm") is Dictionary else {}
	var mjn := int((rm.get("mj", {}) as Dictionary).get("n", 0)) if rm.get("mj") is Dictionary else 0
	var fz := (rm.get("fz", {}) as Dictionary).size() if rm.get("fz") is Dictionary else 0
	var rel: Array = x.get("deepRelic", []) if x.get("deepRelic") is Array else []
	var has := func(k: int) -> bool: return rel.any(func(v: Variant) -> bool: return int(v) == k)
	return [
		["xj3", xj() >= 3, {"rep": 2000.0}],
		["mj1", mjn >= 1, {"pill": 40.0}],
		["fz1", fz >= 1, {"stone": 3000.0}],
		["dp3", has.call(3), {"pill": 60.0}],
		["dp6", has.call(6), {"rep": 4000.0}],
		["xj9", xj() >= 9, {"rep": 6000.0}],
		["dp9", has.call(9), {"rep": 8000.0}],
		["tm", xj() >= 9 and rel.size() >= 9 and fz >= 1 + 9 / 3, {}]]


## v64 一统九州：我方占据的州数（九州世界存档里 own == "P"）
func owned_regions() -> int:
	var w: Variant = S.get("_world")
	if not w is Dictionary or not w.get("regions") is Array:
		return 0
	var n := 0
	for r in w["regions"]:
		if str(r.get("own", "")) == "P":
			n += 1
	return n


func check_ach() -> void:
	var ach: Dictionary = S["ach"]
	# JS 按顺序逐项判定，前一项发奖可能影响后一项判定；这里逐项重新取条件
	var n := _ach_tests().size()
	for i in n:
		var a: Array = _ach_tests()[i]
		if not ach.get(a[0]) and a[1]:
			ach[a[0]] = 1
			if a[0] == "u9" and not S.has("unified"):
				S["unified"] = {"d": int(S["day"]), "shown": false}
			if a[0] == "tm" and not S.has("tianmen"):
				S["tianmen"] = {"d": int(S["day"]), "shown": false}
			for k in a[2]:
				if k == "rep":
					S["rep"] += a[2][k]
				else:
					S["res"][k] = S["res"].get(k, 0.0) + a[2][k]


func edict_tick() -> void:
	var e: Dictionary = S["edict"]
	var before: float = e.get("charge", 0.0)
	if cnt("resonance") > 0:
		e["charge"] = minf(100.0, before + 0.42 + edict_harmony() * 0.58)
	if e["buffT"] > 0.0:
		e["buffT"] = maxf(0.0, e["buffT"] - 1.0)
		match e["buff"]:
			"growth":
				S["res"]["wood"] += 0.85
				S["res"]["herb"] += 0.65
				S["res"]["qi"] = minf(qi_cap(), S["res"]["qi"] + 0.35)
			"insight":
				for d in S["disciples"]:
					if d["job"] == "cult" and not d.get("away", false):
						d["xp"] += 4.0
			"ward":
				S["rep"] += 0.7
				S["evT"] += 0.4


## 升级 / 宗门升级（玩家操作，2e 接界面）
## v116：宗门大殿原来没有造价，升级一直免费直到满级（三.js 原版也如此）；宗主 2026-12-28 定：大殿升级也要花灵石、灵木。
const HALL_UP_COST := {"stone": 150, "wood": 80}


func up_cost(type: String, l: float) -> Dictionary:
	var c := {}
	var cost: Dictionary = B[type].get("cost", {})
	if type == "hall" and cost.is_empty() and not WorldExtended.JS_COMPAT:
		cost = HALL_UP_COST
	for k in cost:
		c[k] = jround(cost[k] * pow(1.7, l))
	return c


func can_pay(c: Dictionary) -> bool:
	for k in c:
		if S["res"].get(k, 0.0) < c[k]:
			return false
	return true


func pay(c: Dictionary) -> void:
	for k in c:
		S["res"][k] -= c[k]


func upgrade(b: Dictionary) -> String:
	if b["lvl"] >= MAXLVL:
		return "已达最高等级"
	var c := up_cost(b["type"], b["lvl"])
	if not can_pay(c):
		return "资源不足"
	pay(c)
	b["lvl"] += 1
	return ""


func level_up() -> String:
	var nx: Variant = _nx()
	if nx == null:
		return "宗门已至顶级"
	if S["rep"] < nx["rep"]:
		return "声望不足"
	if not can_pay(nx["cost"]):
		return "资源不足"
	pay(nx["cost"])
	S["level"] += 1
	# v101：每升一阶得一次「拓岛」机会：解锁一座新岛，或把选中的岛扩大一圈（owner 2026-12-26）
	if not WorldExtended.JS_COMPAT:
		S["isle_pick"] = int(S.get("isle_pick", 0)) + 1
	return ""


## v101：升阶拓岛
const GROW_MAX := 4          # 每座岛最多扩几圈
const GROW_STEP := 2         # 每圈向外长几格
const GROW_KEEP := 5.0       # 与别的岛（含未开辟的）地块至少隔几格


func isle_picks() -> int:
	return int(S.get("isle_pick", 0))


## 下一座未开辟的岛（按序号），没有返回 -1
func next_locked() -> int:
	for i in range(1, S["owned"].size()):
		if not S["owned"][i]:
			return i
	return -1


func grow_rings(i: int) -> int:
	return int((S.get("grow", {}) as Dictionary).get(str(i), 0))


func pick_unlock() -> String:
	if isle_picks() <= 0:
		return "升阶后才能拓岛"
	var i := next_locked()
	if i < 0:
		return "诸峰已全部开辟"
	S["owned"][i] = true
	S["isle_pick"] = isle_picks() - 1
	return ""


## 扩大第 i 座岛一圈要新增的地块
func ring_tiles(i: int) -> Array:
	var mine: Array = isl_tiles[i]
	var others: Array = []
	for k in tile_isl:
		if int(tile_isl[k]) != i:
			others.append(k)
	var cand: Dictionary = {}
	var R := GROW_STEP
	for k in mine:
		for dx in range(-R, R + 1):
			for dz in range(-R, R + 1):
				var m := Vector2i(k.x + dx, k.y + dz)
				if tile_isl.has(m) or cand.has(m) or Vector2(dx, dz).length() > float(R) + 0.3:
					continue
				cand[m] = true
	var out: Array = []
	var keys := cand.keys()
	keys.sort_custom(func(a, b): return a.x < b.x or (a.x == b.x and a.y < b.y))
	for m in keys:
		var ok := true
		for o in others:
			if absi(o.x - m.x) <= int(GROW_KEEP) and absi(o.y - m.y) <= int(GROW_KEEP) and Vector2(o - m).length() < GROW_KEEP:
				ok = false
				break
		if ok:
			out.append(m)
	return out


func pick_grow(i: int) -> String:
	if isle_picks() <= 0:
		return "升阶后才能拓岛"
	if i < 0 or i >= S["owned"].size() or not S["owned"][i]:
		return "只能扩大已开辟的岛"
	if grow_rings(i) >= GROW_MAX:
		return "此岛已扩到最大"
	var add := ring_tiles(i)
	var mine: Array = isl_tiles[i]
	var kept := prune_cover(mine + add, mine, 11.0 + i * 5.0)
	var real: Array = []
	for m in kept:
		if not tile_isl.has(m):
			real.append(m)
	add = real
	if add.size() < 4:
		return "此岛四周已无余地"
	if not S.has("xt"):
		S["xt"] = []
	if not S.has("grow"):
		S["grow"] = {}
	for m in add:
		S["xt"].append([m.x, m.y, i])
		tile_isl[m] = i
		isl_tiles[i].append(m)
	S["grow"][str(i)] = grow_rings(i) + 1
	S["isle_pick"] = isle_picks() - 1
	return ""

## Called at the very start of simTick, before worker assignment and production.
func exploration_tick() -> void:
	if S.get("exp") == null:
		return
	S["exp"]["t"] -= 1
	if S["exp"]["t"] > 0:
		return
	var e: Dictionary = S["exp"]
	S["exp"] = null
	var mul := 1.3 if S["wx"] == "mist" else 1.0
	var pill := 0.0
	var herb := 0.0
	var stone := 0.0
	var repv := 0.0
	for d in e["ds"]:
		var r: float = d["realm"]
		pill += 1.0 + floor(r * 0.8 * (0.6 + rnd() * 0.6))
		herb += jround((6.0 + r * 5.0) * mul)
		stone += jround((60.0 + r * 60.0) * mul)
		repv += 5.0 + r * 3.0
	if rnd() < 0.12:
		# JS Array.sort is stable: first lowest-realm member is injured.
		var low: Dictionary = e["ds"][0]
		for d in e["ds"]:
			if d["realm"] < low["realm"]:
				low = d
		for d in S["disciples"]:
			if d["seed"] == low["seed"]:
				d["xp"] = floor(d["xp"] * 0.75)
				d["secl"] = SECL_T
				break
	S["res"]["pill"] += pill
	S["res"]["herb"] += herb
	S["res"]["stone"] += stone
	S["rep"] += repv
	S["stats"]["exp"] = S["stats"].get("exp", 0) + 1
	for member in e["ds"]:
		for d in S["disciples"]:
			if d["seed"] == member["seed"]:
				d["away"] = false
				d["job"] = "idle"
				break
