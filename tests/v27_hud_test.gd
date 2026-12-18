extends SceneTree
## v27 场景界面测试：godot --headless --path . --script res://tests/v27_hud_test.gd
var main: Node
var fails := 0
var n := 0


func ok(name: String, c: bool, info := "") -> void:
	n += 1
	if c:
		print("PASS ", name)
	else:
		fails += 1
		print("FAIL ", name, " ", info)


func _init() -> void:
	call_deferred("run")


func run() -> void:
	SaveData.dir = "/tmp/v27-hud/"
	DirAccess.make_dir_recursive_absolute(SaveData.dir)
	main = load("res://main.gd").new()
	root.add_child(main)
	await process_frame
	await process_frame
	var ui: GameUI = main.ui
	var hud: GameHud = ui.hud
	ok("hud_exists", hud != null and hud.topbar.visible)
	ok("starts_with_sheet_closed", ui.page == "" and not ui.sheet.visible)
	ok("old_topbar_hidden", not ui.old_top.visible)
	# 字体子集里有界面用到的全部固定汉字
	var font: FontFile = load("res://fonts/wenkai.ttf")
	var miss := ""
	for ch in GameHud.fixed_text():
		if ch != " " and not font.has_char(ch.unicode_at(0)):
			miss += ch
	for k in main.runtime.sim.B:
		for ch in str(main.runtime.sim.B[k]["name"]):
			if not font.has_char(ch.unicode_at(0)):
				miss += ch
	ok("font_has_all_glyphs", miss == "", miss)
	# 资源数值与每秒增速
	main.runtime.running = false
	ok("import_full", main.runtime.import_game(FileAccess.get_file_as_string("res://tests/scen/s2_full.json")))
	main.runtime.running = false
	main.runtime.sim.sim_tick()
	hud.refresh()
	var S: Dictionary = main.runtime.state
	ok("chip_stone_value", (hud.chips["stone"]["value"] as Label).text == GameHud.fmt(S["res"]["stone"]))
	ok("chip_rep_value", (hud.chips["rep"]["value"] as Label).text == GameHud.fmt(S["rep"]))
	var sr: float = float(S["rates"].get("qi", 0.0))
	ok("chip_rate_shown", (hud.chips["qi"]["rate"] as Label).text == GameHud.rate_text(sr) and GameHud.rate_text(sr) != "", str(sr))
	ok("rate_text_fmt", GameHud.rate_text(1.234) == "+1.23/秒" and GameHud.rate_text(-0.5) == "-0.50/秒" and GameHud.rate_text(0.0) == "")
	ok("fmt_wan", GameHud.fmt(123456.0) == "12.3万" and GameHud.fmt(999.9) == "999")
	ok("clock_text", hud.clock_label.text.begins_with("第%d日" % DayClock.sect_day(S)))  # v75 可见日
	ok("shichen", hud.shichen(0.0) == "卯时" and hud.shichen(0.25) == "午时")
	# 目标卡
	var g := hud.current_goal()
	ok("goal_skips_done", not g.is_empty() and not S["ach"].get(g[0], 0))
	ok("goal_progress_sane", not g.is_empty() and float(g[3]) >= 0.0 and float(g[4]) > 0.0)
	# 建造栏
	var total := 0
	for t in GameHud.TABS:
		total += hud.kinds_in_tab(t[0]).size()
	ok("all_32_kinds_in_tabs", total == main.runtime.sim.B.size(), str(total))
	hud.tab = "cult"
	hud._cards_sig = ""
	hud.refresh()
	ok("cards_match_tab", hud.cards_box.get_child_count() == hud.kinds_in_tab("cult").size())
	var lv1_ok := true
	for c in hud.cards_box.get_children():
		var k: String = c.get_meta("kind")
		if bool(c.get_meta("locked")) != (int(main.runtime.sim.B[k]["lvl"]) > int(S["level"])):
			lv1_ok = false
	ok("card_lock_flag", lv1_ok)
	hud.pick_kind("library")
	# R1：宗门里选卡出虚影；退回建造页的老路径仍在（无钩子时）
	ok("pick_kind_starts_ghost", main._cur.interact.mode == "place" and main._cur.interact.place_kind == "library" and not hud.buildbar.visible)
	main._cur.interact.cancel_place()
	var hook: Callable = ui.place_hook
	ui.place_hook = Callable()
	hud.pick_kind("library")
	ui.place_hook = hook
	ok("pick_kind_opens_build", ui.page == "build" and ui.selected_kind == "library")
	ok("sheet_hides_hud_parts", not hud.side.visible and not hud.buildbar.visible and not hud.goal.visible)
	ui.close()
	ok("close_restores_hud", hud.side.visible and hud.buildbar.visible)
	# 右侧按钮
	(hud.side_btns["events"] as Button).pressed.emit()
	ok("side_events", ui.page == "events")
	ui.close()
	(hud.side_btns["menu"] as Button).pressed.emit()
	ok("side_menu", ui.page == "overview")
	ui.close()
	(hud.side_btns["scene_switch"] as Button).pressed.emit()
	await process_frame
	ok("side_switch_map", ui.is_map and not hud.buildbar.visible)
	(hud.side_btns["scene_switch"] as Button).pressed.emit()
	await process_frame
	ok("side_switch_back", not ui.is_map and hud.buildbar.visible)
	# 事件横幅：有待办就显示，不自动弹整页
	var pend := hud.pending_events()
	hud.refresh()
	ok("banner_follows_pending", hud.banner.visible == (not pend.is_empty()))
	main.runtime.sim.event_payloads.append({"uid": 99999, "id": "wander", "n": 1})
	ui.clock = 1.0
	ui._process(0.0)
	hud.refresh()
	ok("new_event_no_auto_sheet", ui.page == "" and hud.banner.visible and hud.badge.visible)
	main.runtime.sim.event_payloads.pop_back()
	hud.banner_btn.pressed.emit()
	ok("banner_opens_events", ui.page == "events")
	ui.close()
	# 横屏布局
	hud.layout(true, Vector4.ZERO)
	ok("landscape_bar_inside", hud.buildbar.position.y + hud.buildbar.size.y <= 720.0 and hud.buildbar.position.y >= 500.0)
	ok("landscape_side_inside", hud.side.position.x + 72.0 <= 1280.0)
	hud.layout(false, Vector4.ZERO)
	ok("portrait_bar_inside", hud.buildbar.position.y + hud.buildbar.size.y <= 1280.0)
	# 界面刷新不碰游戏随机数
	var rn: int = main.runtime.sim.rng_n
	for i in 5:
		hud.refresh()
	ok("rng_untouched", main.runtime.sim.rng_n == rn)
	print("V27_HUD_SUMMARY %d / %d" % [n - fails, n])
	if fails == 0:
		print("V27_HUD_ALL_PASS")
	AudioKit.quit_tree(self, 0 if fails == 0 else 1)
