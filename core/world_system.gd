class_name WorldSystem
extends WorldVisits
## Public native world facade. Pure dictionaries are saved; closure caches stay runtime-only.
func serialize() -> Dictionary:
	return W.duplicate(true)
func restore_departures() -> void:
	var missions := []
	for m in W["missions"]:
		var d := disciple(m.get("seed", -1))
		if d.is_empty(): continue
		d["away"] = true
		d["job"] = "away"
		missions.append(m)
	W["missions"] = missions
	exp_keep()
func frame(seconds: float, speed: float) -> void:
	var delta := seconds * speed / 90.0
	if delta <= 0: return
	W["d"] += delta
	W["acc"] += delta
	missions_step(delta)
	while W["acc"] >= 0.25:
		W["acc"] -= 0.25
		world_tick()
		storyteller()
func siege(r: int) -> Dictionary:
	if S["res"]["stone"] < 80: return {"ok": false, "err": "攻势需要 80 灵石军资"}
	var result := act("war.siege", {"r": r}, "player")
	if result["ok"]: act("player.res", {"res": "stone", "amt": -80}, "player")
	return result
func trade_estimate(r: int, good: String, qty: int) -> Dictionary:
	var cost := quote(4, good, qty, WorldState.truth(defs["GOODS"][good].get("res")))
	var revenue := quote(r, good, qty, true)
	return {"cost": cost, "rev": revenue, "profit": revenue - cost}
func black_offers(r: int) -> Array:
	var seed: float = day() * 31 + r
	seed = fmod(seed * 9301 + 49297, 233280)
	var forbid := 420 + WorldState.jround(seed / 233280 * 120)
	seed = fmod(seed * 9301 + 49297, 233280)
	return [{"id": "core", "n": "来路不明的妖丹 ×5", "cost": WorldState.jround(price(r, "core") * 5 * 0.55), "acts": [["player.inv", {"good": "core", "amt": 5}]], "risk": 0.25, "karma": -3}, {"id": "forbid", "n": "禁术残卷《血炼诀》", "cost": forbid, "acts": [["player.buff", {"k": "cult", "amt": 12, "days": 10}]], "risk": 0.2, "karma": -12}, {"id": "blood", "n": "血炼丹 ×12", "cost": 260 + WorldState.jround(seed / 233280 * 80), "acts": [["player.res", {"res": "pill", "amt": 12}]], "risk": 0.3, "karma": -6}]
func black_buy(r: int, index: int) -> Dictionary:
	if index < 0 or index > 2: return {"err": "无此货"}
	var offer: Dictionary = black_offers(r)[index]
	if S["res"]["stone"] < offer["cost"]: return {"err": "灵石不足"}
	S["res"]["stone"] -= offer["cost"]
	act("player.karma", {"delta": offer["karma"]}, "player")
	if model.rnd() < offer["risk"]:
		chron("🕯️ 浮空仙门在" + defs["REG"][r]["name"] + "黑市被骗走 " + js(offer["cost"]) + " 灵石。", "trade")
		return {"scam": true, "txt": "上当了！对方卷走 " + js(offer["cost"]) + " 灵石消失在夜色里（业力 " + js(offer["karma"]) + "）"}
	var out := []
	for action in offer["acts"]:
		var result := act(action[0], action[1], "player")
		if result["ok"] and not result["txt"].is_empty(): out.append(result["txt"])
	return {"txt": "成交：" + "，".join(out) + "（业力 " + js(offer["karma"]) + "）"}
func war_report() -> Dictionary:
	track_wars()
	var active: Array = W["wars"].duplicate()
	active.sort_custom(func(a, b): return war_priority(a) < war_priority(b))
	var current := []
	var past := []
	for w in active: current.append(war_view(w))
	var archive: Array = war_state()["wr"].duplicate()
	archive.reverse()
	for w in archive: past.append(war_view(w, w["end"]))
	return {"active": current, "past": past}
func war_priority(w: Dictionary) -> int:
	if is_player(w["a"]) or is_player(w["b"]): return 0
	return 1 if not treaty("ally", "P", w["a"]).is_empty() or not treaty("ally", "P", w["b"]).is_empty() else 2
func war_view(w: Dictionary, end: Variant = null) -> Dictionary:
	return {"id": w["id"], "a": w["a"], "b": w["b"], "an": fname(w["a"]), "bn": fname(w["b"]), "since": floor(w.get("since", 0)), "end": end, "score": w["score"], "lead": fname(w["a"]) if w["score"] > 0 else (fname(w["b"]) if w["score"] < 0 else ""), "tr": w.get("tr", []).duplicate(), "lg": w.get("lg", []).duplicate(true), "mine": war_priority(w), "why": w.get("why", "")}
func region_info(r: int) -> Dictionary:
	var region: Dictionary = W["regions"][r]
	var x := ensure()
	var owner: Variant = region["own"]
	var w := war_of("P", owner) if not is_player(owner) and not same(owner, -1) else {}
	var branch: Variant = x["br"].get(str(r))
	return {"r": r, "name": defs["REG"][r]["name"], "own": owner, "ownName": "无主" if same(owner, -1) else fname(owner), "pros": WorldState.jround(region["pros"]), "war": WorldState.truth(region["war"]), "home": WorldState.truth(defs["REG"][r].get("home")), "branch": branch, "atWar": not w.is_empty(), "score": pscore(w) if not w.is_empty() else 0, "canOccupy": allowed("region.occupy", {"r": r}), "canSiege": allowed("war.siege", {"r": r}), "canBuild": is_player(owner) and not defs["REG"][r].get("home", false) and branch == null, "buildCost": 800, "upCost": [0, 800, 1600, 3200][int(branch["lvl"]) + 1] if branch != null and branch["lvl"] < 3 else 0}
func profile_view(d: Dictionary) -> Dictionary:
	var p := profile(d)
	var bonds := []
	var labels := {"zhiji": "知己", "daolv": "道侣", "suidi": "宿敌", "shitu": "师徒"}
	var mentor := ""
	for other in S["disciples"]:
		if dkey(other) == p["m"]: mentor = other["name"]
	for key in p["b"]:
		for other in S["disciples"]:
			if dkey(other) == key:
				var bond: Dictionary = p["b"][key]
				bonds.append({"name": other["name"], "k": labels[bond["k"]], "v": bond["v"], "g": WorldState.jround(bond.get("g", 0)) if bond["k"] == "suidi" else null})
	return {"name": d["name"], "realm": ["炼气", "筑基", "金丹", "元婴", "化神", "渡劫"][int(d["realm"])], "pers": p["p"], "orig": p["o"], "asp": p["a"], "mentor": mentor, "bonds": bonds, "hist": p["h"].duplicate(), "pow": WorldState.jround(disciple_power(d)), "away": d.get("away", false), "secl": d["secl"] > 0}
func achievement_list() -> Array:
	var out := []
	var ach: Dictionary = ensure()["ach"]
	for a in templates["ach"]: out.append({"id": a[0], "n": a[1], "d": a[2], "at": ach.get(a[0], 0)})
	return out
func tour_state() -> Dictionary:
	var tour: Dictionary = ensure()["tour"]
	return {"next": tour["next"], "n": tour["n"], "rank": tour["rank"].duplicate(true), "champ": tour["champ"], "last": tour["last"], "open": tour["open"]}
func script_state() -> Dictionary:
	var sc: Dictionary = ensure()["sc"]
	return {"id": sc["id"], "name": templates["scripts"][sc["id"]]["n"] if sc["id"] != "" else "", "stage": sc["stage"], "next": sc["next"], "done": sc["done"].duplicate(), "cast": script_cast(sc["id"]) if sc["id"] != "" else null, "txt": sc.get("txt"), "src": sc.get("src", "")}
