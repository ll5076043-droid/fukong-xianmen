extends SceneTree
## R4 守山截图（竖屏）：开战 → 灵兽落地 → 天雷 → 万剑归宗 → 妖王。输出 ~/mcp_out/r4/<OUT>/
func _init() -> void:
	run.call_deferred()

func snap(path: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(path)

func wait(k: int) -> void:
	for i in k:
		await process_frame

func run() -> void:
	SaveData.dir = "/tmp/r4-shot/"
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
	rt.state["res"]["qi"] = 900.0
	main.go("sect")
	main.ui.close()
	var out := OS.get_environment("HOME") + "/mcp_out/r4/" + OS.get_environment("OUT") + "/"
	DirAccess.make_dir_recursive_absolute(out)
	var sect: Node = main._cur
	for n in main.find_children("SkyLook", "", true, false):
		if is_instance_valid(n) and not n.is_queued_for_deletion():
			(n as SkyLook).fixed_day_frac = 0.4
	await wait(10)
	var r: Dictionary = main.ui.execute("defend", {"from": "menu"})
	print("R4 start ", r)
	await wait(5)
	var df: SectDefense = sect.defense
	df.paused = true
	print("R4 active ", df.active, " waves ", df.waves, " gate ", df.gate_max)
	for q in 120:
		df.step(1.0 / 30.0)
	await wait(30)
	await snap(out + "0_landing.png")
	for e in df.beasts:
		if int(e["stage"]) >= 1 and float(e["hp"]) > 0.0:
			sect.interact.cam.focus_at((e["node"] as Node3D).global_position + Vector3(0, 0.5, 0), 8.0)
			break
	await wait(60)
	await snap(out + "0b_wolf_close.png")
	sect.interact.cam.focus_at(df.target() + Vector3(0, 0.5, 0), 24.0)
	await wait(40)
	for q in 60:
		df.step(1.0 / 30.0)
	df.cast("thunder")
	for q in 6:
		df.step(1.0 / 30.0)
	await wait(4)
	await snap(out + "1_thunder.png")
	for q in 30:
		df.step(1.0 / 30.0)
	df.cast("swords")
	for q in 12:
		df.step(1.0 / 30.0)
	await wait(3)
	await snap(out + "2_swords.png")
	# 一直打到妖王出现
	var guard := 0
	var has_boss := func() -> bool:
		for e in df.beasts:
			if e["boss"]:
				return true
		return false
	while df.active and not has_boss.call() and guard < 6000:
		df.step(1.0 / 30.0)
		guard += 1
		if guard % 40 == 0:
			df.tap(Vector2(270, 600))
	for q in 60:
		df.step(1.0 / 30.0)
	var bp := Vector3.ZERO
	for e in df.beasts:
		if e["boss"]:
			bp = (e["node"] as Node3D).global_position
	var cam: Orbit = sect.interact.cam
	print("R4 boss pos ", bp, " cam ", cam.global_position)
	if bp != Vector3.ZERO:
		cam.focus_at(bp + Vector3(0, 1, 0), 16.0)
	await wait(50)
	await snap(out + "3_boss.png")
	print("R4 wave ", df.wave, " kills ", df.kills, " gate ", df.gate_hp, " boss ", df.boss, " beasts ", df.beasts.size())
	guard = 0
	while df.active and guard < 9000:
		df.step(1.0 / 30.0)
		guard += 1
		if guard % 20 == 0:
			df.cast("thunder")
	await wait(20)
	await snap(out + "4_result.png")
	print("R4 result ", df.result)
	print("R4_SHOTS_DONE")
	quit()
