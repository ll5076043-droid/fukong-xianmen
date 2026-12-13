extends SceneTree
## R5 截图：灵潮极光（傍晚/夜）、法阵、灵光连击飘字、新手引导页。输出 ~/mcp_out/r5/<OUT>/
func _init() -> void:
	run.call_deferred()

func snap(path: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(path)

func wait(k: int) -> void:
	for i in k:
		await process_frame

func run() -> void:
	SaveData.dir = "/tmp/r5-shot/"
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
	var out := OS.get_environment("HOME") + "/mcp_out/r5/" + OS.get_environment("OUT") + "/"
	DirAccess.make_dir_recursive_absolute(out)
	var sect: Node = main._cur
	var vfx: SectVfx = sect.vfx
	var cam: Orbit = root.get_viewport().get_camera_3d()
	var hall: Dictionary = {}
	for b in rt.state["buildings"]:
		if b["type"] == "hall": hall = b
	var hp: Vector3 = sect.building_info(int(hall["id"]))["pos"]
	for frac in [float(OS.get_environment("FRAC")) if OS.has_environment("FRAC") else 0.9]:
		for n in main.find_children("SkyLook", "", true, false):
			if is_instance_valid(n) and not n.is_queued_for_deletion():
				(n as SkyLook).fixed_day_frac = frac
		rt.state["_tide"]["on"] = 1
		rt.state["_tide"]["t"] = 45
		vfx.tide_k = 1.0
		cam.focus_at(hp + Vector3(0, 0, 4), 46.0)
		cam.pitch_far = -14.0
		cam.pitch_near = -10.0
		cam.pitch = -12.0
		cam.set("_g_pitch", -12.0)
		await wait(20)
		vfx.fx_tide()
		await wait(25)
		await snap(out + "tide_%d.png" % int(frac * 100))
		print("AURK ", vfx.sky._sky_mat.get_shader_parameter("aur_k"), " same=", vfx.sky == sect.sky_look, " env_sky=", vfx.sky.env.sky != null and vfx.sky.env.sky.sky_material == vfx.sky._sky_mat, " bg=", vfx.sky.env.background_mode)
	if OS.has_environment("ONLY_TIDE"):
		AudioKit.quit_tree(self)
		return
	# 法阵近景 + 连击飘字
	for n in main.find_children("SkyLook", "", true, false):
		if is_instance_valid(n) and not n.is_queued_for_deletion():
			(n as SkyLook).fixed_day_frac = 0.45
	rt.state["_tide"]["on"] = 0
	cam.pitch_far = -52.0
	cam.pitch_near = -24.0
	cam.focus_at(hp, 30.0)
	await wait(25)
	vfx.rune(hp + Vector3(0, 0, 7), 6.0, Color(1.0, 0.82, 0.4), 40.0, 0.1)
	await wait(12)
	vfx.fx_orb(hp + Vector3(-3, 4, 6), 46, 4)
	await wait(3)
	await snap(out + "rune_orb.png")
	main.ui.open_page("guide")
	await wait(30)
	await snap(out + "guide.png")
	main.ui.open_page("overview")
	await wait(20)
	main.ui.scroll.scroll_vertical = 900
	await wait(10)
	await snap(out + "overview_layout.png")
	AudioKit.quit_tree(self)
