extends SceneTree
## v101 截图：新的宗门浮岛群（无浮桥、浅岛底、各岛地貌）与传送观摩他方势力。输出 ~/mcp_out/r32/<OUT>/
## PART=sect 只拍宗门；PART=visit 只拍观摩；FACS=逗号分隔的州序号（默认全部）
func _init() -> void:
	run.call_deferred()

func snap(path: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(path)

func wait(k: int) -> void:
	for i in k:
		await process_frame

func run() -> void:
	SaveData.dir = "/tmp/r32-shot/"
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
	var out := OS.get_environment("HOME") + "/mcp_out/r32/" + OS.get_environment("OUT") + "/"
	DirAccess.make_dir_recursive_absolute(out)
	var part := OS.get_environment("PART")
	if part != "visit":
		main.go("sect")
		main.ui.close()
		main.ui.hud.visible = false
		await wait(40)
		var cam := root.get_viewport().get_camera_3d() as Camera3D
		cam.set_process(false)
		var shots := [[Vector3(0, 0, 0), Vector3(0, 110, 260), "sect_far"], [Vector3(0, 0, 0), Vector3(160, 40, 160), "sect_side"],
			[Vector3(0, -10, 0), Vector3(-90, -25, 140), "sect_below"], [Vector3(0, 0, 0), Vector3(0, 300, 60), "sect_top"]]
		for s in shots:
			cam.global_position = s[1]
			cam.look_at(s[0])
			await wait(6)
			await snap(out + str(s[2]) + ".png")
	if part != "sect":
		var facs := OS.get_environment("FACS")
		var regs: Array = []
		if facs == "":
			for f in rt.world.defs["FAC"]:
				regs.append(int(f["home"]))
		else:
			for x in facs.split(","):
				regs.append(int(x))
		for r in regs:
			main.go("visit:%d" % r)
			await wait(30)
			var v: Node = main._cur
			await snap(out + "visit_%d_arrive.png" % r)
			# 跳到广场：弟子走到第 3 个路点
			v.arrive_t = 0.0
			v.walker.position = v.route[2]
			v.route_i = 3
			await wait(20)
			await snap(out + "visit_%d_plaza.png" % r)
			var cam2: Camera3D = root.get_viewport().get_camera_3d()
			cam2.set_process(false)
			cam2.global_position = Vector3(55, 42, 70)
			cam2.look_at(Vector3(0, 0, -5))
			await wait(4)
			await snap(out + "visit_%d_over.png" % r)
	print("R32_SHOTS_DONE")
	quit()
