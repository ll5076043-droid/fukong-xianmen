extends SceneTree
## Fixed save and time for repeatable render comparisons. No player data.
const WARMUP := 4
const SAMPLES := 12
const FIXTURE := "res://tests/scen/s2_full.json"
var out := OS.get_environment("XM_TEMP")

func _init() -> void:
	run.call_deferred()

func run() -> void:
	if out.is_empty() or not OS.get_user_data_dir().begins_with(out + "/"):
		push_error("Expected isolated XDG storage")
		quit(1)
		return
	SaveData.dir = out + "/saves/"
	DirAccess.make_dir_recursive_absolute(SaveData.dir)
	AppSettings.setv("quality", "medium")
	AppSettings.setv("perf_hud", false)
	AppSettings.setv("muted", true)
	seed(59)
	var main: Node = load("res://main.gd").new()
	root.add_child(main)
	await process_frame
	var rt: GameRuntime = main.runtime
	if not rt.import_game(FileAccess.get_file_as_string(FIXTURE)):
		push_error("Could not import " + FIXTURE)
		quit(1)
		return
	rt.running = false
	rt.state["wx"] = "clear"
	var results := {}
	for scene in ["sect", "map"]:
		main.go(scene)
		main.ui.close()
		await process_frame
		if main._which != scene or not is_instance_valid(main._cur) or root.get_camera_3d() == null:
			push_error("Scene did not initialize: " + scene)
			quit(1)
			return
		print("XM_WARMUP ", scene, " ", Time.get_ticks_msec())
		for i in WARMUP:
			await RenderingServer.frame_post_draw
		var frames := []
		var tick := Time.get_ticks_usec()
		for i in SAMPLES:
			await RenderingServer.frame_post_draw
			var now := Time.get_ticks_usec()
			frames.append({"ms": (now - tick) / 1000.0,
				"draw": root.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME),
				"shadow_draw": root.get_render_info(Viewport.RENDER_INFO_TYPE_SHADOW, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME),
				"primitives": root.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME)})
			tick = now
		var image := root.get_texture().get_image()
		if image == null or image.is_empty() or image.save_png(out.path_join(scene + ".png")) != OK:
			push_error("PNG capture failed: " + scene)
			quit(1)
			return
		results[scene] = {"frames":frames, "width":image.get_width(), "height":image.get_height(), "scale_3d":root.scaling_3d_scale}
	var info := {"godot":Engine.get_version_info()["string"], "adapter":RenderingServer.get_video_adapter_name(),
		"renderer":RenderingServer.get_current_rendering_method(), "quality":AppSettings.get_s("quality"),
		"fixture":FIXTURE, "warmup":WARMUP, "samples":SAMPLES, "fps_cap":Engine.max_fps, "scenes":results}
	var file := FileAccess.open(out.path_join("samples.json"), FileAccess.WRITE)
	file.store_string(JSON.stringify(info))
	file.close()
	AudioKit.release_all()
	main.queue_free()
	for i in 3:
		await process_frame
	print("XM_RENDER_COMPLETE")
	quit()
