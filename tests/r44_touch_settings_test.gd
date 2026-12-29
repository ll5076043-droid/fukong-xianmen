extends SceneTree
## P1 触控查找范围 + 设置写盘合并：godot --headless --path . --script res://tests/r44_touch_settings_test.gd
## 1) 按下时只在界面子树找滑条 / 滚动容器（打印与原全树查找的耗时对比）；滑条、纵向滚动、横向滚动、滚动时按钮不触发仍正常。
## 2) 拖音量 / 字体滑条只改内存，停手后合并写一次盘；离开设置页立即写；坏设置文件回退默认。
var main: Node
var fails := 0


func ok(name: String, c: bool, info := "") -> void:
	if c:
		print("PASS ", name)
	else:
		fails += 1
		print("FAIL ", name, " ", info)


func _init() -> void:
	call_deferred("run")


func touch(tf: TouchFix, p: Vector2, down: bool) -> void:
	var t := InputEventScreenTouch.new()
	t.index = 0
	t.pressed = down
	t.position = p
	tf._input(t)


func drag(tf: TouchFix, p: Vector2, rel: Vector2) -> void:
	var d := InputEventScreenDrag.new()
	d.index = 0
	d.position = p
	d.relative = rel
	tf._input(d)


func wait_ms(ms: int) -> void:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < ms:
		await process_frame


func run() -> void:
	SaveData.dir = "/tmp/r44-ts/"
	DirAccess.make_dir_recursive_absolute(SaveData.dir)
	AppSettings.path = "user://r44_settings.json"
	# 坏设置文件 → 默认值
	var f := FileAccess.open(AppSettings.path, FileAccess.WRITE)
	f.store_string("{not json")
	f.close()
	AppSettings.load_settings()
	ok("corrupt_settings_defaults", absf(AppSettings.get_f("volume") - 0.8) < 0.001 and AppSettings.get_s("quality") in AppSettings.QUALITIES)
	# 内存改动合并写盘
	var w0 := AppSettings.writes
	for i in 20:
		AppSettings.setv("volume", 0.3 + i * 0.01, false)
	ok("soft_set_no_write", AppSettings.writes == w0)
	AppSettings.flush_if_idle(100000)
	ok("idle_not_reached_no_write", AppSettings.writes == w0)
	AppSettings.flush()
	AppSettings.flush()
	ok("flush_writes_once", AppSettings.writes == w0 + 1, str(AppSettings.writes - w0))
	var saved: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(AppSettings.path))
	ok("flush_saved_last_value", absf(float(saved.get("volume", 0)) - 0.49) < 0.001, str(saved.get("volume")))
	ok("no_tmp_left", not FileAccess.file_exists(AppSettings.path + ".tmp"))
	AppSettings.setv("muted", true)
	ok("toggle_writes_now", AppSettings.writes == w0 + 2)
	AppSettings.setv("muted", false)

	main = load("res://main.gd").new()
	root.add_child(main)
	await process_frame
	await process_frame
	var ui: GameUI = main.ui
	var tf: TouchFix = ui.get_node("TouchFix")
	# 查找耗时：原来对整棵树 find_children，现在只走界面可见分支
	ui.open_page("settings")
	await process_frame
	await process_frame
	var all_n := root.find_children("*", "", true, false).size()
	var ui_n := ui.root.find_children("*", "", true, false).size()
	var t0 := Time.get_ticks_usec()
	for i in 20:
		root.find_children("*", "ScrollContainer", true, false)
		root.find_children("*", "HSlider", true, false)
	var old_us := (Time.get_ticks_usec() - t0) / 20.0
	t0 = Time.get_ticks_usec()
	for i in 20:
		var a: Array = []
		TouchFix.visible_of(ui.root, "ScrollContainer", a)
		var b: Array = []
		TouchFix.visible_of(ui.root, "HSlider", b)
	var new_us := (Time.get_ticks_usec() - t0) / 20.0
	print("TOUCH_LOOKUP nodes_total=%d ui_nodes=%d old_us=%.0f new_us=%.0f (每次按下)" % [all_n, ui_n, old_us, new_us])
	ok("lookup_finds_same_sliders", _same(root.find_children("*", "HSlider", true, false), ui.root))
	# 音量滑条：拖动只改内存，停手后写一次
	var vol: HSlider = null
	for c in ui.content.find_children("*", "HSlider", true, false):
		if str(c.get_meta("key", "")) == "volume":
			vol = c
	var vr := vol.get_global_rect()
	var w1 := AppSettings.writes
	var p := Vector2(vr.position.x + 4, vr.get_center().y)
	touch(tf, p, true)
	for i in 10:
		p.x += vr.size.x * 0.05
		drag(tf, p, Vector2(vr.size.x * 0.05, 0))
	touch(tf, p, false)
	ok("volume_drag_value", absf(vol.value - 0.5) < 0.08, str(vol.value))
	ok("volume_drag_no_write_yet", AppSettings.writes == w1, str(AppSettings.writes - w1))
	await wait_ms(700)
	ok("volume_written_after_idle", AppSettings.writes == w1 + 1, str(AppSettings.writes - w1))
	# 字体滑条：拖动中不重建页面，停手后重排一次
	var fs: HSlider = null
	for c in ui.content.find_children("*", "HSlider", true, false):
		if str(c.get_meta("key", "")) == "font_scale":
			fs = c
	var fr := fs.get_global_rect()
	var f0 := AppSettings.get_f("font_scale")
	var q := Vector2(fr.position.x + fr.size.x * 0.1, fr.get_center().y)
	touch(tf, q, true)
	for i in 6:
		q.x += fr.size.x * 0.1
		drag(tf, q, Vector2(fr.size.x * 0.1, 0))
	ok("font_drag_keeps_slider", is_instance_valid(fs))
	touch(tf, q, false)
	await wait_ms(800)
	ok("font_applied_after_idle", not is_instance_valid(fs) and ui.root.theme.default_font_size == int(round(22.0 * AppSettings.get_f("font_scale"))), str(AppSettings.get_f("font_scale")))
	AppSettings.setv("font_scale", f0, false)
	ui._font_pending = true
	ui.close()
	ok("close_flushes", not AppSettings._dirty)
	ok("close_applies_font", ui.root.theme.default_font_size == int(round(22.0 * f0)))
	# 纵向滚动：按在按钮上拖动 → 面板滚动、按钮不触发
	ui.open_page("guide")
	await process_frame
	await process_frame
	ui.scroll.scroll_vertical = 0
	var sr := ui.scroll.get_global_rect()
	var p0 := sr.get_center() + Vector2(0, sr.size.y * 0.3)
	touch(tf, p0, true)
	for i in 12:
		drag(tf, p0 - Vector2(0, (i + 1) * 25), Vector2(0, -25))
	touch(tf, p0 - Vector2(0, 300), false)
	await process_frame
	ok("vertical_scroll", ui.scroll.scroll_vertical > 150, str(ui.scroll.scroll_vertical))
	# 小于死区的点按不算滚动
	var sv := ui.scroll.scroll_vertical
	touch(tf, p0, true)
	drag(tf, p0 + Vector2(0, 5), Vector2(0, 5))
	touch(tf, p0 + Vector2(0, 5), false)
	ok("tap_not_scroll", ui.scroll.scroll_vertical == sv and not tf._eat_up)
	ui.close()
	# 横向：底部卡片栏能横滑
	var hud: GameHud = ui.hud
	hud.tab = "sect"
	hud._cards_sig = ""
	hud.refresh()
	await process_frame
	await process_frame
	var cs: ScrollContainer = hud.cards_scroll
	if cs != null and cs.is_visible_in_tree() and cs.get_h_scroll_bar().max_value > cs.size.x + 1.0:
		cs.scroll_horizontal = 0
		var hp := cs.get_global_rect().get_center()
		touch(tf, hp, true)
		for i in 8:
			drag(tf, hp - Vector2((i + 1) * 20, 0), Vector2(-20, 0))
		touch(tf, hp - Vector2(160, 0), false)
		ok("horizontal_scroll", cs.scroll_horizontal > 60, str(cs.scroll_horizontal))
	else:
		ok("horizontal_scroll_skip_not_scrollable", true)
	# 滑条被重建后再收到拖动：不报错、不改值
	ui.open_page("settings")
	await process_frame
	var v2: HSlider = null
	for c in ui.content.find_children("*", "HSlider", true, false):
		if str(c.get_meta("key", "")) == "volume":
			v2 = c
	var r2 := v2.get_global_rect()
	touch(tf, r2.get_center(), true)
	ui.render()
	await process_frame
	drag(tf, r2.get_center() + Vector2(30, 0), Vector2(30, 0))
	touch(tf, r2.get_center(), false)
	ok("freed_slider_safe", tf._sl == null)
	ui.close()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(AppSettings.path))
	print("R44_TOUCH_SETTINGS_ALL_PASS" if fails == 0 else "R44_TOUCH_SETTINGS_FAILS %d" % fails)
	quit(0 if fails == 0 else 1)


func _same(all_sl: Array, ui_root: Control) -> bool:
	var vis: Array = []
	for s in all_sl:
		if (s as HSlider).is_visible_in_tree():
			vis.append(s)
	var mine: Array = []
	TouchFix.visible_of(ui_root, "HSlider", mine)
	return vis.size() == mine.size() and vis.size() >= 1
