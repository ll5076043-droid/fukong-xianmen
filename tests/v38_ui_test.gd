extends SceneTree
## v38 界面主题测试：godot --headless --path . --script res://tests/v38_ui_test.gd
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


func all_labels(node: Node, out: Array) -> void:
	for c in node.get_children():
		if c is Label:
			out.append((c as Label).text)
		all_labels(c, out)


func run() -> void:
	SaveData.dir = "/tmp/v38-ui/"
	DirAccess.make_dir_recursive_absolute(SaveData.dir)
	var th := UiTheme.build(1.0, false)
	# R6：按钮改为贴图框体（漆木 + 金边），这里改查贴图
	var bn_t := th.get_stylebox("normal", "Button") as StyleBoxTexture
	var bn := UiTheme.box(UiTheme.WOOD, UiTheme.GOLD_DIM) if bn_t != null and bn_t.texture != null and bn_t.texture.resource_path.ends_with("button.png") else null
	ok("theme_button_gold_edge", bn != null and bn.border_color == UiTheme.GOLD_DIM and bn.bg_color == UiTheme.WOOD)
	ok("theme_disabled_font", th.get_color("font_disabled_color", "Button") == UiTheme.OFF)
	ok("theme_inputs", th.has_stylebox("normal", "LineEdit") and th.has_stylebox("focus", "TextEdit"))
	ok("theme_popup_window", th.has_stylebox("panel", "PopupMenu") and th.has_stylebox("embedded_border", "Window"))
	ok("theme_scrollbar", th.has_stylebox("grabber", "VScrollBar"))
	ok("theme_colorblind_white", UiTheme.build(1.0, true).get_color("font_color", "Label") == Color.WHITE)
	ok("theme_font_scale", UiTheme.build(1.25, false).default_font_size == 28)
	var main: Node = load("res://main.gd").new()
	root.add_child(main)
	await process_frame
	var rt: GameRuntime = main.runtime
	ok("import", rt.import_game(FileAccess.get_file_as_string("res://tests/scen/s2_full.json")))
	rt.running = false
	main.go("sect")
	await frames(3)
	var ui: GameUI = main.ui
	ok("root_theme", ui.root.theme != null and ui.root.theme.get_stylebox("normal", "Button") is StyleBoxTexture)
	ok("nav_one_row", ui.nav.columns == GameUI.PAGES.size())
	ui.open_page("disciples")
	await frames(3)
	var tb := ui.nav.get_node("tab_disciples") as Button
	var other := ui.nav.get_node("tab_build") as Button
	ok("active_tab", _tex_name(tb.get_theme_stylebox("normal")) == "tab_on.png" and _tex_name(other.get_theme_stylebox("normal")) == "tab_off.png")
	ok("tab_tap_size", tb.custom_minimum_size.y >= UiTheme.TAP)
	var texts: Array = []
	all_labels(ui.content, texts)
	var joined := "\n".join(texts)
	ok("jobs_localized", not joined.contains("idle") and not joined.contains("work ·") and joined.contains("待命") or joined.contains("执役") or joined.contains("修炼"))
	ok("mentor_none", not joined.contains("师承：\n") and not joined.ends_with("师承："))
	# 8.19.0 起标题是 Heading 容器（两侧云纹）；缺图时退回带下划线的 Label
	var hn: Node = ui.content.find_child("Heading", false, false)
	var styled := false
	if hn != null:
		var cl: Node = hn.find_child("CloudL", true, false)
		styled = cl != null and cl is TextureRect and (cl as TextureRect).texture != null and hn.find_child("HeadingText", true, false) != null
	else:
		for c in ui.content.get_children():
			if c is Label and (c as Label).has_theme_stylebox_override("normal"):
				styled = ((c as Label).get_theme_stylebox("normal") as StyleBoxFlat).border_width_bottom == 1
				break
	ok("heading_styled", styled)
	# 竖屏半屏 / 展开
	var portrait := root.size.y >= root.size.x
	ui.sheet_full = false
	ui.responsive()
	await frames(2)
	if portrait:
		ok("portrait_half", ui.sheet.offset_top >= 1280.0 * 0.36 - 1.0, str(ui.sheet.offset_top))
		ui.toggle_expand()
		await frames(2)
		ok("portrait_full", ui.sheet.offset_top < 1280.0 * 0.36 - 1.0 and ui.expand_btn.text == "半屏")
		ui.toggle_expand()
		ok("expand_visible_portrait", ui.expand_btn.visible)
	else:
		ok("landscape_no_expand", not ui.expand_btn.visible)
	ok("hud_palette", GameHud.C_GOLD == UiTheme.GOLD and GameHud.C_PANEL == UiTheme.PANEL_SOFT)
	ok("sheet_box", _tex_name(ui.sheet.get_theme_stylebox("panel")) == "panel.png")
	# 每一页都能打开，不报错
	var pages_ok := true
	for k in GameUI.PAGES:
		ui.open_page(k)
		await frames(1)
		if ui.content.get_child_count() == 0:
			pages_ok = false
			print("empty page ", k)
	ok("all_pages_render", pages_ok)
	ui.close()
	print("V38 %d/%d" % [n - fails, n])
	if fails == 0:
		print("V38_UI_ALL_PASS")
	quit(0 if fails == 0 else 1)


## R6：贴图框体的文件名（不是贴图框体返回空串）
func _tex_name(sb: StyleBox) -> String:
	var t := sb as StyleBoxTexture
	if t == null or t.texture == null:
		return ""
	return t.texture.resource_path.get_file()
