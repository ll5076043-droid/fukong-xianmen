extends SceneTree
## v31 卡顿基准（新旧两版都能跑）：同一存档、同一操作，量 CPU 耗时（微秒）。
## godot --headless --path . --script res://tests/v31_bench.gd
var main: Node


func _init() -> void:
	call_deferred("run")


func us(f: Callable, reps := 1) -> float:
	var t := Time.get_ticks_usec()
	for i in reps:
		f.call()
	return float(Time.get_ticks_usec() - t) / reps


func run() -> void:
	SaveData.dir = "/tmp/v31-bench/"
	DirAccess.make_dir_recursive_absolute(SaveData.dir)
	main = load("res://main.gd").new()
	root.add_child(main)
	await process_frame
	var rt: GameRuntime = main.runtime
	rt.import_game(FileAccess.get_file_as_string("res://tests/scen/s2_full.json"))
	rt.running = false
	main.go("sect")
	for i in 4:
		await process_frame
	var sect: Node = main._cur
	sect.refresh_state()
	# 1 灵光出现（每局每十几秒一次）
	var a := us(func(): rt.sim.spawn_orb(); sect.refresh_state(), 5)
	# 2 灵光消失
	var b := us(func():
		if not rt.sim.orb_payloads.is_empty():
			rt.sim.orb_payloads.pop_back()
		sect.refresh_state(), 5)
	# 3 弟子外出 / 回山
	var d0: Dictionary = rt.state["disciples"][0]
	var c := us(func(): d0["away"] = not d0.get("away", false); sect.refresh_state(), 6)
	# 4 无变化时的例行检查（每 0.5 秒一次）
	var e := us(func(): sect.refresh_state(), 50)
	# 5 HUD 刷新（每 0.5 秒一次），灵石小幅变化
	var hud: GameHud = main.ui.hud
	var f := us(func(): rt.state["res"]["stone"] = float(rt.state["res"]["stone"]) + 11.0; hud.refresh(), 20)
	# 6 静态数据读取
	var g := us(func(): SectSim.load_data(), 20)
	# 7 一次完整的游戏秒推进 + 界面通知
	rt.running = true
	var cnt := [0]
	rt.state_changed.connect(func(): cnt[0] += 1)
	for i in 60:
		rt._process(1.0 / 60.0)
	rt.running = false
	print("BENCH orb_spawn_us=%.0f orb_expire_us=%.0f disciple_away_us=%.0f idle_check_us=%.0f hud_refresh_us=%.0f load_data_us=%.0f state_changed_per_60_frames=%d" % [a, b, c, e, f, g, cnt[0]])
	print("BENCH_DONE")
	AudioKit.quit_tree(self)
