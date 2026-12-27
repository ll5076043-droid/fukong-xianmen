extends SceneTree
## v109 截图：域外魔潮（天裂、魔气、魔兵魔狼、魔蛟）与镇压时弟子御剑扑下。输出 ~/mcp_out/r36/<OUT>/
func _init() -> void:
	run.call_deferred()

func snap(path: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(path)

func wait(k: int) -> void:
	for i in k:
		await process_frame

func run() -> void:
	SaveData.dir = "/tmp/r36-shot/"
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
	rt.state["ascended"] = true
	var out := OS.get_environment("HOME") + "/mcp_out/r36/" + OS.get_environment("OUT") + "/"
	DirAccess.make_dir_recursive_absolute(out)
	main.go("sect")
	main.ui.close()
	await wait(20)
	var sect: Node = main._cur
	var L: MainlandLife = sect.mainland.life
	var mv: MainlandView = sect.mview
	main.ui.hud.visible = false
	var R: Realms = rt.realms
	var r := -1
	for k in L.ml.cities:
		if int(k) != WorldIsles.HOME:
			r = int(k)
			break
	R.mj()["r"] = r
	R.mj()["d0"] = float(rt.world.W["d"])
	L.sync()
	var c: Vector3 = L.city_pos(r)
	for cfg in [["a_far", c + Vector3(0, 120, 0), 420.0], ["b_mid", c + Vector3(0, 60, 0), 230.0], ["c_ground", c + Vector3(90, 0, 0), 150.0]]:
		mv.look_at_point(L.to_global(cfg[1]))
		mv.cam.set_goal(null, cfg[2])
		await wait(60)
		await snap(out + str(cfg[0]) + ".png")
	print("MOJIE_COUNT ", L.mojie_count, " rift ", L.rift_open)
	L.set_process(false)
	var fp: Vector3 = L.mo_men.mm.get_instance_transform(0).origin
	print("DEMON0 ", fp, " vis ", L.mo_men.mm.visible_instance_count, " gy ", L.gy(fp.x, fp.z), " mojie_vis ", L.mojie.visible, " glob ", L.mojie.global_position)
	mv.look_at_point(L.to_global(fp))
	mv.cam.set_goal(null, 70.0)
	await wait(60)
	print("CAM ", mv.cam.global_position)
	await snap(out + "c2_demons.png")
	L.set_process(true)
	# 镇压：十名弟子扑下
	rt.state["res"]["pill"] = 9999.0
	rt.state["res"]["stone"] = 99999.0
	var tries := 0
	while R.mojie_at() >= 0 and tries < 40:
		var rs: Dictionary = R.suppress()
		tries += 1
	L.sync()
	mv.look_at_point(L.to_global(c + Vector3(0, 120, 0)))
	mv.cam.set_goal(null, 420.0)
	L._strike["t0"] = L._clock - 3.0
	await wait(4)
	print("STRIKE ", L.strike_count)
	await snap(out + "d_strike.png")
	quit()
