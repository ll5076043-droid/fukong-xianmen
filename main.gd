extends Node
## 样机入口：宗门 <-> 大地图。命令行参数（-- 之后）：--scene=map  --stats

## v49：不再 preload 场景脚本——那样脚本出错发生在日志装好之前，真机上看不到原因。改成装好日志后再加载并逐个自检。
var SECT: GDScript = null
var MAP: GDScript = null
var VISIT: GDScript = null

var runtime: GameRuntime
var _cur: Node
var ui: GameUI
var _which := ""


func _ready() -> void:
	EngineLogger.install()
	get_tree().quit_on_go_back=false
	ErrorLog.push("boot", "设备 %s · %s %s · GPU %s / %s · %s" % [OS.get_model_name(), OS.get_name(), OS.get_version(), RenderingServer.get_video_adapter_vendor(), RenderingServer.get_video_adapter_name(), RenderingServer.get_video_adapter_api_version()])
	probe_scripts()
	SECT = load("res://scenes/sect.gd") as GDScript
	MAP = load("res://scenes/map.gd") as GDScript
	VISIT = load("res://scenes/visit.gd") as GDScript
	var args := OS.get_cmdline_user_args()
	runtime = GameRuntime.new()
	add_child(runtime)
	runtime.start()
	ui = GameUI.new()
	ui.bind(runtime)
	add_child(ui)
	ui.scene_requested.connect(go_ui)
	ui.changed.connect(_sync_scene)
	go("map" if "--scene=map" in args else "sect")
	if GameUI.should_onboard():
		ui.call_deferred("open_page", "guide")
	var ph := PerfHud.new()
	ph.name = "PerfHud"
	add_child(ph)
	Engine.max_fps = AppSettings.engine_fps()
	if "--stats" in args:
		_run_stats()


## v120 界面点出的切换（宗门 <-> 九州、观摩浮岛）走云海转场；测试直接调 go() 仍立即换
func go_ui(which: String) -> void:
	if which.begins_with("dive:") or which == _which:
		go(which)
		return
	CloudWipe.run(self, func() -> void: go(which))


func go(which: String) -> void:
	# v101：「visit:<州>」= 传送观摩他方势力的浮岛
	if which.begins_with("visit:"):
		_go_visit(int(which.split(":")[1]))
		return
	# v102：「dive:<州>」= 回宗门，镜头穿过云海落到该州（有大军就看大军）
	if which.begins_with("dive:"):
		var r := int(which.split(":")[1])
		if ui != null:
			ui.is_map = false
		if _which != "sect" or not is_instance_valid(_cur):
			go("sect")
		if is_instance_valid(_cur) and _cur.get("mview") is MainlandView:
			(_cur.get("mview") as MainlandView).call_deferred("look_region", r)
		return
	if ui != null and ui.hud != null:
		ui.hud.visible = true
	if _cur:
		if is_instance_valid(_cur) and _cur.get("interact") is SectInteract:
			(_cur.get("interact") as SectInteract).cancel_place()   # v116：切场景前收起摆放 / 搬迁
		_cur.queue_free()
	_which = which
	AudioKit.scene("sect" if which == "sect" else "map")
	var t0 := Time.get_ticks_msec()
	var scr: GDScript = SECT if which == "sect" else MAP
	if scr == null or not scr.can_instantiate():
		ErrorLog.push("scene", "%s 脚本无法实例化，跳过" % which)
		return
	_cur = scr.new()
	_cur.runtime = runtime
	if which == "sect":
		_cur.ui = ui
	add_child(_cur)
	if which == "sect" and not _cur._ready_done:
		ErrorLog.push("sect", "场景搭建中途出错，补建镜头和交互")
		_cur._finish_setup()
	if which == "sect":
		_cur.building_selected.connect(_building_selected)
		ui.place_hook = _cur.interact.begin_place
		_cur.raid.commands=ui.commands
		_cur.raid_resolved.connect(_on_raid)
		_cur.orb_selected.connect(func(id):
			var r: Dictionary = ui.execute("orb", {"uid":id})
			if is_instance_valid(_cur) and _cur.has_method("on_orb"):
				_cur.on_orb(id, r))
		ui.layout_hook = _cur.on_layout
	else:
		_cur.region_selected.connect(_region_selected)
		ui.place_hook = Callable()
		ui.layout_hook = Callable()
		ui.placing = false
	print("SCENE %s built_ms=%d" % [which, Time.get_ticks_msec() - t0])
	ErrorLog.push("scene", "%s 建好 %d ms · 镜头 %s" % [which, Time.get_ticks_msec() - t0, "有" if get_viewport().get_camera_3d() != null else "无"])
	_check_3d(which)
	ui.is_map = which == "map"


func _go_visit(r: int) -> void:
	if VISIT == null or not VISIT.can_instantiate():
		ErrorLog.push("scene", "visit 脚本无法实例化，跳过")
		return
	if _cur:
		if is_instance_valid(_cur) and _cur.get("interact") is SectInteract:
			(_cur.get("interact") as SectInteract).cancel_place()
		_cur.queue_free()
	_which = "visit"
	AudioKit.scene("map")
	var t0 := Time.get_ticks_msec()
	ui.close()
	if ui.hud != null:
		ui.hud.visible = false
	ui.place_hook = Callable()
	ui.layout_hook = Callable()
	ui.placing = false
	_cur = VISIT.new()
	_cur.runtime = runtime
	_cur.region = r
	add_child(_cur)
	_cur.leave_requested.connect(func() -> void:
		ui.is_map = true
		go_ui("map"))
	print("SCENE visit built_ms=%d" % (Time.get_ticks_msec() - t0))
	ErrorLog.push("scene", "visit %d 建好 %d ms" % [r, Time.get_ticks_msec() - t0])


func _run_stats() -> void:
	for w in ["sect", "map"]:
		go(w)
		for i in 30:
			await get_tree().process_frame
		var vp := get_viewport()
		print("STATS scene=%s draw=%d shadow_draw=%d objects=%d prims=%d" % [w,
			vp.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME),
			vp.get_render_info(Viewport.RENDER_INFO_TYPE_SHADOW, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME),
			vp.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_OBJECTS_IN_FRAME),
			vp.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME)])
	print("STATS_DONE")
	get_tree().quit()

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and ui != null:
		if _which == "visit": ui.is_map = true; go("map")
		elif ui.sheet.visible: ui.close()
		elif is_instance_valid(_cur) and _cur.get("mview") is MainlandView and (_cur.get("mview") as MainlandView).viewing: (_cur.get("mview") as MainlandView).leave()
		elif runtime.get_meta("defend_active", false):
			if ui.hud != null: ui.hud.show_toast("守山进行中：点底部「撤阵」可放弃")
		else: ui.open_page("overview")
	if what in [NOTIFICATION_WM_CLOSE_REQUEST, NOTIFICATION_APPLICATION_PAUSED]:
		AppSettings.flush()   # 拖滑条还没落盘的设置
		if runtime != null:
			runtime.save_game()


func _sync_scene() -> void:
	if is_instance_valid(_cur): _cur.refresh_state()
func _building_selected(id: int) -> void:
	var b := runtime.actions.find_building(id)
	if not b.is_empty():
		ui.focused_building=id
		ui.selected_tile = Vector2i(b["x"], b["z"])
		ui.selected_kind = b["type"]
		ui.selected_island = runtime.sim.isl_of(b)
		ui.open_page("build")
func _region_selected(r: int) -> void:
	ui.selected_region = r
	ui.open_page("world")

func _on_raid(text: String, good: bool) -> void:
	if text.begins_with("__duel__:"):
		ui.execute("sect_event", {"uid": int(text.split(":")[1]), "mode": "duel"})
		return
	AudioKit.sfx("war" if good else "error")
	if ui.hud != null:
		ui.hud.show_toast(text)
	ui.render()


## v47：场景建好几秒后自检一次——没有镜头、或者一帧里一个 3D 物体都没画，就在屏幕上直接提示，并附第一条引擎报错。
var diag_banner: Button = null
func _check_3d(which: String) -> void:
	await get_tree().create_timer(4.0).timeout
	if _which != which or not is_inside_tree():
		return
	var cam := get_viewport().get_camera_3d()
	var objs := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME)
	var draws := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	var ok := cam != null and objs > 0
	ErrorLog.push("3d", "%s 自检：镜头 %s · 物体 %d · 绘制 %d · 引擎报错 %d" % [which, "有" if cam != null else "无", objs, draws, EngineLogger.engine_errors])
	if ok:
		return
	if diag_banner == null:
		var cl := CanvasLayer.new()
		cl.layer = 120
		add_child(cl)
		diag_banner = Button.new()
		diag_banner.name = "DiagBanner"
		diag_banner.alignment = HORIZONTAL_ALIGNMENT_LEFT
		diag_banner.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		diag_banner.add_theme_color_override("font_color", Color(1.0, 0.85, 0.6))
		diag_banner.add_theme_font_size_override("font_size", 18)
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.12, 0.05, 0.04, 0.92)
		sb.set_content_margin_all(14)
		for st in ["normal", "hover", "pressed", "focus"]:
			diag_banner.add_theme_stylebox_override(st, sb)
		diag_banner.anchor_left = 0.04
		diag_banner.anchor_right = 0.96
		diag_banner.anchor_top = 0.30
		diag_banner.pressed.connect(func() -> void:
			DisplayServer.clipboard_set(ErrorLog.full_text())
			diag_banner.text = "日志已复制（%d 条），直接粘贴发给我就行。再点一次关闭。" % ErrorLog.size()
			diag_banner.pressed.connect(func() -> void: diag_banner.get_parent().queue_free(); diag_banner = null, CONNECT_ONE_SHOT), CONNECT_ONE_SHOT)
		cl.add_child(diag_banner)
	diag_banner.text = "⚠ 3D 画面没有画出来（镜头 %s，物体 %d）。\n%s\n点这里一键复制完整日志，粘贴发给我。" % ["有" if cam != null else "无", objs, _recent_errors(6)]


func _recent_errors(n: int) -> String:
	var out: Array = []
	var items := ErrorLog.entries()
	for i in range(items.size() - 1, -1, -1):
		var e := str(items[i])
		if e.contains("[engine-script]") or e.contains("[engine-error]") or e.contains("[engine-shader]") or e.contains("[sect]") or e.contains("[probe]"):
			out.push_front(e.substr(0, 160))
			if out.size() >= n:
				break
	return "\n".join(out) if out.size() > 0 else "（暂无报错记录）"


## v49：开机把 core/ 和 scenes/ 下每个脚本都加载一遍，加载失败或不能实例化的记进错误日志（真机黑屏排查用）。
static func probe_scripts() -> Array:
	var bad: Array = []
	for d: String in ["res://core", "res://scenes"]:
		for f in DirAccess.get_files_at(d):
			var fn := f.trim_suffix(".remap")
			if not fn.ends_with(".gd"):
				continue
			var p: String = d + "/" + fn
			var r: Resource = load(p)
			var g := r as GDScript
			if g == null:
				bad.append(fn)
				ErrorLog.push("probe", "%s 加载失败" % fn)
			elif not g.can_instantiate() and not g.is_abstract():
				bad.append(fn)
				ErrorLog.push("probe", "%s 编译失败（不能实例化）" % fn)
	ErrorLog.push("probe", "脚本自检：%d 个有问题 %s" % [bad.size(), str(bad)])
	return bad
