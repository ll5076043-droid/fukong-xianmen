class_name SaveData
extends RefCounted
## 存档结构与读写（对应 game.js 的 newState / save / migrateSave / applyData）。
## 字段名与 three.js 版一致，key 仍为 xianxia-floating-sect-v1，可直接读旧版 JSON。
## 与旧版的唯一有意差异：读档时恢复建筑等级（旧版 applyData 会把全部建筑重置为 1 级，见 reports）。

const SAVE_KEY := "xianxia-floating-sect-v1"
const SAVE_VER := 4
const SLOT_N := 3
const MAXLVL := 5
const REALM_N := 6
const SECT_MAX := 5
## 32 种建筑：game.js 的 B 表 21 种 + SC 扩展模块 11 种（由 v6.9.6 运行时 Object.keys(B) 导出核对）
const BTYPES := ["hall", "field", "wood", "mine", "dorm", "tree", "lamp", "array", "train", "pond", "alchemy",
	"forge", "library", "shield", "pillar", "gate", "market", "beast", "mystic", "tele", "resonance",
	"corridor", "crystal", "shanmen", "bell", "lingguan", "arena", "merit", "chuangong", "law", "ancestor", "cave"]
const WX := ["clear", "mist", "rain", "snow", "storm"]
const EDICT_MODES := ["growth", "insight", "ward"]

static var dir := "user://"


static func new_state() -> Dictionary:
	return {"res": {"stone": 220.0, "wood": 80.0, "pill": 0.0, "qi": 0.0, "herb": 10.0}, "rep": 0.0, "level": 1, "day": 1, "t": 0.30, "speed": 1,
		"disciples": [], "buildings": [], "owned": [true, false, false, false, false], "nextId": 1,
		"ascended": false, "evT": 75.0, "recipe": 0, "tickN": 0, "stats": {"built": 0, "break": 0, "fail": 0, "orb": 0, "exp": 0},
		"rates": {}, "wx": "clear", "wxT": 0.0, "exp": null, "ach": {}, "edict": {"mode": "growth", "charge": 0.0, "buff": "", "buffT": 0.0, "pulses": 0},
		"eff": 1.0, "need": 0, "work": 0, "cult": 0, "slots": 0, "sc": {}, "_world": null}


static func _num(v: Variant, def := 0.0) -> float:
	if v is float or v is int:
		var f := float(v)
		return f if is_finite(f) else def
	return def


static func _int(v: Variant, def := 0) -> int:
	return int(_num(v, def))


## JS 的 migrateSave：版本 1..4 逐级升到 4；结构不对返回 null（绝不静默覆盖）。
static func migrate(d: Variant) -> Variant:
	if typeof(d) != TYPE_DICTIONARY:
		return null
	var v := _int(d.get("v"), 0)
	if v < 1 or v > SAVE_VER:
		return null
	if typeof(d.get("buildings")) != TYPE_ARRAY or typeof(d.get("res")) != TYPE_DICTIONARY:
		return null
	if v == 1:
		d["v"] = 2
		d["migratedFrom"] = 1
	if d["v"] == 2:
		d["v"] = 3
		if not d.has("migratedFrom"):
			d["migratedFrom"] = 2
	if d["v"] == 3:
		d["v"] = 4
		if not d.has("migratedFrom"):
			d["migratedFrom"] = 3
	if d.get("world") != null and typeof(d.get("world")) != TYPE_DICTIONARY:
		d["world"] = null
	if typeof(d.get("disciples")) != TYPE_ARRAY:
		d["disciples"] = []
	if typeof(d.get("owned")) != TYPE_ARRAY:
		d["owned"] = [true, false, false, false, false]
	return d


static func parse(raw: String) -> Variant:
	if raw.is_empty():
		return null
	var j := JSON.new()
	if j.parse(raw) != OK:
		return null
	return migrate(j.data)


static func _dname(seed: float) -> String:
	const SUR := "李王张刘陈杨赵黄周吴徐孙胡朱高林何郭马罗"
	const GIV := "清玄云鹤松竹梅兰一无子道若灵虚长青白紫明安然宁远舟溪山风月"
	var s := int(floor(seed * 1000.0))
	var n := SUR[s % SUR.length()] + GIV[(s * 7 + 3) % GIV.length()]
	if s % 3:
		n += GIV[(s * 13 + 5) % GIV.length()]
	return n


static func make_disciple(seed: float) -> Dictionary:
	return {"realm": 0, "xp": 0.0, "job": "idle", "isl": 0, "seed": seed, "secl": 0.0,
		"comp": int(floor(seed * 37.0)) % 31, "bone": int(floor(seed * 53.0)) % 21, "name": _dname(seed),
		"rank": 1, "peak": -1, "away": false}


## JS 的 applyData（去掉网格部分）：把迁移后的存档字典还原成运行时状态 S。
static func apply(d: Dictionary) -> Dictionary:
	var S := new_state()
	var res: Dictionary = d["res"]
	for k in res:
		res[k] = _num(res[k])
	for k in ["stone", "wood", "pill", "qi", "herb"]:
		if not res.has(k):
			res[k] = 0.0
	S["res"] = res
	S["rep"] = _num(d.get("rep"))
	S["level"] = clampi(_int(d.get("level")), 1, SECT_MAX)
	S["day"] = _num(d.get("day"), 1) if _num(d.get("day")) else 1
	S["t"] = _num(d.get("t"), 0.3) if _num(d.get("t")) else 0.3
	S["owned"] = d["owned"]
	S["nextId"] = _int(d.get("nextId"), 1) if _int(d.get("nextId")) else 1
	S["ascended"] = bool(d.get("ascended", false))
	if d.get("gx") is Dictionary:
		var gx: Dictionary = d["gx"]
		if gx.has("isle_pick"): S["isle_pick"] = _int(gx["isle_pick"])
		if gx.has("xj"): S["xj"] = clampi(_int(gx["xj"]), 0, 9)
		if gx.has("zm_until"): S["zm_until"] = _num(gx["zm_until"])
		if gx.get("tianmen") is Dictionary: S["tianmen"] = {"d": _int(gx["tianmen"].get("d")), "shown": bool(gx["tianmen"].get("shown", true))}
		if gx.get("xt") is Array: S["xt"] = (gx["xt"] as Array).map(func(t: Variant) -> Array: return [int(t[0]), int(t[1]), int(t[2])])
		if gx.get("grow") is Dictionary:
			var g := {}
			for k in gx["grow"]:
				g[str(k)] = _int(gx["grow"][k])
			S["grow"] = g
		# v122 执事代管：只收认识的规则名和非负储备线；坏数据当作全关
		if gx.get("steward") is Dictionary:
			var sw: Dictionary = gx["steward"]
			var on := {}
			if sw.get("on") is Dictionary:
				for r in ["edict", "promote", "recipe"]:
					on[r] = bool(sw["on"].get(r, false))
			var rs := {"stone": 1000, "pill": 20}
			if sw.get("res") is Dictionary:
				for k in rs:
					rs[k] = maxi(0, _int(sw["res"].get(k), rs[k]))
			S["steward"] = {"on": on, "res": rs, "base": clampi(_int(sw.get("base"), -1), -1, 2)}
	if d.get("unified") is Dictionary:
		S["unified"] = {"d": _int(d["unified"].get("d")), "shown": bool(d["unified"].get("shown", true))}
	else:
		S.erase("unified")
	S["evT"] = _num(d.get("evT"), 75) if _num(d.get("evT")) else 75.0
	S["recipe"] = _int(d.get("recipe"))
	var st: Dictionary = d.get("stats") if typeof(d.get("stats")) == TYPE_DICTIONARY else {"built": 0, "break": 0, "fail": 0}
	st["orb"] = st.get("orb", 0) if st.get("orb") else 0
	st["exp"] = st.get("exp", 0) if st.get("exp") else 0
	S["stats"] = st
	S["wx"] = d.get("wx") if d.get("wx") in WX else "clear"
	S["wxT"] = _num(d.get("wxT"))
	S["exp"] = d.get("exp") if d.get("exp") else null
	S["ach"] = d.get("ach") if typeof(d.get("ach")) == TYPE_DICTIONARY else {}
	var e: Dictionary = d.get("edict") if typeof(d.get("edict")) == TYPE_DICTIONARY else {"mode": "growth", "charge": 0, "buff": "", "buffT": 0, "pulses": 0}
	e["mode"] = e.get("mode") if e.get("mode") in EDICT_MODES else "growth"
	e["charge"] = clampf(_num(e.get("charge")), 0.0, 100.0)
	e["buffT"] = maxf(0.0, _num(e.get("buffT")))
	e["pulses"] = maxi(0, _int(e.get("pulses")))
	S["edict"] = e
	S["sc"] = d.get("sc") if typeof(d.get("sc")) == TYPE_DICTIONARY else {}
	S["_world"] = d.get("world")
	# 建筑：JS 版 place(type,x,z,true,rot) 新分配 id 且 lvl=1；这里同样新分配 id（保持 nextId 行为一致），但恢复等级。
	var bs: Array = []
	for b in d["buildings"]:
		if typeof(b) != TYPE_DICTIONARY or not (b.get("type") in BTYPES):
			continue
		bs.append({"id": S["nextId"], "type": b["type"], "x": _int(b.get("x")), "z": _int(b.get("z")),
			"lvl": clampi(_int(b.get("lvl"), 1), 1, MAXLVL), "rot": _int(b.get("rot"))})
		S["nextId"] += 1
	S["buildings"] = bs
	var ds: Array = []
	for x in d["disciples"]:
		if typeof(x) != TYPE_DICTIONARY:
			continue
		var dd := make_disciple(_num(x.get("seed"), randf() * 10.0) if x.has("seed") else randf() * 10.0)
		dd["realm"] = clampi(_int(x.get("realm")), 0, REALM_N - 1)
		dd["xp"] = _num(x.get("xp"))
		dd["secl"] = _num(x.get("secl"))
		dd["rank"] = 1 if x.get("rank") == null else _int(x.get("rank"))
		dd["peak"] = -1 if x.get("peak") == null else _int(x.get("peak"))
		ds.append(dd)
	S["disciples"] = ds
	if typeof(S["exp"]) == TYPE_DICTIONARY and typeof(S["exp"].get("ds")) == TYPE_ARRAY:
		for x in S["exp"]["ds"]:
			for dd in ds:
				if typeof(x) == TYPE_DICTIONARY and dd["seed"] == _num(x.get("seed"), -1.0):
					dd["away"] = true
					dd["job"] = "away"
					break
	return S


const GX_KEYS := ["isle_pick", "xt", "grow", "xj", "zm_until", "tianmen", "steward"]


## JS 的 save：只写持久字段（与 three.js 版完全同名同结构）。
static func serialize(S: Dictionary, app_ver: String, world: Variant = null) -> Dictionary:
	var data := {"v": SAVE_VER, "app": app_ver, "savedAt": int(Time.get_unix_time_from_system() * 1000.0)}
	for k in ["res", "rep", "level", "day", "t", "owned", "nextId", "ascended", "evT", "stats", "wx", "wxT", "exp", "ach", "edict", "sc"]:
		data[k] = S[k]
	data["recipe"] = int(S["recipe"])
	# 重制版独有的宗门字段（拓岛、仙阶），三.js 版没有；旧版对照测试不写
	if not WorldExtended.JS_COMPAT:
		var gx := {}
		for k in GX_KEYS:
			if S.has(k):
				gx[k] = S[k]
		if not gx.is_empty():
			data["gx"] = gx
	if S.get("unified") is Dictionary:
		data["unified"] = {"d": int(S["unified"].get("d", 0)), "shown": bool(S["unified"].get("shown", true))}
	data["buildings"] = S["buildings"].map(func(b: Dictionary) -> Dictionary:
		return {"id": b["id"], "type": b["type"], "x": b["x"], "z": b["z"], "lvl": b["lvl"], "rot": b.get("rot", 0)})
	data["disciples"] = S["disciples"].map(func(x: Dictionary) -> Dictionary:
		return {"realm": x["realm"], "xp": x["xp"], "seed": x["seed"], "secl": x.get("secl", 0), "rank": int(x.get("rank", 0)), "peak": x.get("peak", -1)})
	var w: Variant = world if world != null else S.get("_world")
	if w != null:
		data["world"] = w
	return data


# ---------- 文件读写：主档 + 两个备份槽，损坏时另存原数据并回退到备份 ----------

static func _p(name: String) -> String:
	return dir.path_join(name + ".json")


static func _read(name: String) -> String:
	if not FileAccess.file_exists(_p(name)):
		return ""
	return FileAccess.get_file_as_string(_p(name))


static func _exists(name: String) -> bool:
	return FileAccess.file_exists(_p(name))


## 先写临时文件、核对长度，再改名替换（同目录 rename 原子）；任何一步失败都不碰原文件、删掉临时文件、返回 false。
## fail_next 仅供测试模拟写盘失败。
static var fail_next := false


static func _write(name: String, text: String) -> bool:
	var tmp := _p(name) + ".tmp"
	if fail_next:
		fail_next = false
		return false
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(text)
	var err := f.get_error()
	f.close()
	var want := text.to_utf8_buffer().size()
	var r := FileAccess.open(tmp, FileAccess.READ)
	var got := -1
	if r != null:
		got = r.get_length()
		r.close()
	if err != OK or got != want:
		DirAccess.remove_absolute(tmp)
		return false
	if DirAccess.rename_absolute(tmp, _p(name)) != OK:
		DirAccess.remove_absolute(tmp)
		return false
	_stamp[name] = _sig(name)
	return true


## 本局写过且之后没被改动过的文件（修改时间 + 大小都对得上）不用再整份解析校验——备份轮换原来每次要解析两份 JSON。
static var _stamp: Dictionary = {}


static func _sig(name: String) -> String:
	var p := _p(name)
	if not FileAccess.file_exists(p):
		return ""
	var f := FileAccess.open(p, FileAccess.READ)
	var n := f.get_length() if f != null else -1
	return "%d:%d" % [FileAccess.get_modified_time(p), n]


static func _good(name: String, raw: String) -> bool:
	if raw.is_empty():
		return false
	if _stamp.get(name, "") == _sig(name) and str(_stamp.get(name + "#ok", "")) == _stamp.get(name, ""):
		return true
	var ok := diagnose(raw) == ""
	if ok:
		_stamp[name] = _sig(name)
		_stamp[name + "#ok"] = _stamp[name]
	return ok

## ---- 多存档位（4c）：独立文件、与主存档完全同格式；槽1 即主存档。 ----
static func slot_key(n: int) -> String:
	return SAVE_KEY if n <= 1 else "%s-slot%d" % [SAVE_KEY, n]

static func slot_write(n: int, text: String) -> bool:
	return _write(slot_key(n), text)

static func slot_read(n: int) -> String:
	return _read(slot_key(n))

static func slot_clear(n: int) -> bool:
	if n <= 1:
		return false  # 槽1 = 主存档，禁止从槽位界面删除
	var key := slot_key(n)
	if not FileAccess.file_exists(_p(key)):
		return true
	return DirAccess.remove_absolute(_p(key)) == OK

## 仅读元数据（原始 JSON 直读，不经 migrate/apply）：空槽返回 {}，损坏返回 {corrupt:true}。
static func slot_info(n: int) -> Dictionary:
	var raw := _read(slot_key(n))
	if raw.is_empty():
		return {}
	var j := JSON.new()
	if j.parse(raw) != OK or typeof(j.data) != TYPE_DICTIONARY:
		return {"corrupt": true}
	var d: Dictionary = j.data
	if _int(d.get("v"), 0) < 1:
		return {"corrupt": true}
	var disc: Array = d.get("disciples") if typeof(d.get("disciples")) == TYPE_ARRAY else []
	return {"day": _int(d.get("day"), 1), "level": _int(d.get("level"), 1),
		"disc": disc.size(), "savedAt": _int(d.get("savedAt"), 0), "v": _int(d.get("v"), 0)}


static var _last_bak := 0
const BROKEN_KEEP := 5


## 为什么读不了：""=可用；empty 空文件；json 不是合法 JSON；new 版本比本游戏新；bad 结构或版本不对
static func diagnose(raw: String) -> String:
	if raw.strip_edges().is_empty():
		return "empty"
	var j := JSON.new()
	if j.parse(raw) != OK:
		return "json"
	if typeof(j.data) == TYPE_DICTIONARY and _int(j.data.get("v"), 0) > SAVE_VER:
		return "new"
	return "" if migrate(j.data) != null else "bad"


## 自动存档：每 5 分钟（或强制）先轮换备份——有效的 bak1 挪到 bak2，有效的主档复制成 bak1——再写主档。
## 无效的文件不进备份，免得把坏数据轮换进去、挤掉好备份。返回主档是否写成。
static func save(S: Dictionary, app_ver: String, force_bak := false) -> bool:
	var js := JSON.stringify(serialize(S, app_ver))
	var now := Time.get_ticks_msec()
	if force_bak or now - _last_bak > 300000:
		_last_bak = now
		var o := _read(SAVE_KEY + ".bak1")
		if _good(SAVE_KEY + ".bak1", o):
			_copy_ok(SAVE_KEY + ".bak2", o)
		var cur := _read(SAVE_KEY)
		if _good(SAVE_KEY, cur):
			_copy_ok(SAVE_KEY + ".bak1", cur)
	return _copy_ok(SAVE_KEY, js)


## 写入已知有效的内容，并记下这份文件可信
static func _copy_ok(name: String, text: String) -> bool:
	if not _write(name, text):
		return false
	_stamp[name + "#ok"] = _stamp.get(name, "")
	return true


static func _local_time(ms: int) -> String:
	if ms <= 0:
		return "时间未知"
	var bias := int(Time.get_time_zone_from_system().get("bias", 0))
	return Time.get_datetime_string_from_unix_time(floori(ms / 1000.0) + bias * 60, true).substr(0, 16)


static func _keep_broken(raw: String) -> void:
	_write(SAVE_KEY + ".broken-%d" % int(Time.get_unix_time_from_system() * 1000.0), raw)
	var olds: Array = Array(DirAccess.get_files_at(dir)).filter(func(n: String) -> bool: return n.begins_with(SAVE_KEY + ".broken-"))
	olds.sort()
	while olds.size() > BROKEN_KEEP:
		DirAccess.remove_absolute(dir.path_join(str(olds.pop_front())))


## 返回 {"state": Dictionary 或 null, "note": String, "savedAt": int, "from": main|bak1|bak2|""}
## 没有主档文件 = 首次启动（或主档被玩家/系统删掉）：开新局，不自动拿旧备份顶上。
## 主档在但读不了（零字节、JSON 损坏、结构不对、来自更新版本）：原文件另存 .broken-*，依次试 bak1、bak2。
static func load_game() -> Dictionary:
	if not _exists(SAVE_KEY):
		return {"state": null, "note": "", "savedAt": 0, "from": ""}
	var raw := _read(SAVE_KEY)
	var why := diagnose(raw)
	if why == "":
		var d: Variant = parse(raw)
		_stamp[SAVE_KEY] = _sig(SAVE_KEY)
		_stamp[SAVE_KEY + "#ok"] = _stamp[SAVE_KEY]
		_copy_ok(SAVE_KEY + ".bak1", raw)
		return {"state": apply(d), "note": "", "savedAt": int(d.get("savedAt", 0)), "from": "main"}
	_keep_broken(raw)
	var what: String = {"empty": "是空文件", "json": "内容损坏", "new": "来自更新版本的游戏", "bad": "格式不对"}.get(why, "无法读取")
	for k in ["bak1", "bak2"]:
		var b_raw := _read(SAVE_KEY + "." + k)
		if diagnose(b_raw) == "":
			var bk: Variant = parse(b_raw)
			var at := int(bk.get("savedAt", 0))
			var when := _local_time(at)
			return {"state": apply(bk), "note": "主存档损坏（%s），已从备份%s恢复（%s 的进度），原数据已另存" % [what, "一" if k == "bak1" else "二", when], "savedAt": at, "from": k}
	return {"state": null, "note": "主存档无法读取（%s）且没有可用备份，原数据已另存，已开新局" % what, "savedAt": 0, "from": ""}
