extends SceneTree
## R5b 截图：四种画风（白天）、夜里天灯萤火、冲击波。输出 ~/mcp_out/r5b/<OUT>/
func _init() -> void:
	run.call_deferred()

func snap(path: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(path)

func wait(k: int) -> void:
	for i in k:
		await process_frame

func set_frac(main: Node, f: float) -> void:
	for n in main.find_children("SkyLook", "", true, false):
		if is_instance_valid(n) and not n.is_queued_for_deletion():
			(n as SkyLook).fixed_day_frac = f

func run() -> void:
	SaveData.dir = "/tmp/r5b-shot/"
	DirAccess.make_dir_recursive_absolute(SaveData.dir)
	AppSettings.setv("perf_hud", false)
	AppSettings.setv("quality", "high")
	AppSettings.setv("style", "classic")
	var main: Node = load("res://main.gd").new()
	root.add_child(main)
	await process_frame
	var rt: GameRuntime = main.runtime
	rt.import_game(FileAccess.get_file_as_string("res://tests/scen/s2_full.json"))
	rt.running = false
	rt.state["wx"] = "clear"
	main.go("sect")
	main.ui.close()
	var out := OS.get_environment("HOME") + "/mcp_out/r5b/" + OS.get_environment("OUT") + "/"
	DirAccess.make_dir_recursive_absolute(out)
	var sect: Node = main._cur
	var vfx: SectVfx = sect.vfx
	var post: PostFx = sect.post
	var cam: Orbit = root.get_viewport().get_camera_3d()
	var hp := Vector3(0, sect.ground(0, 0), 0)
	for b in rt.state["buildings"]:
		if b["type"] == "hall": hp = sect.building_info(int(b["id"]))["pos"]
	set_frac(main, 0.45)
	cam.focus_at(hp + Vector3(0, 0, 4), 40.0)
	await wait(25)
	for st in PostFx.STYLES:
		AppSettings.setv("style", st)
		post.set_style(st)
		await wait(4)
		await snap(out + "style_%s.png" % st)
	AppSettings.setv("style", "classic")
	post.set_style("classic")
	# 冲击波
	vfx.shock(hp, 1.2, 3.0)
	await wait(6)
	await snap(out + "shock.png")
	# 夜：天灯 + 萤火
	set_frac(main, 0.92)
	vfx.lanterns.emitting = true
	vfx.fireflies.emitting = true
	cam.focus_at(hp + Vector3(0, 0, 6), 34.0)
	cam.pitch_far = -18.0
	cam.pitch_near = -12.0
	cam.pitch = -16.0
	cam.set("_g_pitch", -16.0)
	await wait(40)
	await snap(out + "night_lanterns.png")
	AudioKit.quit_tree(self)
