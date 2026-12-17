extends SceneTree
## v74 截图：真实树（樱花/青木近看）、灵气团近看、整岛。输出 ~/mcp_out/r17/<OUT>/
func _init() -> void:
	run.call_deferred()

func snap(path: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(path)

func wait(k: int) -> void:
	for i in k:
		await process_frame

func run() -> void:
	SaveData.dir = "/tmp/r17-shot/"
	DirAccess.make_dir_recursive_absolute(SaveData.dir)
	AppSettings.setv("perf_hud", false)
	AppSettings.setv("quality", "high")
	var main: Node = load("res://main.gd").new()
	root.add_child(main)
	await process_frame
	var rt: GameRuntime = main.runtime
	rt.import_game(FileAccess.get_file_as_string("res://tests/scen/s2_full.json"))
	rt.running = false
	rt.state["wx"] = OS.get_environment("WX") if OS.get_environment("WX") != "" else "clear"
	for i in 3:
		rt.sim.spawn_orb()
	main.go("sect")
	main.ui.close()
	main.ui.hud.visible = false
	var out := OS.get_environment("HOME") + "/mcp_out/r17/" + OS.get_environment("OUT") + "/"
	DirAccess.make_dir_recursive_absolute(out)
	await wait(40)
	await snap(out + "overview.png")
	if OS.get_environment("WX") != "":
		var c0: Camera3D = root.get_viewport().get_camera_3d()
		c0.set_process(false)
		var tp: Vector3 = c0.global_position + (-c0.global_basis.z) * 30.0
		c0.global_position = tp + Vector3(14, 6, 14)
		c0.look_at(tp)
		await wait(90)
		await snap(out + "wx_near.png")
		quit()
		return
	var sect: Node = main._cur
	var cam: Camera3D = root.get_viewport().get_camera_3d()
	cam.set_process(false)
	var pr: SectProps = null
	for n in sect.find_children("*", "Node3D", true, false):
		if n is SectProps:
			pr = n
	var shots := []
	if pr != null and not pr.tree_pos.is_empty():
		shots.append(["sakura", pr.tree_pos[0]])
	if pr != null and not pr.green_pos.is_empty():
		shots.append(["green", pr.green_pos[0]])
	for s in shots:
		var p: Vector3 = (s[1] as Array)[0]
		cam.global_position = p + Vector3(7.5, 3.2, 7.5)
		cam.look_at(p + Vector3(0, 2.4, 0))
		await wait(4)
		await snap(out + "tree_%s.png" % s[0])
	var pts: Dictionary = sect._orb_points
	print("ORBS ", pts.size())
	var k := 0
	for uid in pts.keys():
		var p: Vector3 = pts[uid]
		cam.global_position = p + Vector3(2.6, 0.9, 2.6)
		cam.look_at(p)
		await wait(20)
		await snap(out + "orb_%d.png" % k)
		k += 1
		if k >= 2:
			break
	quit()
