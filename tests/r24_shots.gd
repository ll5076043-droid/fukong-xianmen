extends SceneTree
## v90 截图：州岛上的分舵。输出 ~/mcp_out/r24/<OUT>/
func _init() -> void:
	run.call_deferred()

func snap(path: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(path)

func wait(k: int) -> void:
	for i in k:
		await process_frame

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
	rt.state["wx"] = "clear"
	rt.state["t"] = 0.45
	var w = rt.world
	var r := 1
	w.W["regions"][r]["own"] = "P"
	w.ensure()["br"]["1"] = {"lvl": 3, "since": 1, "earn": 0}
	main.go("sect")
	main.ui.close()
	main.ui.hud.visible = false
	var out := OS.get_environment("HOME") + "/mcp_out/r24/" + OS.get_environment("OUT") + "/"
	DirAccess.make_dir_recursive_absolute(out)
	await wait(30)
	var wi: WorldIsles = main._cur.world_isles
	wi.sync()
	var cam: Camera3D = root.get_viewport().get_camera_3d()
	cam.set_process(false)
	var p0: Vector3 = (wi.isles[r]["node"] as Node3D).global_position
	cam.global_position = p0 + Vector3(-45, 28, 45)
	cam.look_at(p0)
	await wait(8)
	await snap(out + "branch.png")
	quit(0)
