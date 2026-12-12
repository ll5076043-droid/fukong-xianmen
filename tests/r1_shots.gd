extends SceneTree
## R1 截图：选中菜单 / 虚影（可放、不可放）/ 跟随弟子 / 撤销条。ENV OUT
func _init() -> void:
	call_deferred("run")

func snap(path: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(path)

func wait(k: int) -> void:
	for i in k:
		await process_frame

func run() -> void:
	SaveData.dir = "/tmp/r1-shot/"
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
	var out := OS.get_environment("HOME") + "/mcp_out/r1/" + OS.get_environment("OUT") + "/"
	DirAccess.make_dir_recursive_absolute(out)
	var sect: Node = main._cur
	var it: SectInteract = sect.interact
	var cam: Orbit = root.get_viewport().get_camera_3d()
	for n in main.find_children("SkyLook", "", true, false):
		if is_instance_valid(n) and not n.is_queued_for_deletion():
			(n as SkyLook).fixed_day_frac = 0.4
	var hall: Dictionary = {}
	for b in rt.state["buildings"]:
		if b["type"] == "hall": hall = b
	var hp: Vector3 = sect.building_info(int(hall["id"]))["pos"]
	cam.focus_at(hp, 40.0)
	await wait(40)
	it.select_building(int(hall["id"]))
	await wait(20)
	await snap(out + "1_menu.png")
	it.tap(Vector2(10, 10))
	main.ui.hud.pick_kind("alchemy" if rt.sim.B.has("alchemy") else "field")
	await wait(20)
	await snap(out + "2_ghost_ok.png")
	it._set_ghost_tile(Vector2i(int(hall["x"]), int(hall["z"])))
	await wait(10)
	await snap(out + "3_ghost_bad.png")
	it._set_ghost_tile(it._nearest_ok(it.ghost_tile))
	it.confirm_place()
	await wait(14)
	await snap(out + "4_drop_undo.png")
	var seed := -1.0
	for d in rt.state["disciples"]:
		if not d.get("away", false): seed = float(d["seed"]); break
	it.start_follow(seed)
	await wait(50)
	await snap(out + "5_follow.png")
	print("R1_SHOTS_DONE")
	AudioKit.quit_tree(self)
