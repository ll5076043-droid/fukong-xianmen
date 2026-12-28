class_name PerfHud
extends CanvasLayer
## v31 性能浮窗（设置里开关，默认关）：帧率、最近 2 秒最慢一帧、脚本耗时、绘制次数、3D 渲染比例、地形重建次数。
## 用来在真机上直接看数据，不影响存档和游戏数值。

var label: Label
var _acc := 0.0
var _worst := 0.0
var _frames := 0
var _hitch := 0
var _force := OS.get_environment("FUKONG_PROF") == "1"


func _ready() -> void:
	layer = 90
	process_priority = 1000   # 最后跑：Prof.end_frame 收齐这一帧所有模块的耗时
	label = Label.new()
	label.name = "PerfLabel"
	label.add_theme_font_size_override("font_size", 15)
	label.add_theme_color_override("font_color", Color(0.75, 1.0, 0.8))
	label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	label.add_theme_constant_override("outline_size", 4)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_constant_override("line_spacing", -2)
	add_child(label)
	visible = AppSettings.get_b("perf_hud")


func _process(delta: float) -> void:
	visible = AppSettings.get_b("perf_hud")
	Prof.on = visible or _force
	Prof.end_frame(delta * 1000.0)
	if not visible:
		return
	_acc += delta
	_frames += 1
	_worst = maxf(_worst, delta)
	if delta > 1.5 / float(AppSettings.fps_cap()):   # v56：超过 1.5 个帧间隔才算卡顿（30 帧上限时每帧都 33 ms，原来几乎每帧都记卡顿）
		_hitch += 1
	if _acc < 2.0:
		return
	var vp := get_viewport()
	var draws := vp.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME)
	var shadow := vp.get_render_info(Viewport.RENDER_INFO_TYPE_SHADOW, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME)
	var prims := vp.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME)
	var sect: Node = get_parent().get("_cur") if get_parent() != null else null
	var rb: int = int(sect.get("rebuild_count")) if sect != null and sect.get("rebuild_count") != null else 0
	# v116：原来贴右侧、宽 240 右对齐，首行比 240 长就向右伸出屏幕、还压在侧栏按钮上（云机实测）。
	# 改到左侧、目标卡下方，左对齐，不挡顶栏、目标卡、侧栏、建造栏和半屏面板。
	var sz := get_viewport().get_visible_rect().size
	label.position = Vector2(12.0, minf(300.0, sz.y * 0.2))   # 目标卡下方、面板上方
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	label.text = "%d 帧/秒（上限 %d · 屏幕 %dHz）· 最慢 %.0f ms · 卡顿 %d\n脚本 %.1f ms\n绘制 %d + 阴影 %d\n三角形 %d 千 · 3D %.2f · 重建 %d\n%s" % [
		roundi(_frames / _acc), Engine.max_fps, roundi(DisplayServer.screen_get_refresh_rate()), _worst * 1000.0, _hitch, Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0,
		draws, shadow, prims / 1000, vp.scaling_3d_scale, rb, ("上次卡顿 " + Prof.last_slow) if Prof.last_slow != "" else "暂无卡顿"]
	label.reset_size()
	_acc = 0.0
	_frames = 0
	_worst = 0.0
	_hitch = 0
