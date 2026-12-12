class_name WorldDaily
extends WorldMissions
var known_wars: Dictionary = {}
var chron_cursor: Variant = null
var chron_started := false
func bonds_daily() -> void:
	var ds: Array = S["disciples"].filter(func(d): return not d.get("away", false))
	var x := ensure()
	if ds.size() < 2: return
	for d in ds: profile(d)
	var sorted := ds.duplicate()
	sorted.sort_custom(func(a, b): return a["realm"] > b["realm"])
	var top: Dictionary = sorted[0]
	if top["realm"] >= 2:
		for d in ds:
			var p := profile(d)
			if not is_same(d, top) and d["realm"] == 0 and p["m"] == "":
				p["m"] = dkey(top)
				var pt := profile(top)
				if pt["b"].size() < 6: pt["b"][dkey(d)] = {"k": "shitu", "v": 30}
				history(d, "拜" + top["name"] + "为师")
	if model.rnd() < 0.12:
		var a: Dictionary = pick(ds)
		var b: Dictionary = pick(ds)
		if not is_same(a, b):
			var pa := profile(a)
			var pb := profile(b)
			var ka := dkey(a)
			var kb := dkey(b)
			if not pa["b"].has(kb) and pa["b"].size() < 4 and pb["b"].size() < 4:
				var clash: bool = pa["p"] == "孤傲" or pb["p"] == "孤傲" or (pa["p"] == pb["p"] and pa["p"] == "豪爽")
				var k := "suidi" if clash else ("daolv" if model.rnd() < 0.15 else "zhiji")
				pa["b"][kb] = {"k": k, "v": 20}
				pb["b"][ka] = {"k": k, "v": 20}
				var label: String = {"suidi": "宿敌", "daolv": "道侣", "zhiji": "知己"}[k]
				history(a, "与" + b["name"] + "结为" + label)
				history(b, "与" + a["name"] + "结为" + label)
	for d in ds:
		var p := profile(d)
		for key in p["b"].keys():
			var others := ds.filter(func(o): return dkey(o) == key)
			if others.is_empty():
				if not S["disciples"].any(func(o): return dkey(o) == key): p["b"].erase(key)
				continue
			var need: float = SectSim.XP_NEED[int(d["realm"])]
			var rate := 0.012 if p["b"][key]["k"] == "daolv" else (0.006 if p["b"][key]["k"] == "suidi" else 0.008)
			d["xp"] = minf(need, d["xp"] + need * rate)
			p["b"][key]["v"] = minf(100, p["b"][key]["v"] + 1)
	for key in x["prof"].keys():
		var p: Dictionary = x["prof"][key]
		if p.get("fallen", 0) or p.get("left", {}):
			if day() - p.get("fallen", p.get("left", {}).get("d", 0)) > 30: x["prof"].erase(key)
		elif not S["disciples"].any(func(o): return dkey(o) == key): x["prof"].erase(key)
func support_tick(delta: float) -> void:
	for m in W["missions"]:
		if m["k"] != "support" or m["ph"] != "stay": continue
		if war_of(m["f"], m["e"]).is_empty():
			m["st"] = 0
			continue
		m["acc"] = m.get("acc", 0) + delta
		if m["acc"] >= 1:
			m["acc"] -= 1
			act("war.support", {"f": m["f"], "e": m["e"], "s": m["seed"]}, "player")
func track_wars() -> void:
	var current := {}
	for w in W["wars"]:
		init_war(w)
		current[js(w["id"])] = w
		if not known_wars.has(js(w["id"])):
			known_wars[js(w["id"])] = w
			if w["lg"].is_empty(): war_log(w, fname(w["a"]) + "向" + fname(w["b"]) + "宣战")
	for key in known_wars.keys():
		if current.has(key): continue
		var w: Dictionary = known_wars[key]
		known_wars.erase(key)
		var x := ensure()
		var why := "罢兵"
		if not treaty("tribute", w["a"], w["b"]).is_empty() and (x["vas"].has(js(w["a"])) or x["vas"].has(js(w["b"]))): why = "称臣"
		elif not treaty("truce", w["a"], w["b"]).is_empty(): why = "停战"
		elif not is_player(w["a"]) and not W["fac"][int(w["a"])]["alive"]: why = fname(w["a"]) + "覆灭"
		elif not is_player(w["b"]) and not W["fac"][int(w["b"])]["alive"]: why = fname(w["b"]) + "覆灭"
		war_log(w, "战事结束：" + why)
		var state := war_state()
		state["wr"].append({"id": w["id"], "a": w["a"], "b": w["b"], "since": floor(w.get("since", 0)), "end": day(), "score": w["score"], "why": why, "lg": w["lg"].slice(-12).duplicate(true), "tr": w["tr"].duplicate()})
		while state["wr"].size() > 8: state["wr"].pop_front()
	var entries: Array = W["chron"]
	if not chron_started:
		chron_started = true
		chron_cursor = entries[-1] if not entries.is_empty() else null
		return
	var index := -1
	if chron_cursor != null:
		for i in entries.size():
			if is_same(entries[i], chron_cursor): index = i
	var fresh: Array = [] if index < 0 and chron_cursor != null else entries.slice(index + 1)
	if not entries.is_empty(): chron_cursor = entries[-1]
	var regex := RegEx.new()
	regex.compile("易主|兵临|攻打|进犯|失守|占领|助阵")
	for e in fresh:
		if not e["k"] in ["war", "ev", "peace", "ally"]: continue
		for w in W["wars"]:
			var ha: bool = fname(w["a"]) in e["t"]
			var hb: bool = fname(w["b"]) in e["t"]
			if (ha and hb) or ((ha or hb) and e["k"] == "war" and regex.search(e["t"]) != null):
				var prefix := RegEx.new()
				prefix.compile("^\\S+\\s")
				war_log(w, prefix.sub(e["t"], ""))
func init_war(w: Dictionary) -> void:
	if not w.get("id", 0):
		w["id"] = W["nid"]
		W["nid"] += 1
	if not w.get("lg") is Array: w["lg"] = []
	if not w.get("tr") is Array: w["tr"] = []
	if w.get("since") == null: w["since"] = W["d"]
func trend_daily() -> void:
	for w in W["wars"]:
		init_war(w)
		w["tr"].append(w["score"])
		while w["tr"].size() > 40: w["tr"].pop_front()
func grudge_daily() -> void:
	var ds: Array = S["disciples"].filter(func(d): return not d.get("away", false))
	var seen := {}
	var pairs := []
	for a in ds:
		var pa := profile(a)
		for key in pa["b"]:
			if pa["b"][key]["k"] != "suidi": continue
			var others := ds.filter(func(d): return dkey(d) == key)
			if others.is_empty(): continue
			var keys := [dkey(a), key]
			keys.sort()
			var pair_key := "|".join(keys)
			if seen.has(pair_key): continue
			seen[pair_key] = true
			pairs.append([a, others[0], pa["b"][key]])
	for pair in pairs:
		var a: Dictionary = pair[0]
		var b: Dictionary = pair[1]
		if pair[2].get("g") == null: pair[2]["g"] = 0
		var fight := model.rnd() < 0.15
		act("disciple.grudge", {"a": a["seed"], "b": b["seed"], "delta": 6 if fight else 1}, "rules")
		if fight:
			history(a, "与" + b["name"] + "斗法，不欢而散")
			history(b, "与" + a["name"] + "斗法，不欢而散")
	if W["evq"].any(func(e): return e["id"] == "d_rift"): return
	for pair in pairs:
		var a: Dictionary = pair[0]
		var b: Dictionary = pair[1]
		if profile(a)["b"][dkey(b)].get("g", 0) < 80: continue
		var low: Dictionary = a if a["realm"] < b["realm"] or (a["realm"] == b["realm"] and disciple_power(a) <= disciple_power(b)) else b
		var high: Dictionary = b if is_same(low, a) else a
		if not defect_block(low).is_empty(): continue
		if model.rnd() < 0.35:
			queue_event("d_rift", {"s": low["seed"], "o": high["seed"]})
			return
func exp_keep() -> void:
	var x := ensure()
	if x["exp"] == null: return
	x["exp"]["party"] = x["exp"]["party"].filter(func(seed): return not disciple(seed).is_empty())
	if x["exp"]["party"].is_empty():
		x["exp"] = null
		return
	for seed in x["exp"]["party"]:
		var d := disciple(seed)
		if not d.get("away", false):
			d["away"] = true
			d["job"] = "away"
