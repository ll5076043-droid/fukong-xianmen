extends SceneTree
## v59：祈天、重置存档、天机 / 交谈页卡片化
var fails := 0


func ok(c: bool, m: String) -> void:
	if c:
		print("OK ", m)
	else:
		fails += 1
		print("FAIL ", m)


func _init() -> void:
	run.call_deferred()


func _labels_bad(n: Node) -> int:
	var bad := 0
	for l in n.find_children("*", "Label", true, false):
		var t := (l as Label).text
		for i in t.length():
			var c := t.unicode_at(i)
			if c >= 0x10000 or c == 0xFE0F or (c >= 0x2600 and c <= 0x27BF) or c == 0x23F3 or c == 0x2705:
				bad += 1
				print("GLYPH ", t)
				break
	return bad


func run() -> void:
	SaveData.dir = "/tmp/v59-pray/"
	DirAccess.make_dir_recursive_absolute(SaveData.dir)
	var main: Node = load("res://main.gd").new()
	root.add_child(main)
	await process_frame
	await process_frame
	var ui: GameUI = main.ui
	var s: Dictionary = ui.runtime.state
	# 祈天花费与效果
	ok(GameCommands.PRAY_OPTS.size() == 5, "five pray options")
	s["level"] = 1
	var storm: Dictionary = ui.commands.pray_option("storm")
	ok(ui.commands.pray_cost(storm) == [500, 10], "storm cost at level 1")
	s["level"] = 3
	ok(ui.commands.pray_cost(ui.commands.pray_option("rain")) == [540, 5], "rain cost at level 3")
	s["res"]["stone"] = 5000
	s["res"]["pill"] = 50
	var r: Dictionary = ui.execute("pray", {"w": "rain"})
	ok(r["ok"] and s["wx"] == "rain" and float(s["wxT"]) == 150.0, "pray rain sets weather 150s")
	ok(int(s["res"]["stone"]) == 5000 - 540 and int(s["res"]["pill"]) == 45, "pray deducts cost")
	s["res"]["stone"] = 10
	var r2: Dictionary = ui.execute("pray", {"w": "storm"})
	ok(not r2["ok"] and s["wx"] == "rain", "pray fails when poor")
	ok(not ui.execute("pray", {"w": "xx"})["ok"], "unknown weather rejected")
	# 祈天页
	s["res"]["stone"] = 5000
	ui.open_page("pray")
	await process_frame
	ok(ui.title.text == "祈天", "pray page title")
	for id in ["clear", "mist", "rain", "snow", "storm"]:
		ok(ui.content.find_child("Pray_" + id, true, false) != null, "pray card " + id)
	ok(ui.content.find_child("PrayStats", true, false) != null, "pray stats")
	ok(ui.content.find_child("cmd_pray", true, false) != null or ui.content.find_children("*", "Button", true, false).size() >= 5, "pray buttons")
	# 顶部天象可点
	var clock: Label = ui.hud.clock_label if ui.hud != null else null
	ok(clock != null and clock.mouse_filter == Control.MOUSE_FILTER_STOP, "hud clock tappable")
	ui.open_page("overview")
	if clock != null:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = false
		ui.hud._clock_input(ev)
	ok(ui.page == "pray", "hud clock opens pray")
	ui.open_page("operations")
	await process_frame
	ok(ui.content.find_child("PrayEntry", true, false) != null and ui.content.find_child("open_pray", true, false) != null, "operations pray entry")
	# 重置存档
	ui.open_page("save")
	await process_frame
	ok(ui.content.find_child("ResetCard", true, false) != null and ui.content.find_child("reset_save", true, false) != null, "reset card")
	s["day"] = 40
	ui.runtime.state["buildings"].append({"id": 999, "type": "field", "x": 2, "z": 2, "lvl": 1, "rot": 0})
	var rr: Dictionary = ui.execute("reset", {})
	var ns: Dictionary = ui.runtime.state
	ok(rr["ok"] and not is_same(ns, s), "reset replaces state")
	ok(int(ns["day"]) <= 1 and ns["buildings"].size() == 1 and ns["disciples"].size() == 3, "reset gives fresh sect")
	ok(SaveData.load_game()["state"] != null and int(SaveData.load_game()["state"]["day"]) <= 1, "reset saved to slot 1")
	# 天机 / 交谈
	ui.open_page("ai")
	await process_frame
	for nm in ["AiStats", "AiStatusCard", "AiProviderCard", "AiKeyCard", "AiSwitchCard", "AiRunCard", "ai_base", "ai_key", "ai_enabled", "ai_test", "ai_td_now", "ai_sg_now", "ai_preset"]:
		ok(ui.content.find_child(nm, true, false) != null, "ai " + nm)
	ok(_labels_bad(ui.content) == 0, "ai page no missing glyphs")
	ui.open_page("talk")
	await process_frame
	for nm in ["TalkWho", "TalkLog", "TalkInput", "talk_pick", "talk_edit", "talk_send", "talk_reply"]:
		ok(ui.content.find_child(nm, true, false) != null, "talk " + nm)
	ok(_labels_bad(ui.content) == 0, "talk page no missing glyphs")
	var pick: OptionButton = ui.content.find_child("talk_pick", true, false) as OptionButton
	var badopt := 0
	if pick != null:
		for i in pick.item_count:
			if GameUI.plain(pick.get_item_text(i)) != pick.get_item_text(i): badopt += 1
	ok(badopt == 0, "talk picker plain names")
	print("V59_PRAY_FAILS %d" % fails if fails > 0 else "V59_PRAY_ALL_PASS")
	quit(1 if fails > 0 else 0)
