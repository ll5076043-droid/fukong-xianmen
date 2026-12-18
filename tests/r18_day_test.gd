extends SceneTree
## v75：一天 6 分钟（DayClock）——太阳、时辰、第几日按可见日走；内部 90 秒模拟日不变；时长文字换算；对照模式逐字不变
var fails := 0
func ok(n: String, c: bool) -> void:
	print(("PASS " if c else "FAIL ") + n)
	if not c: fails += 1

func _init() -> void:
	run.call_deferred()

func run() -> void:
	WorldExtended.JS_COMPAT = false
	ok("k4", DayClock.k() == 4)
	ok("day_sec", is_equal_approx(DayClock.DAY_SEC, 360.0))
	# 开局：第 1 日午后（0.30），与旧版开局时辰一致
	var S := {"day": 1, "t": 0.30}
	ok("start_day", DayClock.sect_day(S) == 1)
	ok("start_frac", absf(DayClock.sect_frac(S) - 0.30) < 1e-6)
	# 一个模拟日（90 秒）只走 1/4 天
	ok("quarter", absf(DayClock.sect_frac({"day": 2, "t": 0.30}) - 0.55) < 1e-6 and DayClock.sect_day({"day": 2, "t": 0.30}) == 1)
	ok("full_day", DayClock.sect_day({"day": 5, "t": 0.30}) == 2 and absf(DayClock.sect_frac({"day": 5, "t": 0.30}) - 0.30) < 1e-6)
	# 时长
	ok("dur_whole", DayClock.dur(20) == "5 日")
	ok("dur_half", DayClock.dur(10) == "2 日半")
	ok("dur_shi", DayClock.dur(3) == "9 个时辰")
	ok("dur_mix", DayClock.dur(6) == "1 日半" and DayClock.dur(5) == "1 日 3 时辰")
	ok("dur_nosp", DayClock.dur(12, "") == "3日")
	ok("dur_cn", DayClock.dur_cn(3, "三日") == "九个时辰" and DayClock.dur_cn(20, "二十日") == "五日" and DayClock.dur_cn(10, "十日") == "两日半")
	ok("fix_text", DayClock.fix_text("任其自愈（修炼 -10%，持续 6 日）") == "任其自愈（修炼 -10%，持续 1 日半）")
	ok("fix_keep_stamp", DayClock.fix_text("第 12 日 · 第12日") == "第 12 日 · 第12日")
	ok("fix_every", DayClock.fix_text("订立朝贡（from 每 3 日向 to 进贡灵石）") == "订立朝贡（from 每 9 个时辰向 to 进贡灵石）")
	ok("vd", DayClock.vd(1) == 1 and DayClock.vd(9) == 3)
	ok("per_day", DayClock.per_day(2) == 8 and AiController.lim("turns") == 40)
	# 真实运行：360 秒（4 个模拟日）= 1 个可见日；宗门产出节奏与改前同为每 90 次 step 一个模拟日
	var rt := GameRuntime.new()
	root.add_child(rt)
	rt.start(2024)
	rt.running = false
	await process_frame
	var d0 := DayClock.sect_day(rt.state)
	var f0 := DayClock.sect_frac(rt.state)
	var sd0 := int(rt.state["day"])
	for i in 360:
		rt.sim.step()
	ok("sim_day_unchanged", int(rt.state["day"]) == sd0 + 4)
	ok("one_visible_day", DayClock.sect_day(rt.state) == d0 + 1 and absf(DayClock.sect_frac(rt.state) - f0) < 0.01)
	var hud_txt := "第%d日" % DayClock.sect_day(rt.state)
	ok("hud_day", hud_txt == "第%d日" % (d0 + 1))
	# 对照模式：K=1，文字与旧版逐字一致
	WorldExtended.JS_COMPAT = true
	ok("compat_k1", DayClock.k() == 1)
	ok("compat_dur", DayClock.dur(10) == "10 日" and DayClock.dur(3, "") == "3日")
	ok("compat_cn", DayClock.dur_cn(3, "三日") == "三日")
	ok("compat_fix", DayClock.fix_text("持续 6 日") == "持续 6 日")
	ok("compat_vd", DayClock.vd(17) == 17)
	ok("compat_frac", absf(DayClock.sect_frac({"day": 3, "t": 0.4}) - 0.4) < 1e-6)
	WorldExtended.JS_COMPAT = false
	rt.queue_free()
	await process_frame
	print("R18_DAY_ALL_PASS" if fails == 0 else "R18_DAY_FAIL %d" % fails)
	quit(1 if fails else 0)
