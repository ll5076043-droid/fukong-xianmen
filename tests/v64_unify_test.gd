extends SceneTree
## v64：一统九州（治理上限、都城门槛、攻城间隔、目标链、结局）
var fails := 0

func ok(name: String, c: bool, info := "") -> void:
	if c: print("PASS ", name)
	else:
		fails += 1
		print("FAIL ", name, " ", info)

func _init() -> void:
	call_deferred("run")

func run() -> void:
	SaveData.dir = "/tmp/v64-unify/"
	DirAccess.make_dir_recursive_absolute(SaveData.dir)
	var rt := GameRuntime.new()
	root.add_child(rt)
	rt.running = false
	rt.start(2024, SaveData.new_state())
	var w := rt.world
	ok("start_one_region", w.owned_count() == 1, str(w.owned_count()))
	ok("cap_lv1", w.gov_cap() == 1)
	# 九州全是他派都城
	var target := -1
	for r in 9:
		if not WorldCore.is_player(w.W["regions"][r]["own"]):
			target = r
			break
	var f := int(w.W["regions"][target]["own"])
	ok("capital_detect", w.capital_of(target) == f)
	ok("occupy_blocked_by_cap", w.occupy_block(target).contains("最多治理"), w.occupy_block(target))
	rt.state["level"] = 2
	ok("cap_lv2", w.gov_cap() == 3)
	ok("occupy_needs_war", w.occupy_block(target).contains("宣战"), w.occupy_block(target))
	w.act("faction.declare_war", {"a": "P", "b": f}, "player")
	var war := w.war_of("P", f)
	ok("war_on", not war.is_empty())
	war["score"] = 7.0 if WorldCore.is_player(war["a"]) else -7.0
	ok("capital_needs_10", not w.allowed("region.occupy", {"r": target}), w.occupy_block(target))
	war["score"] = 10.0 if WorldCore.is_player(war["a"]) else -10.0
	ok("capital_occupy_ok", w.allowed("region.occupy", {"r": target}), w.occupy_block(target))
	# 攻城间隔
	war["score"] = 0.0
	rt.state["res"]["stone"] = 5000.0
	ok("siege_ready", w.allowed("war.siege", {"r": target}))
	w.siege(target)
	ok("siege_gap", not w.allowed("war.siege", {"r": target}) and w.siege_wait(target) > 0.4)
	w.W["d"] += 0.6
	ok("siege_ready_again", w.allowed("war.siege", {"r": target}))
	# 占领与目标链
	war["score"] = 10.0 if WorldCore.is_player(war["a"]) else -10.0
	w.act("region.occupy", {"r": target}, "player")
	ok("owned_2", w.owned_count() == 2 and rt.sim.owned_regions() == 2)
	# 直接把剩下的州给我方，验证 u3/u6/u9 与结局标记
	for r in 9: w.W["regions"][r]["own"] = "P"
	rt.sim.check_ach()
	ok("ach_u3_u6_u9", rt.state["ach"].get("u3", 0) == 1 and rt.state["ach"].get("u6", 0) == 1 and rt.state["ach"].get("u9", 0) == 1)
	ok("unified_flag", rt.state.has("unified") and not bool(rt.state["unified"]["shown"]))
	ok("codex_has_u9", Codex.ACH.any(func(a): return a[0] == "u9"))
	ok("goal_order", GameHud.GOAL_ORDER.has("u3") and GameHud.GOAL_ORDER.has("u9") and GameHud.GOAL_ORDER.back() == "tm")
	# 群雄合纵
	for r in 9: w.W["regions"][r]["own"] = -1
	w.W["regions"][4]["own"] = "P"
	ok("coal_zero", w.coalition() == 0.0)
	for r in [0, 1, 2, 3]: w.W["regions"][r]["own"] = "P"
	ok("coal_5", absf(w.coalition() - 0.6) < 0.001, str(w.coalition()))
	var f2 := 5
	w.W["regions"][5]["own"] = f2
	var p0: float = float(w.W["fac"][7]["pow"])
	w.W["regions"][8]["own"] = 7
	w.W["regions"][6]["own"] = "P"
	w.coalition_rise()
	ok("coal_rise", bool(w.ensure().get("coal", false)) and absf(float(w.W["fac"][7]["pow"]) - p0 * 1.3) < 0.01)
	w.act("faction.declare_war", {"a": "P", "b": f2}, "player")
	ok("siege_def_has_coal", absf(w.siege_defense(5) - (float(w.W["fac"][f2]["pow"]) * 0.45 + 0.8 * w.player_power())) < 0.01, str(w.siege_defense(5)))
	ok("siege_chance_range", w.siege_chance(5) > 0.0 and w.siege_chance(5) < 1.0)
	for r in 9: w.W["regions"][r]["own"] = "P"
	# 存档往返
	var raw := rt.export_game()
	var rt2 := GameRuntime.new()
	root.add_child(rt2)
	rt2.running = false
	ok("import", rt2.import_game(raw))
	ok("roundtrip_owned", rt2.world.owned_count() == 9, str(rt2.world.owned_count()))
	ok("roundtrip_unified", rt2.state.has("unified"))
	ok("roundtrip_coal", bool(rt2.world.ensure().get("coal", false)))
	print("V64_UNIFY_ALL_PASS" if fails == 0 else "V64_UNIFY_FAIL %d" % fails)
	quit(0 if fails == 0 else 1)
