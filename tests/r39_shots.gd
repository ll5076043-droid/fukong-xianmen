extends SceneTree
## v115 截图：几个时辰的光影。输出 ~/mcp_out/r39/<OUT>/
func _init() -> void:
	run.call_deferred()

func snap(path: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(path)

func wait(k: int) -> void:
	for i in k:
		await process_frame

func run() -> void:
	SaveData.dir = "/tmp/r39-shot/"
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
	var out := OS.get_environment("HOME") + "/mcp_out/r39/" + OS.get_environment("OUT") + "/"
	DirAccess.make_dir_recursive_absolute(out)
	main.go("sect")
	main.ui.close()
	await wait(20)
	var sky: SkyLook = main._cur.sky_look
	for f in [0.45, 0.72]:
		sky.fixed_day_frac = f
		await wait(3)
		await snap(out + "t%03d.png" % int(f * 1000))
	quit(0)
