extends SceneTree
## v110 真模型实测第二轮：首领议和/结盟、行商讲价与成交、弟子点拨、首领来访当面谈、省钱+非流式、天道自动跑 40 日（预算上限）。
var count := 0
var fails: Array = []
func check(ok: bool, label: String) -> void:
	if ok:
		count += 1
		print("PASS ", label)
	else:
		fails.append(label)
		print("FAIL ", label)
func _init() -> void:
	call_deferred("run")
func ms(t0: int) -> String:
	return "%.1fs" % ((Time.get_ticks_msec() - t0) / 1000.0)
var ai: AiController
var rt: GameRuntime
func talk(id: String, q: String, label: String) -> Dictionary:
	var n: Variant = ai.npc_of(id)
	var t0 := Time.get_ticks_msec()
	var s: Dictionary = await ai.say(id, q)
	while bool(s.get("busy", false)):
		await create_timer(0.5).timeout
		s = await ai.say(id, q)
	check(str(s.get("reply", "")) != "" and not bool(s.get("offline", false)), "%s %s %s why=%s" % [label, str(n["name"]) if n is Dictionary else id, ms(t0), str(s.get("why", ""))])
	print("  问: ", q)
	print("  答: ", s.get("reply", ""), "  好感 ", s.get("imp", ""), "  结果 ", s.get("done", []), "  开价 ", s.get("deals", []), "  驳回 ", s.get("rej", []))
	return s
func run() -> void:
	var key := OS.get_environment("FUKONG_AI_KEY")
	var base := OS.get_environment("FUKONG_AI_BASE")
	var model := OS.get_environment("FUKONG_AI_MODEL")
	if key.is_empty():
		print("AI_LIVE3_SKIP"); quit(0); return
	SaveData.dir = "/tmp/ai-live3/"
	DirAccess.make_dir_recursive_absolute(SaveData.dir)
	rt = GameRuntime.new()
	root.add_child(rt)
	rt.start()
	rt.import_game(FileAccess.get_file_as_string("res://tests/scen/s2_full.json"))
	rt.running = false
	await process_frame
	ai = rt.ai
	rt.ai_transport.key_set(key, base)
	ai.cfg["enabled"] = true
	ai.cfg["base"] = base
	ai.cfg["model"] = model
	ai.cfg["timeout"] = 90
	ai.cfg["extra"] = OS.get_environment("FUKONG_AI_EXTRA")
	for f in ai.cfg["on"]:
		ai.cfg["on"][f] = true
	var w: WorldSystem = rt.world
	# 1 首领：找一个和玩家交战的，没有就找好感最高的
	var foe := -1
	var friend := -1
	for i in w.W["fac"].size():
		if not bool(w.W["fac"][i].get("alive", false)): continue
		if foe < 0 and not w.war_of("P", i).is_empty(): foe = i
		if friend < 0 or float(w.W["fac"][i].get("rel", {}).get("P", 0)) > float(w.W["fac"][friend].get("rel", {}).get("P", 0)): friend = i
	if foe < 0:
		foe = (friend + 1) % w.W["fac"].size()
		w.act("faction.declare_war", {"a": foe, "b": "P"}, "test")
	var s1 := await talk("f%d" % foe, "两家交兵多日，生灵涂炭。本宗愿罢兵言和，你意下如何？若要赔礼，可以商量。", "首领议和")
	for dl in s1.get("deals", []):
		var r: Dictionary = ai.deal_exec("f%d" % foe, dl)
		print("  成交: ", r)
	w.W["fac"][friend]["rel"]["P"] = 60
	await talk("f%d" % friend, "你我两家素来交好，如今九州动荡，不如结为同盟，共御外敌？", "首领结盟")
	# 2 行商
	var s2 := await talk("merchant", "三娘，我要买二十份灵草，便宜些，十五灵石一份如何？", "行商讲价")
	var stone0 := float(w.S["res"]["stone"])
	for dl in s2.get("deals", []):
		var r2: Dictionary = ai.deal_exec("merchant", dl)
		print("  成交: ", r2, " 灵石 ", stone0, " -> ", w.S["res"]["stone"])
		check(not r2.has("err"), "行商成交")
		break
	# 3 弟子
	var did := AiController.disciple_key(w.S["disciples"][0])
	await talk(did, "近来修行可有心得？为师点拨你几句。", "弟子点拨")
	# 4 首领来访当面谈
	var m := ai.mem("f%d" % friend)
	m["visit"] = {"d": w.day(), "k": "marry"}
	await talk("f%d" % friend, "贵派远道而来，听闻有意联姻，愿闻其详。", "来访联姻")
	# 5 省钱 + 非流式
	ai.cfg["lowCost"] = true
	ai.cfg["stream"] = false
	var t0 := Time.get_ticks_msec()
	var td: Dictionary = await ai.run_tiandao(true)
	var rep: Dictionary = td.get("report", {})
	check(bool(td.get("ok", false)) and str(rep.get("src", "")) == "llm", "省钱非流式天道 %s 动作%d 驳回%s 用量%s" % [ms(t0), rep.get("acts", []).size(), str(rep.get("rej", [])), str(rep.get("tok", {}))])
	await talk("elder", "长老，下一步先扩建什么好？", "省钱非流式对话")
	ai.cfg["lowCost"] = false
	ai.cfg["stream"] = true
	# 6 自动跑 40 日，调用上限 12
	ai.stats["calls"] = 0
	ai.cfg["dailyCalls"] = 12
	ai.cfg["every"] = 5
	var d0 := w.day()
	var reps0: int = (w.W["ai"].get("reports", []) as Array).size() if w.W["ai"].get("reports") is Array else 0
	rt.state["speed"] = 20
	rt.running = true
	t0 = Time.get_ticks_msec()
	var errs := 0
	while w.day() - d0 < 40 and Time.get_ticks_msec() - t0 < 600000:
		rt._process_body(0.5)
		await process_frame
		if ai.busy.size() > 0:
			while ai.busy.size() > 0 and Time.get_ticks_msec() - t0 < 600000:
				await create_timer(0.3).timeout
	rt.running = false
	var reps: Array = w.W["ai"].get("reports", []) if w.W["ai"].get("reports") is Array else []
	var llm := 0
	var rules := 0
	for r in reps.slice(reps0):
		if str(r.get("src", "")) == "llm": llm += 1
		else: rules += 1
	print("  自动: %d 日 用时 %s 天道期数 llm=%d 规则=%d 调用=%d 史官=%d" % [w.day() - d0, ms(t0), llm, rules, int(ai.stats.get("calls", 0)), (w.W["ai"].get("annals", []) as Array).size()])
	check(w.day() - d0 >= 40 and llm >= 3, "自动天道 40 日")
	check(int(ai.stats.get("calls", 0)) <= 12, "调用上限生效 calls=%d" % int(ai.stats.get("calls", 0)))
	var el: Array = ErrorLog.entries()
	print("  错误日志: ", el.slice(-8))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(ai.config_path()))
	print("AI_LIVE3_SUMMARY ", count, " passed, ", fails.size(), " failed ", fails)
	quit(0 if fails.is_empty() else 1)
