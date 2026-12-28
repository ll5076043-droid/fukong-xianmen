extends SceneTree
## v116 云机实测问题回归：godot --headless --path . --script res://tests/r40_ui_fix_test.gd
## 1) 摆放中切到九州再切回，旧摆放条不残留、新宗门能正常摆放；2) 性能浮窗不出屏；3) 开宗须知收起即记为看过。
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


func _overlays(ui: GameUI) -> int:
	var n := 0
	for c in ui.root.get_children():
		if str(c.name).begins_with("SceneOverlay") and not c.is_queued_for_deletion():
			n += 1
	return n


func run() -> void:
	SaveData.dir = "/tmp/r40-ui/"
	DirAccess.make_dir_recursive_absolute(SaveData.dir)
	main = load("res://main.gd").new()
	root.add_child(main)
	await process_frame
	await process_frame
	var ui: GameUI = main.ui
	ok("one_overlay_at_start", _overlays(ui) == 1, str(_overlays(ui)))
	var it: SectInteract = main._cur.interact
	it.begin_place("field")
	await process_frame
	ok("placing_started", it.mode == "place" and ui.placing)
	main.go("map")
	await process_frame
	await process_frame
	ok("no_overlay_on_map", _overlays(ui) == 0, str(_overlays(ui)))
	ok("placing_flag_cleared", not ui.placing)
	main.go("sect")
	await process_frame
	await process_frame
	ok("one_overlay_after_return", _overlays(ui) == 1, str(_overlays(ui)))
	var it2: SectInteract = main._cur.interact
	it2.begin_move(int(main.runtime.state["buildings"][0]["id"]))
	await process_frame
	ok("move_bar_is_live", it2.place_bar.visible and it2.place_label.text.begins_with("搬迁"), it2.place_label.text)
	it2.cancel_place()
	ok("cancel_works", it2.mode == "")
	for i in 3:
		main.go("map")
		await process_frame
		main.go("sect")
		await process_frame
	await process_frame
	ok("no_overlay_leak_after_switches", _overlays(ui) == 1, str(_overlays(ui)))
	# 性能浮窗
	AppSettings.setv("perf_hud", true)
	var ph: PerfHud = main.get_node("PerfHud")
	for i in 200:
		await process_frame
		if ph.label.text != "":
			break
	var vw: float = ph.get_viewport().get_visible_rect().size.x
	var r: float = ph.label.position.x + ph.label.get_combined_minimum_size().x
	ok("perf_hud_has_text", ph.label.text != "")
	ok("perf_hud_inside_screen", ph.label.position.x >= 0.0 and r <= vw, "%.0f > %.0f" % [r, vw])
	AppSettings.setv("perf_hud", false)
	# 开宗须知
	AppSettings.setv("onboard", 0)
	AppSettings.setv("consent", 0)
	ui.open_page("guide")
	ui.close()
	ok("guide_close_marks_seen", AppSettings.get_f("onboard") >= GameUI.ONBOARD_VER and AppSettings.get_f("consent") >= GameUI.CONSENT_VER)
	# v116 第二轮：触摸模拟鼠标（下拉框 / 滑条 / 面板滚动要靠它），场景输入忽略模拟鼠标
	ok("emulate_mouse_on", bool(ProjectSettings.get_setting("input_devices/pointing/emulate_mouse_from_touch")))
	var emu := InputEventMouseButton.new()
	emu.device = InputEvent.DEVICE_ID_EMULATION
	emu.button_index = MOUSE_BUTTON_LEFT
	emu.pressed = true
	var cam3: Orbit = main.get_viewport().get_camera_3d() as Orbit
	ok("orbit_ignores_emulated_mouse", cam3.handle(emu) == false)
	# 大殿升级要花钱；唯一建筑不能再摆
	var hc: Dictionary = main.runtime.sim.up_cost("hall", 1)
	ok("hall_upgrade_costs", int(hc.get("stone", 0)) > 0 and int(hc.get("wood", 0)) > 0, str(hc))
	var it3: SectInteract = main._cur.interact
	it3.begin_place("hall")
	ok("unique_hall_not_placeable", it3.mode == "")
	ui.selected_kind = "hall"
	ui.open_page("build")
	var pb: Button = ui.content.find_child("place_in_scene", true, false)
	ok("build_page_hall_disabled", pb != null and pb.disabled and pb.text.contains("已建"), pb.text if pb != null else "")
	ui.close()
	# 雨夜比晴夜暗
	var sky: SkyLook = main._cur.get("sky_look")
	if sky != null:
		sky.fixed_day_frac = 0.0
		main.runtime.state["wx"] = "clear"
		sky.wx_fade(SkyLook.WX_FADE)
		for i in 5:
			await process_frame
		var clear_amb := sky.env.ambient_light_energy
		main.runtime.state["wx"] = "rain"
		sky.wx_fade(SkyLook.WX_FADE)   # 直接走完渐变
		for i in 5:
			await process_frame
		ok("rain_night_darker", sky.env.ambient_light_energy < clear_amb * 0.8, "%.2f vs %.2f" % [sky.env.ambient_light_energy, clear_amb])
	else:
		ok("sky_found", false)
	print("R40_UI_FIX_ALL_PASS" if fails == 0 else "R40_UI_FIX_FAILED %d" % fails)
	quit(0 if fails == 0 else 1)
