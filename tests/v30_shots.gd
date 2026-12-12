extends SceneTree
func _init() -> void:
	call_deferred("run")


func run() -> void:
	SaveData.dir = "/tmp/v30-shot/"
	DirAccess.make_dir_recursive_absolute(SaveData.dir)
	var main: Node = load("res://main.gd").new()
	root.add_child(main)
	await process_frame
	var rt: GameRuntime = main.runtime
	rt.running = false
	rt.import_game(FileAccess.get_file_as_string("res://tests/scen/s1_v3.json"))
	rt.running = false
	main.go("sect")
	main.ui.close()
	for k in 3:
		await process_frame
	var ev := {"uid": 31, "id": "beast", "n": 6, "raid_t": 31.0}
	rt.sim.event_payloads.append(ev)
	main._cur.raid.step(0.0)
	main._cur.set_process(false)
	main._cur.raid.set_process(false)
	var out := OS.get_environment("HOME") + "/mcp_out/v30/"
	DirAccess.make_dir_recursive_absolute(out)
	var tag := "portrait" if root.size.y > root.size.x else "landscape"
	for k in 10:
		await process_frame
	main.ui.hud.refresh()
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out + tag + "_raid.png")
	print("V30_SHOTS_DONE")
	AudioKit.quit_tree(self)
