extends SceneTree
## v34 截图：弟子模型与动作（GL 兼容渲染）
func _init() -> void:
	call_deferred("run")


func snap(path: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(path)


func wait(k: int) -> void:
	for i in k:
		await process_frame


func run() -> void:
	SaveData.dir = "/tmp/v34-shot/"
	DirAccess.make_dir_recursive_absolute(SaveData.dir)
	AppSettings.setv("perf_hud", false)
	AppSettings.setv("quality", "medium")
	var main: Node = load("res://main.gd").new()
	root.add_child(main)
	await process_frame
	var rt: GameRuntime = main.runtime
	rt.import_game(FileAccess.get_file_as_string("res://tests/scen/s2_full.json"))
	rt.running = false
	rt.sim.step()
	rt.state["wx"] = "clear"
	rt.state["t"] = 0.2
	main.go("sect")
	main.ui.close()
	var sect: Node = main._cur
	var anim: DiscipleAnim = sect.anim
	anim.paused = true
	for i in 900:
		anim.advance(1.0 / 30.0)
	var out := OS.get_environment("HOME") + "/mcp_out/v34/"
	DirAccess.make_dir_recursive_absolute(out)
	var tag: String = "portrait" if root.size.y > root.size.x else "landscape"
	var cam: Orbit = root.get_viewport().get_camera_3d()
	cam.dist = 30.0
	cam.apply()
	await wait(30)
	await snap(out + tag + "_overview.png")
	if tag == "landscape":
		print("V34_SHOTS_DONE")
		AudioKit.quit_tree(self)
		return
	main.ui.visible = false
	var pick := func(act: String) -> Dictionary:
		for k in anim.brains:
			var bb: Dictionary = anim._bld(int(anim.brains[k]["plan"].get("bid", -1)))
			if anim.brains[k]["act"] == act and anim.brains[k]["mode"] == "arrive" and (act != "work" or ArchGen.has(str(bb.get("type", "")))):
				return anim.brains[k]
		return {}
	for act in ["work", "cult"]:
		var br: Dictionary = pick.call(act)
		if br.is_empty():
			continue
		cam.target = (br["pos"] as Vector3) + Vector3.UP * 0.8
		cam.dist = 6.0
		cam.pitch = -24.0
		cam.apply()
		anim.advance(0.2)
		await wait(20)
		await snap(out + tag + "_" + act + ".png")
	var bw: Dictionary = pick.call("cult")
	if bw.is_empty():
		bw = anim.brains[anim.brains.keys()[0]]
	bw["act"] = "secl"
	var st: Vector3 = bw["pos"]
	anim._occ = {}
	# 御剑
	var far := st + Vector3(18, 0, -6)
	far.y = sect.ground(far.x, far.z)
	anim._go(bw, far)
	anim.advance(float(bw["fly_len"]) * 0.45)
	for q in 8:
		anim.advance(0.05)
	cam.target = (bw["pos"] as Vector3)
	cam.dist = 8.0
	cam.apply()
	await wait(20)
	await snap(out + tag + "_fly.png")
	for q in 200:
		anim._tick(bw, 0.05)
	# 走路
	st = bw["pos"]
	anim._occ = {}
	var tg := st + Vector3(-4, 0, 3)
	tg.y = sect.ground(tg.x, tg.z)
	anim._go(bw, tg)
	anim.advance(0.6)
	cam.target = (bw["pos"] as Vector3) + Vector3.UP * 0.8
	cam.dist = 6.0
	cam.pitch = -22.0
	cam.apply()
	await wait(20)
	await snap(out + tag + "_walk.png")
	print("V34_SHOTS_DONE")
	AudioKit.quit_tree(self)
