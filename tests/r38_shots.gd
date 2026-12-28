extends SceneTree
## v113 截图：点访客 / 长老后的人物卡与跟随镜头。输出 ~/mcp_out/r38/<OUT>/
func _init() -> void:
	run.call_deferred()

func snap(path: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(path)

func wait(k: int) -> void:
	for i in k:
		await process_frame

func run() -> void:
	SaveData.dir = "/tmp/r38-shot/"
	DirAccess.make_dir_recursive_absolute(SaveData.dir)
	AppSettings.setv("perf_hud", false)
	var main: Node = load("res://main.gd").new()
	root.add_child(main)
	await process_frame
	var rt: GameRuntime = main.runtime
	rt.import_game(FileAccess.get_file_as_string("res://tests/scen/s2_full.json"))
	rt.running = false
	rt.state["wx"] = "clear"
	var out := OS.get_environment("HOME") + "/mcp_out/r38/" + OS.get_environment("OUT") + "/"
	DirAccess.make_dir_recursive_absolute(out)
	main.go("sect")
	main.ui.close()
	await wait(20)
	var sect: Node = main._cur
	var it: SectInteract = sect.interact
	var R: Realms = rt.realms
	rt.world.W["evq"].clear()
	R.queue("rm_seek", R.npc("w1"))
	await wait(5)
	it.start_follow_npc("w1")
	await wait(35)
	await snap(out + "a_guest.png")
	for np in sect.npc_points():
		if str(np[0]) == "elder:1":
			it.start_follow_npc("elder:1")
	await wait(35)
	await snap(out + "b_elder.png")
	quit(0)
