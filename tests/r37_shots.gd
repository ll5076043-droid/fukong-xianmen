extends SceneTree
## v112 截图：心魔劫 / 域外妖兽画面、分宗殿宇、宾客从山门走向大殿。输出 ~/mcp_out/r37/<OUT>/
func _init() -> void:
	run.call_deferred()

func snap(path: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(path)

func wait(k: int) -> void:
	for i in k:
		await process_frame

func run() -> void:
	SaveData.dir = "/tmp/r37-shot/"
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
	rt.state["ascended"] = true
	var out := OS.get_environment("HOME") + "/mcp_out/r37/" + OS.get_environment("OUT") + "/"
	DirAccess.make_dir_recursive_absolute(out)
	main.go("sect")
	main.ui.close()
	await wait(20)
	var sect: Node = main._cur
	var L: MainlandLife = sect.mainland.life
	var mv: MainlandView = sect.mview
	main.ui.hud.visible = false
	var R: Realms = rt.realms
	# 宾客
	rt.world.W["evq"].clear()
	R.queue("rm_seek", R.npc("w1"))
	rt.world.visit_daily(true, "greet")
	var door := L.hall_door()
	print("DOOR ", door)
	var cam := root.get_viewport().get_camera_3d() as Camera3D
	cam.set_process(false)
	var mid := (MainlandLife.SECT_GATE + door) * 0.5
	cam.global_position = mid + Vector3(-22, 14, 10)
	cam.look_at(mid + Vector3(0, 1, 0))
	L._clock = 10.0
	L._upd_realm()
	await wait(10)
	print("GUESTS walk ", L.guest_walking, " stand ", L.gate_count, " first ", L.guest_walk.first, " vis ", L.guest_walk.mm.visible_instance_count, " mi_vis ", L.guest_walk.mi.is_visible_in_tree(), " ground ", sect.ground(L.guest_walk.first.x, L.guest_walk.first.z))
	await snap(out + "a_guests.png")
	var g0: Vector3 = L.guest_walk.first
	cam.global_position = g0 + Vector3(-5, 3, 5)
	cam.look_at(g0 + Vector3(0, 0.8, 0))
	L.set_process(false)
	await wait(5)
	await snap(out + "a2_guest_close.png")
	L.set_process(true)
	cam.set_process(true)
	# 魔劫两型 + 分宗
	var cities: Array = []
	for k in L.ml.cities:
		if int(k) != WorldIsles.HOME:
			cities.append(int(k))
	var r: int = cities[0]
	R.branches()[str(cities[1])] = {"lead": "郭明", "realm": 5, "lv": 3, "d0": 0.0}
	R.mj()["r"] = r
	R.mj()["k"] = "xin"
	R.mj()["d0"] = float(rt.world.W["d"])
	L.sync()
	var c: Vector3 = L.city_pos(r)
	mv.look_at_point(L.to_global(c + Vector3(0, 60, 0)))
	mv.cam.set_goal(null, 230.0)
	await wait(60)
	await snap(out + "b_xin.png")
	R.mj()["k"] = "yao"
	L.sync()
	mv.look_at_point(L.to_global(c + Vector3(60, 0, 0)))
	mv.cam.set_goal(null, 170.0)
	await wait(60)
	await snap(out + "c_yao.png")
	var c2: Vector3 = L.city_pos(cities[1])
	var fz: Node3D = L.fz_node.get_child(0) as Node3D
	print("FZ ", L.fz_count, " at ", fz.get_child(0).position if fz.get_child_count() > 0 else Vector3.ZERO)
	mv.look_at_point(L.to_global((fz.get_child(0) as Node3D).position))
	mv.cam.set_goal(null, 120.0)
	await wait(60)
	await snap(out + "d_fenzong.png")
	quit(0)
