class_name WorldScripts
extends WorldExpedition
func _init(state: Dictionary, world: Dictionary, seed: int) -> void:
	super(state, world, seed)
	event_defs["x_script"] = {"k": "zhong", "t": "📜 天道剧本", "sys": true, "chain": false}
func script_cast(id: String) -> Dictionary:
	var sc: Dictionary = ensure()["sc"]
	if sc["id"] == id and sc.get("cast") is Dictionary: return sc["cast"].duplicate()
	var roles: Dictionary = templates["scripts"][id]["roles"]
	return {"F": roles["F"]["d"], "V": roles["V"]["d"], "R": roles["R"]["d"]}
func fill_text(text: String, cast: Dictionary) -> String:
	return text.replace("{F}", fname(cast["F"])).replace("{V}", fname(cast["V"])).replace("{R}", defs["REG"][int(cast["R"])]["name"])
func fill_actions(actions: Array, cast: Dictionary) -> Array:
	var out := []
	for action in actions:
		var p := {}
		for key in action[1]:
			var value: Variant = action[1][key]
			p[key] = cast[value.substr(1)] if value is String and value in ["$F", "$V", "$R"] else value
		out.append([action[0], p])
	return out
func script_start(id: String, cast: Dictionary, text: Variant = null, source := "rules") -> void:
	var sc: Dictionary = ensure()["sc"]
	sc.merge({"id": id, "stage": 0, "flags": {}, "cast": cast, "txt": text, "src": source}, true)
	chron("📜 天机示警：「" + templates["scripts"][id]["n"] + "」将起" + ("（" + fname(cast["F"]) + "为主角）" if source == "llm" else "") + "。", "tiandao")
func script_next() -> void:
	var sc: Dictionary = ensure()["sc"]
	sc["stage"] += 1
	sc["next"] = day() + model.ri(18, 28)
func script_end(id: String, win: bool) -> void:
	var x := ensure()
	x["sc"]["done"].append(id)
	x["sc"].merge({"id": "", "stage": 0, "flags": {}, "cast": null, "txt": null, "src": "", "next": day() + model.ri(35, 50)}, true)
	if win: x["ach"]["sc_" + id] = day()
	chron("📜 天道剧本「" + templates["scripts"][id]["n"] + "」落幕" + ("，浮空仙门得偿所愿" if win else "") + "。", "tiandao")
func script_daily() -> void:
	var x := ensure()
	var sc: Dictionary = x["sc"]
	if day() < sc["next"] or W["evq"].any(func(e): return e["id"] == "x_script"): return
	if sc["id"] == "":
		var left: Array = templates["scripts"].keys().filter(func(id): return not id in sc["done"])
		if left.is_empty():
			sc["done"] = []
			left = templates["scripts"].keys()
		var id: String = pick(left)
		script_start(id, script_cast(id))
	if not templates["scripts"].has(sc["id"]):
		sc["id"] = ""
		return
	var stages: Array = templates["scripts"][sc["id"]]["stages"]
	if sc["stage"] >= stages.size():
		script_end(sc["id"], false)
		return
	var stage: Dictionary = stages[int(sc["stage"])]
	for action in fill_actions(stage.get("pre", []), script_cast(sc["id"])): act(action[0], action[1], "rules")
	sc["next"] = day() + 999
	queue_event("x_script", {"id": sc["id"], "stage": sc["stage"]})
func script_bonus(id: String, flags: Dictionary) -> float:
	var weights: Dictionary = {"blood": {"ally": 0.15, "prep": 0.15, "fight": 0.2}, "star": {"scout": 0.2, "buy": 0.15, "peace": 0.1}, "dynasty": {"heal": 0.2, "prince": 0.2, "merchant": 0.1}, "plague": {"med": 0.2, "help": 0.2, "seal": 0.1}, "beast": {"guard": 0.2, "calm": 0.15, "aid": 0.15}}[id]
	var total := 0.0
	for key in weights:
		if WorldState.truth(flags.get(key)): total += weights[key]
	return total
func build_body(id: String, data: Dictionary) -> Dictionary:
	if id != "x_script": return super.build_body(id, data)
	var key: String = data["id"]
	if not templates["scripts"].has(key) or data["stage"] >= templates["scripts"][key]["stages"].size(): return body("天机已散。", [option("知道了", [])], data)
	var template: Dictionary = templates["scripts"][key]
	var stage: Dictionary = template["stages"][int(data["stage"])]
	var sc: Dictionary = ensure()["sc"]
	var cast := script_cast(key)
	var text := fill_text(stage["txt"], cast)
	if sc["id"] == key and sc.get("txt") is Array and data["stage"] < sc["txt"].size() and WorldState.truth(sc["txt"][int(data["stage"])]): text = sc["txt"][int(data["stage"])]
	if stage.get("final", false):
		var difficulty: float = W["fac"][int(cast["F"])]["pow"] * 0.4 if key in ["blood", "beast"] else (60 + S["level"] * 15 if key == "star" else (40 if key == "dynasty" else 50 + S["level"] * 10))
		var probability := chance(player_power() * (1 + script_bonus(key, sc["flags"])), difficulty)
		var win := model.rnd() < probability
		var fight := option("倾全宗之力（胜算约 " + str(WorldState.jround(probability * 100)) + "%）", fill_actions(stage["win"] if win else stage["lose"], cast), null, fill_text(stage["wt"] if win else stage["lt"], cast), "script_end")
		fight["win"] = win
		return body("【" + template["n"] + "·终章】" + text, [fight, option("避其锋芒（不战，剧本落幕）", [], null, "浮空仙门置身事外", "script_end")], data)
	var choices := []
	for c in stage["ch"]:
		var choice := option(fill_text(c["l"], cast), fill_actions(c["a"], cast), c.get("need"), "", "script_next")
		choice["flag"] = c["fl"]
		choices.append(choice)
	return body("【" + template["n"] + "·第 " + js(data["stage"] + 1) + " 幕】" + text, choices, data)
func prepare_choice(choice: Dictionary, data: Dictionary) -> void:
	super.prepare_choice(choice, data)
	if choice.get("hook") == "script_next":
		ensure()["sc"]["flags"][choice["flag"]] = 1
		script_next()
	elif choice.get("hook") == "script_end": script_end(data["id"], choice.get("win", false))
func script_propose(p: Variant, source := "llm") -> Dictionary:
	var x := ensure()
	if not p is Dictionary: return {"err": "剧本提案格式无效"}
	if x["sc"]["id"] != "": return {"err": "已有剧本「" + templates["scripts"][x["sc"]["id"]]["n"] + "」在演，不接受新剧本"}
	var id := str(p.get("id", ""))
	if not templates["scripts"].has(id): return {"err": "剧本模板不存在：" + id.left(20)}
	var template: Dictionary = templates["scripts"][id]
	var cast := {}
	for key in ["F", "V", "R"]: cast[key] = p.get(key, template["roles"][key]["d"])
	for key in ["F", "V"]:
		var f: Variant = cast[key]
		var valid: bool = (f is float or f is int) and f == floor(f) and f >= 0 and f < 8
		if valid: valid = W["fac"][int(f)]["alive"] and (not template["roles"][key].has("camp") or defs["FAC"][int(f)]["camp"] in template["roles"][key]["camp"])
		if key == "V" and same(f, cast["F"]): valid = false
		if not valid: return {"err": ("主角势力不合模板：" if key == "F" else "对手势力不合模板：") + (js(p[key]) if p.has(key) else "undefined").left(10)}
	var r: Variant = cast["R"]
	if not (r is float or r is int) or r != floor(r) or r < 0 or r > 8 or defs["REG"][int(r)].get("home", false): return {"err": "剧本地点无效（不能是本宗所在）"}
	var texts: Variant = null
	if p.get("txt") != null:
		if not p["txt"] is Array or p["txt"].size() > template["stages"].size(): return {"err": "改写文案条数不对"}
		var regex := RegEx.new()
		regex.compile("[\\[\\]{}<>]")
		for i in p["txt"].size():
			var text: Variant = p["txt"][i]
			if text == null or (text is String and text == ""): continue
			if not text is String: return {"err": "改写文案必须是文字"}
			if text.to_utf16_buffer().size() / 2 > 60: return {"err": "第 " + str(i + 1) + " 幕文案超过 60 字"}
			if regex.search(text) != null: return {"err": "第 " + str(i + 1) + " 幕文案夹带格式或指令"}
		texts = p["txt"].map(func(text): return text.strip_edges() if text is String and not text.strip_edges().is_empty() else null)
	script_start(id, cast, texts, source)
	x["sc"]["next"] = minf(x["sc"]["next"], day() + 1)
	return {"ok": true, "txt": "天道择定剧本「" + template["n"] + "」：" + fname(cast["F"]) + "为主角，" + fname(cast["V"]) + "为对手，起于" + defs["REG"][int(cast["R"])]["name"]}
