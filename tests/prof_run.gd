extends SceneTree
## v56 卡顿采样：读 s2_full 存档，让宗门跑 SECS 秒（真实时间），打印各模块累计 / 单帧最大耗时和慢帧。
func _init() -> void:
	run.call_deferred()

func run() -> void:
	SaveData.dir = "/tmp/prof-run/"
	DirAccess.make_dir_recursive_absolute(SaveData.dir)
	AppSettings.setv("quality", OS.get_environment("Q") if OS.has_environment("Q") else "high")
	var main: Node = load("res://main.gd").new()
	root.add_child(main)
	await process_frame
	var rt: GameRuntime = main.runtime
	rt.import_game(FileAccess.get_file_as_string("res://tests/scen/s2_full.json"))
	rt.state["speed"] = int(OS.get_environment("SPEED")) if OS.has_environment("SPEED") else 1
	main.go("sect")
	main.ui.close()
	rt.running = true
	for i in 30:
		await process_frame
	Prof.on = true
	Prof.totals.clear()
	Prof.maxes.clear()
	Prof.frames = 0
	Prof.slow_n = 0
	var slows: Array = []
	var secs := float(OS.get_environment("SECS")) if OS.has_environment("SECS") else 30.0
	var t0 := Time.get_ticks_msec()
	var last := Prof.last_slow
	while Time.get_ticks_msec() - t0 < secs * 1000.0:
		await process_frame
		if Prof.last_slow != last:
			last = Prof.last_slow
			slows.append(last)
	print("FRAMES ", Prof.frames, " slow ", Prof.slow_n, " avg_ms ", secs * 1000.0 / maxf(1, Prof.frames))
	for n in Prof.top(Prof.totals, 20):
		print("SEC %-8s total %7.1f ms  avg %.2f ms  max %.1f ms" % [n, Prof.totals[n] / 1000.0, Prof.totals[n] / 1000.0 / maxf(1, Prof.frames), Prof.maxes[n] / 1000.0])
	for s in slows.slice(0, 40):
		print("SLOW ", s)
	AudioKit.quit_tree(self)
