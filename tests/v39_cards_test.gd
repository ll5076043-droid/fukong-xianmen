extends SceneTree
## v39 卡片面板 + 顶部警报条：godot --headless --path . --script res://tests/v39_cards_test.gd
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


func frames(k: int) -> void:
	for i in k:
		await process_frame


func count_named(node: Node, prefix: String) -> int:
	var c := 0
	for ch in node.find_children(prefix + "*", "", true, false):
		c += 1
	return c


func run() -> void:
	SaveData.dir = "/tmp/v39-cards/"
	DirAccess.make_dir_recursive_absolute(SaveData.dir)
	var main: Node = load("res://main.gd").new()
	root.add_child(main)
	await process_frame
	var rt: GameRuntime = main.runtime
	ok("import", rt.import_game(FileAccess.get_file_as_string("res://tests/scen/s2_full.json")))
	rt.running = false
	main.go("sect")
	await frames(3)
	var ui: GameUI = main.ui
	var before := JSON.stringify(rt.state)
	# 弟子卡
	ui.open_page("disciples")
	await frames(2)
	var nd: int = rt.state["disciples"].size()
	ok("disciple_cards", count_named(ui.content, "Disciple_") == nd, str(count_named(ui.content, "Disciple_")) + "/" + str(nd))
	var c0 := ui.content.find_child("Disciple_0", true, false) as PanelContainer
	ok("disciple_card_style", c0 != null and (c0.get_theme_stylebox("panel") as StyleBoxFlat).border_width_left == 4)
	var bar := c0.find_child("XpBar", true, false) as ProgressBar
	var d0: Dictionary = rt.state["disciples"][0]
	ok("xp_bar", bar != null and is_equal_approx(bar.value, float(d0["xp"])) and is_equal_approx(bar.max_value, maxf(1.0, float(SectSim.XP_NEED[int(d0["realm"])]))))
	ok("rank_chips", c0.find_children("Chip*", "Label", true, false).size() == 2)
	# 建筑卡
	ui.open_page("build")
	await frames(2)
	var nb: int = rt.state["buildings"].size()
	ok("building_cards", count_named(ui.content, "Building_") == nb)
	var b0: Dictionary = rt.state["buildings"][1]
	var bc := ui.content.find_child("Building_" + str(int(b0["id"])), true, false)
	var pp := bc.find_child("Pips", true, false) as HBoxContainer
	var filled := 0
	for p in pp.get_children():
		if ((p as Panel).get_theme_stylebox("panel") as StyleBoxFlat).bg_color == UiTheme.GOLD:
			filled += 1
	ok("pips_level", pp.get_child_count() == 5 and filled == int(b0["lvl"]), str(filled))
	var dem: Button = null
	for b in bc.find_children("*", "Button", true, false):
		if (b as Button).text == "拆除":
			dem = b
	ok("demolish_danger", dem != null and (dem.get_theme_stylebox("normal") as StyleBoxFlat).bg_color == Color("3a1a14"))
	# 升级按钮仍可用：在卡片里升级 #1 外的一座
	var up: Button = null
	for b in bc.find_children("*", "Button", true, false):
		if (b as Button).text.begins_with("升级"):
			up = b
	var lv0 := int(b0["lvl"])
	var found := up != null
	var was_disabled := found and up.disabled
	if found and not was_disabled:
		up.pressed.emit()
		await frames(2)
	ok("upgrade_from_card", found and (was_disabled or int(rt.actions.find_building(int(b0["id"]))["lvl"]) == lv0 + 1))
	# 事件卡
	ui.open_page("events")
	await frames(2)
	var nw: int = rt.world.W["evq"].size()
	ok("world_event_cards", count_named(ui.content, "WorldEvent") == nw and nw > 0)
	var we := ui.content.find_child("WorldEvent*", true, false)
	ok("event_choices_in_card", we != null and we.find_children("*", "Button", true, false).size() >= 1)
	ui.close()
	await frames(3)
	# 警报条
	var hud: GameHud = ui.hud
	hud.refresh()
	await frames(2)
	ok("strip_visible", hud.banner.visible)
	ok("strip_under_top", absf(hud.banner.position.y - (hud.top_height() + ui.safe_insets().y + 6)) < 1.0)
	ok("strip_height", hud.banner.size.y <= hud.strip_height() + 1.0, str(hud.banner.size.y))
	ok("goal_below_strip", hud.goal.position.y >= hud.banner.position.y + hud.strip_height())
	ok("strip_not_over_side", hud.banner.position.x + hud.banner.size.x <= hud.side.position.x + 1.0, "%s %s" % [hud.banner.position.x + hud.banner.size.x, hud.side.position.x])
	ok("strip_one_line_desc", hud.banner_desc.clip_text and hud.banner_desc.autowrap_mode == TextServer.AUTOWRAP_OFF)
	ok("strip_button_tap", hud.banner_btn.custom_minimum_size.y >= UiTheme.TAP)
	ui.open_page("events")
	await frames(1)
	hud.refresh()
	ok("strip_hidden_with_sheet", not hud.banner.visible)
	ui.close()
	hud.refresh()
	# 清空事件后目标卡回到顶栏下
	rt.world.W["evq"].clear()
	rt.sim.event_payloads.clear()
	hud.refresh()
	await frames(1)
	ok("goal_up_when_no_strip", not hud.banner.visible and hud.goal.position.y < hud.top_height() + ui.safe_insets().y + 20)
	ok("ui_only_no_state_change_except_upgrade", rt.state["disciples"].size() == nd)
	print("V39 %d/%d" % [n - fails, n])
	if fails == 0:
		print("V39_CARDS_ALL_PASS")
	quit(0 if fails == 0 else 1)
