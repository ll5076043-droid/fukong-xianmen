extends SceneTree
## v31 截图：均衡画质 + 性能浮窗打开，宗门场景（完整存档）与弟子页
func _init() -> void:
	call_deferred("run")


func run() -> void:
	SaveData.dir = "/tmp/v31-shot/"
	DirAccess.make_dir_recursive_absolute(SaveData.dir)
	AppSettings.setv("perf_hud", OS.get_environment("NOHUD") == "")
	AppSettings.setv("quality", "medium")
	var main: Node = load("res://main.gd").new()
	root.add_child(main)
	await process_frame
	var rt: GameRuntime = main.runtime
	rt.import_game(FileAccess.get_file_as_string("res://tests/scen/s2_full.json"))
	rt.running = true
	main.go("sect")
	main.ui.close()
	var out := OS.get_environment("HOME") + "/mcp_out/v31/"
	DirAccess.make_dir_recursive_absolute(out)
	var tag := "portrait" if root.size.y > root.size.x else "landscape"
	for k in 150:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out + tag + "_sect.png")
	var cam: Orbit = root.get_viewport().get_camera_3d()
	cam.dist = 45.0
	cam.apply()
	for k in 30:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out + tag + "_close.png")
	main.go("map")
	for k in 60:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out + tag + "_map.png")
	AppSettings.setv("perf_hud", false)
	print("V31_SHOTS_DONE")
	AudioKit.quit_tree(self)
