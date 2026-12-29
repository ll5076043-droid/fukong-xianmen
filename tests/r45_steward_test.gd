extends SceneTree
## v122 执事代管：godot --headless --path . --script res://tests/r45_steward_test.gd
var fails := 0


func ok(name: String, c: bool, info := "") -> void:
	if c:
		print("PASS ", name)
	else:
		fails += 1
		print("FAIL ", name, " ", info)


func _init() -> void:
	run.call_deferred()


func chron_has(rt: GameRuntime, word: String) -> bool:
	for e in rt.world.W["chron"]:
		if str(e["t"]).begins_with("执事代管") and word in str(e["t"]):
			return true
	return false


func run() -> void:
	SaveData.dir = "/tmp/r45-steward/"
	DirAccess.make_dir_recursive_absolute(SaveData.dir)
	var rt := GameRuntime.new()
	root.add_child(rt)
	rt.start()
	rt.import_game(FileAccess.get_file_as_string("res://tests/scen/s2_full.json"))
	rt.running = false
	await process_frame
	var S := rt.state
	var cmd := rt.commands()
	# 旧档默认全关，tick 什么都不做
	ok("old_save_all_off", not Steward.any_on(S))
	S["edict"]["charge"] = 100
	ok("off_does_nothing", Steward.tick(rt).is_empty() and int(S["edict"]["charge"]) == 100)
	# 律令
	ok("cmd_rule_on", cmd.run("steward", {"rule": "edict", "on": true}).get("ok", false))
	var p0 := int(S["edict"]["pulses"])
	Steward.tick(rt)
	ok("edict_pulsed", int(S["edict"]["pulses"]) == p0 + 1 and int(S["edict"]["charge"]) == 0)
	ok("edict_logged", chron_has(rt, "天衍共鸣"))
	S["edict"]["charge"] = 60
	Steward.tick(rt)
	ok("edict_not_full_no_pulse", int(S["edict"]["pulses"]) == p0 + 1)
	cmd.run("steward", {"rule": "edict", "on": false})
	# 晋升：找一个杂役，储备线挡住 / 放行
	var idx := -1
	for i in S["disciples"].size():
		if int(S["disciples"][i]["rank"]) == 0:
			idx = i
			break
	if idx < 0:
		S["disciples"][0]["rank"] = 0
		idx = 0
	for i in S["disciples"].size():
		if i != idx and int(S["disciples"][i]["rank"]) < 3:
			S["disciples"][i]["rank"] = 3     # 只让 idx 一人可晋升，结果好判
	cmd.run("steward", {"rule": "promote", "on": true})
	S["res"]["stone"] = 1050.0                # 付 60 后 990 < 1000
	Steward.tick(rt)
	ok("reserve_blocks_promote", int(S["disciples"][idx]["rank"]) == 0 and absf(float(S["res"]["stone"]) - 1050.0) < 0.01)
	S["res"]["stone"] = 1100.0
	Steward.tick(rt)
	ok("promote_above_reserve", int(S["disciples"][idx]["rank"]) == 1 and absf(float(S["res"]["stone"]) - 1040.0) < 0.01, str(S["res"]["stone"]))
	ok("promote_logged", chron_has(rt, "晋升"))
	cmd.run("steward", {"reserve": "stone", "v": -50})
	ok("reserve_not_negative", int(Steward.st(S)["res"]["stone"]) == 0)
	cmd.run("steward", {"rule": "promote", "on": false})
	var rk := int(S["disciples"][idx]["rank"])
	S["res"]["stone"] = 1.0e5
	S["res"]["pill"] = 1.0e3
	Steward.tick(rt)
	ok("promote_off_stops", int(S["disciples"][idx]["rank"]) == rk)
	# 丹方
	S["recipe"] = 2
	cmd.run("steward", {"rule": "recipe", "on": true})
	var cap: float = rt.sim.res_cap("pill")
	S["res"]["pill"] = cap
	Steward.tick(rt)
	ok("recipe_full_to_qi", int(S["recipe"]) == Steward.QI_RECIPE and int(Steward.st(S)["base"]) == 2)
	S["res"]["pill"] = cap * 0.7
	Steward.tick(rt)
	ok("recipe_mid_stays", int(S["recipe"]) == Steward.QI_RECIPE)
	S["res"]["pill"] = cap * 0.4
	Steward.tick(rt)
	ok("recipe_low_back", int(S["recipe"]) == 2)
	S["res"]["pill"] = cap
	Steward.tick(rt)
	cmd.run("steward", {"rule": "recipe", "on": false})
	ok("recipe_off_restores", int(S["recipe"]) == 2)
	# 存档往返
	cmd.run("steward", {"rule": "promote", "on": true})
	cmd.run("steward", {"reserve": "pill", "v": 35})
	var raw := rt.export_game()
	var rt2 := GameRuntime.new()
	root.add_child(rt2)
	rt2.start()
	rt2.import_game(raw)
	rt2.running = false
	ok("save_roundtrip", Steward.is_on(rt2.state, "promote") and not Steward.is_on(rt2.state, "edict") and int(Steward.st(rt2.state)["res"]["pill"]) == 35)
	var bad: Dictionary = JSON.parse_string(raw)
	bad["gx"]["steward"] = {"on": "x", "res": {"stone": -5}, "base": 99}
	rt2.import_game(JSON.stringify(bad))
	ok("bad_steward_data_safe", not Steward.any_on(rt2.state) and int(Steward.st(rt2.state)["res"]["stone"]) == 0 and int(Steward.st(rt2.state)["base"]) == 2)
	ok("bad_command_rejected", not cmd.run("steward", {"rule": "build_all", "on": true}).get("ok", true))
	# 在线推进时由运行时自动调用
	S["edict"]["charge"] = 100
	cmd.run("steward", {"rule": "edict", "on": true})
	var p1 := int(S["edict"]["pulses"])
	rt.running = true
	rt._process_body(1.0)
	ok("runtime_ticks_steward", int(S["edict"]["pulses"]) == p1 + 1)
	# 界面：宗门事务页的开关和顶栏标记
	var main: Node = load("res://main.gd").new()
	root.add_child(main)
	await process_frame
	await process_frame
	var ui: GameUI = main.ui
	ui.open_page("operations")
	await process_frame
	var cb: CheckBox = ui.content.find_child("steward_promote", true, false)
	ok("ui_checkbox_exists", cb != null and not cb.button_pressed)
	if cb != null:
		cb.button_pressed = true
		await process_frame
		ok("ui_toggle_sets_rule", Steward.is_on(main.runtime.state, "promote"))
		ui.hud.refresh()
		ok("ui_brand_marker", "代管中" in ui.hud.brand.text, ui.hud.brand.text)
		var inc: Button = ui.content.find_child("steward_pill_inc", true, false)
		if inc != null:
			inc.pressed.emit()
		ok("ui_reserve_step", int(Steward.st(main.runtime.state)["res"]["pill"]) == 25)
		var cb2: CheckBox = ui.content.find_child("steward_promote", true, false)
		cb2.button_pressed = false
		await process_frame
		ui.hud.refresh()
		ok("ui_off_marker_gone", not ("代管中" in ui.hud.brand.text))
	print("R45_STEWARD_ALL_PASS" if fails == 0 else "R45_STEWARD_FAILS %d" % fails)
	quit(0 if fails == 0 else 1)
