extends SceneTree
## v37 截图：云海 / 天气 / 昼夜（GL 兼容渲染）。ENV WX=clear/snow/rain/storm，NIGHT=1，OUT=子目录名
func _init() -> void:
	call_deferred("run")


func snap(path: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(path)


func wait(k: int) -> void:
	for i in k:
		await process_frame


func run() -> void:
	SaveData.dir = "/tmp/v37-shot/"
	DirAccess.make_dir_recursive_absolute(SaveData.dir)
	AppSettings.setv("perf_hud", false)
	var q := OS.get_environment("Q")
	AppSettings.setv("quality", q if q != "" else "medium")
	var main: Node = load("res://main.gd").new()
	root.add_child(main)
	await process_frame
	var rt: GameRuntime = main.runtime
	rt.import_game(FileAccess.get_file_as_string("res://tests/scen/s2_full.json"))
	rt.running = false
	var wx := OS.get_environment("WX")
	rt.state["wx"] = wx if wx != "" else "clear"
	rt.state["t"] = 0.75 if OS.get_environment("NIGHT") != "" else 0.2
	main.go("sect")
	main.ui.close()
	main.ui.visible = false
	var sect: Node = main._cur
	if OS.get_environment("HIDE") != "":
		for nm in OS.get_environment("HIDE").split(","):
			var hn: Node = sect.find_child(nm, true, false)
			if hn != null:
				hn.visible = false
	var o := OS.get_environment("OUT")
	var out := OS.get_environment("HOME") + "/mcp_out/v37/" + (o if o != "" else "cur") + "/"
	DirAccess.make_dir_recursive_absolute(out)
	var tag: String = "portrait" if root.size.y > root.size.x else "landscape"
	var cam: Orbit = root.get_viewport().get_camera_3d()
	cam.dist = 42.0
	cam.apply()
	await wait(40)
	await snap(out + tag + "_overview.png")
	cam.dist = 95.0
	cam.pitch = -10.0
	cam.apply()
	await wait(20)
	await snap(out + tag + "_sky.png")
	cam.dist = 42.0
	cam.pitch = -35.0
	cam.apply()
	if tag == "landscape":
		print("V37_SHOTS_DONE")
		AudioKit.quit_tree(self)
		return
	var hall: Dictionary = {}
	for b in rt.state["buildings"]:
		if b["type"] == "hall":
			hall = b
	var hp := Vector3(float(hall["x"]) * 2.0 + 1.0, 0, float(hall["z"]) * 2.0 + 1.0)
	hp.y = sect.ground(hp.x, hp.z)
	cam.target = hp + Vector3.UP * 1.5
	cam.dist = 11.0
	cam.pitch = -24.0
	cam.apply()
	await wait(20)
	await snap(out + tag + "_hall.png")
	cam.target = Vector3(0, sect.ground(0, 0) - 6.0, 0)
	cam.dist = 48.0
	cam.pitch = -8.0
	cam.yaw = 200.0
	cam.apply()
	await wait(20)
	await snap(out + tag + "_cliff.png")
	print("V37_SHOTS_DONE")
	AudioKit.quit_tree(self)
