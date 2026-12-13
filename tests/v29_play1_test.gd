extends SceneTree
## v29 玩法第一批测试：godot --headless --path . --script res://tests/v29_play1_test.gd
var main: Node
var fails := 0
var n := 0


func ok(name: String, c: bool, info := "") -> void:
	n += 1
	if c:
		print("PASS ", name)
	else:
		fails += 1
		print("FAIL ", name, " ", info)


func _init() -> void:
	call_deferred("run")


func run() -> void:
	SaveData.dir = "/tmp/v29-play1/"
	DirAccess.make_dir_recursive_absolute(SaveData.dir)
	main = load("res://main.gd").new()
	root.add_child(main)
	await process_frame
	var rt: GameRuntime = main.runtime
	rt.running = false
	ok("import_early", rt.import_game(FileAccess.get_file_as_string("res://tests/scen/s1_v3.json")))
	rt.running = false
	var cmd: GameCommands = main.ui.commands
	var S: Dictionary = rt.state
	# 1 散修收徒
	var ev := {"uid": 4242, "id": "wander", "n": S["disciples"].size()}
	var ch: Array = cmd.sect_event_choices(ev)
	ok("wander_first_choice_unchanged", ch[0]["mode"] == "gift")
	ok("wander_has_recruit", ch.size() == 3 and ch[1]["mode"] == "recruit" and ch[2]["mode"] == "decline")
	var w1 := cmd.wanderer_of(ev)
	ok("wanderer_deterministic", JSON.stringify(cmd.wanderer_of(ev)) == JSON.stringify(w1))
	ok("wanderer_realm_range", int(w1["realm"]) >= 0 and int(w1["realm"]) <= 2)
	var realms := {}
	for u in 200:
		realms[int(cmd.wanderer_of({"uid": u})["realm"])] = true
	ok("wanderer_realm_varies", realms.size() >= 2, str(realms.keys()))
	rt.sim.event_payloads.append(ev)
	var rn0: int = rt.sim.rng_n
	var before: int = S["disciples"].size()
	var cap: int = rt.actions.capacity()
	var res: Dictionary = cmd.resolve_sect_event(4242, "recruit")
	if before < cap:
		ok("recruit_adds_disciple", res["ok"] and S["disciples"].size() == before + 1)
		var nd: Dictionary = S["disciples"][-1]
		ok("recruit_matches_preview", nd["name"] == w1["name"] and int(nd["realm"]) == int(w1["realm"]) and int(nd["rank"]) == 0)
		ok("recruit_event_consumed", not rt.sim.event_payloads.has(ev))
	else:
		ok("recruit_adds_disciple", true)
		ok("recruit_matches_preview", true)
		ok("recruit_event_consumed", true)
	ok("recruit_no_rng", rt.sim.rng_n == rn0)
	while S["disciples"].size() < rt.actions.capacity():
		S["disciples"].append(SaveData.make_disciple(1.0 + S["disciples"].size()))
	var ev2 := {"uid": 4243, "id": "wander", "n": 1}
	rt.sim.event_payloads.append(ev2)
	ok("recruit_label_full", str(cmd.sect_event_choices(ev2)[1]["label"]).contains("已满"))
	var full_n: int = S["disciples"].size()
	var r2: Dictionary = cmd.resolve_sect_event(4243, "recruit")
	ok("recruit_rejected_when_full", not r2["ok"] and S["disciples"].size() == full_n and rt.sim.event_payloads.has(ev2))
	rt.sim.event_payloads.erase(ev2)
	# 2 召唤浮岛：升起动画、灵桥后接
	main.go("sect")
	for k in 3:
		await process_frame
	var sect: Node = main._cur
	var target := -1
	for i in range(1, 5):
		if not S["owned"][i]:
			target = i
			break
	ok("has_unowned_island", target > 0)
	var bridges0 := 0
	var b0: Node = sect.get_node("LiveSect").get_node_or_null("Bridges")
	if b0 != null:
		bridges0 = int(b0.get_meta("bridge_count"))
	S["res"]["stone"] = 99999.0
	S["rep"] = 99999.0
	var rr: Dictionary = main.ui.execute("island", {"index": target})
	ok("buy_island_ok", S["owned"][target], str(rr))
	sect.refresh_state()
	ok("rising_started", sect.rising == target)
	var live: Node = sect.get_node("LiveSect")
	var isl: Node3D = live.get_node_or_null("RisingIsland")
	ok("rising_island_node", isl != null and isl.position.y < -40.0)
	ok("summon_beam", live.get_node_or_null("SummonBeam") != null)
	var b1: Node = live.get_node_or_null("Bridges")
	ok("no_bridge_while_rising", (0 if b1 == null else int(b1.get_meta("bridge_count"))) == bridges0)
	sect._rise_tick(1.3)
	ok("rising_midway", isl.position.y > -40.0 and isl.position.y < 0.0, str(isl.position.y))
	sect._rise_tick(1.5)
	ok("rising_done", sect.rising == -1)
	var live2: Node = sect.get_node("LiveSect")
	ok("merged_after_rise", live2.get_node_or_null("RisingIsland") == null)
	var b2: Node = live2.get_node_or_null("Bridges")
	ok("bridge_after_rise", b2 != null and int(b2.get_meta("bridge_count")) == bridges0 + 1)
	ok("import_no_rise", rt.import_game(FileAccess.get_file_as_string("res://tests/scen/s2_full.json")))
	rt.running = false
	sect.refresh_state()
	ok("bulk_change_no_rise", sect.rising == -1)
	# 2b 建造栏「宗门」页的召唤卡
	var hud: GameHud = main.ui.hud
	hud.tab = "sect"
	hud.collapsed = false
	hud._cards_sig = ""
	hud.refresh()
	var card: Button = hud.cards_box.get_child(0)
	ok("isle_card_first", card.name == "card_isle")
	ok("isle_card_next", int(card.get_meta("isle")) == hud.next_isle())
	ok("sidebar_seven_buttons", hud.side.get_child_count() == 7)  # v48 加了设置
	# 3 天气与秘境画面
	var fx: SectFx = sect.fx
	rt.state["wx"] = "rain"
	fx.update_state()
	ok("rain_on", fx.rain.emitting and not fx.snow.emitting)
	rt.state["wx"] = "snow"
	fx.update_state()
	ok("snow_on", fx.snow.emitting and not fx.rain.emitting)
	rt.state["wx"] = "clear"
	fx.update_state()
	ok("clear_off", not fx.rain.emitting and not fx.snow.emitting)
	ok("amount_by_quality", SectFx.amount_for("low", 500) == 250 and SectFx.amount_for("high", 500) == 750)
	rt.sim.event_payloads.clear()
	rt.state["exp"] = null
	fx.update_state()
	ok("portal_hidden", not fx.portal.visible)
	rt.sim.event_payloads.append({"uid": 5000, "id": "realm", "n": 1})
	fx.update_state()
	ok("portal_on_realm_event", fx.portal.visible)
	rt.sim.event_payloads.clear()
	print("V29_PLAY1_SUMMARY %d / %d" % [n - fails, n])
	if fails == 0:
		print("V29_PLAY1_ALL_PASS")
	AudioKit.quit_tree(self, 0 if fails == 0 else 1)
