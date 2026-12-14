extends SceneTree
## v60 截图（竖屏）：灵兽园麒麟近景/中景、等级三档、守山妖王出场镜头。输出 ~/mcp_out/v60/<OUT>/
func _init() -> void:
	run.call_deferred()

func snap(path: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(path)

func wait(k: int) -> void:
	for i in k:
		await process_frame

func run() -> void:
	SaveData.dir = "/tmp/v60-shot/"
	DirAccess.make_dir_recursive_absolute(SaveData.dir)
	AppSettings.setv("perf_hud", false)
	AppSettings.setv("quality", "high")
	var main: Node = load("res://main.gd").new()
	root.add_child(main)
	await process_frame
	var rt: GameRuntime = main.runtime
	rt.import_game(FileAccess.get_file_as_string("res://tests/scen/s2_full.json"))
	rt.running = false
	rt.state["wx"] = "clear"
	main.go("sect")
	main.ui.close()
	var out := OS.get_environment("HOME") + "/mcp_out/v60/" + OS.get_environment("OUT") + "/"
	DirAccess.make_dir_recursive_absolute(out)
	var sect: Node = main._cur
	for n in main.find_children("SkyLook", "", true, false):
		if is_instance_valid(n) and not n.is_queued_for_deletion():
			(n as SkyLook).fixed_day_frac = 0.42
	await wait(20)
	if main.ui.hud != null:
		main.ui.hud.visible = false
	var pets: SectPets = sect.pets
	print("V60 pets ", pets.pets.size())
	var cam: Orbit = sect.interact.cam
	var pid: int = pets.pets.keys()[0]
	var home: Vector3 = pets.pets[pid]["home"]
	cam.focus_at(home + Vector3(0, 0.3, 0), 4.5)
	await wait(90)
	await snap(out + "0_qilin_close.png")
	cam.set_goal(null, -1.0, cam.goal_yaw() + 70.0)
	await wait(60)
	await snap(out + "1_qilin_side.png")
	cam.focus_at(home + Vector3(0, 0.3, 0), 9.0)
	await wait(70)
	await snap(out + "2_garden_mid.png")
	for b in rt.state["buildings"]:
		if String(b["type"]) == "beast":
			b["lvl"] = 6
	print("V60 lvl up")
	sect.call("_sync_buildings", false)
	print("V60 synced ", pets.pets.size())
	cam.focus_at(home + Vector3(0, 0.3, 0), 6.0)
	await wait(70)
	await snap(out + "3_garden_t2.png")
	# 落剑与妖王镜头
	var df: SectDefense = sect.defense
	df.paused = true
	df.start()
	await wait(5)
	cam.focus_at(df.target() + Vector3(0, 0.5, 0), 14.0)
	await wait(50)
	var g0 := df.target() + Vector3(1.5, 0, 1.0)
	g0.y = sect.ground(g0.x, g0.z)
	df.tap_cd = 0.0
	df.tap(cam.unproject_position(g0))
	for q in 9:
		df.step(1.0 / 60.0)
	await wait(1)
	await snap(out + "4_sword_fall.png")
	for q in 10:
		df.step(1.0 / 60.0)
	await wait(1)
	await snap(out + "5_sword_stuck.png")
	df.call("_spawn", true)
	for q in 40:
		df.step(1.0 / 30.0)
	await wait(70)
	await snap(out + "6_boss_frame.png")
	print("V60_SHOTS_DONE")
	quit()
