extends SceneTree
## v89 截图：石柱峰开辟前后、宗门镜头远景、九州地图第三人称。输出 ~/mcp_out/r23/<OUT>/
func _init() -> void:
	run.call_deferred()

func snap(path: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(path)

func wait(k: int) -> void:
	for i in k:
		await process_frame

func run() -> void:
	SaveData.dir = "/tmp/r23-shot/"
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
	var only := OS.get_environment("ONLY")
	if only == "map":
		main.go("map")
		main.ui.close()
		main.ui.hud.visible = false
		var o2 := OS.get_environment("HOME") + "/mcp_out/r23/" + OS.get_environment("OUT") + "/"
		DirAccess.make_dir_recursive_absolute(o2)
		await _map_shots(o2)
		quit(0)
		return
	main.go("sect")
	main.ui.close()
	main.ui.hud.visible = false
	var out := OS.get_environment("HOME") + "/mcp_out/r23/" + OS.get_environment("OUT") + "/"
	DirAccess.make_dir_recursive_absolute(out)
	await wait(40)
	var cam: Orbit = root.get_viewport().get_camera_3d()
	var c := Vector2.ZERO
	for t in rt.sim.isl_tiles[5]: c += Vector2(t.x, t.y) * 2.0
	c /= float(rt.sim.isl_tiles[5].size())
	var pc := Vector3(c.x, 0, c.y)
	cam.focus_at(pc, 70.0)
	await wait(60)
	await snap(out + "pillar_locked.png")
	rt.state["owned"][5] = true
	rt.state["owned"][6] = true
	main._cur.refresh_state()
	await wait(40)
	await snap(out + "pillar_owned.png")
	cam.focus_at(Vector3(0, 0, 0), 360.0)
	await wait(90)
	await snap(out + "sect_far.png")
	main.go("map")
	await _map_shots(out)
	quit(0)


func _map_shots(out: String) -> void:
	await wait(40)
	await snap(out + "map_top.png")
	var mc: Orbit = root.get_viewport().get_camera_3d()
	mc.zoom_by(0.12)
	await wait(90)
	await snap(out + "map_mid.png")
	mc.zoom_by(0.01)
	await wait(90)
	await snap(out + "map_third.png")
