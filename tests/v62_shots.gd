extends SceneTree
## v62 截图（竖屏）：大地图八方首领近景。输出 ~/mcp_out/v62/<OUT>/
func _init() -> void:
	run.call_deferred()

func wait(k: int) -> void:
	for i in k:
		await process_frame

func snap(path: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(path)

func run() -> void:
	SaveData.dir = "/tmp/v62-shot/"
	DirAccess.make_dir_recursive_absolute(SaveData.dir)
	AppSettings.setv("perf_hud", false)
	AppSettings.setv("quality", "high")
	var main: Node = load("res://main.gd").new()
	root.add_child(main)
	await process_frame
	var rt: GameRuntime = main.runtime
	rt.import_game(FileAccess.get_file_as_string("res://tests/scen/s2_full.json"))
	rt.running = false
	main.go("map")
	main.ui.close()
	if main.ui.hud != null:
		main.ui.hud.visible = false
	var out := OS.get_environment("HOME") + "/mcp_out/v62/" + OS.get_environment("OUT") + "/"
	DirAccess.make_dir_recursive_absolute(out)
	var mp: Node = main._cur
	await wait(20)
	var cam: Orbit = mp.find_children("*", "Orbit", true, false)[0]
	cam.min_d = 10.0
	cam.pitch = -18.0
	cam.pan_mode = false
	await snap(out + "0_map.png")
	var ml: MapLeaders = mp.get("leaders")
	var k := 0
	for f in [5, 0, 3, 7]:
		var n: Node3D = ml.nodes[f]
		if not n.visible:
			continue
		var fw := n.global_transform.basis.z.normalized()
		cam.set_goal(n.global_position + Vector3(0, 16.0, 0), 55.0, rad_to_deg(atan2(fw.x, fw.z)) + 25.0)
		await wait(60)
		await snap(out + "%d_leader_%d.png" % [k + 1, f])
		k += 1
	print("V62_SHOTS_DONE")
	quit()
