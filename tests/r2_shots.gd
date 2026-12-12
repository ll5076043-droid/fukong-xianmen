extends SceneTree
## R2 截图：大殿近景 / 中景 / 全景（竖屏）。ENV OUT
func _init() -> void:
	call_deferred("run")

func snap(path: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(path)

func wait(k: int) -> void:
	for i in k:
		await process_frame

func run() -> void:
	SaveData.dir = "/tmp/r2-shot/"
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
	var out := OS.get_environment("HOME") + "/mcp_out/r2/" + OS.get_environment("OUT") + "/"
	DirAccess.make_dir_recursive_absolute(out)
	var sect: Node = main._cur
	var cam: Orbit = root.get_viewport().get_camera_3d()
	for n in main.find_children("SkyLook", "", true, false):
		if is_instance_valid(n) and not n.is_queued_for_deletion():
			(n as SkyLook).fixed_day_frac = 0.4
	var hall: Dictionary = {}
	for b in rt.state["buildings"]:
		if b["type"] == "hall": hall = b
	var hp: Vector3 = sect.building_info(int(hall["id"]))["pos"]
	var i := 0
	for d in [16.0, 30.0, 70.0]:
		cam.focus_at(hp, d)
		await wait(50)
		await snap(out + "%d_d%d.png" % [i, int(d)])
		i += 1
	print("R2_SHOTS_DONE")
	quit()
