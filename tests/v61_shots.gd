extends SceneTree
## v61 截图（竖屏）：三位长老近景、施法。输出 ~/mcp_out/v61/<OUT>/
func _init() -> void:
	run.call_deferred()

func snap(path: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(path)

func wait(k: int) -> void:
	for i in k:
		await process_frame

func run() -> void:
	SaveData.dir = "/tmp/v61-shot/"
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
	if main.ui.hud != null:
		main.ui.hud.visible = false
	var out := OS.get_environment("HOME") + "/mcp_out/v61/" + OS.get_environment("OUT") + "/"
	DirAccess.make_dir_recursive_absolute(out)
	var sect: Node = main._cur
	for n in main.find_children("SkyLook", "", true, false):
		if is_instance_valid(n) and not n.is_queued_for_deletion():
			(n as SkyLook).fixed_day_frac = 0.42
	await wait(20)
	var el: SectElders = sect.elders
	print("V61 elders ", el.names())
	var cam: Orbit = sect.interact.cam
	cam.min_d = 2.0
	var i := 0
	for e in el.elders:
		if e.is_empty():
			continue
		var n: Node3D = e["node"]
		var fwd := n.global_transform.basis.z.normalized()
		var yaw := rad_to_deg(atan2(fwd.x, fwd.z))
		cam.set_goal(n.global_position + Vector3(0, 0.75, 0), 4.5, yaw + 20.0)
		await wait(80)
		await snap(out + "%d_elder.png" % i)
		i += 1
	var e0: Dictionary = el.elders[0]
	el.cast(e0, (e0["node"] as Node3D).global_position + Vector3(2, 0, 3))
	var n0: Node3D = e0["node"]
	var f0 := n0.global_transform.basis.z.normalized()
	cam.set_goal(n0.global_position + Vector3(0, 0.75, 0), 3.4, rad_to_deg(atan2(f0.x, f0.z)) + 35.0)
	await wait(12)
	await snap(out + "9_cast.png")
	cam.set_goal(n0.global_position + Vector3(0, 1.05, 0), 1.3, rad_to_deg(atan2(f0.x, f0.z)) + 10.0)
	el.play(e0, SectElders.IDLE)
	e0["cast"] = 0.0
	await wait(60)
	await snap(out + "8_face.png")
	print("V61_SHOTS_DONE")
	quit()
