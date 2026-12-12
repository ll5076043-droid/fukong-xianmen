extends SceneTree
## v30 妖兽袭山测试：godot --headless --path . --script res://tests/v30_raid_test.gd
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
	SaveData.dir = "/tmp/v30-raid/"
	DirAccess.make_dir_recursive_absolute(SaveData.dir)
	main = load("res://main.gd").new()
	root.add_child(main)
	await process_frame
	var rt: GameRuntime = main.runtime
	rt.running = false
	ok("import", rt.import_game(FileAccess.get_file_as_string("res://tests/scen/s1_v3.json")))
	rt.running = false
	main.go("sect")
	for k in 3:
		await process_frame
	var cmd: GameCommands = main.ui.commands
	var S: Dictionary = rt.state
	var sect: Node = main._cur
	var raid: BeastRaid = sect.raid
	# 1 选项：原有的保留在前，迎战在最后
	var ev := {"uid": 7001, "id": "beast", "n": S["disciples"].size()}
	var ch: Array = cmd.sect_event_choices(ev)
	ok("old_first_choice_kept", ch[0]["mode"] != "duel")
	ok("duel_last", ch[-1]["mode"] == "duel" and ch.any(func(c): return c["mode"] == "fight"))
	var c0 := cmd.raid_chance()
	ok("chance_range", c0 >= 0.15 and c0 <= 0.95, str(c0))
	ok("target_owned", S["owned"][cmd.raid_target(ev)])
	# 2 迎战：结果确定、不碰游戏随机数
	rt.sim.event_payloads.append(ev)
	var rn0: int = rt.sim.rng_n
	var res0: Dictionary = S["res"].duplicate()
	var rep0: float = S["rep"]
	var xp0: Array = S["disciples"].map(func(d): return float(d["xp"]))
	var won := false
	for t in 12:
		var r: Dictionary = cmd.resolve_sect_event(7001, "duel")
		if r["ok"]:
			won = true
			break
	ok("duel_no_rng", rt.sim.rng_n == rn0)
	ok("duel_eventually_wins", won)
	if won:
		ok("win_reward", S["res"]["stone"] >= res0["stone"] + cmd.raid_reward()["stone"] - 0.01)
		ok("win_rep", S["rep"] >= rep0 + 40.0)
		ok("win_consumes_event", not rt.sim.event_payloads.has(ev))
		ok("win_counts_kill", int(S["stats"].get("raid", 0)) >= 1 and int(S["stats"].get("kill", 0)) >= 1)
	# 确定性：同一事件、同一次尝试结果一样
	var a := {"uid": 8001, "id": "beast", "n": 1}
	var b := {"uid": 8001, "id": "beast", "n": 1}
	var sx: Dictionary = S.duplicate(true)
	var ra: bool = cmd.raid_duel(a)["ok"]
	rt.state.merge(sx, true)
	var rb: bool = cmd.raid_duel(b)["ok"]
	ok("duel_deterministic", ra == rb)
	# 3 到达：抢掠 15%
	S["res"]["stone"] = 1000.0
	S["res"]["herb"] = 200.0
	S["res"]["wood"] = 400.0
	var ev2 := {"uid": 7002, "id": "beast", "n": 1}
	rt.sim.event_payloads.append(ev2)
	var shielded := cmd.raid_shielded(ev2)
	var r2: Dictionary = cmd.raid_arrive(ev2)
	if not shielded:
		ok("plunder_15pct", not r2["ok"] and absf(S["res"]["stone"] - 850.0) < 0.01 and absf(S["res"]["herb"] - 170.0) < 0.01 and absf(S["res"]["wood"] - 340.0) < 0.01)
	else:
		ok("plunder_15pct", r2["ok"])
	ok("arrive_consumes", not rt.sim.event_payloads.has(ev2))
	# 护山大阵：在目标岛上放一座 shield 后自动击退
	var ev3 := {"uid": 7003, "id": "beast", "n": 1}
	var t3 := cmd.raid_target(ev3)
	var tile: Vector2i = rt.sim.isl_tiles[t3][0]
	S["buildings"].append({"id": 9999, "type": "shield", "x": tile.x, "z": tile.y, "lvl": 1, "rot": 0})
	ok("shield_detected", cmd.raid_shielded(ev3))
	rt.sim.event_payloads.append(ev3)
	var st0: float = S["res"]["stone"]
	var r3: Dictionary = cmd.raid_arrive(ev3)
	ok("shield_repels", r3["ok"] and S["res"]["stone"] > st0)
	S["buildings"].pop_back()
	# 4 画面与计时
	var ev4 := {"uid": 7004, "id": "beast", "n": 1}
	rt.sim.event_payloads.append(ev4)
	rt.running = true
	raid.step(0.1)
	ok("dragon_visible", raid.dragon.visible)
	var p_start: Vector3 = raid.dragon.position
	raid.step(10.0)
	ok("dragon_moves", raid.dragon.position.distance_to(p_start) > 5.0)
	ok("timer_advances", absf(float(ev4["raid_t"]) - 10.1) < 0.01)
	rt.running = false
	raid.step(5.0)
	ok("timer_paused", absf(float(ev4["raid_t"]) - 10.1) < 0.01)
	main.ui.hud.refresh()
	ok("banner_raid", main.ui.hud.banner.visible and main.ui.hud.banner_title.text.begins_with("妖兽袭山") and main.ui.hud.banner_btn.text.contains("迎战"))
	rt.running = true
	var got := []
	raid.resolved.connect(func(t, g): got.append([t, g]))
	raid.step(30.0)
	ok("arrival_resolves", got.size() == 1 and not rt.sim.event_payloads.has(ev4) and not raid.dragon.visible)
	rt.running = false
	# 5 其他原有应对照常结束袭山
	var ev5 := {"uid": 7005, "id": "beast", "n": 1}
	rt.sim.event_payloads.append(ev5)
	var r5: Dictionary = cmd.resolve_sect_event(7005, "fight")
	ok("old_fight_still_works", r5["ok"] and not rt.sim.event_payloads.has(ev5))
	print("V30_RAID_SUMMARY %d / %d" % [n - fails, n])
	if fails == 0:
		print("V30_RAID_ALL_PASS")
	AudioKit.quit_tree(self, 0 if fails == 0 else 1)
