extends SceneTree
## R2 截图：大殿近景 / 中景 / 全景（竖屏）。ENV OUT
func _init() -> void:
	call_deferred("run")

func snap(path: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(path)

func wait(k: int) -> void:
	for i in k:
		await process_frame

func run() -> void:
	SaveData.dir = "/tmp/r2-shot/"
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
	rt.state["res"]["stone"] = 99999.0
	rt.state["res"]["wood"] = 99999.0
	main.go("sect")
	main.ui.close()
	var out := OS.get_environment("HOME") + "/mcp_out/r2/" + OS.get_environment("OUT") + "/"
	DirAccess.make_dir_recursive_absolute(out)
	var sect: Node = main._cur
	var cam: Orbit = root.get_viewport().get_camera_3d()
	for n in main.find_children("SkyLook", "", true, false):
		if is_instance_valid(n) and not n.is_queued_for_deletion():
			(n as SkyLook).fixed_day_frac = 0.4
	var hall: Dictionary = {}
	for b in rt.state["buildings"]:
		if b["type"] == "hall": hall = b
	var hp: Vector3 = sect.building_info(int(hall["id"]))["pos"]
	var i := 0
	var only := OS.get_environment("ONLY")
	for d in ([] if only != "" else [16.0, 30.0, 70.0]):
		cam.focus_at(hp, d)
		await wait(50)
		await snap(out + "%d_d%d.png" % [i, int(d)])
		i += 1
	# 现成模型：演武场、灵纹长廊
	var it: SectInteract = sect.interact
	for b in rt.state["buildings"]:
		if b["type"] == "arena" and only != "corridor":
			cam.focus_at(sect.building_info(int(b["id"]))["pos"], 18.0)
			await wait(50)
			await snap(out + "3_arena.png")
	var mx := 0
	for b in rt.state["buildings"]:
		mx = maxi(mx, int(b["id"]))
	var placed := false
	for dx in range(2, 8):
		for dz in range(-3, 4):
			if placed: break
			var px := int(hall["x"]) + dx
			var pz := int(hall["z"]) + dz
			var why: String = rt.actions.place_check("corridor", px, pz, -1, false)
			if dz == 0: print("corridor check ", px, ",", pz, " ", why)
			if why == "":
				rt.state["buildings"].append({"id": mx + 1, "type": "corridor", "x": px, "z": pz, "lvl": 1, "rot": 0})
				placed = true
	sect._sync_buildings(false)
	await wait(30)
	for b in rt.state["buildings"]:
		if b["type"] == "corridor":
			cam.focus_at(sect.building_info(int(b["id"]))["pos"], 14.0)
			await wait(50)
			await snap(out + "4_corridor.png")
	print("R2_SHOTS_DONE")
	quit()
