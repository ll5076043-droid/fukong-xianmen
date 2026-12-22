extends SceneTree
## v85 截图（竖屏）：真实地理大地图。输出 ~/mcp_out/r24/<OUT>/
func _init() -> void:
	run.call_deferred()

func wait(k: int) -> void:
	for i in k:
		await process_frame

func snap(path: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(path)

func run() -> void:
	SaveData.dir = "/tmp/r24-shot/"
	DirAccess.make_dir_recursive_absolute(SaveData.dir)
	AppSettings.setv("perf_hud", false)
	AppSettings.setv("quality", "high")
	var main: Node = load("res://main.gd").new()
	root.add_child(main)
	await process_frame
	var rt: GameRuntime = main.runtime
	rt.import_game(FileAccess.get_file_as_string("res://tests/scen/s2_full.json"))
	rt.running = false
	var out := OS.get_environment("HOME") + "/mcp_out/r24/" + OS.get_environment("OUT") + "/"
	DirAccess.make_dir_recursive_absolute(out)
	if OS.get_environment("PART") != "sect":
		main.go("map")
		main.ui.close()
		if main.ui.hud != null:
			main.ui.hud.visible = false
		await wait(20)
		await snap(out + "map_default.png")
		var cam: Orbit = main._cur.find_children("*", "Orbit", true, false)[0]
		cam.dist = cam.max_d
		cam.apply()
		await wait(10)
		await snap(out + "map_far.png")
		cam.dist = 200.0
		cam.pitch = -30.0
		cam.target = Vector3(-60, 0, -10)
		cam.apply()
		await wait(10)
		await snap(out + "map_tilt.png")
	if OS.get_environment("PART") != "map":
		main.go("sect")
		main.ui.close()
		if main.ui.hud != null:
			main.ui.hud.visible = false
		await wait(30)
		await snap(out + "sect_default.png")
		var oc: Array = main._cur.find_children("*", "Orbit", true, false)
		if oc.size() > 0:
			var so: Orbit = oc[0]
			so.dist = so.max_d
			so.pitch = -16.0
			so.apply()
			await wait(4)
			await snap(out + "sect_far.png")
			so.yaw += 120.0
			so.apply()
			await wait(4)
			await snap(out + "sect_far2.png")
		var sc: Camera3D = root.get_viewport().get_camera_3d()
		var ml: Node3D = main._cur.find_child("Mainland", true, false)
		if ml != null and sc != null:
			for v in [[Vector3(0, 60, 260), Vector3(0, -170, -200), "land_s"], [Vector3(-200, 40, 200), Vector3(-700, -170, -100), "land_w"], [Vector3(0, 300, 10), Vector3(0, -175, -400), "land_top"]]:
				var cm := Camera3D.new()
				cm.far = 6000.0
				root.add_child(cm)
				cm.global_position = v[0]
				cm.look_at(v[1])
				cm.current = true
				await wait(3)
				print("SHOT ", v[2], " ", Time.get_ticks_msec())
				await snap(out + str(v[2]) + ".png")
				cm.queue_free()
	print("R24_SHOTS_DONE")
	quit()
