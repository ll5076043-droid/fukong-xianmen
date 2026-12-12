extends SceneTree
## R3 角色截图：竖屏 540x1200。大殿中景 + 跟拍几个弟子（走路 / 干活 / 打坐）。输出 ~/mcp_out/r3/<OUT>/
func _init() -> void:
	run.call_deferred()

func snap(path: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(path)

func wait(k: int) -> void:
	for i in k:
		await process_frame

func run() -> void:
	SaveData.dir = "/tmp/r3-shot/"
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
	var out := OS.get_environment("HOME") + "/mcp_out/r3/" + OS.get_environment("OUT") + "/"
	DirAccess.make_dir_recursive_absolute(out)
	var sect: Node = main._cur
	var cam: Orbit = root.get_viewport().get_camera_3d()
	for n in main.find_children("SkyLook", "", true, false):
		if is_instance_valid(n) and not n.is_queued_for_deletion():
			(n as SkyLook).fixed_day_frac = 0.4
	var anim: DiscipleAnim = sect.anim
	print("R3 use_chars=", anim.use_chars, " chars=", anim.chars.size())
	# 差事轮着分：干活 / 修炼 / 闭关 / 待命，方便每种动作都拍到
	var jobs := ["work", "cult", "work", "secl", "cult", "idle"]
	var ji := 0
	for d in rt.state["disciples"]:
		d["job"] = jobs[ji % jobs.size()]
		ji += 1
	anim.sync()
	# 让大家先走一会儿，散到各自岗位
	for q in 400:
		anim.advance(1.0 / 30.0)
	var hall: Dictionary = {}
	for b in rt.state["buildings"]:
		if b["type"] == "hall": hall = b
	var hp: Vector3 = sect.building_info(int(hall["id"]))["pos"]
	cam.focus_at(hp, 22.0)
	await wait(60)
	await snap(out + "0_hall.png")
	var picked := {}
	for k in anim.brains:
		var br: Dictionary = anim.brains[k]
		var tag := str(br["mode"]) if str(br["mode"]) != "arrive" else str(br["act"])
		if picked.has(tag):
			continue
		picked[tag] = k
	var i := 1
	for tag in picked:
		var br2: Dictionary = anim.brains[picked[tag]]
		cam.focus_at(br2["pos"] as Vector3 + Vector3(0, 0.6, 0), 7.5)
		await wait(45)
		await snap(out + "%d_%s.png" % [i, tag])
		print("R3 shot ", tag, " clip ", anim.clip_of(br2))
		i += 1
		if i > 6:
			break
	print("R3_SHOTS_DONE")
	quit()
