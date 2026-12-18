extends SceneTree
## v76 截图：八州大岛、放大后的五峰、岛间御剑往来。输出 ~/mcp_out/r19/<OUT>/
func _init() -> void:
	run.call_deferred()

func snap(path: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(path)

func wait(k: int) -> void:
	for i in k:
		await process_frame

func run() -> void:
	SaveData.dir = "/tmp/r19-shot/"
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
	var out := OS.get_environment("HOME") + "/mcp_out/r19/" + OS.get_environment("OUT") + "/"
	DirAccess.make_dir_recursive_absolute(out)
	await wait(40)
	await snap(out + "overview.png")
	var sect: Node = main._cur
	var cam: Camera3D = root.get_viewport().get_camera_3d()
	cam.set_process(false)
	# 拉远俯瞰五峰
	cam.global_position = Vector3(0, 120, 150)
	cam.look_at(Vector3(0, 0, 0))
	await wait(6)
	await snap(out + "peaks.png")
	# 从主峰望向远处八州大岛（平视）
	var wi: WorldIsles = sect.world_isles
	var tf: IsleTraffic = sect.traffic
	var keys: Array = wi.isles.keys()
	var r0: int = keys[0]
	var r1: int = keys[1]
	var p0: Vector3 = wi.isle_top(r0)
	cam.global_position = Vector3(0, 40, 0) + (p0 - Vector3(0, 40, 0)).normalized() * -30.0
	cam.look_at(p0)
	await wait(6)
	await snap(out + "isle_far.png")
	# 近看一座大岛
	cam.global_position = p0 + Vector3(55, 30, 55)
	cam.look_at(p0)
	await wait(6)
	await snap(out + "isle_near.png")
	# 御剑往来：从岛 r0 飞往大殿，跟拍
	tf.launch(p0, tf.hall_point(0), Color("#8fd3ff"), "visit_in")
	tf.launch(p0 + Vector3(3, 1, 0), wi.isle_top(r1), Color("#e0554b"), "war")
	await wait(3)
	tf.flyers[0]["t"] = float(tf.flyers[0]["len"]) * 0.55
	tf.set_process(false)
	tf._place(tf.flyers[0], 0.55)
	tf._place(tf.flyers[1], 0.3)
	var fl: Node3D = tf.flyers[0]["node"]
	cam.global_position = fl.global_position + Vector3(5, 1.5, 5)
	cam.look_at(fl.global_position)
	await wait(1)
	await snap(out + "flyer.png")
	print("ISLES ", wi.isles.size(), " LAUNCHED ", tf.launched, " TILES ", SectSim.load_data()["tiles"].size())
	quit()
