extends SceneTree
## v63 截图（竖屏）：点弟子看详情的弟子卡。输出 ~/mcp_out/v63/<OUT>/
func _init() -> void:
	run.call_deferred()

func wait(k: int) -> void:
	for i in k:
		await process_frame

func run() -> void:
	SaveData.dir = "/tmp/v63-shot/"
	DirAccess.make_dir_recursive_absolute(SaveData.dir)
	AppSettings.setv("perf_hud", false)
	var main: Node = load("res://main.gd").new()
	root.add_child(main)
	await process_frame
	var rt: GameRuntime = main.runtime
	rt.import_game(FileAccess.get_file_as_string("res://tests/scen/s2_full.json"))
	rt.running = false
	main.go("sect")
	main.ui.close()
	var out := OS.get_environment("HOME") + "/mcp_out/v63/" + OS.get_environment("OUT") + "/"
	DirAccess.make_dir_recursive_absolute(out)
	var sect: Node = main._cur
	await wait(20)
	var k := 0
	for d in rt.state["disciples"]:
		if d.get("away", false):
			continue
		sect.interact.start_follow(float(d["seed"]))
		await wait(90)
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(out + "%d_card.png" % k)
		k += 1
		if k >= 2:
			break
	print("V63_SHOTS_DONE")
	quit()
