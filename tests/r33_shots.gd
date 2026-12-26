extends SceneTree
## v102 截图：云下九州的人事（行军、扎营围城、商队、村民、御剑出征、来访使者、分舵）。输出 ~/mcp_out/r33/<OUT>/
func _init() -> void:
	run.call_deferred()

func snap(path: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(path)

func wait(k: int) -> void:
	for i in k:
		await process_frame

func run() -> void:
	SaveData.dir = "/tmp/r33-shot/"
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
	var out := OS.get_environment("HOME") + "/mcp_out/r33/" + OS.get_environment("OUT") + "/"
	DirAccess.make_dir_recursive_absolute(out)
	main.go("sect")
	main.ui.close()
	await wait(20)
	var sect: Node = main._cur
	var L: MainlandLife = sect.mainland.life
	var mv: MainlandView = sect.mview
	var w := rt.world
	w.W["wars"].clear()
	var fs: Array = []
	for f in w.W["fac"].size():
		if w.W["fac"][f]["alive"] and not w.regions_of(f).is_empty():
			fs.append(f)
	w.W["wars"].append({"a": fs[0], "b": fs[1], "since": w.W["d"], "score": 0})
	w.W["wars"].append({"a": fs[2], "b": fs[3], "since": w.W["d"], "score": 0})
	var r_go: int = int(w.regions_of(fs[4])[0]["id"])
	w.dispatch("envoy", r_go, {})
	w.dispatch("envoy", int(w.regions_of(fs[1])[0]["id"]), {})
	w.visit_daily(true, "greet", fs[5])
	L.sync()
	var A: Dictionary = L.army_mm.values()[0]
	var B: Dictionary = L.army_mm.values()[1]
	A["d"] = float(A["len"]) * 0.45
	B["d"] = float(B["len"])
	w.W["regions"][int(B["tgt"])]["war"] = 1
	L.sync()
	w.W["missions"][0]["p"] = 0.12
	w.W["missions"][1]["ph"] = "stay"
	L._clock = 200.0
	L._upd_armies(0.01)
	L._upd_flyers()
	main.ui.hud.visible = false
	var shots: Array = []
	shots.append(["a_march", A["front"]])
	shots.append(["b_siege", B["front"]])
	for c in L.caravans:
		if c["on"]:
			L._upd_caravans()
			shots.append(["c_caravan", (c["men"] as MainlandLife.Crowd).first])
			break
	shots.append(["d_village", L.ml.village_pts[3]])
	shots.append(["e_stay", L.mission_target(w.W["missions"][1]) + Vector3(0, 20, 0)])
	for s in shots:
		mv.look_at_point(s[1])
		mv.cam.set_goal(null, 80.0)
		await wait(30)
		await snap(out + str(s[0]) + ".png")
	mv.leave()
	await wait(30)
	# 御剑出征：从宗门看向下飞的弟子
	var cam := root.get_viewport().get_camera_3d() as Camera3D
	cam.set_process(false)
	var fp: Vector3 = L.flyer_pos[0]
	cam.global_position = fp + Vector3(14, 8, 22)
	cam.look_at(fp)
	await wait(6)
	await snap(out + "f_fly.png")
	# 使者候在山门外
	cam.global_position = MainlandLife.SECT_GATE + Vector3(26, 14, 40)
	cam.look_at(MainlandLife.SECT_GATE)
	await wait(6)
	await snap(out + "g_envoy.png")
	# 从宗门边上俯瞰云下（看得到大军与烟柱吗）
	cam.global_position = Vector3(60, 40, 160)
	cam.look_at(Vector3(B["front"]))
	await wait(6)
	await snap(out + "h_far.png")
	# 传闻条
	main.ui.hud.visible = true
	cam.set_process(true)
	mv.show_rumor("⚔️ " + w.fname(fs[0]) + "向" + w.fname(fs[1]) + "宣战。", "war")
	await wait(8)
	await snap(out + "i_rumor.png")
	print("R33_SHOTS_DONE")
	quit()
