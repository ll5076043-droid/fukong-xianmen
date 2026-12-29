extends SceneTree
## v120 截图：插画、交谈立绘、人物卡头像、开宗须知、云海转场。输出 ~/mcp_out/r42/<OUT>/
func _init() -> void:
	run.call_deferred()

func snap(path: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(path)

func wait(k: int) -> void:
	for i in k:
		await process_frame

func run() -> void:
	SaveData.dir = "/tmp/r42-shot/"
	DirAccess.make_dir_recursive_absolute(SaveData.dir)
	AppSettings.setv("perf_hud", false)
	var main: Node = load("res://main.gd").new()
	root.add_child(main)
	await process_frame
	var rt: GameRuntime = main.runtime
	rt.running = false
	var out := OS.get_environment("HOME") + "/mcp_out/r42/" + OS.get_environment("OUT") + "/"
	DirAccess.make_dir_recursive_absolute(out)
	var ui: GameUI = main.ui
	ui.close()
	await wait(10)
	var s := CgShow.show_cg(ui, "tupo", ui.root.theme)
	await wait(40)
	await snap(out + "1_cg_tupo.png")
	s.dismiss()
	await wait(40)
	ui.talk_target = "f3"
	ui.open_page("talk")
	await wait(10)
	await snap(out + "2_talk.png")
	ui.open_page("guide")
	await wait(10)
	await snap(out + "3_guide.png")
	ui.close()
	main._cur.interact.start_follow_npc("elder:2")
	await wait(20)
	await snap(out + "4_card.png")
	main.go_ui("map")
	await wait(16)
	await snap(out + "5_wipe.png")
	await wait(60)
	await snap(out + "6_map.png")
	quit(0)
