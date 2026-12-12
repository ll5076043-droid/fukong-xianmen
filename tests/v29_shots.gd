extends SceneTree
## v29 截图：灵雨 + 秘境光环 + 浮岛升起到一半
func _init() -> void:
	call_deferred("run")


func run() -> void:
	SaveData.dir = "/tmp/v29-shot/"
	DirAccess.make_dir_recursive_absolute(SaveData.dir)
	var main: Node = load("res://main.gd").new()
	root.add_child(main)
	await process_frame
	var rt: GameRuntime = main.runtime
	rt.running = false
	rt.import_game(FileAccess.get_file_as_string("res://tests/scen/s1_v3.json"))
	rt.running = false
	main.go("sect")
	main.ui.close()
	for k in 3:
		await process_frame
	var S: Dictionary = rt.state
	S["wx"] = "rain"
	rt.sim.event_payloads.append({"uid": 77, "id": "realm", "n": 1})
	S["res"]["stone"] = 99999.0
	S["rep"] = 99999.0
	main.ui.execute("island", {"index": 2})
	main._cur.refresh_state()
	main._cur.fx.update_state()
	main._cur.set_process(false)  # 冻结升起动画，下面手动推进
	var out := OS.get_environment("HOME") + "/mcp_out/v29/"
	DirAccess.make_dir_recursive_absolute(out)
	var tag := "portrait" if root.size.y > root.size.x else "landscape"
	var cam: Orbit = root.get_viewport().get_camera_3d()
	cam.target = Vector3(-36, 0, 22)
	cam.dist = 85.0
	cam.apply()
	for k in 40:
		await process_frame
	main._cur._rise_tick(1.2)
	for k in 6:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out + tag + "_rising.png")
	main._cur._rise_tick(2.0)
	for k in 8:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out + tag + "_risen.png")
	cam.target = Vector3(0, 2, 2)
	cam.dist = 60.0
	cam.apply()
	for k in 8:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out + tag + "_portal_rain.png")
	print("V29_SHOTS_DONE")
	AudioKit.quit_tree(self)
