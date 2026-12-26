extends SceneTree
## v103 截图：云海小字、山门外候着的凡人、九州页州中人物、交谈名单。输出 ~/mcp_out/r34/<OUT>/
func _init() -> void:
	run.call_deferred()

func snap(path: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(path)

func wait(k: int) -> void:
	for i in k:
		await process_frame

func run() -> void:
	SaveData.dir = "/tmp/r34-shot/"
	DirAccess.make_dir_recursive_absolute(SaveData.dir)
	AppSettings.setv("perf_hud", false)
	var main: Node = load("res://main.gd").new()
	root.add_child(main)
	await process_frame
	var rt: GameRuntime = main.runtime
	rt.import_game(FileAccess.get_file_as_string("res://tests/scen/s2_full.json"))
	rt.running = false
	rt.state["wx"] = "clear"
	var out := OS.get_environment("HOME") + "/mcp_out/r34/" + OS.get_environment("OUT") + "/"
	DirAccess.make_dir_recursive_absolute(out)
	var w := rt.world
	var R: Realms = rt.realms
	w.W["wars"].clear()
	var fs: Array = []
	for f in w.W["fac"].size():
		if w.W["fac"][f]["alive"] and not w.regions_of(f).is_empty():
			fs.append(f)
	w.W["wars"].append({"a": fs[0], "b": fs[1], "since": w.W["d"], "score": 0})
	w.dispatch("envoy", int(w.regions_of(fs[4])[0]["id"]), {})
	for i in 3:
		R.st()["npcs"]["w%d" % i]["go"] = (int(R.st()["npcs"]["w%d" % i]["r"]) + 3) % 9
		R.st()["npcs"]["w%d" % i]["gt"] = 0.6
	w.W["evq"].clear()
	R.queue("rm_seek", R.npc("w5"))
	R.queue("rm_challenge", R.npc("m4wu"))
	main.go("sect")
	main.ui.close()
	await wait(20)
	var sect: Node = main._cur
	var L: MainlandLife = sect.mainland.life
	L.sync()
	await wait(30)
	await snap(out + "a_sect_tags.png")
	var cam := root.get_viewport().get_camera_3d() as Camera3D
	cam.set_process(false)
	cam.global_position = MainlandLife.SECT_GATE + Vector3(-30, 9, 30)
	cam.look_at(MainlandLife.SECT_GATE + Vector3(-12, 1, 4))
	await wait(6)
	await snap(out + "b_gate.png")
	cam.set_process(true)
	main.ui.selected_region = 4
	main.ui.open_page("world")
	await wait(4)
	var sc: ScrollContainer = main.ui.find_child("*Scroll*", true, false) as ScrollContainer
	var card: Control = main.ui.find_child("RealmPeople", true, false)
	if sc != null and card != null:
		sc.ensure_control_visible(card)
		await wait(3)
	await snap(out + "c_people.png")
	main.ui.talk_target = "m4gov"
	main.ui.open_page("talk")
	await wait(4)
	await snap(out + "d_talk.png")
	main.ui.close()
	main.ui.open_page("events")
	await wait(4)
	await snap(out + "e_events.png")
	print("R34_SHOTS_DONE")
	quit()
