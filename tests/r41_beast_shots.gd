extends SceneTree
## v119 妖兽截图：守山战各类妖兽特写 + 妖王山魈 + 黑蛟。输出 ~/mcp_out/r41/<OUT>/
func _init() -> void:
	run.call_deferred()

func snap(path: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(path)

func wait(k: int) -> void:
	for i in k:
		await process_frame

func run() -> void:
	SaveData.dir = "/tmp/r41-shot/"
	DirAccess.make_dir_recursive_absolute(SaveData.dir)
	AppSettings.setv("perf_hud", false)
	var main: Node = load("res://main.gd").new()
	root.add_child(main)
	await process_frame
	var rt: GameRuntime = main.runtime
	rt.import_game(FileAccess.get_file_as_string("res://tests/scen/s2_full.json"))
	rt.running = false
	rt.state["wx"] = "clear"
	rt.state["level"] = int(OS.get_environment("LVL")) if OS.get_environment("LVL") != "" else 4
	rt.state["res"]["qi"] = 900.0
	main.go("sect")
	main.ui.close()
	var out := OS.get_environment("HOME") + "/mcp_out/r41/" + OS.get_environment("OUT") + "/"
	DirAccess.make_dir_recursive_absolute(out)
	var sect: Node = main._cur
	for n in main.find_children("SkyLook", "", true, false):
		if is_instance_valid(n) and not n.is_queued_for_deletion():
			(n as SkyLook).fixed_day_frac = 0.4
	await wait(10)
	main.ui.execute("defend", {"from": "menu"})
	await wait(5)
	var df: SectDefense = sect.defense
	df.paused = true
	var only_boss := OS.get_environment("ONLY") in ["boss", "jiao"]
	for q in (0 if only_boss else 14):
		df._spawn(false)
	for q in (0 if only_boss else 150):
		df.step(1.0 / 30.0)
	if not only_boss:
		await wait(20)
		await snap(out + "0_wave.png")
	var seen := {}
	for e in df.beasts:
		var k := str(e["kind"])
		if seen.has(k) or float(e["hp"]) <= 0.0 or int(e["stage"]) < 1:
			continue
		seen[k] = true
		sect.interact.cam.focus_at((e["node"] as Node3D).global_position + Vector3(0, 0.6, 0), 6.0)
		await wait(45)
		await snap(out + "1_%s.png" % k)
	if OS.get_environment("ONLY") != "jiao":
		df._spawn(true)
	for q in 60:
		df.step(1.0 / 30.0)
	for e in df.beasts:
		if e["boss"]:
			sect.interact.cam.focus_at((e["node"] as Node3D).global_position + Vector3(0, 2.0, 0), 14.0)
	print("R41 boss spawned")
	if OS.get_environment("ONLY") == "jiao":
		pass
	else:
		await wait(45)
		await snap(out + "2_boss.png")
	print("R41 boss snapped")
	var raid: BeastRaid = sect.raid
	raid.dragon.visible = true
	var cam: Camera3D = root.get_viewport().get_camera_3d()
	var p := cam.global_position - cam.global_transform.basis.z * 45.0 + Vector3(0, 6, 0)
	raid.dragon.global_transform = Transform3D(Basis(Vector3.UP, 0.9), p)
	raid.set_process(false)
	await wait(30)
	await snap(out + "3_jiao.png")
	print("R41_SHOTS_DONE ", seen.keys())
	quit()
