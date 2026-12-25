extends SceneTree
## v101 截图：游戏内的大地（地形贴图、城池、村落、山中寺观）。输出 ~/mcp_out/r31/<OUT>/
func _init() -> void:
	run.call_deferred()

func snap(path: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(path)

func wait(k: int) -> void:
	for i in k:
		await process_frame

func look(cam: Camera3D, p: Vector3, off: Vector3, path: String) -> void:
	cam.global_position = p + off
	cam.look_at(p)
	await wait(6)
	await snap(path)

func run() -> void:
	SaveData.dir = "/tmp/r31-shot/"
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
	var out := OS.get_environment("HOME") + "/mcp_out/r31/" + OS.get_environment("OUT") + "/"
	DirAccess.make_dir_recursive_absolute(out)
	await wait(40)
	var cam := root.get_viewport().get_camera_3d() as Camera3D
	cam.far = 6000.0
	cam.set_process(false)
	var sect: Node = main._cur
	var ml: Mainland = sect.mainland
	var n := 0
	await look(cam, Vector3(0, -150, -150), Vector3(0, 210, 410), out + "a_overview.png")
	await look(cam, Vector3(300, -150, -300), Vector3(-500, 110, 600), out + "b_land.png")
	var keys: Array = ml.cities.keys()
	for i in mini(2, keys.size()):
		var c: Node3D = ml.cities[keys[i]]["node"]
		await look(cam, c.global_position, Vector3(70, 55, 70), out + "c_city_%d.png" % i)
	for kind in ["sh_house_age2", "sh_farm_age3", "sh_mill_age2", "vn_drum-tower", "vn_hexagonal-garden-pavilion"]:
		var found := ml.find_children("Village_" + kind, "MultiMeshInstance3D", true, false)
		if found.is_empty():
			continue
		var mmi: MultiMeshInstance3D = found[0]
		if mmi.multimesh.instance_count == 0:
			continue
		var p: Vector3 = mmi.global_transform * mmi.multimesh.get_instance_transform(0).origin
		var d := 22.0 if kind.begins_with("vn_") else 14.0
		await look(cam, p, Vector3(d, d * 0.75, d), out + "d_%s.png" % kind)
		n += 1
	# 地表贴图近看
	var g: Vector3 = (ml.cities[keys[0]]["node"] as Node3D).global_position + Vector3(160, 0, 40)
	g.y = ml.height(g.x, g.z)
	await look(cam, g, Vector3(25, 18, 25), out + "e_ground.png")
	print("R31_SHOTS ", n)
	quit()
