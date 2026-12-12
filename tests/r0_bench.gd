extends SceneTree
## R0：直接计时每个系统的 _process（每个跑 60 次取中位数）
func _init() -> void:
	call_deferred("run")

func collect(n: Node, out: Array) -> void:
	if n.has_method("_process") and n.get_script() != null: out.append(n)
	for c in n.get_children(): collect(c, out)

func run() -> void:
	SaveData.dir = "/tmp/r0-prof/"
	DirAccess.make_dir_recursive_absolute(SaveData.dir)
	AppSettings.setv("perf_hud", false)
	var main: Node = load("res://main.gd").new()
	root.add_child(main)
	await process_frame
	var rt: GameRuntime = main.runtime
	rt.import_game(FileAccess.get_file_as_string("res://tests/scen/s2_full.json"))
	main.go("sect")
	main.ui.close()
	rt.running = true
	for i in 10: await process_frame
	var nodes: Array = []
	collect(root, nodes)
	for n in nodes:
		var ts: Array = []
		var mx := 0.0
		for i in 60:
			var t := Time.get_ticks_usec()
			n._process(1.0 / 60.0)
			var d := float(Time.get_ticks_usec() - t) / 1000.0
			ts.append(d); mx = maxf(mx, d)
		ts.sort()
		var tot := 0.0
		for d in ts: tot += d
		print("BENCH %-22s med=%.2f avg=%.2f max=%.2f" % [str(n.get_script().resource_path.get_file()), ts[30], tot / 60.0, mx])
	print("BENCH_DONE")
	AudioKit.quit_tree(self)
