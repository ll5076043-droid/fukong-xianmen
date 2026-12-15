extends SceneTree
## v64 截图（竖屏）：九州页一统进度卡、结局弹窗。输出 ~/mcp_out/v64/<OUT>/
func _init() -> void:
	run.call_deferred()

func wait(k: int) -> void:
	for i in k:
		await process_frame

func run() -> void:
	SaveData.dir = "/tmp/v64-shot/"
	DirAccess.make_dir_recursive_absolute(SaveData.dir)
	AppSettings.setv("perf_hud", false)
	var main: Node = load("res://main.gd").new()
	root.add_child(main)
	await process_frame
	var rt: GameRuntime = main.runtime
	rt.import_game(FileAccess.get_file_as_string("res://tests/scen/s2_full.json"))
	rt.running = false
	main.go("sect")
	var out := OS.get_environment("HOME") + "/mcp_out/v64/" + OS.get_environment("OUT") + "/"
	DirAccess.make_dir_recursive_absolute(out)
	await wait(20)
	main.ui.open_page("world")
	await wait(30)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out + "0_world.png")
	main.ui.close()
	for r in rt.world.W["regions"]: r["own"] = "P"
	rt.sim.check_ach()
	await wait(90)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out + "1_ending.png")
	print("V64_SHOTS_DONE ", rt.state.has("unified"))
	quit()
