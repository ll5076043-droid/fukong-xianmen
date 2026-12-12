extends SceneTree
## v38 截图：界面（GL 兼容渲染）。ENV OUT=子目录名
func _init() -> void:
	call_deferred("run")


func snap(path: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(path)


func wait(k: int) -> void:
	for i in k:
		await process_frame


func run() -> void:
	SaveData.dir = "/tmp/v38-shot/"
	DirAccess.make_dir_recursive_absolute(SaveData.dir)
	AppSettings.setv("perf_hud", false)
	AppSettings.setv("quality", "medium")
	var main: Node = load("res://main.gd").new()
	root.add_child(main)
	await process_frame
	var rt: GameRuntime = main.runtime
	rt.import_game(FileAccess.get_file_as_string("res://tests/scen/s2_full.json"))
	rt.running = false
	rt.state["wx"] = "clear"
	rt.state["t"] = 0.2
	main.go("sect")
	main.ui.close()
	var o := OS.get_environment("OUT")
	var out := OS.get_environment("HOME") + "/mcp_out/v38/" + (o if o != "" else "cur") + "/"
	DirAccess.make_dir_recursive_absolute(out)
	var tag: String = "portrait" if root.size.y > root.size.x else "landscape"
	var cam: Orbit = root.get_viewport().get_camera_3d()
	cam.dist = 42.0
	cam.apply()
	await wait(30)
	await snap(out + tag + "_hud.png")
	var pages := OS.get_environment("PAGES")
	for pg in (pages if pages != "" else "overview,build,disciples,events,world,market").split(","):
		main.ui.open_page(pg)
		await wait(8)
		await snap(out + tag + "_" + pg + ".png")
	print("V38_SHOTS_DONE")
	AudioKit.quit_tree(self)
