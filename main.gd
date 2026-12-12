extends Node
## 样机入口：宗门 <-> 大地图。命令行参数（-- 之后）：--scene=map  --stats

const SECT := preload("res://scenes/sect.gd")
const MAP := preload("res://scenes/map.gd")

var runtime: GameRuntime
var _cur: Node
var ui: GameUI
var _which := ""


func _ready() -> void:
	get_tree().quit_on_go_back=false
	var args := OS.get_cmdline_user_args()
	runtime = GameRuntime.new()
	add_child(runtime)
	runtime.start()
	ui = GameUI.new()
	ui.bind(runtime)
	add_child(ui)
	ui.scene_requested.connect(go)
	ui.changed.connect(_sync_scene)
	go("map" if "--scene=map" in args else "sect")
	var ph := PerfHud.new()
	ph.name = "PerfHud"
	add_child(ph)
	Engine.max_fps = AppSettings.fps_cap()
	if "--stats" in args:
		_run_stats()


func go(which: String) -> void:
	if _cur:
		_cur.queue_free()
	_which = which
	AudioKit.scene("sect" if which == "sect" else "map")
	var t0 := Time.get_ticks_msec()
	_cur = SECT.new() if which == "sect" else MAP.new()
	_cur.runtime = runtime
	if which == "sect":
		_cur.ui = ui
	add_child(_cur)
	if which == "sect":
		_cur.building_selected.connect(_building_selected)
		ui.place_hook = _cur.interact.begin_place
		_cur.raid.commands=ui.commands
		_cur.raid_resolved.connect(_on_raid)
		_cur.orb_selected.connect(func(id): ui.execute("orb", {"uid":id}))
	else:
		_cur.region_selected.connect(_region_selected)
		ui.place_hook = Callable()
		ui.placing = false
	print("SCENE %s built_ms=%d" % [which, Time.get_ticks_msec() - t0])
	ui.is_map = which == "map"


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
		if ui.sheet.visible: ui.close()
		elif runtime.get_meta("defend_active", false):
			if ui.hud != null: ui.hud.show_toast("守山进行中：点底部「撤阵」可放弃")
		else: ui.open_page("overview")
	if what in [NOTIFICATION_WM_CLOSE_REQUEST, NOTIFICATION_APPLICATION_PAUSED] and runtime != null:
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
