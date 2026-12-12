extends SceneTree
## v31 帧耗时对比（新旧版都能跑，需在有窗口的渲染下跑）：同一存档，记录 400 帧的脚本耗时与整帧耗时
func _init() -> void:
	call_deferred("run")
func run() -> void:
	SaveData.dir = "/tmp/v31-fb/"
	DirAccess.make_dir_recursive_absolute(SaveData.dir)
	var main: Node = load("res://main.gd").new()
	root.add_child(main)
	await process_frame
	main.runtime.import_game(FileAccess.get_file_as_string("res://tests/scen/s2_full.json"))
	main.runtime.running = true
	main.runtime.state["speed"] = 4
	main.go("sect")
	main.ui.close()
	for i in 60: await process_frame
	var proc := []
	var wall := []
	var t := Time.get_ticks_usec()
	for i in 400:
		await process_frame
		var n := Time.get_ticks_usec()
		wall.append((n - t) / 1000.0)
		t = n
		proc.append(Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0)
	proc.sort(); wall.sort()
	var pa := 0.0
	for v in proc: pa += v
	var wa := 0.0
	for v in wall: wa += v
	print("FRAME_BENCH script_avg=%.2f script_p99=%.2f script_max=%.2f wall_avg=%.1f wall_p99=%.1f wall_max=%.1f" % [pa/400, proc[395], proc[399], wa/400, wall[395], wall[399]])
	quit()
