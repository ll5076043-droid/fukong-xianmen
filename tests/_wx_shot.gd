extends SceneTree
func _init() -> void:
	run.call_deferred()
func run() -> void:
	SaveData.dir = "/tmp/wx-shot/"
	DirAccess.make_dir_recursive_absolute(SaveData.dir)
	AppSettings.setv("perf_hud", false)
	var main: Node = load("res://main.gd").new()
	root.add_child(main)
	await process_frame
	var rt: GameRuntime = main.runtime
	rt.state["wx"] = OS.get_environment("WX")
	main.go("sect")
	main.ui.close()
	for i in 120:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("/tmp/wx_%s.png" % OS.get_environment("WX"))
	print("WXDONE ", rt.state.get("wx"))
	quit()
