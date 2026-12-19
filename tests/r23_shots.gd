extends SceneTree
## v81 截图：新增的建筑款式和长老装扮。输出 ~/mcp_out/r23/<OUT>/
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
	# 把编号改成能轮到新款式的号（只为截图）
	var SV: GDScript = load("res://scenes/sect.gd")
	var want := {"mine": "sh_mining_camp", "forge": "sh_siege_workshop", "alchemy": "vn_hexagonal", "library": "g_estate", "law": "g_tower",
		"lingguan": "vn_hexagonal", "bell": "sh_watch_tower", "shanmen": "vn_city-gate", "chuangong": "g_estate", "dorm": "vn_round"}
	var used := {}
	for b in rt.state["buildings"]:
		used[int(b["id"])] = true
	var nid := 200
	var done := {}
	for b in rt.state["buildings"]:
		var t := str(b["type"])
		if not want.has(t) or done.has(t): continue
		for cand in range(nid, nid + 40):
			if used.has(cand): continue
			if str(SV.variant_of(t, int(b["lvl"]), cand)).begins_with(want[t]):
				b["id"] = cand
				used[cand] = true
				done[t] = cand
				break
	rt.state["nextId"] = 400
	print("ids ", done)
	main.go("sect")
	main.ui.close()
	main.ui.hud.visible = false
	var out := OS.get_environment("HOME") + "/mcp_out/r23/" + OS.get_environment("OUT") + "/"
	DirAccess.make_dir_recursive_absolute(out)
	await wait(60)
	var cam := root.get_viewport().get_camera_3d() as Camera3D
	cam.set_process(false)
	var sect: Node = main._cur
	for mk in sect.get_node("LiveSect").get_children():
		if not str(mk.name).begins_with("Building_"): continue
		var b: Dictionary = mk.get_meta("building")
		if not done.has(str(b["type"])) or int(b["id"]) != int(done[str(b["type"])]): continue
		var rb := Basis(Vector3.UP, deg_to_rad(float(b["rot"]) * 90.0))
		cam.global_position = (mk as Node3D).global_position + rb * Vector3(4.5, 4.5, 9.0)
		cam.look_at((mk as Node3D).global_position + Vector3.UP * 1.2)
		await wait(6)
		await snap(out + "b_" + str(b["type"]) + ".png")
	# v82：门前石狮近景
	for mk in sect.get_node("LiveSect").get_children():
		if not str(mk.name).begins_with("Building_"): continue
		var bb: Dictionary = mk.get_meta("building")
		if not str(bb["type"]) in ["hall", "shanmen"]: continue
		var rb2 := Basis(Vector3.UP, deg_to_rad(float(bb["rot"]) * 90.0))
		var half := 2.0
		cam.global_position = (mk as Node3D).global_position + rb2 * Vector3(1.5, 1.6, 2.2 * half + 3.0)
		cam.look_at((mk as Node3D).global_position + rb2 * Vector3(0, 0.6, 2.2 * half))
		await wait(6)
		await snap(out + "lion_" + str(bb["type"]) + ".png")
	var el: SectElders = sect.get("elders")
	if el != null:
		for e in el.elders:
			if (e as Dictionary).is_empty() or not e.has("node"): continue
			var n: Node3D = e["node"]
			var p: Vector3 = n.global_position
			cam.global_position = p + n.global_transform.basis.z.normalized() * 2.4 + Vector3.UP * 1.3
			cam.look_at(p + Vector3.UP * 0.9)
			await wait(6)
			await snap(out + "elder.png")
			break
	print("R23_SHOTS_DONE")
	quit()
