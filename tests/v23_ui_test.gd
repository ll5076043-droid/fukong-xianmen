extends SceneTree
## 任务9 测试：横屏弹窗规则、两列选项、导航横滚、战报折叠、人物五官、首领尺寸/朝向。
var fails := 0
func _init() -> void: call_deferred("run")
func check(n: String, ok: bool) -> void:
	print(("PASS " if ok else "FAIL ") + n)
	if not ok: fails += 1
func run() -> void:
	SaveData.dir = "/tmp/v23-ui-test/"
	DirAccess.make_dir_recursive_absolute(SaveData.dir)
	var main: Node = load("res://main.gd").new()
	root.add_child(main)
	await process_frame
	await process_frame
	main.runtime.running = false
	var ui: GameUI = main.ui
	root.size = Vector2i(1280, 720)
	ui.responsive()
	# 视口模拟：窗口为横屏（headless 默认 1152x648）
	var d := ui.design_size()
	var m := ui.max_popup_size()
	check("popup_max_lt_viewport", m.x < d.x and m.y < d.y and m.y == d.y - 2 * GameUI.POPUP_MARGIN - int(ui.safe_insets().y + ui.safe_insets().w))
	check("fit_size_clamps", ui.fit_size(Vector2i(9999, 9999)) == m and ui.fit_size(Vector2i(100, 100)) == Vector2i(100, 100))
	check("landscape_sheet_right_half", d.x > d.y and is_equal_approx(ui.sheet.anchor_left, 0.5))
	check("landscape_nav_single_row", ui.nav.columns == GameUI.PAGES.size() and ui.nav_scroll.horizontal_scroll_mode in [ScrollContainer.SCROLL_MODE_AUTO, ScrollContainer.SCROLL_MODE_SHOW_NEVER])  # v38: bar hidden, still swipeable
	# 离线弹窗：很多条战报时高度不超过上限，内容在 ScrollContainer 内
	var w = main.runtime.world
	var chron: Array = []
	for i in 40: chron.append({"d": i, "t": "测试见闻 %d" % i})
	ui._show_offline_summary({"away_hours": 30, "days": 3, "res_delta": {"stone": 1200}, "rep_delta": 1.0, "sect_day_before": 7, "sect_day_after": 10,
		"world_day_before": 13, "world_day_after": 16, "missions_before": 1, "missions_after": 0, "chron_new": chron})
	await process_frame
	await process_frame
	var dlg: AcceptDialog = null
	for c in ui.root.get_children():
		if c is AcceptDialog and c != ui.confirmation: dlg = c
	check("offline_dialog_exists", dlg != null)
	if dlg != null:
		check("offline_dialog_height_le_max", dlg.size.y <= m.y)
		check("offline_dialog_has_scroll", dlg.has_meta("summary_scroll"))
	# 选项两列
	var g := ui.choice_grid()
	check("choice_grid_two_columns_landscape", g.columns == 2)
	g.queue_free()
	# 战报折叠
	ui.war_expanded = false
	ui.open_page("war")
	var folded := ui.content.get_child_count()
	ui.war_expanded = true
	ui.render()
	var open := ui.content.get_child_count()
	check("war_fold_button_exists", ui.content.find_child("war_fold", true, false) != null)
	check("war_expand_shows_more_or_equal", open >= folded)
	# 人物五官：有眼睛（BROW 色顶点）且发髻前沿高于眉线
	for nm in ["disciple_outer", "elder", "leader_tianjian", "sect_master"]:
		var arr = Prefab.get_mesh(nm).surface_get_arrays(0)
		var V: PackedVector3Array = arr[0]
		var C: PackedColorArray = arr[3]
		var head := Face.head_of(V, C)
		var eyes := 0
		var low_hair := 0
		for k in V.size():
			var d3: Vector3 = V[k] - head["center"]
			var dark: bool = C[k].r < 0.06 and C[k].g < 0.06 and C[k].b < 0.06
			var r: float = head["r"]
			var is_eye: bool = dark and d3.z > r * 0.7 and absf(d3.x) > r * 0.2 and d3.y > -r * 0.2 and d3.y < r * 0.5
			if is_eye: eyes += 1
			elif dark and d3.z > -r * 0.6 and d3.y < r * 0.2 and d3.length() < r * 1.8:
				low_hair += 1
		print(nm," eyes=",eyes," low=",low_hair)
		check("face_%s_has_features" % nm, eyes >= 4 * 36)
		check("face_%s_no_low_hair_band" % nm, low_hair == 0)
	check("face_non_figure_untouched", not Prefab.is_figure("pagoda") and Prefab.is_figure("leader_dazhou"))
	# 首领尺寸与朝向
	check("leader_size_enlarged", (load("res://scenes/map.gd") as GDScript).get_script_constant_map()["LEADER_SIZE"] >= 30.0)
	print("V23_UI_ALL_PASS" if fails == 0 else "V23_UI_FAIL %d" % fails)
	AudioKit.quit_tree(self, 0 if fails == 0 else 1)
