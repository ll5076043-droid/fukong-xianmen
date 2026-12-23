extends SceneTree
## v92 分舵值守弟子截图; based on v90 截图：州岛上的分舵。输出 ~/mcp_out/r26/<OUT>/
func _init() -> void:
	run.call_deferred()

func snap(path: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(path)

func wait(k: int) -> void:
	for i in k:
		await process_frame

func run() -> void:
	SaveData.dir = "/tmp/r26-shot/"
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
	w.W["missions"].append({"id": 999, "k": "garrison", "r": r, "ph": "stay", "p": 0.0, "seed": -1, "dn": "", "enc": 0, "hurt": 0, "earn": 0, "dur": 1.0, "st": 1e9})
	main.go("sect")
	main.ui.close()
	main.ui.hud.visible = false
	var out := OS.get_environment("HOME") + "/mcp_out/r26/" + OS.get_environment("OUT") + "/"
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
	var bra: Node3D = wi.isles[r]["branch"]
	var gs: Array = wi.isles[r]["guards"]
	print("bra scale ", bra.global_transform.basis.get_scale(), " guards ", gs.size())
	var gp := Vector3.ZERO
	for g in gs:
		print("guard ", (g["node"] as Node3D).global_position)
		gp += (g["node"] as Node3D).global_position
	gp /= float(maxi(1, gs.size()))
	var away := (gp - bra.global_position)
	away.y = 0
	away = away.normalized()
	var sc := bra.global_transform.basis.get_scale().x
	cam.global_position = gp + away * 9.0 * sc + Vector3(0, 3.5 * sc, 0)
	cam.look_at(gp + Vector3(0, 1.2 * sc, 0))
	await wait(40)
	await snap(out + "guards_near.png")
	cam.global_position = gp + away * 20.0 * sc + Vector3(0, 9 * sc, 0)
	cam.look_at(bra.global_position + Vector3(0, 2 * sc, 0))
	await wait(20)
	await snap(out + "guards_mid.png")
	quit(0)
