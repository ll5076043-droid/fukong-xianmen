class_name WorldTourney
extends WorldDaily
var templates: Dictionary
var tour_seed: float
func _init(state: Dictionary, world: Dictionary, seed: int) -> void:
	super(state, world, seed)
	templates = JSON.parse_string(FileAccess.get_file_as_string("res://data/world_ext_templates.json"))
	event_defs["x_tourney"] = {"k": "zhong", "t": "🏆 九州宗门大比", "sys": true, "chain": false}
func supports(name: String) -> bool:
	return name == "sect.tourney" or super.supports(name)
func allowed(name: String, p: Dictionary) -> bool:
	if name == "sect.tourney": return bool(ensure()["tour"]["open"])
	return super.allowed(name, p)
func execute(name: String, p: Dictionary) -> String:
	if name == "sect.tourney": return tourney_run()
	return super.execute(name, p)
func tour_rnd() -> float:
	tour_seed = fmod(tour_seed * 9301 + 49297, 233280)
	return tour_seed / 233280
func tourney_run() -> String:
	var x := ensure()
	tour_seed = fmod(abs(floor(day() * 131 + x["tour"]["n"] * 17)), 233279) + 1
	var list := []
	x["tour"]["open"] = false
	x["tour"]["n"] += 1
	for i in W["fac"].size():
		var f: Dictionary = W["fac"][i]
		if not f["alive"]: continue
		for k in 2: list.append({"n": templates["talent"][i][k], "f": i, "p": WorldState.jround(f["pow"] * (0.32 - k * 0.07) * (0.8 + tour_rnd() * 0.4))})
	var mine: Array = S["disciples"].filter(func(d): return not d.get("away", false) and d["secl"] <= 0)
	mine.sort_custom(func(a, b): return disciple_power(a) > disciple_power(b))
	mine = mine.slice(0, 3)
	for d in mine: list.append({"n": d["name"], "f": "P", "p": WorldState.jround(disciple_power(d) * (0.8 + tour_rnd() * 0.4)), "s": d["seed"]})
	# Stable insertion matches original stable Array.sort on tied power.
	for i in range(1, list.size()):
		var j := i
		while j > 0 and list[j]["p"] > list[j - 1]["p"]:
			var previous: Dictionary = list[j - 1]
			list[j - 1] = list[j]
			list[j] = previous
			j -= 1
	x["tour"]["rank"] = []
	for i in mini(10, list.size()): x["tour"]["rank"].append({"i": i + 1, "n": list[i]["n"], "f": list[i]["f"], "p": list[i]["p"]})
	var best := 99
	for i in list.size():
		if is_player(list[i]["f"]):
			best = mini(best, i + 1)
			var d := disciple(list[i]["s"])
			if not d.is_empty(): history(d, "宗门大比列第 " + str(i + 1) + " 名")
	var out: String
	if best == 1:
		x["tour"]["champ"] += 1
		act("player.res", {"res": "rep", "amt": 200}, "event")
		act("player.res", {"res": "pill", "amt": 10}, "event")
		act("player.buff", {"k": "cult", "amt": 8, "days": 10}, "event")
		out = "浮空仙门弟子夺得魁首！声望 +200、灵丹 +10、修炼 +8%（" + DayClock.dur(10) + "）"
	elif best <= 3:
		act("player.res", {"res": "rep", "amt": 100}, "event")
		act("player.res", {"res": "pill", "amt": 4}, "event")
		out = "浮空仙门弟子位列第 " + str(best) + "，声望 +100、灵丹 +4"
	elif best <= 10:
		act("player.res", {"res": "rep", "amt": 40}, "event")
		out = "浮空仙门最好名次第 " + str(best) + "，声望 +40"
	else:
		act("player.res", {"res": "rep", "amt": 10}, "event")
		out = "浮空仙门弟子未入前十，声望 +10" if not mine.is_empty() else "无人出战"
	if not list.is_empty(): chron("🏆 第 " + js(x["tour"]["n"]) + " 届九州宗门大比落幕，魁首：" + list[0]["n"] + "（" + fname(list[0]["f"]) + "）。", "ev")
	x["tour"]["last"] = out
	return out
func build_body(id: String, data: Dictionary) -> Dictionary:
	if id == "x_tourney":
		var available: int = S["disciples"].filter(func(d): return not d.get("away", false) and d["secl"] <= 0).size()
		return body("每" + DayClock.dur_cn(30, "三十日") + "一届的九州宗门大比开幕，各派天骄齐聚雍州论剑台。本宗将派出修为最高的在宗弟子（当前可出战 " + str(mini(3, available)) + " 人）。", [option("派出精英参赛", [["sect.tourney", {}]]), option("闭门不出（声望 -10）", [["player.res", {"res": "rep", "amt": -10}]], null, "", "close_tourney")], data)
	return super.build_body(id, data)
func resolve_event(uid: int, choice: int) -> Dictionary:
	var ev: Dictionary = {}
	for e in W["evq"]:
		if int(e["uid"]) == uid: ev = e
	if ev.get("id") == "x_tourney" and choice == 1: ensure()["tour"]["open"] = false
	var result := super.resolve_event(uid, choice)
	if result.get("ok", false) and not ev.is_empty():
		var seen: Dictionary = ensure()["seen"]
		seen[ev["id"]] = int(seen.get(ev["id"], 0)) + 1
	return result
func tourney_daily() -> void:
	var x := ensure()
	if day() >= x["tour"]["next"] and not x["tour"]["open"]:
		x["tour"]["open"] = true
		x["tour"]["next"] = day() + 30
		queue_event("x_tourney")
func achievement_conditions() -> Dictionary:
	var x := ensure()
	var allies: int = W["treaties"].filter(func(t): return t["t"] == "ally" and (is_player(t["a"]) or is_player(t["b"]))).size()
	var couple := false
	for p in x["prof"].values():
		for bond in p.get("b", {}).values():
			if bond["k"] == "daolv": couple = true
	return {"d100": day() >= 100, "d365": day() >= 365, "lv3": S["level"] >= 3, "lv5": S["level"] >= 5, "d10": S["disciples"].size() >= 10, "jindan": S["disciples"].any(func(d): return d["realm"] >= 2), "land2": regions_of("P").size() >= 2, "land4": regions_of("P").size() >= 4, "branch": x["br"].size() >= 1, "vassal": x["vas"].size() >= 1, "champ": x["tour"]["champ"] >= 1, "exp3": x["expBest"] >= 3, "exp_clear": x["expBest"] > 5, "good": W["karma"] >= 50, "evil": W["karma"] <= -50, "ally2": allies >= 2, "script": x["ach"].keys().any(func(k): return str(k).begins_with("sc_")), "bond": couple}
func ach_daily() -> void:
	var x := ensure()
	var conditions := achievement_conditions()
	for a in templates["ach"]:
		if WorldState.truth(x["ach"].get(a[0])): continue
		if conditions[a[0]]:
			x["ach"][a[0]] = day()
			act("player.res", {"res": "rep", "amt": 15}, "rules")
			chron("🎖️ 成就「" + a[1] + "」。", "w")
