extends SceneTree
## v77 截图：九州大地。输出 ~/mcp_out/r20/<OUT>/
func _init() -> void:
	run.call_deferred()
func snap(path: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(path)
func wait(k: int) -> void:
	for i in k:
		await process_frame
func run() -> void:
	SaveData.dir = "/tmp/r20-shot/"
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
	main.go("sect")
	main.ui.close()
	main.ui.hud.visible = false
	var out := OS.get_environment("HOME") + "/mcp_out/r20/" + OS.get_environment("OUT") + "/"
	DirAccess.make_dir_recursive_absolute(out)
	await wait(40)
	var cam := root.get_viewport().get_camera_3d() as Camera3D
	cam.set("_g_dist", 240.0)
	await wait(60)
	await snap(out + "zoomout.png")
	var sect: Node = main._cur
	var ml: Mainland = sect.mainland
	cam.set_process(false)
	cam.global_position = Vector3(0, 60, 260)
	cam.look_at(Vector3(0, -150, -150))
	await wait(6)
	await snap(out + "below.png")
	var keys: Array = ml.cities.keys()
	var c: Node3D = ml.cities[keys[0]]["node"]
	cam.global_position = c.global_position + Vector3(90, 90, 90)
	cam.look_at(c.global_position)
	await wait(6)
	await snap(out + "city.png")
	cam.global_position = Vector3(-200, -40, 300)
	cam.look_at(Vector3(300, -150, -300))
	await wait(6)
	await snap(out + "land.png")
	# 宗门近景：建筑轮换
	cam.global_position = Vector3(10, 18, 30)
	cam.look_at(Vector3(0, 0, 0))
	await wait(6)
	await snap(out + "sect.png")
	# v79 摆件近景
	var shot_k := {}
	for mk in sect.get_node("LiveSect").get_children():
		if not str(mk.name).begins_with("Building_"): continue
		var bt := str((mk.get_meta("building") as Dictionary)["type"])
		if shot_k.has(bt) or not bt in ["hall", "train", "dorm", "ancestor", "bell", "shanmen"]: continue
		var has_p := false
		for ch in mk.get_children(): has_p = has_p or str(ch.name).begins_with("Prop_")
		if not has_p: continue
		shot_k[bt] = true
		var rb := Basis(Vector3.UP, deg_to_rad(float((mk.get_meta("building") as Dictionary)["rot"]) * 90.0))
		cam.global_position = (mk as Node3D).global_position + rb * Vector3(3.5, 3.2, 7.5)
		cam.look_at((mk as Node3D).global_position + Vector3.UP * 0.8)
		await wait(6)
		await snap(out + "prop_" + bt + ".png")
	var wi: WorldIsles = sect.world_isles
	var p0: Vector3 = wi.isle_top(wi.isles.keys()[2])
	cam.global_position = p0 + Vector3(45, 28, 45)
	cam.look_at(p0)
	await wait(6)
	await snap(out + "isle.png")
	print("R20_SHOTS_DONE")
	quit()
