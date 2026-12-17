extends SceneTree
## v73 截图：20:9 竖屏整屏（底栏应贴底）、飞鸟近看（振翅/滑翔）。输出 ~/mcp_out/r16/<OUT>/
func _init() -> void:
	run.call_deferred()

func snap(path: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(path)

func wait(k: int) -> void:
	for i in k:
		await process_frame

func run() -> void:
	SaveData.dir = "/tmp/r16-shot/"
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
	main.ui.hud.visible = false if OS.get_environment("SKIP_HUD") == "1" else true
	var out := OS.get_environment("HOME") + "/mcp_out/r16/" + OS.get_environment("OUT") + "/"
	DirAccess.make_dir_recursive_absolute(out)
	await wait(30)
	if OS.get_environment("SKIP_HUD") != "1":
		await snap(out + "hud.png")
	var sect: Node = main._cur
	var sc: SectScenery = null
	for n in sect.find_children("*", "Node3D", true, false):
		if n is SectScenery:
			sc = n
	print("BIRDS ", sc.birds.size())
	var cam: Camera3D = root.get_viewport().get_camera_3d()
	var orbit := cam as Node
	orbit.set_process(false)
	for i in 4:
		await wait(12 + i * 7)
		var b: Node3D = sc.birds[0]["node"]
		var p := b.global_position
		var side := b.global_basis.x.normalized() if i % 2 == 0 else b.global_basis.z.normalized()
		cam.global_position = p + side * 11.0 + Vector3(0, 6.0, 0)
		cam.look_at(p + Vector3(0, 1.4, 0))
		await wait(1)
		await snap(out + "bird_%d.png" % i)
	quit()
