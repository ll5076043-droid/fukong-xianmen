extends SceneTree
## v91 截图：名山历练飞行路线（地图）与任务页名山卡。输出 ~/mcp_out/r25/<OUT>/
func _init() -> void:
	run.call_deferred()

func snap(path: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(path)

func wait(k: int) -> void:
	for i in k:
		await process_frame

func run() -> void:
	SaveData.dir = "/tmp/r25-shot/"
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
	var w = rt.world
	var a: Dictionary = w.dispatch("train", 8, {"mt": 7})
	var b: Dictionary = w.dispatch("train", 3, {"mt": 3})
	if a.has("m"): a["m"]["p"] = 0.55
	if b.has("m"): b["m"]["p"] = 0.35
	print("dispatch ", a.has("m"), " ", b.has("m"))
	var out := OS.get_environment("HOME") + "/mcp_out/r25/" + OS.get_environment("OUT") + "/"
	DirAccess.make_dir_recursive_absolute(out)
	main.go("map")
	main.ui.close()
	main.ui.hud.visible = false
	await wait(40)
	await snap(out + "map_top.png")
	var mc: Orbit = root.get_viewport().get_camera_3d()
	mc.zoom_by(0.4)
	await wait(90)
	await snap(out + "map_mid.png")
	main.ui.hud.visible = true
	main.ui.open_page("missions")
	await wait(20)
	await snap(out + "missions_page.png")
	var sc: ScrollContainer = main.ui.find_child("*Scroll*", true, false) as ScrollContainer
	if sc != null:
		sc.scroll_vertical = 900
		await wait(10)
		await snap(out + "missions_page2.png")
	quit(0)
