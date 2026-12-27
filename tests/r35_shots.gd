extends SceneTree
## v106 截图：村镇兴衰：云下九州的人事（行军、扎营围城、商队、村民、御剑出征、来访使者、分舵）。输出 ~/mcp_out/r35/<OUT>/
func _init() -> void:
	run.call_deferred()

func snap(path: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(path)

func wait(k: int) -> void:
	for i in k:
		await process_frame

func run() -> void:
	SaveData.dir = "/tmp/r35-shot/"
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
	var out := OS.get_environment("HOME") + "/mcp_out/r35/" + OS.get_environment("OUT") + "/"
	DirAccess.make_dir_recursive_absolute(out)
	main.go("sect")
	main.ui.close()
	await wait(20)
	var sect: Node = main._cur
	var L: MainlandLife = sect.mainland.life
	var mv: MainlandView = sect.mview
	main.ui.hud.visible = false
	var st: Dictionary = rt.realms.settlements()
	var vp: Vector3 = L.ml.village_pts[3]
	for cfg in [["a_small", 0.3, 0.0, 0.0], ["b_full", 1.0, 0.0, 0.0], ["c_town", 1.0, 1.0, 0.0], ["d_ruin", 1.0, 0.3, 0.6]]:
		for k in st:
			st[k] = {"h": cfg[1], "up": cfg[2], "ru": cfg[3]}
		L.sync()
		mv.look_at_point(vp)
		mv.cam.set_goal(null, 60.0)
		await wait(40)
		await snap(out + str(cfg[0]) + ".png")
	# v107：州仙宫三级
	var pr := -1
	for k in L.ml.cities:
		pr = int(k)
		break
	rt.realms.palaces()[str(pr)] = 3
	L.sync()
	mv.look_at_point((L.palace_node.get_child(0) as Node3D).global_position)
	mv.cam.set_goal(null, 90.0)
	await wait(40)
	await snap(out + "e_palace.png")
	quit()
