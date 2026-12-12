extends SceneTree
## v23 截图：xvfb + lavapipe 下运行；窗口尺寸用 --resolution 指定（竖 720x1280 / 横 1280x720）。
## 输出目录：环境变量 SHOT_DIR（默认 ~/mcp_out/v23），文件名前缀 portrait_/landscape_。
## 用户参数（-- 之后）：要截的场景列表，逗号分隔；默认全部。
var main: Node
var out := ""
var tag := ""


func _init() -> void:
	call_deferred("run")


func snap(name: String) -> void:
	for i in 10:
		await process_frame
	await RenderingServer.frame_post_draw
	var path := out + "/" + tag + "_" + name + ".png"
	root.get_texture().get_image().save_png(path)
	print("SHOT ", path)


func run() -> void:
	SaveData.dir = "/tmp/v23-shots/"
	DirAccess.make_dir_recursive_absolute(SaveData.dir)
	out = OS.get_environment("SHOT_DIR")
	if out.is_empty():
		out = OS.get_environment("HOME") + "/mcp_out/v23"
	DirAccess.make_dir_recursive_absolute(out)
	var args := OS.get_cmdline_user_args()
	var want: String = args[0] if args.size() > 0 else "all"
	main = load("res://main.gd").new()
	root.add_child(main)
	await process_frame
	await process_frame
	tag = "portrait" if root.size.y > root.size.x else "landscape"
	main.runtime.running = false
	assert(main.runtime.import_game(FileAccess.get_file_as_string("res://tests/scen/s2_full.json")))
	main.runtime.running = false
	var ui: GameUI = main.ui
	var w = main.runtime.world
	if want == "all" or "events" in want:
		w.visit_daily(true, "", 2)
		main.go("sect")
		ui.open_page("events")
		await snap("events")
	if want == "all" or "war" in want:
		ui.open_page("war")
		await snap("war")
	if want == "all" or "build" in want:
		main.go("sect")
		ui.open_page("build")
		await snap("build")
	if want == "all" or "offline" in want:
		ui.close()
		ui._show_offline_summary({"away_hours": 30, "days": 3, "res_delta": {"stone": 1200, "herb": 300}, "rep_delta": 12.0,
			"sect_day_before": 7, "sect_day_after": 10, "world_day_before": 13, "world_day_after": 16,
			"missions_before": 1, "missions_after": 0, "chron_new": w.W["chron"] + w.W["chron"] + w.W["chron"]})
		await snap("offline")
		for c in ui.root.get_children():
			if c is AcceptDialog and c != ui.confirmation:
				c.queue_free()
	if want == "all" or "sect" in want:
		main.go("sect")
		ui.close()
		await snap("sect")
	if want == "all" or "map" in want:
		main.go("map")
		ui.close()
		await snap("map")
	print("V23_SHOTS_DONE")
	AudioKit.quit_tree(self)
