extends SceneTree
## v33 截图：事件特效与天气（GL 兼容渲染）。ENV WX=clear/storm/mist，NIGHT=1 固定夜里
func _init() -> void:
	call_deferred("run")


func snap(path: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(path)


func wait(k: int) -> void:
	for i in k:
		await process_frame


func wait_ms(ms: int) -> void:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < ms:
		await process_frame


func run() -> void:
	SaveData.dir = "/tmp/v33-shot/"
	DirAccess.make_dir_recursive_absolute(SaveData.dir)
	AppSettings.setv("perf_hud", false)
	AppSettings.setv("quality", "medium")
	var main: Node = load("res://main.gd").new()
	root.add_child(main)
	await process_frame
	var rt: GameRuntime = main.runtime
	rt.import_game(FileAccess.get_file_as_string("res://tests/scen/s2_full.json"))
	rt.running = false
	var wx := OS.get_environment("WX")
	rt.state["wx"] = wx if wx != "" else "clear"
	rt.state["t"] = 0.75 if OS.get_environment("NIGHT") != "" else 0.2
	main.go("sect")
	main.ui.close()
	var sect: Node = main._cur
	var vfx: SectVfx = sect.vfx
	var out := OS.get_environment("HOME") + "/mcp_out/v33/"
	DirAccess.make_dir_recursive_absolute(out)
	var tag: String = ("portrait" if root.size.y > root.size.x else "landscape") + "_" + str(rt.state["wx"]) + ("_night" if OS.get_environment("NIGHT") != "" else "")
	var cam: Orbit = root.get_viewport().get_camera_3d()
	cam.dist = 42.0
	cam.apply()
	await wait(90)
	await snap(out + tag + "_ambient.png")
	if OS.get_environment("FX") == "":
		print("V33_SHOTS_DONE")
		AudioKit.quit_tree(self)
		return
	main.ui.visible = false
	var b: Dictionary = rt.state["buildings"][2]
	var pos := vfx.building_pos(b)
	cam.target = pos + Vector3.UP * 2.0
	cam.dist = 30.0
	cam.apply()
	await wait(10)
	vfx.fx_build(pos, 2.0, int(b["id"]))
	await wait_ms(550)
	await snap(out + tag + "_build.png")
	await wait_ms(1800)
	vfx.fx_upgrade(pos, 2.0, int(b["id"]))
	await wait_ms(650)
	await snap(out + tag + "_upgrade.png")
	await wait_ms(1800)
	var d: Dictionary = rt.state["disciples"][0]
	var dp: Vector3 = sect.disciple_pos(d)
	cam.target = dp + Vector3.UP * 5.0
	cam.dist = 36.0
	cam.apply()
	vfx.fx_tribulation(dp)
	var t0 := Time.get_ticks_msec()
	var k := 0
	while Time.get_ticks_msec() - t0 < 3600:
		await process_frame
		var e := Time.get_ticks_msec() - t0
		if (k == 0 and e > 900) or (k == 1 and e > 1450) or (k == 2 and e > 3300):
			await snap(out + tag + "_trib%d.png" % k)
			k += 1
	await wait(60)
	cam.target = Vector3(0, sect.ground(0, 0), 0)
	cam.dist = 55.0
	cam.apply()
	vfx.fx_sect_level()
	await wait_ms(900)
	await snap(out + tag + "_level.png")
	print("V33_SHOTS_DONE")
	AudioKit.quit_tree(self)
