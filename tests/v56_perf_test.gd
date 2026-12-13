extends SceneTree
## v56 卡顿定位与预热：Prof 计时、慢帧记录、特效预热不计入 fired、降档门槛跟帧率上限、画质缩放与设置文字一致。
var fails := 0


func ok(c: bool, m: String) -> void:
	if c:
		print("OK ", m)
	else:
		fails += 1
		print("FAIL ", m)


func _init() -> void:
	run.call_deferred()


func run() -> void:
	SaveData.dir = "/tmp/v56-perf/"
	DirAccess.make_dir_recursive_absolute(SaveData.dir)
	# ---- Prof ----
	Prof.on = false
	var t := Prof.t0()
	ok(t == 0, "prof off: no timing")
	Prof.add("x", t)
	ok(not Prof.cur.has("x"), "prof off: add ignored")
	Prof.on = true
	Prof.cur.clear()
	Prof.end_frame(0.0)
	var a := Prof.t0()
	OS.delay_msec(60)
	Prof.add("重活", a)
	ok(int(Prof.cur.get("重活", 0)) >= 50000, "prof records usec")
	var n0 := Prof.slow_n
	Prof.end_frame(0.0)
	ok(Prof.slow_n == n0 + 1 and Prof.last_slow.contains("重活"), "slow frame names the culprit: " + Prof.last_slow)
	ok(Prof.cur.is_empty(), "frame buffer cleared")
	ok(int(Prof.maxes.get("重活", 0)) >= 50000, "max tracked")
	Prof.end_frame(0.0)
	OS.delay_msec(60)
	Prof.end_frame(0.0)
	ok(Prof.last_slow.contains("渲染"), "slow frame with no script time blamed on render: " + Prof.last_slow)
	Prof.on = false
	# ---- 降档 / 缩放 ----
	ok(SkyLook.downgrade_target("high", 40.0, 60) == "", "v57: 40 fps never downgrades (v55 rule)")
	ok(SkyLook.downgrade_target("medium", 20.0, 30) == "low", "20 fps downgrades")
	ok(is_equal_approx(SkyLook.scale_for("low"), 0.75) and is_equal_approx(SkyLook.scale_for("medium"), 1.0) and is_equal_approx(SkyLook.scale_for("high"), 1.0), "v57: v55 scales restored")
	ok(AppSettings.engine_fps() == AppSettings.fps_cap(), "v57: engine fps = plain cap")
	# ---- 帧率对齐刷新率 ----
	ok(AppSettings.aligned_fps(60, 144.0) == 48, "144Hz cap60 -> 48: %d" % AppSettings.aligned_fps(60, 144.0))
	ok(AppSettings.aligned_fps(30, 144.0) == 36, "144Hz cap30 -> 36: %d" % AppSettings.aligned_fps(30, 144.0))
	ok(AppSettings.aligned_fps(60, 120.0) == 60 and AppSettings.aligned_fps(30, 120.0) == 30, "120Hz unchanged")
	ok(AppSettings.aligned_fps(60, 60.0) == 60 and AppSettings.aligned_fps(30, 60.0) == 30, "60Hz unchanged")
	ok(AppSettings.aligned_fps(60, 90.0) == 45 and AppSettings.aligned_fps(30, 90.0) == 30, "90Hz -> 45 / 30")
	ok(AppSettings.aligned_fps(60, -1.0) == 60, "unknown refresh keeps cap")
	# ---- 预热 ----
	var main: Node = load("res://main.gd").new()
	root.add_child(main)
	for i in 3:
		await process_frame
	await create_timer(0.6).timeout
	await process_frame
	var vfx: SectVfx = main._cur.vfx
	ok(vfx.warmed, "fx warmed up after entering sect")
	ok(vfx.fired.is_empty(), "warmup not counted as fx: " + str(vfx.fired))
	await create_timer(0.6).timeout
	await process_frame
	await process_frame
	ok(vfx.active == 0, "warmup fx freed: " + str(vfx.active))
	ok(not main._cur.post.rect.visible, "post pass hidden again after warm")
	var ph: PerfHud = main.find_children("*", "PerfHud", true, false)[0] if not main.find_children("*", "PerfHud", true, false).is_empty() else null
	ok(ph == null or ph.process_priority >= 1000, "perf hud runs last")
	if fails == 0:
		print("V56_PERF_ALL_PASS")
	AudioKit.quit_tree(self)
