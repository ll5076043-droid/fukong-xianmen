extends SceneTree
## R0 截图：几个时辰 / 天气下的宗门（ENV OUT、FRACS="0.3,0.5"、WX=clear）
func _init() -> void:
	call_deferred("run")

func snap(path: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(path)

func wait(k: int) -> void:
	for i in k:
		await process_frame

func run() -> void:
	SaveData.dir = "/tmp/r0-shot/"
	DirAccess.make_dir_recursive_absolute(SaveData.dir)
	AppSettings.setv("perf_hud", false)
	AppSettings.setv("quality", "high")
	var main: Node = load("res://main.gd").new()
	root.add_child(main)
	await process_frame
	var rt: GameRuntime = main.runtime
	rt.import_game(FileAccess.get_file_as_string("res://tests/scen/s2_full.json"))
	rt.running = false
	var wx := OS.get_environment("WX")
	rt.state["wx"] = wx if wx != "" else "clear"
	main.go("sect")
	main.ui.close()
	var out := OS.get_environment("HOME") + "/mcp_out/r0/" + OS.get_environment("OUT") + "/"
	DirAccess.make_dir_recursive_absolute(out)
	var cam: Orbit = root.get_viewport().get_camera_3d()
	cam.dist = 46.0
	cam.apply()
	await wait(10)
	var fr := OS.get_environment("FRACS")
	for f in (fr if fr != "" else "0.3,0.5,0.72,0.9").split(","):
		var sk: SkyLook = null
		for n in main.find_children("SkyLook", "", true, false):
			if is_instance_valid(n) and not n.is_queued_for_deletion(): sk = n
		sk.fixed_day_frac = float(f)
		sk.update_daynight(float(f))
		await wait(int(OS.get_environment("WAITF")) if OS.get_environment("WAITF") != "" else 25)
		await snap(out + "f%s.png" % f)
	print("R0_SHOTS_DONE")
	AudioKit.quit_tree(self)
