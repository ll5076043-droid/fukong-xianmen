class_name SectActions
extends RefCounted
## 2c: original v6.9.6 disciple/player actions; no renderer/UI dependencies.
## Pass SectSim.rnd as random_source to share the simulation's RNG stream.
var S: Dictionary
var random_source: Callable

func _init(state: Dictionary, source: Callable) -> void:
	S = state
	random_source = source

func count_building(kind: String) -> int:
	var n := 0
	for b in S["buildings"]:
		if b["type"] == kind:
			n += 1
	return n

func capacity() -> int:
	var n: int = SectSim.SECT[int(S["level"])]["cap"]
	for b in S["buildings"]:
		if b["type"] == "dorm":
			n += 4 + 2 * (int(b["lvl"]) - 1)
	return n

func recruit_cost() -> int:
	return int(floor((20 + 5 * S["disciples"].size()) * (0.8 if count_building("shanmen") > 0 else 1.0) + 0.5))

func recruit() -> Dictionary:
	var cost := recruit_cost()
	if S["disciples"].size() >= capacity():
		return {"ok": false, "reason": "capacity"}
	if S["res"]["stone"] < cost:
		return {"ok": false, "reason": "resources"}
	S["res"]["stone"] -= cost
	var d := SaveData.make_disciple(random_source.call() * 10.0)
	# Original addDisciple leaves rank undefined, interpreted as 0 by rank|0.
	# SaveData.make_disciple defaults to 1 for legacy loading, not recruitment.
	d["rank"] = 0
	S["disciples"].append(d)
	return {"ok": true, "index": S["disciples"].size() - 1}

func seats() -> int:
	var n := count_building("cave")
	for d in S["disciples"]:
		if int(d["rank"]) == 3:
			n -= 1
	return n

func promotion(index: int) -> Dictionary:
	if index < 0 or index >= S["disciples"].size():
		return {}
	var d: Dictionary = S["disciples"][index]
	match int(d["rank"]):
		0: return {"cost": {"stone": 60}, "ok": true, "why": ""}
		1: return {"cost": {"stone": 200, "pill": 2}, "ok": d["realm"] >= 1 and count_building("chuangong") > 0, "why": "需筑基期" if d["realm"] < 1 else ("" if count_building("chuangong") > 0 else "需先建传功殿")}
		2: return {"cost": {"stone": 500, "pill": 6}, "ok": d["realm"] >= 2 and seats() > 0, "why": "需金丹期" if d["realm"] < 2 else ("" if seats() > 0 else "需空闲的真传洞府")}
	return {}

func promote(index: int) -> Dictionary:
	var p := promotion(index)
	if p.is_empty():
		return {"ok": false, "reason": "invalid"}
	if not p["ok"]:
		return {"ok": false, "reason": "requirements"}
	for k in p["cost"]:
		if S["res"].get(k, 0) < p["cost"][k]:
			return {"ok": false, "reason": "resources"}
	for k in p["cost"]:
		S["res"][k] -= p["cost"][k]
	var d: Dictionary = S["disciples"][index]
	d["rank"] += 1
	S["rep"] += [0, 3, 10, 30][int(d["rank"])]
	return {"ok": true}

# The remaining 2c actions share SectSim state and RNG. Attach the simulator once.
var simulator: SectSim

func bind_simulator(value: SectSim) -> void:
	assert(is_same(S, value.S), "Actions and simulator must share state")
	simulator = value

func assign_lord(index: int, island: int) -> bool:
	if index < 0 or index >= S["disciples"].size():
		return false
	var d: Dictionary = S["disciples"][index]
	if int(d["rank"]) < 2:
		return false
	if island == -1:
		d["peak"] = -1
		return true
	if island < 0 or island >= S["owned"].size() or not S["owned"][island]:
		return false
	for other in S["disciples"]:
		if int(other["rank"]) >= 2 and int(other["peak"]) == island:
			other["peak"] = -1
	d["peak"] = island
	return true

func find_building(id: int) -> Dictionary:
	for b in S["buildings"]:
		if int(b["id"]) == id:
			return b
	return {}

## R1：落点检查（不扣费）。返回空字符串表示可以放；否则是原因。ignore_id 用于搬迁时忽略自己。
func place_check(kind: String, px: int, pz: int, ignore_id := -1, check_cost := true) -> String:
	assert(simulator != null)
	if not simulator.B.has(kind):
		return "未知建筑"
	var def: Dictionary = simulator.B[kind]
	var tile := Vector2i(px, pz)
	if not simulator.tile_isl.has(tile):
		return "不在岛上"
	var island: int = simulator.tile_isl[tile]
	if not S["owned"][island]:
		return "浮岛未开辟"
	if def["lvl"] > S["level"]:
		return "宗门 %d 阶解锁" % int(def["lvl"])
	for dx in int(def["s"]):
		for dz in int(def["s"]):
			var p := tile + Vector2i(dx, dz)
			if not simulator.tile_isl.has(p) or simulator.tile_isl[p] != island:
				return "超出岛边"
			for b in S["buildings"]:
				if int(b["id"]) == ignore_id:
					continue
				var size: int = simulator.B[b["type"]]["s"]
				if p.x >= b["x"] and p.x < b["x"] + size and p.y >= b["z"] and p.y < b["z"] + size:
					return "与建筑重叠"
	if check_cost:
		if def.get("unique", false) and count_building(kind) > 0:
			return "只能建一座"
		if not simulator.can_pay(def.get("cost", {})):
			return "资源不足"
	return ""

func place(kind: String, px: int, pz: int, rot := 0) -> Dictionary:
	if place_check(kind, px, pz) != "":
		return {}
	var def: Dictionary = simulator.B[kind]
	simulator.pay(def.get("cost", {}))
	S["stats"]["built"] = S["stats"].get("built", 0) + 1
	var b := {"id": S["nextId"], "type": kind, "x": px, "z": pz, "lvl": 1, "rot": rot}
	S["nextId"] += 1
	S["buildings"].append(b)
	return b

## R1：搬迁（免费）。
func move_building(id: int, px: int, pz: int, rot := -1) -> bool:
	var b := find_building(id)
	if b.is_empty():
		return false
	if place_check(b["type"], px, pz, id, false) != "":
		return false
	b["x"] = px
	b["z"] = pz
	if rot >= 0:
		b["rot"] = rot % 4
	return true

func demolish(id: int) -> bool:
	assert(simulator != null)
	var b := find_building(id)
	if b.is_empty() or b["type"] == "hall" or (b["type"] == "mystic" and S.get("exp") != null):
		return false
	var cost: Dictionary = simulator.B[b["type"]].get("cost", {})
	for k in cost:
		S["res"][k] += floor(float(cost[k]) * 0.5)
	S["buildings"] = S["buildings"].filter(func(q): return int(q["id"]) != id)
	return true

func upgrade_building(id: int) -> String:
	var b := find_building(id)
	return "建筑不存在" if b.is_empty() else simulator.upgrade(b)

func upgrade_sect() -> String:
	return simulator.level_up()

# expUI admits 1..3 non-away, non-secluded disciples; validate at the action boundary.
func explore(indices: Array) -> bool:
	if S.get("exp") != null or indices.is_empty() or indices.size() > 3:
		return false
	var seen := {}
	var team := []
	for raw in indices:
		var i := int(raw)
		if i < 0 or i >= S["disciples"].size() or seen.has(i):
			return false
		seen[i] = true
		var d: Dictionary = S["disciples"][i]
		if d.get("away", false) or d["secl"] > 0:
			return false
		team.append({"seed": d["seed"], "name": d["name"], "realm": d["realm"]})
	S["exp"] = {"t": 60, "ds": team}
	for raw in indices:
		S["disciples"][int(raw)]["away"] = true
		S["disciples"][int(raw)]["job"] = "away"
	return true

func competition() -> bool:
	if S["sc"].get("bigT", 0) > 0:
		return false
	var ranked := []
	for i in S["disciples"].size():
		var d: Dictionary = S["disciples"][i]
		if d.get("away", false):
			continue
		ranked.append({"index": i, "d": d})
	if ranked.size() < 2:
		return false
	for entry in ranked:
		var d: Dictionary = entry["d"]
		entry["score"] = d["realm"] * 100.0 + minf(99.0, d["xp"] / SectSim.XP_NEED[int(d["realm"])] * 60.0) + d["comp"] * 0.6 + d["bone"] * 0.6 + random_source.call() * 45.0
	ranked.sort_custom(func(a, b): return a["score"] > b["score"] if a["score"] != b["score"] else a["index"] < b["index"])
	for i in ranked.size():
		var d: Dictionary = ranked[i]["d"]
		if d["realm"] < SectSim.REALM_TOP:
			var need: float = SectSim.XP_NEED[int(d["realm"])]
			d["xp"] = minf(need, d["xp"] + need * ([0.4, 0.25, 0.15][i] if i < 3 else 0.05))
		if i < 3:
			S["rep"] += [30, 15, 8][i] * S["level"]
	var winner: Dictionary = ranked[0]["d"]
	if int(winner["rank"]) == 0 or (int(winner["rank"]) == 1 and winner["realm"] >= 1):
		winner["rank"] += 1
	S["sc"]["bigT"] = 180
	S["stats"]["big"] = S["stats"].get("big", 0) + 1
	return true

func commissions() -> Array:
	if count_building("merit") == 0:
		return []
	var sc: Dictionary = S["sc"]
	if not sc.has("comm") or S["day"] - sc["comm"]["day"] >= 3:
		var rng := Mulberry32.new(int(S["day"] * 977 + S["level"] * 31))
		var n := 3
		for b in S["buildings"]:
			if b["type"] == "merit":
				n = 4 if b["lvl"] >= 3 else 3
				break
		var list := []
		var pool := ["stone", "wood", "herb", "qi", "pill"]
		var base := {"stone": 150, "wood": 70, "herb": 25, "qi": 80, "pill": 2}
		var names := ["护送商队", "修缮山道", "收服山魈", "采办灵材", "巡视灵脉", "救济山民", "镇压水患", "赴会论道"]
		for i in n:
			var k: String = pool[int(rng.next() * pool.size())]
			var amount := int(floor(base[k] * S["level"] * (0.8 + rng.next() * 0.6) + 0.5))
			var reward := {"rep": 8 + 6 * S["level"]}
			if k == "stone":
				reward["pill"] = 1 + S["level"]
			elif k == "pill":
				reward["stone"] = amount * 90
			else:
				reward["stone"] = int(floor(amount * (6.0 if k == "herb" else (2.4 if k == "wood" else 2.0)) + 0.5))
			if rng.next() < 0.35:
				reward["pill"] = reward.get("pill", 0) + 1
			list.append({"k": k, "a": amount, "rew": reward, "done": false, "name": names[int(rng.next() * 8)]})
		sc["comm"] = {"day": S["day"], "list": list}
	return sc["comm"]["list"]

func complete_commission(index: int) -> bool:
	# Just like an open commUI button, don't regenerate a list during delivery.
	if count_building("merit") == 0 or not S["sc"].has("comm"):
		return false
	var list: Array = S["sc"]["comm"]["list"]
	if index < 0 or index >= list.size():
		return false
	var q: Dictionary = list[index]
	if q["done"] or S["res"][q["k"]] < q["a"]:
		return false
	S["res"][q["k"]] -= q["a"]
	for k in q["rew"]:
		if k == "rep":
			S["rep"] += q["rew"][k]
		else:
			S["res"][k] += q["rew"][k]
	q["done"] = true
	S["stats"]["comm"] = S["stats"].get("comm", 0) + 1
	return true


## R5：一键布局（v6.9.6 C.autoLayout）：把主峰上的大殿、山门、钟鼓楼、灵官殿、藏经阁移到中轴推荐位，
## 挡路的建筑就近挪开，实在放不下的拆掉并全额退还材料。返回 {ok, txt, moved, placed, lost}
const AXIS_TPL := [{"type": "hall", "x": -1, "z": -1}, {"type": "shanmen", "x": -1, "z": 6}, {"type": "bell", "x": -4, "z": 4},
	{"type": "bell", "x": 3, "z": 4}, {"type": "lingguan", "x": -1, "z": 3}, {"type": "library", "x": -1, "z": -4}]


func _foot(t: String, x: int, z: int) -> Array:
	var sz := int(simulator.B[t]["s"])
	var r: Array = []
	for i in sz:
		for j in sz:
			r.append(Vector2i(x + i, z + j))
	return r


func auto_layout() -> Dictionary:
	var isl := 0
	var used: Array = []
	var plan: Array = []
	for tp in AXIS_TPL:
		for b in S["buildings"]:
			if str(b["type"]) == tp["type"] and simulator.isl_of(b) == isl and not used.has(b):
				used.append(b)
				plan.append({"b": b, "s": tp})
				break
	if plan.is_empty():
		return {"ok": false, "txt": "主峰上还没有可归位的中轴建筑"}
	var res := {}
	for p in plan:
		for t in _foot(p["s"]["type"], p["s"]["x"], p["s"]["z"]):
			res[t] = true
	for t in res:
		if not simulator.tile_isl.has(t) or int(simulator.tile_isl[t]) != isl:
			return {"ok": false, "txt": "布局失败：主峰地形不足"}
	var occ := {}
	var blockers: Array = []
	for b in S["buildings"]:
		if used.has(b):
			continue
		var f := _foot(str(b["type"]), int(b["x"]), int(b["z"]))
		var hit := false
		for t in f:
			if res.has(t):
				hit = true
		if hit and simulator.isl_of(b) == isl:
			blockers.append(b)
		else:
			for t in f:
				occ[t] = true
	for p in plan:
		p["b"]["x"] = p["s"]["x"]
		p["b"]["z"] = p["s"]["z"]
		p["b"]["rot"] = 0
		for t in _foot(p["s"]["type"], p["s"]["x"], p["s"]["z"]):
			occ[t] = true
	var moved := 0
	var lost: Array = []
	for b in blockers:
		var ox := int(b["x"])
		var oz := int(b["z"])
		var cand: Array = (simulator.isl_tiles[isl] as Array).duplicate()
		cand.sort_custom(func(a, c): return Vector2(a.x - ox, a.y - oz).length() < Vector2(c.x - ox, c.y - oz).length())
		var ok := false
		for t in cand:
			var good := true
			var f := _foot(str(b["type"]), t.x, t.y)
			for q in f:
				if not simulator.tile_isl.has(q) or int(simulator.tile_isl[q]) != isl or occ.has(q) or res.has(q):
					good = false
					break
			if good:
				b["x"] = t.x
				b["z"] = t.y
				for q in f:
					occ[q] = true
				ok = true
				break
		if ok:
			moved += 1
		else:
			lost.append(b)
			var cost: Dictionary = simulator.B[b["type"]].get("cost", {})
			for k in cost:
				S["res"][k] += float(cost[k])
	if not lost.is_empty():
		S["buildings"] = S["buildings"].filter(func(q): return not lost.has(q))
	var a: Dictionary = simulator.axis()
	var txt := "已按中轴归位 %d 座建筑" % plan.size()
	if moved > 0:
		txt += "，让出位置的 %d 座就近安置" % moved
	if not lost.is_empty():
		txt += "，%d 座无处安置已全额退还材料" % lost.size()
	txt += "。中轴 %d/4" % int(a["score"])
	return {"ok": true, "txt": txt, "placed": plan.size(), "moved": moved, "lost": lost.size()}
