class_name GameUI
extends CanvasLayer
signal scene_requested(which: String)
signal changed
var runtime: GameRuntime
var commands: GameCommands
var root: Control
var sheet: PanelContainer
var content: Container
var scroll: ScrollContainer
var title: Label
var status: Label
var overview: Label
var nav: GridContainer
var nav_scroll: ScrollContainer
var war_expanded := false
var header: Label
var page := ""
var selected_region := 4
var selected_kind := "field"
var selected_island := 0
var selected_tile := Vector2i.ZERO
var selected_rotation := 0
## R6b：营造页「手动选地格」折叠开关；总览数据格的数值标签
var show_tiles := false
var _ov_vals: Dictionary = {}
var focused_building := -1
var placing := false               # R1：场景里正在摆放虚影
var place_hook: Callable = Callable()
## R5：一键布局后通知场景放法阵
var layout_hook: Callable = Callable()
const CONSENT_VER := 1
const ONBOARD_VER := 1
const PRIVACY := "本游戏离线可玩，不收集、不上传任何个人信息，进度只保存在本机；卸载即删除全部数据。\nAI 天道是可选功能：只有你自己填入模型服务的密钥并开启后，你输入的对话和必要的局势摘要才会发往你选择的服务商。AI 生成的文字可能不准确，不代表开发者观点，请勿输入个人敏感信息。\n本游戏内容纯属虚构，适合 12 岁以上用户，无付费内容。请合理安排游戏时间。"
var selected_seed := -1.0
var selected_good := "herb"
var quantity := 10
var quote_label: Label
var team: Array = []
var clock := 0.0
var import_box: TextEdit
var confirmation: ConfirmationDialog
var pending: Callable
var is_map := false
var last_sect_event := -1
var _font_pending := false   # 拖字体滑条：停手 0.6 秒后才整页重排（原来每格都重建整页、连拖动中的滑条一起销毁）
var _font_at := 0
var _cgw := {}   # v120 关键时刻插画：上一秒各项是否成立，只在由否变是时弹
var contract_offers: Dictionary = {}
var talk_target := ""
var talk_text := ""
var talk_status := ""
var talk_deals: Array = []
var talk_rej: Array = []
var talk_done: Array = []
var talk_reply: Label
var ai_base_edit: LineEdit
var ai_model_edit: LineEdit
var ai_key_edit: LineEdit
var hud: GameHud
var expand_btn: Button
var sheet_full := false
var old_top: Control
const PAGES := {"overview": "宗门", "build": "营造", "disciples": "弟子", "operations": "事务", "world": "九州", "missions": "任务", "market": "坊市", "events": "事件", "war": "战报", "expedition": "远征", "records": "典籍", "ai": "天机", "talk": "交谈", "save": "存档", "settings": "设置"}
## 任务8：命令 → 音效（成功时播放；成就解锁优先 ach）
const CMD_SFX := {"place": "build", "move": "build", "undo": "click", "demolish": "build", "upgrade": "upgrade", "level": "upgrade", "ascend": "breakthrough", "promote": "breakthrough",
	"trade": "trade", "bid": "trade", "black": "trade", "contract": "trade", "siege": "war", "diplomacy": "war", "dispatch": "open", "event": "event", "sect_event": "event", "orb": "trade", "crystal": "upgrade", "layout": "build"}
const RES := {"stone": "灵石", "wood": "灵木", "herb": "灵药", "pill": "灵丹", "qi": "灵气", "rep": "声望"}
func bind(value: GameRuntime) -> void:
	runtime = value
	commands = GameCommands.new(value)
	runtime.state_changed.connect(refresh_header)
	runtime.ensure_ai()
	runtime.ai.updated.connect(_on_ai_updated)
	runtime.ai.npc_partial.connect(_on_ai_partial)
	runtime.ai.busy_changed.connect(_on_ai_busy)
func _ready() -> void:
	AppSettings.load_settings()
	layer = 5
	root = Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# v117：手指拖动面板滚动、拖音量滑条（见 TouchFix）
	var tf := TouchFix.new()
	tf.name = "TouchFix"
	tf.ui_root = root
	add_child(tf)
	var theme := UiTheme.build(AppSettings.get_f("font_scale"), AppSettings.get_b("colorblind"))
	root.theme = theme
	add_child(root)
	var top := PanelContainer.new()
	var top_style:=StyleBoxFlat.new()
	top_style.bg_color=Color("10232b")
	top.add_theme_stylebox_override("panel",top_style)
	root.add_child(top)
	top.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	old_top = top
	top.visible = false  # v27：由 GameHud 顶栏取代，节点保留（header 仍更新）
	var topbox := VBoxContainer.new()
	top.add_child(topbox)
	header = Label.new()
	header.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	header.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	topbox.add_child(header)
	var quick := HBoxContainer.new()
	topbox.add_child(quick)
	button(quick, "宗门 / 九州", func(): is_map = not is_map; scene_requested.emit("map" if is_map else "sect"), "scene_switch")
	button(quick, "菜单", func(): AudioKit.sfx("open"); open_page("overview"), "menu_open")
	button(quick, "待办事件", func(): open_page("events"), "events_open")
	sheet = PanelContainer.new()
	root.add_child(sheet)
	sheet.anchor_right = 1
	sheet.anchor_bottom = 1
	sheet.offset_left = 14
	sheet.offset_top = 150
	sheet.offset_right = -14
	sheet.offset_bottom = -65
	var background := UiTheme.sheet_box()
	sheet.add_theme_stylebox_override("panel", background)
	var stack := VBoxContainer.new()
	sheet.add_child(stack)
	var bar := HBoxContainer.new()
	stack.add_child(bar)
	title = Label.new()
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_color_override("font_color", UiTheme.GOLD)
	title.add_theme_font_size_override("font_size", int(round(28.0 * AppSettings.get_f("font_scale"))))
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	bar.add_child(title)
	# v38：竖屏默认半屏（露出场景），可展开到全高
	expand_btn = button(bar, "展开", toggle_expand, "sheet_expand")
	expand_btn.size_flags_horizontal = Control.SIZE_SHRINK_END
	expand_btn.custom_minimum_size = Vector2(96, UiTheme.TAP)
	var cb := button(bar, "收起 ×", close, "sheet_close")
	cb.size_flags_horizontal = Control.SIZE_SHRINK_END
	cb.custom_minimum_size = Vector2(112, UiTheme.TAP)
	nav_scroll = ScrollContainer.new()
	nav_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	nav_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	nav_scroll.name = "NavScroll"
	stack.add_child(nav_scroll)
	nav = GridContainer.new()
	nav.columns = PAGES.size()
	nav.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nav_scroll.add_child(nav)
	for key in PAGES:
		var tb := button(nav, PAGES[key], open_page.bind(key), "tab_" + key)
		tb.size_flags_horizontal = Control.SIZE_FILL
		tb.autowrap_mode = TextServer.AUTOWRAP_OFF
	mark_tabs()
	scroll = ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stack.add_child(scroll)
	content = VBoxContainer.new()
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation", 12)
	scroll.add_child(content)
	status = Label.new()
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var status_style:=StyleBoxFlat.new()
	status_style.bg_color=Color(0.04,0.09,0.12,0.94)
	status_style.content_margin_left=10
	status_style.content_margin_right=10
	status_style.content_margin_top=6
	status.add_theme_stylebox_override("normal",status_style)
	root.add_child(status)
	status.anchor_top = 1
	status.anchor_bottom = 1
	status.anchor_right = 1
	status.offset_left = 16
	status.offset_right = -16
	status.offset_top = -60
	status.text = "点击菜单管理宗门；收起面板可拖动、缩放场景。"
	confirmation = ConfirmationDialog.new()
	confirmation.title = "请确认"
	confirmation.ok_button_text = "确认执行"
	confirmation.cancel_button_text = "取消"
	confirmation.confirmed.connect(func(): if pending.is_valid(): pending.call())
	root.add_child(confirmation)
	hud = GameHud.new()
	hud.ui = self
	root.add_child(hud)
	root.move_child(hud, 0)
	status.visible = false  # v27：提示改由 GameHud 的提示条显示
	get_viewport().size_changed.connect(responsive)
	responsive()
	refresh_header()
	close()  # v27：开局直接看场景，菜单收起
	if runtime != null and not runtime.offline_summary.is_empty():
		_show_offline_summary(runtime.offline_summary)
	# v122 云机实测：读档时的存档提示（主档损坏、已从备份恢复等）原来从没显示给玩家
	if runtime != null and runtime.note != "":
		show_save_note(runtime.note)
		runtime.note = ""
	apply_settings(false)
	AudioKit.ensure(root)
## v118：云机实测离线收益出现「+24.2999999999986」，统一保留一位小数
static func fmt_num(v: float) -> String:
	return str(int(roundf(v))) if absf(v - roundf(v)) < 0.05 else ("%.1f" % v)


func show_save_note(t: String) -> void:
	ErrorLog.push("save", t)
	var dlg := AcceptDialog.new()
	dlg.name = "SaveNote"
	dlg.title = "存档提示"
	dlg.ok_button_text = "知道了"
	var body := Label.new()
	body.name = "SaveNoteText"
	body.text = t + "\n\n坏掉的原存档没有删除，另存在游戏目录里；这条提示也记在「设置 → 错误日志」。"
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.custom_minimum_size = Vector2(300, 80)
	dlg.add_child(body)
	dlg.theme = root.theme
	root.add_child(dlg)
	_popup(dlg, Vector2i(560, 320))
	dlg.canceled.connect(dlg.queue_free)
	dlg.confirmed.connect(dlg.queue_free)


func _show_offline_summary(s: Dictionary) -> void:
	var lines: Array = []
	lines.append("你离开了约 %d 小时，离线推进 %s（上限 %s）：" % [int(s.get("away_hours", 0)), DayClock.dur(float(s.get("days", 0))), DayClock.dur(float(OfflineSettle.MAX_DAYS))])
	var rd: Dictionary = s.get("res_delta", {})
	if not rd.is_empty():
		var parts: Array = []
		for k in rd:
			var v: float = float(rd[k])
			var sv: String = fmt_num(v)
			parts.append("%s %s%s" % [RES.get(k, k), "+" if v > 0 else "", sv])
		lines.append("宗门收益：" + "、".join(parts))
	if absf(float(s.get("rep_delta", 0.0))) >= 0.01:
		var rv: float = float(s["rep_delta"])
		lines.append("声望 %s%d" % ["+" if rv > 0 else "", int(roundf(rv))])
	lines.append("宗门日：第%d天 → 第%d天；九州日：第%d天 → 第%d天" % [
		DayClock.vd(s["sect_day_before"]), DayClock.vd(s["sect_day_after"]),
		DayClock.vd(s["world_day_before"]), DayClock.vd(s["world_day_after"])])
	var mn: int = int(s.get("missions_after", 0)) - int(s.get("missions_before", 0))
	if mn != 0:
		lines.append("出发中的弟子任务：%d → %d" % [int(s["missions_before"]), int(s["missions_after"])])
	var chron: Array = s.get("chron_new", [])
	if not chron.is_empty():
		lines.append("九州见闻：")
		var show: int = mini(6, chron.size())
		for i in show:
			var e: Dictionary = chron[chron.size() - show + i]
			lines.append("· 第%d天 %s" % [DayClock.vd(e.get("d", 0)), str(e.get("t", ""))])
		if chron.size() > show:
			lines.append("…共%d条，详见「九州」编年史" % chron.size())
	var dlg := AcceptDialog.new()
	dlg.title = "你不在时"
	dlg.ok_button_text = "知道了"
	var sc := ScrollContainer.new()
	sc.name = "SummaryScroll"
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var body := Label.new()
	body.text = "\n".join(lines)
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(body)
	sc.custom_minimum_size = Vector2(300, 120)
	dlg.add_child(sc)
	dlg.set_meta("summary_scroll", sc)
	dlg.theme = root.theme
	root.add_child(dlg)
	_popup(dlg,Vector2i(560, 460))
	dlg.canceled.connect(dlg.queue_free)
	dlg.confirmed.connect(dlg.queue_free)


func button(parent: Node, text: String, callback: Callable, key := "") -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, 52)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	b.name = key if not key.is_empty() else "Action"
	parent.add_child(b)
	UiTheme.press_pop(b)
	b.pressed.connect(func(): AudioKit.sfx("click"))
	b.pressed.connect(callback)
	return b
func label(text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(l)
	return l
## R6c：标题两侧云纹（art/ui/frames/head_cloud.png 自制，右侧水平翻转）；缺图时退回下划线
func heading(text: String) -> void:
	var t := UiTheme.tex("res://art/ui/frames/head_cloud.png")
	if t == null:
		var l0 := label(text)
		l0.add_theme_stylebox_override("normal", UiTheme.heading_box())
		l0.add_theme_color_override("font_color", UiTheme.GOLD)
		l0.add_theme_font_size_override("font_size", int(round(26.0 * AppSettings.get_f("font_scale"))))
		return
	var h := HBoxContainer.new()
	h.name = "Heading"
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_theme_constant_override("separation", 6)
	content.add_child(h)
	h.add_child(_cloud(t, false))
	var l := Label.new()
	l.text = text
	l.name = "HeadingText"
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_color_override("font_color", UiTheme.GOLD)
	l.add_theme_font_size_override("font_size", int(round(26.0 * AppSettings.get_f("font_scale"))))
	h.add_child(l)
	h.add_child(_cloud(t, true))
func _cloud(t: Texture2D, flip: bool) -> TextureRect:
	var r := TextureRect.new()
	r.name = "CloudR" if flip else "CloudL"
	r.texture = t
	r.flip_h = not flip   # 贴图云卷在左、金线向右；标题左侧要线朝外，所以左侧翻转
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	r.custom_minimum_size = Vector2(0, 30)
	r.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	r.size_flags_stretch_ratio = 1.0
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r
func row() -> HBoxContainer:
	var h := HBoxContainer.new()
	content.add_child(h)
	return h
func action(text: String, id: String, p: Dictionary = {}, enabled := true, warning := "", parent: Node = null) -> Button:
	var b := button(parent if parent != null else content, text, func():
		if warning.is_empty(): execute(id, p)
		else:
			pending = execute.bind(id, p)
			confirmation.dialog_text = warning
			_popup(confirmation,Vector2i(520, 220))
	, "cmd_" + id)
	b.disabled = not enabled
	b.set_meta("command", id)
	b.set_meta("params", p)
	return b
func execute(id: String, p: Dictionary = {}) -> Dictionary:
	var ach_before: int = runtime.state["ach"].size()
	var result := commands.run(id, p)
	if not result.get("ok", false):
		ErrorLog.push("action", str(id) + "：" + str(result.get("txt", result.get("err", "失败"))))
	if runtime.state["ach"].size() > ach_before and AppSettings.get_b("vibrate") and Input.has_method("vibrate_handheld"):
		Input.vibrate_handheld(60)
	if runtime.state["ach"].size() > ach_before:
		AudioKit.sfx("ach")
	elif not result.get("ok", false):
		AudioKit.sfx("error")
	else:
		var cue: String = CMD_SFX.get(id, "")
		if cue != "":
			AudioKit.sfx(cue)
	status.text = ("✓ " if result.get("ok", false) else "⚠ ") + str(result.get("txt", result.get("err", "操作完成")))
	status.add_theme_color_override("font_color", _ok_color() if result.get("ok", false) else _bad_color())
	if result.get("compensation",false):
		pending=execute.bind("diplomacy",{"kind":"peace","f":p["f"],"compensate":true})
		confirmation.dialog_text="对方占据优势，确认赔偿400灵石以停战%s？" % DayClock.dur(10, "")
		_popup(confirmation,Vector2i(520,220))
	if id == "layout" and result.get("ok", false) and layout_hook.is_valid():
		layout_hook.call()
	changed.emit()
	runtime.state_changed.emit()
	refresh_header()
	call_deferred("render")
	return result
func close() -> void:
	# v116：开宗须知点「收起」也算看过（页内写明继续游戏即表示同意），不再每次启动都弹（云机实测）
	if page == "guide":
		AppSettings.setv("onboard", ONBOARD_VER)
		AppSettings.setv("consent", CONSENT_VER)
	drop_text_focus()
	_apply_font_now()
	AppSettings.flush()
	sheet.hide()
	page = ""
	if hud != null: hud.refresh()


## v118：关面板、换页时放掉输入框焦点并收起软键盘（手机实测：去过天机页后点声音「开」会弹键盘）
func drop_text_focus() -> void:
	var vp := get_viewport()
	if vp == null:
		return
	var f := vp.gui_get_focus_owner()
	if f is LineEdit or f is TextEdit:
		f.release_focus()
	if DisplayServer.has_feature(DisplayServer.FEATURE_VIRTUAL_KEYBOARD) and DisplayServer.virtual_keyboard_get_height() > 0:
		DisplayServer.virtual_keyboard_hide()


func open_page(key: String) -> void:
	if page == "settings" and key != "settings":
		_apply_font_now()
		AppSettings.flush()
	page = key
	var was_open := sheet.visible
	sheet.show()
	# R6：从无到有时淡入上滑；页内切换不动
	if not was_open and sheet.is_inside_tree():
		UiTheme.pop_in(sheet, 28.0)
	if hud != null: hud.refresh()
	scroll.scroll_vertical = 0
	render()
## v38：分页标签单行可滑动，当前页金底高亮并滚到可见
func mark_tabs() -> void:
	if nav == null:
		return
	for c in nav.get_children():
		var b := c as Button
		var on := b.name == "tab_" + page
		b.add_theme_stylebox_override("normal", UiTheme.tab_box(on))
		b.add_theme_stylebox_override("hover", UiTheme.tab_box(on) if on else UiTheme.box(UiTheme.WOOD_HI, UiTheme.GOLD, 1, 6, 12, 8))
		b.add_theme_color_override("font_color", Color("1a130c") if on else UiTheme.TEXT)
		b.add_theme_color_override("font_hover_color", Color("1a130c") if on else UiTheme.TEXT_HI)
		if on and nav_scroll.is_inside_tree():
			nav_scroll.call_deferred("ensure_control_visible", b)


func toggle_expand() -> void:
	sheet_full = not sheet_full
	responsive()


func clear_content() -> void:
	if not _content_stack.is_empty():
		content = _content_stack[0]
		_content_stack.clear()
	for child in content.get_children():
		content.remove_child(child)
		child.queue_free()
func render() -> void:
	if page == "" or runtime == null: return
	drop_text_focus()
	clear_content()
	title.text = PAGES.get(page, page)
	mark_tabs()
	match page:
		"overview": overview_page()
		"build": build_page()
		"disciples": disciples_page()
		"operations": operations_page()
		"world": world_page()
		"missions": missions_page()
		"market": market_page()
		"events": events_page()
		"war": war_page()
		"expedition": expedition_page()
		"records": records_page()
		"ai": ai_page()
		"talk": talk_page()
		"save": save_page()
		"settings": settings_page()
		"pray":
			title.text = "祈天"
			pray_page()
		"guide":
			title.text = "欢迎来到浮空仙门"
			guide_page()
var _last_pending := -1
func refresh_header() -> void:
	if runtime == null or not is_instance_valid(header): return
	var pend: int = runtime.world.W["evq"].size() + runtime.sim.event_payloads.size()
	if _last_pending >= 0 and pend > _last_pending:
		AudioKit.sfx("event")
	_last_pending = pend
	var s := runtime.state
	header.text = "浮空仙门 · %d 阶 · 世界第 %d 日%s\n灵石 %d  灵木 %d  灵药 %d  灵丹 %d  灵气 %d · 声望 %d" % [s["level"], DayClock.vday_f(float(runtime.world.W["d"])), " · 已暂停" if not runtime.running else "", s["res"]["stone"], s["res"]["wood"], s["res"]["herb"], s["res"]["pill"], s["res"]["qi"], s["rep"]]
func _process(delta: float) -> void:
	var _p0 := Prof.t0()
	_process_body(delta)
	Prof.add("界面", _p0)


func _process_body(delta: float) -> void:
	AppSettings.flush_if_idle()
	if _font_pending and Time.get_ticks_msec() - _font_at >= 600:
		_apply_font_now()
	clock += delta
	if clock >= 1:
		clock = 0
		refresh_header()
		if not runtime.sim.event_payloads.is_empty():
			var uid:int=int(runtime.sim.event_payloads[0]["uid"])
			if uid!=last_sect_event:
				last_sect_event=uid
				if hud!=null: hud.refresh()
		if page == "market": update_quote()
		if page == "overview" and is_instance_valid(overview): overview.text = overview_text()
		if page == "overview": _refresh_stats()
		if runtime.take_popup("unified"):
			show_unified()
		if runtime.take_popup("tianmen"):
			show_tianmen()
		_cg_watch()
## v64 一统九州结局
func unified_lines() -> Array:
	var s := runtime.state
	var w := runtime.world
	var best := 0
	for d in s["disciples"]:
		best = maxi(best, int(d["realm"]))
	var vas: int = w.ensure()["vas"].size()
	var dead := 0
	for f in w.W["fac"]:
		if not bool(f["alive"]): dead += 1
	var lines: Array = ["一统九州", ""]
	lines.append("第 %d 日，九州尽归浮空仙门。" % DayClock.vd(s["unified"]["d"]))
	lines.append("自此山门之下，再无烽烟。")
	lines.append("")
	lines.append("宗门 %d 阶 · 声望 %d" % [int(s["level"]), int(s["rep"])])
	lines.append("门人 %d 名 · 最高境界 %s" % [s["disciples"].size(), Codex.REALM_NAMES[clampi(best, 0, 5)]])
	lines.append("建筑 %d 座 · 浮岛 %d 座" % [s["buildings"].size(), s["owned"].filter(func(x): return x).size()])
	lines.append("覆灭势力 %d · 附庸 %d" % [dead, vas])
	lines.append("")
	lines.append("天下已定，你可以继续经营宗门。")
	return lines
func show_unified() -> void:
	AudioKit.sfx("breakthrough")
	var dlg := AcceptDialog.new()
	dlg.name = "UnifiedDialog"
	dlg.title = "一统九州"
	dlg.ok_button_text = "继续经营"
	var body := Label.new()
	body.text = "\n".join(unified_lines())
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	body.custom_minimum_size = Vector2(300, 120)
	dlg.add_child(body)
	dlg.theme = root.theme
	root.add_child(dlg)
	_popup(dlg, Vector2i(560, 460))
	dlg.canceled.connect(dlg.queue_free)
	dlg.confirmed.connect(dlg.queue_free)
	runtime.world.chron("天下归一：浮空仙门一统九州。", "war")
## v114 飞升天门结局：九重仙阶、九件遗宝、分宗开满
func tianmen_lines() -> Array:
	var s := runtime.state
	var R: Realms = runtime.realms
	var lines: Array = ["飞升天门", ""]
	lines.append("第 %d 日，九重仙阶尽头，天门洞开。" % DayClock.vd(s["tianmen"]["d"]))
	lines.append("浮空仙门诸弟子踏云而上，名列仙籍。")
	lines.append("")
	lines.append("宗门 %d 阶 · 仙阶 %d 重 · 声望 %d" % [int(s["level"]), runtime.sim.xj(), int(s["rep"])])
	if R != null:
		lines.append("平定魔劫 %d 次 · 分宗 %d 座" % [int(R.mj()["n"]), R.branches().size()])
	var names: Array = []
	for k in range(1, WorldExpedition.DEEP.size()):
		if runtime.world.has_relic(k): names.append(str(WorldExpedition.DEEP[k]["relic"]))
	lines.append("遗宝：" + "、".join(PackedStringArray(names)))
	lines.append("")
	lines.append("天道已成，你可以继续经营宗门。")
	return lines
## v120 关键时刻插画：守山之战开打、出发探秘境、首位弟子结丹 / 入渡劫境、魔劫降世、天骄大比开榜时，第一次各弹一张
func _cg_watch() -> void:
	if not CgShow.can_auto():
		return
	var cur := {}
	cur["shouchao"] = bool(runtime.get_meta("defend_active", false))
	cur["mijing"] = runtime.state.get("exp") != null
	var mr := 0
	for d in runtime.state.get("disciples", []):
		mr = maxi(mr, int(d.get("realm", 0)))
	cur["tupo"] = mr >= 2
	cur["dujie"] = mr >= 5
	if runtime.realms != null:
		cur["mojie"] = runtime.realms.mojie_at() >= 0
	if runtime.world != null and runtime.world.has_method("ensure"):
		var x: Dictionary = runtime.world.ensure()
		cur["dabi"] = x.get("tour") is Dictionary and bool(x["tour"].get("open", false))
	var prev := _cgw
	_cgw = cur
	for k in cur:
		if bool(cur[k]) and prev.has(k) and not bool(prev[k]):
			if CgShow.first_time(self, str(k), root.theme):
				return


func show_tianmen() -> void:
	CgShow.first_time(self, "feisheng", root.theme)
	AudioKit.sfx("breakthrough")
	var dlg := AcceptDialog.new()
	dlg.name = "TianmenDialog"
	dlg.title = "飞升天门"
	dlg.ok_button_text = "继续经营"
	var body := Label.new()
	body.text = "\n".join(tianmen_lines())
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	body.custom_minimum_size = Vector2(300, 120)
	dlg.add_child(body)
	dlg.theme = root.theme
	root.add_child(dlg)
	_popup(dlg, Vector2i(560, 520))
	dlg.canceled.connect(dlg.queue_free)
	dlg.confirmed.connect(dlg.queue_free)
	runtime.world.chron("天门洞开：浮空仙门九重仙阶圆满，举派名列仙籍。", "ev")
func _unhandled_key_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		if sheet.visible: close()
		else: open_page("overview")
		get_viewport().set_input_as_handled()
func cost_text(cost: Dictionary) -> String:
	var parts := []
	for k in cost: parts.append(RES.get(k, k) + " " + str(int(cost[k])))
	return "、".join(parts) if not parts.is_empty() else "无消耗"
func overview_text() -> String:
	var s := runtime.state
	return "宗门第 %d 日 · 弟子 %d / %d\n执役 %d · 修炼 %d · 建筑 %d\n天气 %s · 律令灵机 %d%%\n待办事件 %d · 外出任务 %d · 进行中战争 %d" % [DayClock.sect_day(s), s["disciples"].size(), runtime.actions.capacity(), s["work"], s["cult"], s["buildings"].size(), {"clear":"晴","mist":"雾","rain":"雨","snow":"雪","storm":"雷暴"}.get(s["wx"],s["wx"]), s["edict"]["charge"], runtime.world.W["evq"].size(), runtime.world.W["missions"].size(), runtime.world.W["wars"].size()]
func overview_page() -> void:
	heading("云海之上 · 宗门总览")
	label("开宗指引：营造灵田、灵林与矿脉获取资源；招募弟子执役，建修炼台与炼丹炉培养门人。点场景中的建筑可管理，点灵光可拾取；九州事务在待办事件中处理。")
	# R6b：总览数字改成图标数据格；原文字版保留但不显示（刷新逻辑和旧测试仍可读）
	_stat_grid()
	overview = label(overview_text())
	overview.visible = false
	var next: Variant = runtime.sim._nx()
	if next != null: action("宗门升阶 · 需声望 %d / %s" % [next["rep"], cost_text(next["cost"])], "level", {}, runtime.state["rep"] >= next["rep"] and runtime.sim.can_pay(next["cost"]))
	else: label("宗门已至最高阶")
	action("⚔ 守山试炼（灵兽来袭，亲自坐镇）", "defend", {"from": "menu"}, runtime.state["disciples"].size() > 0)
	var td: Dictionary = runtime.state.get("_tide", {})
	if int(td.get("on", 0)) == 1:
		var tl := lab(content, "灵潮涌动 · 修炼 ×2 · 灵光大量涌现，拾取另有加成（还剩 %d 秒）" % int(td.get("t", 0)), 19, Color(0.62, 0.95, 1.0))
		tl.name = "TideLine"
	var tr := HBoxContainer.new()
	tr.name = "TimeRow"
	content.add_child(tr)
	action("暂停 / 继续", "pause", {}, true, "", tr)
	for value in [1, 2, 4]:
		var sb := action("×" + str(value), "speed", {"value": value}, true, "", tr)
		sb.name = "speed_%d" % value
		if is_equal_approx(float(runtime.state.get("speed", 1)), float(value)):
			sb.add_theme_stylebox_override("normal", UiTheme.tab_box(true))
			sb.add_theme_color_override("font_color", Color("1a130c"))
	for orb in runtime.sim.orb_payloads:action("拾取灵光 · 灵气 +%d" % [12+4*int(runtime.state["level"])],"orb",{"uid":orb["uid"]})
	action("举宗飞升 · 声望5000 / 灵丹300","ascend",{},not runtime.state["ascended"],"确认举宗飞升？消耗300灵丹，产出永久提高50%。")
	if bool(runtime.state["ascended"]) and not WorldExtended.JS_COMPAT:
		var sim: SectSim = runtime.sim
		if sim.xj() >= SectSim.XJ_MAX:
			lab(content, "九重仙阶已满：仓储上限 +180%、产出 +90%", 17, UiTheme.GOLD)
		else:
			var xc: Dictionary = sim.xj_cost()
			var xwhy: String = sim.xj_block()
			action("登第 %d 重仙阶 · 声望%d 灵石%d 木%d 药%d 丹%d%s" % [sim.xj() + 1, int(sim.xj_rep()), int(xc["stone"]), int(xc["wood"]), int(xc["herb"]), int(xc["pill"]), "" if xwhy == "" else "（" + xwhy + "）"], "xianjie", {}, xwhy == "", "确认登阶？仓储上限 +20%、全宗产出 +10%、镇压魔劫战力 +15%。")
	# v114：炼器房炼制法宝
	if not WorldExtended.JS_COMPAT and runtime.sim.cnt("forge") > 0:
		for fk in ["hu", "zhen"]:
			var fd: Dictionary = SectSim.FABAO[fk]
			var fwhy: String = runtime.sim.fabao_block(fk)
			var extra := ""
			if fk == "zhen" and runtime.realms != null and runtime.realms.zhenmo_on():
				extra = "（在效，余 %d 日）" % int(ceil(float(runtime.state.get("zm_until", 0.0)) - float(runtime.world.W["d"])))
			action("炼制%s · %s · %s%s%s" % [str(fd["n"]), str(fd["d"]), cost_text(runtime.sim.fabao_cost(fk)), extra, "" if fwhy == "" else "（" + fwhy + "）"], "fabao", {"kind": fk}, fwhy == "")
	layout_card()
	isle_pick_card()
	heading("峰脉拓展")
	for i in range(1, runtime.state["owned"].size()):
		var isl: Dictionary = SectSim.load_data()["islands"][i]
		var name: String = isl["name"]
		var pr := SectSim.isle_price(i)
		if runtime.state["owned"][i]: label(name + " · 已并入")
		else: action(("开辟石柱峰 " if isl.get("pillar", false) else "购入") + name + " · 灵石 %d / 声望 %d" % [pr[0], pr[1]], "island", {"index": i})
## v101：升阶拓岛（每升一阶一次）：解锁新岛，或扩大选中的岛一圈
func isle_pick_card() -> void:
	var sim: SectSim = runtime.sim
	var n := sim.isle_picks()
	if n <= 0:
		return
	var data: Dictionary = SectSim.load_data()
	begin_card("升阶拓岛 · 二选一", UiTheme.GOLD, "IslePickCard", [["%d 次" % n, UiTheme.GOLD]])
	lab(content, "宗门每升一阶，可以从云海召出一座新岛，或把选中的岛向外扩大一圈。", 17, UiTheme.DIM)
	var nl := sim.next_locked()
	if nl >= 0:
		action("解锁新岛 · " + str(data["islands"][nl]["name"]), "pick_isle", {})
	var owned_ids: Array = []
	var names: Array = []
	for i in runtime.state["owned"].size():
		if runtime.state["owned"][i]:
			owned_ids.append(i)
			names.append(str(data["islands"][i]["name"]) + "（已扩 %d/%d 圈）" % [sim.grow_rings(i), SectSim.GROW_MAX])
	var at := maxi(0, owned_ids.find(selected_island))
	choose(content, names, at, func(j): selected_island = int(owned_ids[j]); render(), "grow_island")
	var gi: int = owned_ids[at]
	action("扩大选中的岛 · " + str(data["islands"][gi]["name"]), "grow_isle", {"index": gi}, sim.grow_rings(gi) < SectSim.GROW_MAX)
	end_card()


## R5：宗门布局（中轴清单 + 一键布局）
func layout_card() -> void:
	var a: Dictionary = runtime.sim.axis()
	begin_card("宗门布局 · 主峰中轴", UiTheme.GOLD_DIM, "LayoutCard", [["%d/4" % int(a["score"]), UiTheme.GOLD if a["full"] else UiTheme.DIM]])
	lab(content, "坐北朝南：山门牌坊在最前，灵官殿居殿前，钟鼓楼左右对称，藏经阁居殿后。每齐一项全宗产出 +3%%，四项齐备「中轴成势」再 +5%%、修炼 +10%%。".replace("%%", "%"), 17, UiTheme.DIM)
	action("一键布局（主峰中轴归位）", "layout", {}, true, "把主峰上已建的大殿、山门、钟鼓楼、灵官殿、藏经阁移到中轴推荐位，挡路的建筑就近挪开，放不下的全额退还材料。此操作无法撤销，确定吗？")
	end_card()


## R5：首次启动的新手引导，附隐私提示（不另弹窗）
const GUIDE_ROWS := [["view", "单指拖动", "平移视野，松手有惯性；双指捏合缩放，双指扭转旋转镜头"],
	["build", "营造", "在营造页选建筑，点「在场景中摆放」，再点空地预览、点确认放下"],
	["prod", "长按建筑", "约半秒后震动，即可拖动搬迁；放错了可在提示条上撤销"],
	["menu", "双击空地", "镜头飞过去环绕；再双击拉回远景"],
	["qi", "灵光与灵晶", "点飘在空中的灵光拾取，3.5 秒内接连拾取有连击加成；轻触灵晶簇可聚气"],
	["events", "灵潮", "不时涌起灵潮，天边出现极光：45 秒内修炼 ×2，灵光大量涌现"],
	["sect", "守山", "灵兽来袭时点屏出剑，弟子会随你迎敌"],
	["map", "云海九州", "九州页里派弟子跑商、历练，与各方势力往来"]]


func guide_page() -> void:
	heading("开宗须知")
	_lihui_card("zongzhu", "浮空仙门 · 宗主", "云海初开，山门新立。门下弟子、长老与九州八方，都等你定夺。")
	for r in GUIDE_ROWS:
		var c := card(content, UiTheme.GOLD_DIM, "Guide_" + str(r[0]))
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 10)
		c.add_child(h)
		h.add_child(UiTheme.icon_rect(str(r[0]), 40))
		var v := VBoxContainer.new()
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(v)
		lab(v, str(r[1]), 20, UiTheme.GOLD)
		lab(v, str(r[2]), 17, UiTheme.TEXT)
	lab(content, "进度会自动保存在本机。本页可随时在「设置 → 新手引导」再看。", 16, UiTheme.DIM)
	var cl := lab(content, "本游戏离线可玩、不收集个人信息，适合 12 岁以上。继续游戏即表示同意隐私政策与用户协议（设置页可随时查看）。", 16, UiTheme.DIM)
	cl.name = "ConsentLine"
	var go := button(content, "开始修行", func():
		AppSettings.setv("onboard", ONBOARD_VER)
		AppSettings.setv("consent", CONSENT_VER)
		close()
		CgShow.first_time(self, "kaizong", root.theme), "guide_start")
	go.add_theme_stylebox_override("normal", UiTheme.tab_box(true))
	go.add_theme_color_override("font_color", Color("1a130c"))


static func should_onboard() -> bool:
	var args := OS.get_cmdline_args()
	if args.has("--script") or args.has("-s") or OS.has_environment("FUKONG_NO_GUIDE"):
		return false
	return AppSettings.get_f("onboard") < ONBOARD_VER or AppSettings.get_f("consent") < CONSENT_VER


## R6b：总览数据格 [图标, 名称, 数值]
func overview_stats() -> Array:
	var s := runtime.state
	return [
		["records", "宗门日", "第 %d 日" % DayClock.sect_day(s)],
		["disciples", "弟子", "%d / %d" % [s["disciples"].size(), runtime.actions.capacity()]],
		["build", "建筑", str(s["buildings"].size())],
		["wood", "执役", str(s["work"])],
		["cult", "修炼", str(s["cult"])],
		["view", "天气", str({"clear":"晴","mist":"雾","rain":"雨","snow":"雪","storm":"雷暴"}.get(s["wx"], s["wx"]))],
		["qi", "律令灵机", "%d%%" % int(s["edict"]["charge"])],
		["events", "待办事件", str(runtime.world.W["evq"].size())],
		["map", "外出 · 战事", "%d · %d" % [runtime.world.W["missions"].size(), runtime.world.W["wars"].size()]],
	]


func _stat_grid() -> void:
	_ov_vals.clear()
	stat_strip(overview_stats(), "StatGrid", 3, _ov_vals)


## R6c：事务 / 九州 / 任务 / 坊市 页顶部的图标数据格（与宗门总览同款）
func stat_strip(rows: Array, key: String, cols := 3, vals: Dictionary = {}) -> void:
	var g := GridContainer.new()
	g.name = key
	g.columns = cols
	g.add_theme_constant_override("h_separation", 8)
	g.add_theme_constant_override("v_separation", 8)
	content.add_child(g)
	for st in rows:
		var pc := PanelContainer.new()
		pc.name = "Stat_" + str(st[1])
		pc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pc.add_theme_stylebox_override("panel", UiTheme.frame("chip", 8, 8, 6))
		g.add_child(pc)
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 6)
		pc.add_child(h)
		h.add_child(UiTheme.icon_rect(str(st[0]), 34))
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", -4)
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(v)
		var val := lab(v, str(st[2]), 21, UiTheme.TEXT_HI)
		val.autowrap_mode = TextServer.AUTOWRAP_OFF
		lab(v, str(st[1]), 14, UiTheme.DIM).autowrap_mode = TextServer.AUTOWRAP_OFF
		vals[st[1]] = val


func _refresh_stats() -> void:
	for st in overview_stats():
		var l: Label = _ov_vals.get(st[1])
		if is_instance_valid(l) and l.text != str(st[2]):
			l.text = str(st[2])


func choose(parent: Node, items: Array, selected: int, callback: Callable, key: String) -> OptionButton:
	var field := OptionButton.new()
	field.name = key
	field.custom_minimum_size.y = 54
	field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for item in items: field.add_item(str(item))
	if not items.is_empty(): field.select(clampi(selected, 0, items.size() - 1))
	field.item_selected.connect(callback)
	parent.add_child(field)
	return field
func build_page() -> void:
	var s := runtime.state
	var focused:=runtime.actions.find_building(focused_building)
	if not focused.is_empty():
		var fc := card(content, UiTheme.GOLD, "FocusedCard")
		var fh := card_head(fc, "选中：#%d %s" % [focused["id"],runtime.sim.B[focused["type"]]["name"]])
		fh.get_child(0).size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pips(fh, int(focused["lvl"]))
		action("升级所选建筑 · "+cost_text(runtime.sim.up_cost(focused["type"],focused["lvl"])),"upgrade",{"id":focused["id"]},focused["lvl"]<5,"",fc)
		if focused["type"]!="hall":UiTheme.danger(action("拆除所选建筑","demolish",{"id":focused["id"]},true,"确认拆除选中的建筑？仅返还基础材料的一半。",fc))
		if focused["type"]=="alchemy":button(fc,"调整丹方",open_page.bind("operations"))
		if focused["type"]=="resonance":button(fc,"调整律令",open_page.bind("operations"))
	heading("营造 · 选建筑")
	var sd: Dictionary = runtime.sim.B[selected_kind]
	var can_build: bool = int(sd["lvl"]) <= int(s["level"])
	# v116：唯一建筑（宗门大殿等）已建时不再给「在场景中摆放」（原来能进摆放、点建造没反应）
	var dup: bool = sd.get("unique", false) and runtime.actions.count_building(selected_kind) > 0
	var pb := button(content, ("%s · 已建（唯一）" % sd["name"]) if dup else "在场景中摆放 · %s · %s" % [sd["name"], cost_text(sd.get("cost", {}))], func():
		if place_hook.is_valid() and not is_map:
			close()
			place_hook.call(selected_kind)
		, "place_in_scene")
	pb.disabled = dup or not can_build or not place_hook.is_valid() or is_map
	pb.add_theme_stylebox_override("normal", UiTheme.tab_box(true))
	pb.add_theme_color_override("font_color", Color("1a130c"))
	pb.add_theme_color_override("font_hover_color", Color("1a130c"))
	# R6b：建筑选单改为缩略图格（原来是一条长下拉框）；摆放按钮在上，选完即可点
	_kind_grid()
	var tg := button(content, ("收起地格" if show_tiles else "手动选地格（高级）"), func(): show_tiles = not show_tiles; render(), "toggle_tiles")
	tg.add_theme_color_override("font_color", UiTheme.DIM)
	if show_tiles:
		_tile_picker(s)
	_built_list(s)


func _kind_grid() -> void:
	var g := GridContainer.new()
	g.name = "KindGrid"
	g.columns = 4 if design_size().x > design_size().y else 3
	g.add_theme_constant_override("h_separation", 8)
	g.add_theme_constant_override("v_separation", 8)
	content.add_child(g)
	var keys: Array = runtime.sim.B.keys()
	keys.sort_custom(func(a, b): return int(runtime.sim.B[a]["lvl"]) < int(runtime.sim.B[b]["lvl"]))
	for k in keys:
		var d: Dictionary = runtime.sim.B[k]
		var locked: bool = int(d["lvl"]) > int(runtime.state["level"])
		var b := Button.new()
		b.name = "kind_" + str(k)
		b.custom_minimum_size = Vector2(0, 132)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.focus_mode = Control.FOCUS_NONE
		var on: bool = k == selected_kind
		var fr := "tab_on" if on else ("bcard_lock" if locked else "bcard")
		for st in ["normal", "hover", "pressed"]:
			b.add_theme_stylebox_override(st, UiTheme.frame(fr if st == "normal" else ("tab_on" if on else "bcard"), 12, 4, 4))
		UiTheme.press_pop(b)
		b.pressed.connect(func(): AudioKit.sfx("click"); selected_kind = k; render())
		g.add_child(b)
		var v := VBoxContainer.new()
		v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 4)
		v.add_theme_constant_override("separation", 0)
		v.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(v)
		var th := TextureRect.new()
		th.texture = UiTheme.thumb(k)
		th.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		th.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		th.size_flags_vertical = Control.SIZE_EXPAND_FILL
		th.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if locked:
			th.modulate = Color(0.45, 0.42, 0.38, 0.8)
		v.add_child(th)
		var dark := Color("1a130c")
		var nm := lab(v, str(d["name"]), 17, dark if on else (UiTheme.DIM if locked else UiTheme.GOLD))
		nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		nm.autowrap_mode = TextServer.AUTOWRAP_OFF
		nm.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var sub := lab(v, ("%d 阶解锁" % int(d["lvl"])) if locked else cost_text(d.get("cost", {})), 13, dark if on else UiTheme.DIM)
		sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		sub.autowrap_mode = TextServer.AUTOWRAP_OFF
		sub.clip_text = true
		sub.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		sub.mouse_filter = Control.MOUSE_FILTER_IGNORE


func _tile_picker(s: Dictionary) -> void:
	var islands: Array = SectSim.load_data()["islands"]
	choose(content, islands.map(func(i): return i["name"]), selected_island, func(i): selected_island = i; render(), "building_island")
	label("落点 (%d, %d) · 占地 %d×%d。点击下方地格选择；建筑编号可在清单中管理。" % [selected_tile.x, selected_tile.y, runtime.sim.B[selected_kind]["s"], runtime.sim.B[selected_kind]["s"]])
	choose(content,["朝向：默认","朝向：右转90°","朝向：180°","朝向：左转90°"],selected_rotation,func(i):selected_rotation=i;render(),"building_rotation")
	action("在所选地格建造 · " + cost_text(runtime.sim.B[selected_kind].get("cost", {})), "place", {"kind": selected_kind, "x": selected_tile.x, "z": selected_tile.y, "rot":selected_rotation}, s["owned"][selected_island] and runtime.sim.B[selected_kind]["lvl"] <= s["level"])
	var gridscroll := ScrollContainer.new()
	gridscroll.custom_minimum_size.y = 300
	content.add_child(gridscroll)
	var grid := GridContainer.new()
	gridscroll.add_child(grid)
	var tiles: Array = runtime.sim.isl_tiles[selected_island]
	var xmin := 999
	var xmax := -999
	var zmin := 999
	var zmax := -999
	for pos in tiles:
		xmin = mini(xmin, pos.x); xmax = maxi(xmax, pos.x)
		zmin = mini(zmin, pos.y); zmax = maxi(zmax, pos.y)
	grid.columns = xmax - xmin + 1
	for z in range(zmin, zmax + 1):
		for x in range(xmin, xmax + 1):
			var pos := Vector2i(x,z)
			var b := button(grid, "·", func(): select_build_tile(pos), "tile_%d_%d" % [x,z])
			b.custom_minimum_size = Vector2(48,48)
			b.disabled = not runtime.sim.tile_isl.has(pos) or runtime.sim.tile_isl[pos] != selected_island
			for building in s["buildings"]:
				var size: int = runtime.sim.B[building["type"]]["s"]
				if x >= building["x"] and x < building["x"] + size and z >= building["z"] and z < building["z"] + size: b.text = str(int(building["id"]))
			if pos == selected_tile: b.modulate = Color("d9c788")


func _built_list(s: Dictionary) -> void:
	heading("已建建筑 · %d 座" % s["buildings"].size())
	var bg := choice_grid(content, 2)
	for b in s["buildings"]:
		var c := card(bg, UiTheme.GOLD if int(b["id"]) == focused_building else UiTheme.GOLD_DIM, "Building_" + str(int(b["id"])))
		var h := card_head(c, str(runtime.sim.B[b["type"]]["name"]), 21)
		h.get_child(0).size_flags_horizontal = Control.SIZE_EXPAND_FILL
		# R6：卡片标题左侧放建筑缩略图
		var th_tex := UiTheme.thumb(str(b["type"]))
		if th_tex != null:
			var th := TextureRect.new()
			th.name = "Thumb"
			th.texture = th_tex
			th.custom_minimum_size = Vector2(44, 44)
			th.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			th.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			th.mouse_filter = Control.MOUSE_FILTER_IGNORE
			h.add_child(th)
			h.move_child(th, 0)
		pips(h, int(b["lvl"]))
		lab(c, "#%d · 坐标 (%d,%d)" % [b["id"], b["x"], b["z"]], 16, UiTheme.DIM)
		action("升级 · " + cost_text(runtime.sim.up_cost(b["type"], b["lvl"])) if b["lvl"] < 5 else "已满级", "upgrade", {"id": b["id"]}, b["lvl"] < 5, "", c)
		if b["type"] != "hall": UiTheme.danger(action("拆除", "demolish", {"id": b["id"]}, true, "确认拆除此建筑？只返还基础材料的一半，升级消耗不会返还。", c))
## 弟子头像：男女按名字定（稳定不变），道袍档位和场景一致（杂役外门 0、内门 1、真传 2）
static func portrait_key(d: Dictionary, rk: int) -> String:
	var g := absi(hash(str(d.get("name", "")))) % 2
	var r := 2 if rk >= 3 else (1 if rk >= 2 else 0)
	return "%d_%d" % [g, r]


func portrait(d: Dictionary, rk: int) -> Control:
	var t := UiTheme.tex("res://art/ui/portraits/%s.png" % portrait_key(d, rk))
	if t == null:
		return null
	var pc := PanelContainer.new()
	pc.name = "Portrait"
	pc.custom_minimum_size = Vector2(64, 64)
	pc.add_theme_stylebox_override("panel", UiTheme.frame("round", 36, 3, 3))
	pc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tr := TextureRect.new()
	tr.texture = t
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	tr.custom_minimum_size = Vector2(58, 58)
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pc.add_child(tr)
	return pc


func disciples_page() -> void:
	heading("门人录")
	action("招募弟子 · 灵石 %d · 人数 %d/%d" % [runtime.actions.recruit_cost(),runtime.state["disciples"].size(),runtime.actions.capacity()], "recruit")
	for i in runtime.state["disciples"].size():
		var d: Dictionary = runtime.state["disciples"][i]
		var p := runtime.world.profile_view(d)
		var rk := clampi(int(d["rank"]),0,3)
		var c := card(content, UiTheme.RANK_COL[rk], "Disciple_" + str(i))
		var h := card_head(c, str(d["name"]))
		h.get_child(0).size_flags_horizontal = Control.SIZE_EXPAND_FILL
		# R6b：半身像（用场景里同款弟子模型渲染，男女 × 三档道袍）
		var por := portrait(d, rk)
		if por != null:
			h.add_child(por)
			h.move_child(por, 0)
		chip(h, ["杂役","外门","内门","真传"][rk], UiTheme.RANK_COL[rk])
		chip(h, str(p["realm"]), UiTheme.JADE)
		var need: int = SectSim.XP_NEED[int(d["realm"])]
		var xr := HBoxContainer.new()
		c.add_child(xr)
		var bar := ProgressBar.new()
		bar.name = "XpBar"
		bar.max_value = maxf(1.0, float(need))
		bar.value = float(d["xp"])
		bar.show_percentage = false
		bar.custom_minimum_size = Vector2(0, 12)
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		xr.add_child(bar)
		var xl := lab(xr, "修为 %.1f/%d" % [d["xp"], need], 17, UiTheme.DIM)
		xl.size_flags_horizontal = Control.SIZE_SHRINK_END
		xl.autowrap_mode = TextServer.AUTOWRAP_OFF
		var st: String = "外出" if d.get("away",false) else ("闭关 %.0f 秒" % d["secl"] if d["secl"] > 0 else str(Codex.JOBS.get(str(d["job"]), str(d["job"]))))
		lab(c, "%s · 悟性 %d · 根骨 %d" % [st, d["comp"], d["bone"]], 20)
		lab(c, "%s · %s · 志向：%s · 师承：%s" % [p["pers"],p["orig"],p["asp"],p["mentor"] if str(p["mentor"]) != "" else "无"], 17, UiTheme.DIM)
		for b in p["bonds"]: lab(c, "与" + b["name"] + "：" + b["k"] + " · 情谊 " + str(int(b["v"])) + (" · 怨气 " + str(b["g"]) if b["g"] != null else ""), 17, UiTheme.DIM)
		for hh in p["hist"]: lab(c, "· " + str(hh), 17, UiTheme.DIM)
		var promotion := runtime.actions.promotion(i)
		if not promotion.is_empty(): action("晋升 · " + cost_text(promotion["cost"]) + " " + promotion["why"], "promote", {"index":i}, promotion["ok"] and runtime.sim.can_pay(promotion["cost"]), "", c)
		if d["rank"] >= 2:
			var islands: Array = SectSim.load_data()["islands"]
			choose(c, ["不任峰主"] + islands.map(func(isl):return isl["name"]), int(d["peak"])+1, func(j): execute("lord", {"index":i,"island":j-1}), "lord_"+str(i))
func operations_stats() -> Array:
	var st := runtime.state
	var free := 0
	for d in st["disciples"]:
		if not d.get("away", false) and d["secl"] <= 0: free += 1
	return [
		["alchemy", "丹方", ["基础炼丹","聚灵炼丹","凝元炼丹"][clampi(int(st["recipe"]), 0, 2)]],
		["qi", "律令灵机", "%d%%" % int(st["edict"]["charge"])],
		["explore", "探险", "空闲" if st["exp"] == null else "余 %.0f 秒" % st["exp"]["t"]],
		["disciples", "空闲弟子", "%d / %d" % [free, st["disciples"].size()]],
		["contract", "功勋委托", str(runtime.actions.commissions().size())],
		["pill", "灵丹", str(int(st["res"]["pill"]))],
	]
func operations_page() -> void:
	heading("宗门事务")
	stat_strip(operations_stats(), "OpsStats")
	var wxk := str(runtime.state["wx"])
	begin_card("天象 · " + str(WX_NAMES.get(wxk, wxk)), UiTheme.ACCENT_WORLD, "PrayEntry", [], "qi")
	lab(content, str(WX_FX.get(wxk, "")) + "。也可点顶部天象进入。", 17, UiTheme.DIM)
	button(content, "祈天 · 改换天象", func(): open_page("pray"), "open_pray")
	end_card()
	begin_card("丹房与律令", UiTheme.GOLD_DIM, "AlchemyCard", [], "alchemy")
	choose(content,["基础炼丹","聚灵炼丹","凝元炼丹"],int(runtime.state["recipe"]),func(i):execute("recipe",{"index":i}),"recipe")
	var modes := ["growth","insight","ward"]
	choose(content,["生发律","问道律","镇域律"],modes.find(runtime.state["edict"]["mode"]),func(i):execute("edict",{"mode":modes[i]}),"edict")
	var pb := ProgressBar.new()
	pb.name = "EdictBar"
	pb.max_value = 100.0
	pb.value = float(runtime.state["edict"]["charge"])
	pb.show_percentage = false
	pb.custom_minimum_size = Vector2(0, 12)
	content.add_child(pb)
	begin_grid(2)
	action("发动天衍共鸣 · 灵机 %d%%" % runtime.state["edict"]["charge"],"pulse",{},runtime.state["edict"]["charge"]>=100)
	action("举行门内大比", "competition",{},runtime.state["disciples"].size()>=2)
	end_card()
	# v122 执事代管：三条规则各自开关，默认全关；储备线以下不晋升
	var sw := Steward.st(runtime.state)
	var inner := content   # 丹房卡还开着：执事代管卡放在它后面、与它同级
	if not _content_stack.is_empty():
		content = _content_stack.back()
	begin_card("执事代管", UiTheme.GOLD_DIM, "StewardCard", [["代管中" if Steward.any_on(runtime.state) else "未开", UiTheme.DIM]])
	lab(content, "只在游戏开着时代管，离线不代管；不花钱买东西、不派遣、不建造。每次动作都记进编年史。", 17, UiTheme.DIM)
	for r in Steward.RULES:
		var cb := CheckBox.new()
		cb.name = "steward_" + r
		cb.text = str(Steward.RULE_NAMES[r]) + {"edict": "（灵机满时按当前律令发动）", "promote": "（付完费用后不低于储备线才晋升）", "recipe": "（灵丹满了换聚灵炼丹，回落一半换回）"}[r]
		cb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		cb.button_pressed = Steward.is_on(runtime.state, r)
		var rr: String = r
		cb.toggled.connect(func(on: bool) -> void: execute("steward", {"rule": rr, "on": on}); render())
		content.add_child(cb)
	for k in ["stone", "pill"]:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		content.add_child(row)
		var nm: String = "灵石" if k == "stone" else "灵丹"
		var lb := lab(row, "储备线 · %s %d" % [nm, int(sw["res"][k])], 18)
		lb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var stp: int = 100 if k == "stone" else 5
		for dd in [-1, 1]:
			var b := Button.new()
			b.text = "减" if dd < 0 else "加"
			b.name = "steward_%s_%s" % [k, "dec" if dd < 0 else "inc"]
			b.custom_minimum_size = Vector2(88, UiTheme.TAP)
			var kk: String = k
			var delta: int = stp * dd
			b.pressed.connect(func() -> void: execute("steward", {"reserve": kk, "v": int(Steward.st(runtime.state)["res"][kk]) + delta}); render())
			row.add_child(b)
	end_card()
	content = inner
	end_card()
	begin_card("宗门探险 · 选一至三名弟子", UiTheme.ACCENT_WORLD, "ExploreCard", [["进行中", UiTheme.JADE]] if runtime.state["exp"] != null else [], "explore")
	team_select()
	action("派出探险（60 秒）","explore",{"indices":team.duplicate()},runtime.state["exp"]==null and not team.is_empty())
	if runtime.state["exp"]!=null: lab(content, "探险剩余 %.0f 秒" % runtime.state["exp"]["t"], 18, UiTheme.DIM)
	end_card()
	heading("功勋委托")
	var list := runtime.actions.commissions()
	if list.is_empty(): lab(content, "建造功勋堂后可接取委托。", 18, UiTheme.DIM)
	for i in list.size():
		var c:Dictionary=list[i]
		begin_card(str(c["name"]), UiTheme.JADE if c["done"] else UiTheme.GOLD_DIM, "Commission_" + str(i), [["已完成", UiTheme.JADE]] if c["done"] else [], "contract")
		lab(content, "交付 %s %s → %s" % [RES.get(c["k"],c["k"]), str(c["a"]), cost_text(c["rew"])], 18, UiTheme.DIM)
		action("交付" if not c["done"] else "已完成","commission",{"index":i},not c["done"])
		end_card()
## R6c：探险选人改成头像卡（点卡片切换选中），名字仍在 CheckButton 上，测试和读屏都能找到
func team_select() -> void:
	team = team.filter(func(i): return i>=0 and i<runtime.state["disciples"].size() and not runtime.state["disciples"][i].get("away",false) and runtime.state["disciples"][i]["secl"]<=0)
	var g := choice_grid(content, 2)
	g.name = "TeamGrid"
	for i in runtime.state["disciples"].size():
		var d:Dictionary=runtime.state["disciples"][i]
		var pc := PanelContainer.new()
		pc.name = "Team_" + str(i)
		pc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pc.add_theme_stylebox_override("panel", UiTheme.frame("bcard" if i in team else "chip", 10, 6, 4))
		g.add_child(pc)
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 6)
		pc.add_child(h)
		var por := portrait(d, clampi(int(d.get("rank", 0)), 0, 3))
		if por != null:
			por.custom_minimum_size = Vector2(48, 48)
			(por.get_child(0) as Control).custom_minimum_size = Vector2(42, 42)
			h.add_child(por)
		var b:=CheckButton.new()
		b.text=d["name"]+" · "+str(int(d["realm"]))+"境"+(" · 外出" if d.get("away",false) else (" · 闭关" if d["secl"]>0 else ""))
		b.custom_minimum_size.y=52
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.button_pressed=i in team
		b.disabled=d.get("away",false) or d["secl"]>0
		h.add_child(b)
		b.toggled.connect(func(on):
			if on and not i in team: team.append(i)
			elif not on: team.erase(i)
			call_deferred("render"))
func region_picker() -> void:
	choose(content,runtime.world.defs["REG"].map(func(r):return r["name"]),selected_region,func(i):selected_region=i;render(),"region_picker")
func world_action(text:String,name:String,p:Dictionary,enabled:=true,warning:="") -> void:
	action(text,"world_act",{"name":name,"params":p},enabled,warning)
func world_stats() -> Array:
	var w := runtime.world
	var own := 0
	var branches := 0
	var allies := 0
	for r in w.W["regions"].size():
		if WorldCore.is_player(w.W["regions"][r]["own"]): own += 1
	branches = w.ensure()["br"].size()
	for i in w.W["fac"].size():
		if not w.treaty("ally","P",i).is_empty(): allies += 1
	return [
		["territory", "领地", str(own)],
		["build", "分舵", str(branches)],
		["ally", "盟友", str(allies)],
		["war", "战事", str(w.W["wars"].size())],
		["mission", "外出弟子", str(w.W["missions"].size())],
		["siege", "战力", str(w.player_power())],
	]
## v64 一统九州：进度、治理上限、怎么推进
## v108：域外魔劫（飞升后周期来袭）
func mojie_card() -> void:
	var R: Realms = runtime.realms
	if R == null or not bool(runtime.state["ascended"]):
		return
	var c := card(content, UiTheme.ACCENT_EVENT, "MojieCard")
	var h := card_head(c, "域外魔劫", 23, "event")
	h.get_child(0).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var r := R.mojie_at()
	var n := int(R.mj()["n"])
	if r < 0:
		chip(h, "已平 %d 次" % n, UiTheme.JADE)
		var left := float(R.mj()["t"]) - float(runtime.world.W["d"])
		lab(c, "天幕安稳。" + ("约 %d 日后天裂将再开。" % maxi(1, int(ceil(left))) if float(R.mj()["t"]) >= 0.0 else "魔潮动向未明。"), 17, UiTheme.DIM)
		return
	var kd: Dictionary = Realms.MJ_KIND[R.mojie_kind()]
	chip(h, str(kd["n"]), UiTheme.ACCENT_EVENT)
	lab(c, "%s盘踞%s（第 %d 次）：%s%s" % [str(kd["n"]), R.reg_name(r), n + 1, str(kd["d"]), "本州有分宗，损毁减半。" if R.branch_lvl(r) > 0 else ""], 17, UiTheme.TEXT)
	lab(c, str(kd["how"]), 16, UiTheme.DIM)
	var sc: Dictionary = R.suppress_cost()
	var why: String = R.suppress_block()
	var verb: String = {"tian": "镇压天魔", "xin": "破除心魔", "yao": "围猎妖兽"}.get(R.mojie_kind(), "镇压魔劫")
	action("%s · %s · 胜算 %d%%%s" % [verb, cost_text(sc), int(round(R.suppress_chance() * 100.0)), "" if why == "" else "（" + why + "）"], "suppress", {}, why == "", "", c)


func unify_card() -> void:
	var w := runtime.world
	var own: int = w.owned_count()
	var cap: int = w.gov_cap()
	var c := card(content, UiTheme.GOLD, "UnifyCard")
	var h := card_head(c, "一统九州", 23, "territory")
	h.get_child(0).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	chip(h, "%d / 9 州" % own, UiTheme.GOLD if own >= 9 else UiTheme.JADE)
	var bar := ProgressBar.new()
	bar.name = "UnifyBar"
	bar.max_value = 9
	bar.value = own
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(0, 12)
	c.add_child(bar)
	if runtime.state.has("unified"):
		lab(c, "第 %d 日，九州尽归浮空仙门。天下已定，宗门可继续经营。" % DayClock.vd(runtime.state["unified"]["d"]), 18)
	else:
		lab(c, "宗门 %d 阶可治理 %d 州%s" % [int(runtime.state["level"]), cap, "，已到上限，先升宗门阶位" if own >= cap else ""], 18)
		lab(c, "无主之地可直接占领；他派之地先宣战、攻城把战局打到 6（都城 10），再占领。", 17, UiTheme.DIM)
		if w.coalition() > 0.0:
			lab(c, "群雄合纵：你占的州越多，守军越强（当前按我方战力 +%d%% 守城）%s" % [int(round(w.coalition() * 100.0)), "，诸派已结盟共抗" if w.ensure().get("coal", false) else ""], 17, UiTheme.ACCENT_EVENT)
func world_page() -> void:
	var w:=runtime.world
	heading("九州 · 领地与外交")
	unify_card()
	mojie_card()
	stat_strip(world_stats(), "WorldStats")
	var info:=w.region_info(selected_region)
	begin_card(str(info["name"]) + " · " + str(info["ownName"]), UiTheme.ACCENT_WORLD, "RegionCard", [["战火中", UiTheme.ACCENT_EVENT] if info["war"] else ["安宁", UiTheme.JADE]], "territory")
	region_picker()
	lab(content, "繁荣 %d · 战局 %.1f" % [info["pros"], info["score"]], 18, UiTheme.DIM)
	begin_grid(2)
	world_action("占领此州","region.occupy",{"r":selected_region},info["canOccupy"])
	var wait: float = w.siege_wait(selected_region)
	var odds: String = " · 胜算 %d%%" % int(round(w.siege_chance(selected_region) * 100.0)) if info["atWar"] else ""
	action("发动攻城 · 80 灵石" + (" · %d 秒后" % int(ceil(wait * 90.0)) if wait > 0.0 else odds),"siege",{"r":selected_region},info["canSiege"])
	if selected_region != WorldIsles.HOME:
		var rv := selected_region
		button(content, "传送观摩此州（跟随弟子去看建筑布局）", func(): close(); scene_requested.emit("visit:%d" % rv), "visit_region")
		button(content, "下到云海看此州（行军、商队、城中动静）", func(): close(); scene_requested.emit("dive:%d" % rv), "dive_region")
	world_action("建立分舵 · 800 灵石","branch.build",{"r":selected_region},info["canBuild"])
	if info["branch"]!=null:
		world_action("升级分舵 · %d 灵石" % info["upCost"],"branch.upgrade",{"r":selected_region},info["upCost"]>0)
	end_card()
	realm_people_card(selected_region)
	var why: String = w.occupy_block(selected_region)
	if why != "" and why != "已是我方领地":
		lab(content, "占领条件：" + why, 17, UiTheme.DIM)
	if w.capital_of(selected_region) >= 0 and not WorldCore.is_player(w.W["regions"][selected_region]["own"]):
		lab(content, "此州是%s都城：守军更强，战局需达到 %d 才能占领" % [w.fname(w.capital_of(selected_region)), int(WorldExtended.SCORE_CAPITAL)], 17, UiTheme.DIM)
	var prod_names: Array = w.defs["REG"][selected_region].get("prod", []).map(func(g): return str(w.defs["GOODS"][g]["n"]))
	if info["branch"]!=null:
		lab(content, "分舵 %d 级 · 累计收益 %d" % [info["branch"]["lvl"],info["branch"].get("earn",0)], 18)
		if not prod_names.is_empty():
			lab(content, "当州特产 %s · 每日 +%d（分舵等级%s）· 累计 %d" % ["、".join(prod_names), w.branch_special_qty(selected_region), "，驻守弟子 +1" if w.garrisoned(selected_region) else "；派弟子驻守再 +1", int(info["branch"].get("spec", 0))], 17, UiTheme.DIM)
	elif not prod_names.is_empty() and info["canBuild"]:
		lab(content, "建分舵后每日产当州特产：" + "、".join(prod_names), 17, UiTheme.DIM)
	var x:=w.ensure()
	action("领地保护："+("开启" if x["protect"] else "关闭"),"protect",{"value":not x["protect"]},true,"切换领地保护？关闭后战败可能失地、分舵受损。")
	end_card()
	heading("八方势力")
	for i in w.W["fac"].size():
		var f:Dictionary=w.W["fac"][i]
		var at_war := not w.war_of("P",i).is_empty()
		var ally := not w.treaty("ally","P",i).is_empty()
		var tag: Array = ["已覆灭", UiTheme.OFF] if not f["alive"] else (["交战中", UiTheme.ACCENT_EVENT] if at_war else (["盟友", UiTheme.JADE] if ally else ["未结盟", UiTheme.DIM]))
		begin_card(w.fname(i), tag[1], "Faction_" + str(i), [tag], "war" if at_war else "ally")
		lab(content, "好感 %.0f · 实力 %.0f · 财富 %.0f" % [w.relation(i,"P"),f["pow"],f["wealth"]], 18, UiTheme.DIM)
		begin_grid(2)
		action("赠礼 · %d 灵石" % [150+runtime.state["level"]*50],"diplomacy",{"kind":"gift","f":i},f["alive"] and not at_war)
		action("缔结盟约 · 好感≥50","diplomacy",{"kind":"ally","f":i},f["alive"] and w.relation(i,"P")>=50 and not at_war and not ally)
		UiTheme.danger(action("宣战","diplomacy",{"kind":"war","f":i},w.allowed("faction.declare_war",{"a":"P","b":i}),"确认向"+w.fname(i)+"宣战？无故攻伐可能增加恶业。"))
		action("议和 · 停战十日","diplomacy",{"kind":"peace","f":i},at_war)
		action("索要朝贡 · 需1.5倍战力","diplomacy",{"kind":"demand","f":i},f["alive"] and w.player_power()>=f["pow"]*1.5)
		action("进献朝贡 · 每%s80灵石" % DayClock.dur(3, ""),"diplomacy",{"kind":"offer","f":i},f["alive"],"确认向该势力称臣纳贡%s？" % DayClock.dur(12, ""))
		action("邀约大比 · 100灵石","diplomacy",{"kind":"duel","f":i},f["alive"] and not at_war)
		button(content,"商议供货契约",func():preview_contract(i),"contract_offer_"+str(i)).disabled=not f["alive"] or at_war or w.relation(i,"P")<0
		UiTheme.danger(world_action2("解除同盟","faction.break_alliance",{"a":"P","b":i},ally,"确认撕毁盟约？"))
		world_action("令其称臣","faction.vassal",{"f":i},w.allowed("faction.vassal",{"f":i}))
		end_card()
		button(content,"出使 / 支援 / 跑商 → "+w.fname(i),func():selected_region=int(w.defs["FAC"][i]["home"]);open_page("missions"))
		end_card()
func world_action2(text:String,name:String,p:Dictionary,enabled:=true,warning:="") -> Button:
	return action(text,"world_act",{"name":name,"params":p},enabled,warning)
func missions_page() -> void:
	var w:=runtime.world
	heading("派遣弟子")
	var ds:Array=runtime.state["disciples"]
	var idle := 0
	for d0 in ds:
		if not d0.get("away", false) and d0["secl"] <= 0: idle += 1
	stat_strip([["mission", "外出", str(w.W["missions"].size())], ["disciples", "空闲弟子", str(idle)], ["stone", "灵石", str(int(runtime.state["res"]["stone"]))]], "MissionStats")
	begin_card("选地点、弟子与货物", UiTheme.ACCENT_WORLD, "DispatchCard", [], "mission")
	region_picker()
	var names:=[]
	var selected:=0
	for i in ds.size():
		names.append(ds[i]["name"]+(" · 外出" if ds[i].get("away",false) else (" · 闭关" if ds[i]["secl"]>0 else "")))
		if ds[i]["seed"]==selected_seed: selected=i
	if not ds.is_empty():
		selected_seed=ds[selected]["seed"]
		var ph := HBoxContainer.new()
		ph.name = "DispatchWho"
		ph.add_theme_constant_override("separation", 8)
		content.add_child(ph)
		var por := portrait(ds[selected], clampi(int(ds[selected].get("rank", 0)), 0, 3))
		if por != null: ph.add_child(por)
		var dd := choose(ph,names,selected,func(i):selected_seed=ds[i]["seed"];render(),"mission_disciple")
		dd.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		dd.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	goods_picker()
	begin_grid(2)
	for kind in ["trade","train","explore","garrison","envoy","hostage","support"]:
		var why:=w.can_kind(kind,selected_region)
		var options:Dictionary={"seed":selected_seed,"good":selected_good,"qty":quantity}
		action(w.defs["MKIND"].get(kind,{"n":"支援盟友"})["n"]+(" · "+why if not why.is_empty() else ""),"dispatch",{"kind":kind,"r":selected_region,"options":options},why.is_empty() and not ds.is_empty())
	end_card()
	end_card()
	begin_card("名山历练", UiTheme.ACCENT_WORLD, "MountCard", [], "mission")
	lab(content, "修为长得比寻常历练多，归来带回山中灵材；山越险越易负伤。", 17, UiTheme.DIM)
	begin_grid(2)
	for mi in WorldMissions.MOUNTS.size():
		var mt: Array = WorldMissions.MOUNTS[mi]
		var mopt:Dictionary={"seed":selected_seed,"mt":mi}
		action("%s · %s · 得%s" % [mt[0], w.defs["REG"][int(mt[1])]["name"], w.defs["GOODS"][str(mt[5])]["n"]],"dispatch",{"kind":"train","r":int(mt[1]),"options":mopt},not ds.is_empty())
	end_card()
	end_card()
	heading("正在执行 · %d" % w.W["missions"].size())
	if w.W["missions"].is_empty(): lab(content, "眼下没有外出的弟子。", 18, UiTheme.DIM)
	for m in w.W["missions"].duplicate():
		var ph: String = {"go":"去程","stay":"执行中","back":"返程"}.get(m["ph"],"")
		begin_card(str(m["dn"])+" · "+w.defs["MKIND"].get(m["k"],{"n":"支援盟友"})["n"], UiTheme.ACCENT_WORLD, "Mission", [[ph, UiTheme.JADE if m["ph"] == "stay" else UiTheme.ACCENT_WORLD]], "mission")
		var pb := ProgressBar.new()
		pb.name = "MissionBar"
		pb.max_value = 1.0
		pb.value = float(m["p"])
		pb.show_percentage = false
		pb.custom_minimum_size = Vector2(0, 12)
		content.add_child(pb)
		lab(content, "→ %s · 进度 %.0f%% · 收益 %.0f" % [w.dest_name(m), m["p"]*100, m["earn"]], 18, UiTheme.DIM)
		action("召回","recall",{"id":m["id"]},m["ph"]!="back")
		end_card()
func goods_picker() -> void:
	var keys:Array=runtime.world.defs["GOODS"].keys()
	choose(content,keys.map(func(g):return runtime.world.defs["GOODS"][g]["n"]),keys.find(selected_good),func(i):selected_good=keys[i];render(),"goods_picker")
	var spin:=SpinBox.new()
	spin.name="goods_quantity"
	spin.min_value=1;spin.max_value=999;spin.value=quantity;spin.step=1
	spin.custom_minimum_size.y=54
	spin.value_changed.connect(func(value):quantity=int(value);update_quote())
	content.add_child(spin)
func market_page() -> void:
	var w:=runtime.world
	heading("豫州坊市")
	stat_strip([["stone", "灵石", str(int(runtime.state["res"]["stone"]))], ["rep", "声望", str(int(runtime.state["rep"]))], ["contract", "供货契约", str(w.W["contracts"].size())]], "MarketStats")
	var keep := lab(content, "坊市自动换货时保留灵石 %d 不动（声望够升下一阶时，保留升阶所需灵石）；灵药、灵木存到仓库八成以上会自动卖出溢出部分。" % int(runtime.sim.mkt_keep()), 17, UiTheme.DIM)
	keep.name = "MarketKeep"
	begin_card("买卖", UiTheme.GOLD_DIM, "TradeCard", [], "market")
	goods_picker()
	quote_label=label("持有 %s %.0f · 买入 %d / 卖出 %d 灵石（当前数量 %d）" % [w.defs["GOODS"][selected_good]["n"],w.have(selected_good),w.quote(4,selected_good,quantity,false),w.quote(4,selected_good,quantity,true),quantity])
	begin_grid(3)
	button(content,"买入",func():execute("trade",{"good":selected_good,"qty":quantity,"sell":false}),"trade_buy")
	button(content,"卖出",func():execute("trade",{"good":selected_good,"qty":quantity,"sell":true}),"trade_sell")
	button(content,"刷新报价",render)
	end_card()
	end_card()
	var c:Variant=w.W["auc"].get("cur")
	if c!=null:
		var item:=w.auction_item()
		begin_card("万宝拍卖 · " + str(item["n"]), UiTheme.GOLD, "AuctionCard", [["进行中", UiTheme.GOLD]], "auction")
		lab(content, str(item["d"]), 18)
		lab(content, "当前价 %.0f · 领先 %s" % [c["price"],"无人" if w.same(c["lead"],-1) else w.fname(c["lead"])], 18, UiTheme.DIM)
		begin_grid(2)
		action("加价竞拍","bid")
		action("落槌结算","auction_close",{},true,"确认按当前竞价落槌？若你领先，将支付灵石。")
		end_card()
	else:
		begin_card("万宝拍卖", UiTheme.GOLD_DIM, "AuctionCard", [], "auction")
		lab(content, "下一场拍卖：世界第 %d 日" % DayClock.vd(w.W["auc"]["next"]), 18, UiTheme.DIM)
	end_card()
	begin_card("黑市", Color("a8503a"), "BlackCard", [["有被骗风险", Color("d9704f")]], "black")
	region_picker()
	var offers:=w.black_offers(selected_region)
	for i in offers.size(): UiTheme.danger(action(offers[i]["n"]+" · %d 灵石 · 风险 %.0f%% / 业力 %d" % [offers[i]["cost"],offers[i]["risk"]*100,offers[i]["karma"]],"black",{"r":selected_region,"index":i},true,"黑市交易可能被骗，并增加恶业。继续？"))
	end_card()
	heading("供货契约 · %d" % w.W["contracts"].size())
	for c0 in w.W["contracts"].duplicate():
		begin_card(w.fname(c0["f"]), UiTheme.JADE, "Contract", [["已履约 %d 次" % c0["done"], UiTheme.JADE]], "contract")
		lab(content, "每 %s交 %s ×%d，收 %d 灵石" % [DayClock.dur(float(c0["every"])),w.defs["GOODS"][c0["good"]]["n"],c0["qty"],c0["pay"]], 18)
		UiTheme.danger(action("解除契约","break_contract",{"id":c0["id"]},true,"解约会损失关系与声望，确认？"))
		end_card()
	lab(content, "供货提案可在商贾来访时签订。", 17, UiTheme.DIM)
func events_page() -> void:
	var w:=runtime.world
	heading("宗门随机事件")
	if runtime.sim.event_payloads.is_empty(): lab(content, "眼下宗门无事。", 18, UiTheme.DIM)
	for event in runtime.sim.event_payloads.duplicate():
		var c := card(content, UiTheme.ACCENT_EVENT, "SectEvent")
		var h := card_head(c, {"ausp":"天降祥瑞","beast":"灵兽潮","wander":"游方散修","realm":"秘境现世","merchant":"云游商人"}.get(event["id"],event["id"]), 23, "events")
		h.get_node("HeadText").size_flags_horizontal = Control.SIZE_EXPAND_FILL
		chip(h, "宗门", UiTheme.ACCENT_EVENT)
		var g1:=choice_grid(c)
		for ch in commands.sect_event_choices(event):action(ch["label"],"sect_event",{"uid":event["uid"],"mode":ch["mode"]},true,"",g1)
	heading("天机待办")
	if w.W["evq"].is_empty(): lab(content, "暂无待处理事件。时间推进时，九州局势会带来新的因果。", 18, UiTheme.DIM)
	for ev in w.W["evq"].duplicate():
		var c := card(content, UiTheme.ACCENT_WORLD, "WorldEvent")
		var h := card_head(c, plain(str(ev["t"])), 23, "map")
		h.get_node("HeadText").size_flags_horizontal = Control.SIZE_EXPAND_FILL
		(h.get_node("HeadText") as Label).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		chip(h, "第 %d 日" % DayClock.vd(ev["d"]), UiTheme.ACCENT_WORLD)
		lab(c, DayClock.fix_text(str(ev["txt"])), 19)
		if not w.bodies.has(int(ev["uid"])):
			w.bodies[int(ev["uid"])]=w.build_body(ev["id"],ev["data"])
			w.bodies[int(ev["uid"])]["txt"]=ev["txt"]
		var body:Dictionary=w.bodies[int(ev["uid"])]
		var g2:=choice_grid(c)
		for i in body["ch"].size():
			var cc:Dictionary=body["ch"][i]
			var enabled:=true
			var short := ""
			if cc.get("need") is Dictionary:
				for k in cc["need"]:
					if runtime.state["res"].get(k,0)<cc["need"][k]:
						enabled=false
						short = "（%s不足）" % RES.get(k, k)
			action(DayClock.fix_text(str(cc["l"])) + short,"event",{"uid":ev["uid"],"choice":i},enabled,"",g2)
	button(content,"刷新待办",render)
func war_page() -> void:
	var report:=runtime.world.war_report()
	heading("战争 · 当前与历史")
	stat_strip([["war", "进行中", str(report["active"].size())], ["records", "已归档", str(report["past"].size())], ["siege", "我方战力", str(runtime.world.player_power())]], "WarStats")
	for key in ["active","past"]:
		heading("进行中" if key=="active" else "历史归档")
		if report[key].is_empty(): lab(content, "暂无战事", 18, UiTheme.DIM)
		for w in report[key]:
			var mine := int(w["mine"]) == 0
			var tags: Array = [["我方", UiTheme.ACCENT_EVENT]] if mine else ([["盟友", UiTheme.JADE]] if int(w["mine"]) == 1 else [])
			if key == "past": tags.append(["已结束", UiTheme.DIM])
			begin_card(str(w["an"]) + " 对 " + str(w["bn"]), UiTheme.ACCENT_EVENT if key == "active" else UiTheme.GOLD_DIM, "War", tags, "war")
			lab(content, "第 %d 日起 · 战局 %.1f%s" % [DayClock.vd(w["since"]), w["score"], (" · " + str(w["why"])) if str(w["why"]) != "" else ""], 18, UiTheme.DIM)
			_war_bar(float(w["score"]))
			var tr: Array = w["tr"]
			if not tr.is_empty(): lab(content, "趋势：" + " ".join(tr.map(func(v): return str(v))), 16, UiTheme.DIM)
			var lg:Array=w["lg"]
			var from:int=0 if war_expanded else maxi(0,lg.size()-3)
			if from>0: lab(content, "（已折叠较早的 %d 条战报）" % from, 16, UiTheme.DIM)
			for ei in range(from,lg.size()): lab(content, "%d 日 · %s" % [DayClock.vd(lg[ei]["d"]),lg[ei]["t"]], 18)
			end_card()
	button(content,"收起战报" if war_expanded else "展开全部战报",func(): war_expanded=not war_expanded; render(),"war_fold")
## 战局条：中间为势均力敌，偏左 = 后者占优，偏右 = 前者占优（战局 ±10 封顶显示）
func _war_bar(score: float) -> void:
	var pb := ProgressBar.new()
	pb.name = "WarBar"
	pb.min_value = -10.0
	pb.max_value = 10.0
	pb.value = clampf(score, -10.0, 10.0)
	pb.show_percentage = false
	pb.custom_minimum_size = Vector2(0, 10)
	content.add_child(pb)
func expedition_page() -> void:
	var w:=runtime.world
	var state:Variant=w.exp_state()
	heading("多层秘境远征")
	if state==null:
		begin_card("组队出发", UiTheme.ACCENT_WORLD, "ExpTeamCard", [["困难", UiTheme.ACCENT_EVENT]] if w.ensure()["hard"] else [], "explore")
		lab(content, "路资 60 灵石，选择 1～3 名弟子。远征不同于宗门 60 秒探险。", 18, UiTheme.DIM)
		team_select()
		var seeds:=[]
		for i in team:seeds.append(runtime.state["disciples"][i]["seed"])
		begin_grid(2)
		action("组队出发","exp_start",{"seeds":seeds},not seeds.is_empty() and seeds.size()<=3)
		# v111：仙阶秘境深层，登第 k 重仙阶开第 k 层
		for k in range(1, w.deep_open() + 1):
			var dp: Dictionary = WorldExpedition.DEEP[k]
			var got: bool = w.has_relic(k)
			var rs: Dictionary = runtime.state["res"]
			action("深渊第 %d 层 · %s · 灵石%d 药%d 丹%d%s" % [k, str(dp["boss"]), 1000 * k, 100 * k, 10 * k, "（遗宝已得）" if got else "（遗宝 " + str(dp["relic"]) + "）"], "exp_start", {"seeds": seeds, "deep": k}, not seeds.is_empty() and seeds.size() <= 3 and float(rs["stone"]) >= 1000.0 * k and float(rs["herb"]) >= 100.0 * k and float(rs["pill"]) >= 10.0 * k, "深渊守护者强于寻常秘境（第 %d 层难度 ×%.1f），首通得遗宝：%s。出发？" % [k, 1.0 + 1.0 * k, str(dp["d"])])
		action("困难模式："+("开" if w.ensure()["hard"] else "关"),"hard",{"value":not w.ensure()["hard"]},true,"困难模式中，远征败退可能有弟子陨落。确认切换？")
		end_card()
		end_card()
	else:
		if int(state.get("deep", 0)) > 0: lab(content, "仙阶深渊第 %d 层" % int(state["deep"]), 18, UiTheme.GOLD)
		stat_strip([["map", "层数", "%d / %d" % [state["floor"], state["max"]]], ["herb", "体力", str(state["hp"])], ["disciples", "队伍", str(state["party"].size())]], "ExpStats")
		begin_card("第 %d 层 · %s" % [state["floor"], state["enc"]["n"]], UiTheme.ACCENT_EVENT, "ExpFloorCard", [], "war")
		lab(content, "、".join(state["party"]), 18)
		lab(content, "收获：" + cost_text(state["loot"]), 18, UiTheme.GOLD)
		for text in state["log"]: lab(content, str(text), 17, UiTheme.DIM)
		begin_grid(2)
		for mode in ["fight","wit","skip","retreat"]:
			var text:String={"fight":"力战 · 胜算 %d%%" % state["pFight"],"wit":"智取 · 胜算 %d%%" % state["pWit"],"skip":"绕行（守护者无法绕开）","retreat":"撤回并结算"}[mode]
			action(text,"exp_choose",{"mode":mode})
		end_card()
		end_card()
## 典籍里的一行：左边勾 / 圈换成小章（字体缺 ✓○ 等字形）
## 去掉字体里没有的符号（表情、变体选择符、⚔ 等），避免显示成方块
static func plain(t: String) -> String:
	var out := ""
	for i in t.length():
		var c := t.unicode_at(i)
		if c >= 0x10000 or c == 0xFE0F or (c >= 0x2600 and c <= 0x27BF) or c == 0x23F3 or c == 0x2705:
			continue
		out += char(c)
	return out.strip_edges()
func _rec_row(done: bool, text: String) -> void:
	text = plain(text)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	content.add_child(h)
	chip(h, "已得" if done else "未得", UiTheme.JADE if done else UiTheme.OFF)
	lab(h, text, 18, UiTheme.TEXT if done else UiTheme.DIM)
## v75：下届 / 下幕存的是九州日戳，这里换成「还有多久」（可见日、时辰）
func _left(next_d: Variant) -> String:
	var left := float(next_d) - float(runtime.world.W["d"])
	return "即将" if left <= 0.05 else DayClock.dur(left)
func records_page() -> void:
	var w:=runtime.world
	var cx := Codex.build(runtime)
	heading("九州天骄榜")
	var tour:=w.tour_state()
	stat_strip([["compete", "届数", str(tour["n"])], ["rep", "夺冠", str(tour["champ"])], ["records", "下届", _left(tour["next"])], ["build", "图鉴建筑", "%d" % cx["buildings"].filter(func(b): return b["built"]).size()], ["disciples", "在宗弟子", str(cx["disciples"].size())], ["events", "宗门成就", "%d / 15" % cx["ach_count"]]], "RecStats")
	begin_card("天骄榜", UiTheme.GOLD, "TourCard", [], "compete")
	if str(tour["last"]) != "": lab(content, str(tour["last"]), 18, UiTheme.DIM)
	if tour["rank"].is_empty() and str(tour["last"]) == "": lab(content, "首届天骄榜尚未开赛，%s揭榜。" % (_left(tour["next"]) + ("" if _left(tour["next"]) == "即将" else "后")), 18, UiTheme.DIM)
	for entry in tour["rank"]: lab(content, "%d · %s · %s · 战力 %d" % [entry["i"],entry["n"],w.fname(entry["f"]),entry["p"]], 18)
	end_card()
	var sc:=w.script_state()
	begin_card("天道剧本", UiTheme.ACCENT_WORLD, "ScriptCard", [], "events")
	lab(content, "暂无剧本在演" if sc["id"]=="" else sc["name"]+" · 第 %d 幕 · 下幕 %s" % [sc["stage"]+1,_left(sc["next"])], 18)
	lab(content, "已落幕："+("、".join(sc["done"]) if not sc["done"].is_empty() else "无"), 17, UiTheme.DIM)
	end_card()
	heading("成就")
	begin_card("", UiTheme.GOLD_DIM, "WorldAch")
	for a in w.achievement_list(): _rec_row(bool(a["at"]), a["n"]+" · "+a["d"]+(" · 第 %d 日" % DayClock.vd(a["at"]) if a["at"] else ""))
	end_card()
	heading("九州编年史")
	begin_card("", UiTheme.GOLD_DIM, "Chron")
	var entries:Array=w.W["chron"].duplicate()
	entries.reverse()
	if entries.is_empty(): lab(content, "暂无记载", 18, UiTheme.DIM)
	for e in entries: lab(content, "%d 日 · %s" % [DayClock.vd(e["d"]),e["t"]], 17)
	end_card()
	heading("宗门成就（%d/15）" % cx["ach_count"])
	begin_card("", UiTheme.GOLD_DIM, "SectAch")
	for a in cx["achievements"]: _rec_row(bool(a["got"]), a["name"] + " · " + a["desc"])
	end_card()
	heading("图鉴 · 建筑（%d）" % cx["buildings"].size())
	var bg := choice_grid(content, 2)
	bg.name = "CodexBuildings"
	for b in cx["buildings"]:
		var c := card(bg, UiTheme.GOLD if b["built"] else UiTheme.OFF, "Codex_" + str(b["id"]))
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 6)
		c.add_child(h)
		var th_tex := UiTheme.thumb(str(b["id"]))
		if th_tex != null:
			var th := TextureRect.new()
			th.texture = th_tex
			th.custom_minimum_size = Vector2(44, 44)
			th.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			th.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			th.mouse_filter = Control.MOUSE_FILTER_IGNORE
			if not b["built"]: th.modulate = Color(0.45, 0.45, 0.45, 0.8)
			h.add_child(th)
		var v := VBoxContainer.new()
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		v.add_theme_constant_override("separation", -2)
		h.add_child(v)
		lab(v, str(b["name"]) + (" · 唯一" if b["unique"] else ""), 18, UiTheme.GOLD if b["built"] else UiTheme.DIM)
		lab(v, "未建" if not b["built"] else "已建 ×%d · 最高 %d 级" % [b["n"], b["lvl"]], 15, UiTheme.DIM)
	heading("图鉴 · 弟子（在宗 %d）" % cx["disciples"].size())
	begin_card("", UiTheme.GOLD_DIM, "CodexDisciples")
	for d in cx["disciples"]: lab(content, "%s · %s · %s" % [d["name"], Codex.REALM_NAMES[d["realm"]], d["status"]], 18)
	end_card()
	heading("陨落与出走（%d）" % cx["departed"].size())
	begin_card("", UiTheme.OFF, "Departed")
	if cx["departed"].is_empty(): lab(content, "尚无陨落或叛离的弟子", 18, UiTheme.DIM)
	for p in cx["departed"]:
		var h2 := HBoxContainer.new()
		h2.add_theme_constant_override("separation", 8)
		content.add_child(h2)
		if p["kind"] == "fallen":
			chip(h2, "陨落", UiTheme.OFF)
			lab(h2, "%s · 第 %d 日" % [p["name"], DayClock.vd(p["day"])], 18)
		else:
			chip(h2, "叛离", UiTheme.ACCENT_EVENT)
			lab(h2, "%s · 第 %d 日投奔%s" % [p["name"], DayClock.vd(p["day"]), p["to"]], 18)
	end_card()
	heading("图鉴 · 宗门事件（%d）" % cx["sevents"].size())
	begin_card("", UiTheme.GOLD_DIM, "CodexSEvents")
	for e in cx["sevents"]: _rec_row(e["st"] == "待处理", e["t"] + " · " + e["st"])
	end_card()
	heading("图鉴 · 九州事件（%d）" % cx["wevents"].size())
	begin_card("", UiTheme.GOLD_DIM, "CodexWEvents")
	for e in cx["wevents"]: _rec_row(e["st"] != "未触发", e["t"] + " · " + e["st"])
	end_card()
	heading("宗门志 · 按年（编年史共 %d 条，仅存最近 150 条）" % cx["chron_total"])
	if cx["years"].is_empty(): lab(content, "暂无记载", 18, UiTheme.DIM)
	for y in cx["years"]:
		var yn := int(y["y"])
		begin_card("第 %d 年（第 %d–%d 日）" % [yn, (yn - 1) * Codex.YEAR_DAYS + 1, yn * Codex.YEAR_DAYS], UiTheme.GOLD_DIM, "Year_" + str(yn), [], "records")
		for e in y["entries"]: lab(content, "第 %d 日 · %s" % [DayClock.vd(e.get("d", 0)), str(e.get("t", ""))], 17)
		end_card()
	_cg_gallery()


## v120 画卷：看过的关键时刻插画可在此重看
func _cg_gallery() -> void:
	var seen := ArtKit.cg_seen()
	heading("画卷（%d / %d）" % [seen.size(), ArtKit.CG_ORDER.size()])
	begin_card("", UiTheme.GOLD_DIM, "CgGallery")
	var g := choice_grid(content, 2)
	for k in ArtKit.CG_ORDER:
		var info: Array = ArtKit.CG[k]
		var ok: bool = k in seen
		var b := button(g, str(info[1]) if ok else "未解锁", func() -> void: CgShow.show_cg(self, str(k), root.theme), "cg_" + str(k))
		b.disabled = not ok
	lab(content, "每张插画在对应时刻第一次发生时展开一次；「设置 → 画风」可关掉自动展开。", 16, UiTheme.DIM)
	end_card()


## 立绘卡：左立绘、右名字与一句介绍
func _lihui_card(id: String, nm: String, intro: String) -> void:
	var t := ArtKit.lihui(id)
	if t == null:
		return
	var c := card(content, UiTheme.GOLD_DIM, "Lihui_" + id)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	c.add_child(h)
	var tr := TextureRect.new()
	tr.name = "LihuiImage"
	tr.texture = t
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.custom_minimum_size = Vector2(170, 280)
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(tr)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_child(v)
	lab(v, nm, 22, UiTheme.GOLD)
	lab(v, intro, 17, UiTheme.TEXT)


func save_page() -> void:
	heading("存档 · 本地保存与旧版 JSON 互通")
	begin_card("当前进度", UiTheme.GOLD_DIM, "SaveNowCard", [], "records")
	lab(content, "每 30 秒自动保存；导入会替换当前进度。请先复制导出内容备份。此处不包含云端 AI 密钥。", 17, UiTheme.DIM)
	action("立即保存","save")
	end_card()
	begin_card("文本存档（与旧版 JSON 互通）", UiTheme.GOLD_DIM, "SaveJsonCard", [], "contract")
	import_box=TextEdit.new()
	import_box.name="save_json"
	import_box.custom_minimum_size.y=320
	import_box.wrap_mode=TextEdit.LINE_WRAPPING_BOUNDARY
	content.add_child(import_box)
	button(content,"生成当前存档到文本框",func():import_box.text=runtime.export_game(),"export_json")
	button(content,"复制文本框",func():DisplayServer.clipboard_set(import_box.text);status.text="已复制存档，请妥善保管。","copy_json")
	button(content,"从剪贴板粘贴",func():import_box.text=DisplayServer.clipboard_get(),"paste_json")
	button(content,"导入文本框存档",func():
		var raw:=import_box.text
		pending=func():
			team.clear()
			execute("import",{"text":raw})
		confirmation.dialog_text="确认载入此存档并替换当前进度？请先导出备份。"
		_popup(confirmation,Vector2i(520,220))
	,"import_json")
	end_card()
	heading("多存档位（槽1 = 当前进度，每30秒自动保存）")
	for n in range(1, SaveData.SLOT_N + 1):
		var info := SaveData.slot_info(n)
		var desc := "空"
		if info.get("corrupt", false):
			desc = "损坏（可先导出到文本框再删除）"
		elif not info.is_empty():
			desc = "第 %d 日 · 弟子 %d · 等级 %d" % [DayClock.vd(info["day"]), int(info["disc"]), int(info["level"])]
		begin_card("槽%d" % n, UiTheme.GOLD if n == 1 else UiTheme.GOLD_DIM, "Slot_" + str(n), [["当前", UiTheme.JADE]] if n == 1 else ([["损坏", UiTheme.ACCENT_EVENT]] if info.get("corrupt", false) else []), "build")
		lab(content, "槽%d · %s" % [n, desc], 18, UiTheme.DIM)
		var row := choice_grid(content, 2)
		button(row, "存入", _slot_save.bind(n), "slot_save%d" % n)
		button(row, "读取", _slot_load.bind(n), "slot_load%d" % n)
		button(row, "导出到文本框", _slot_export.bind(n), "slot_export%d" % n)
		if n > 1:
			UiTheme.danger(button(row, "删除", _slot_del.bind(n), "slot_del%d" % n))
		end_card()
	heading("重置")
	begin_card("重置存档", UiTheme.ACCENT_EVENT, "ResetCard", [["不可撤销", UiTheme.ACCENT_EVENT]], "records")
	lab(content, "清空当前进度，从一座新宗门重新开始。只覆盖槽1，其他存档位保留；建议先导出备份。", 17, UiTheme.DIM)
	var rb := button(content, "重置存档", func():
		pending = func():
			team.clear()
			execute("reset", {})
		confirmation.dialog_text = "确认清空当前进度、重开新宗门？此操作不可撤销，其他存档位不受影响。"
		_popup(confirmation, Vector2i(520, 220))
	, "reset_save")
	UiTheme.danger(rb)
	end_card()
	heading("导出与分享（不申请任何存储权限）")
	lab(content, "安卓：系统分享 / 保存到「下载」（MediaStore，API29+）；桌面：剪贴板 / 导出到文件。", 17, UiTheme.DIM)
	button(content, "分享当前存档", _share_current, "share_save")
	button(content, "保存当前存档到下载", _save_downloads, "save_dl")
	if OS.get_name() != "Android":
		button(content, "导出到文件…", _export_file_dialog, "export_file")

func _slot_save(n: int) -> void:
	if n <= 1:
		status.text = "已保存到槽1（主存档）" if runtime.save_game() else "保存失败"
	else:
		status.text = ("已存入槽%d" % n) if SaveData.slot_write(n, runtime.export_game()) else ("槽%d写入失败" % n)
	render()

func _slot_load(n: int) -> void:
	if SaveData.slot_read(n).is_empty():
		status.text = "槽%d为空" % n
		return
	pending = func():
		runtime.save_game()
		team.clear()
		execute("import", {"text": SaveData.slot_read(n)})
	confirmation.dialog_text = "读取槽%d？当前进度会先保存到槽1，再以槽%d内容继续。" % [n, n]
	_popup(confirmation,Vector2i(560, 220))

func _slot_export(n: int) -> void:
	var raw := SaveData.slot_read(n)
	if raw.is_empty():
		status.text = "槽%d为空" % n
		return
	import_box.text = raw
	status.text = "槽%d已导出到文本框" % n

func _slot_del(n: int) -> void:
	if n <= 1:
		return
	pending = func():
		SaveData.slot_clear(n)
		render()
	confirmation.dialog_text = "删除槽%d？不可恢复。" % n
	_popup(confirmation,Vector2i(480, 200))

func _share_current() -> void:
	var r := ShareKit.share("浮空仙门存档", runtime.export_game())
	if not bool(r.get("ok", false)):
		status.text = str(r.get("err", "分享失败"))
	elif str(r.get("how", "")) == "intent":
		status.text = "已调起系统分享"
	else:
		status.text = "已复制到剪贴板（系统分享不可用，已降级）"

func _save_downloads() -> void:
	var fname := "浮空仙门-存档-%s.json" % Time.get_date_string_from_system()
	var r := ShareKit.save_downloads(fname, runtime.export_game())
	status.text = ("已保存到下载：" + fname) if bool(r.get("ok", false)) else str(r.get("err", "保存失败"))

var _file_dialog: FileDialog

func _export_file_dialog() -> void:
	if _file_dialog == null:
		_file_dialog = FileDialog.new()
		_file_dialog.file_mode = FileDialog.FILE_MODE_SAVE_FILE
		_file_dialog.access = FileDialog.ACCESS_FILESYSTEM
		_file_dialog.filters = PackedStringArray(["*.json ; JSON 存档"])
		_file_dialog.file_selected.connect(_on_export_file)
		root.add_child(_file_dialog)
	_file_dialog.current_file = "浮空仙门-存档.json"
	_file_dialog.popup_centered_ratio(0.75)

func _on_export_file(path: String) -> void:
	var r := ShareKit.save_file(path, runtime.export_game())
	status.text = ("已写入 " + path) if bool(r.get("ok", false)) else str(r.get("err", "写入失败"))

func _apply_font_now() -> void:
	if not _font_pending:
		return
	_font_pending = false
	apply_settings(page == "settings")


func apply_settings(refresh := true) -> void:
	if root != null and root.theme != null:
		root.theme.default_font_size = int(round(22.0 * AppSettings.get_f("font_scale")))
		var cb: bool = AppSettings.get_b("colorblind")
		root.theme.set_color("font_color", "Label", Color("ffffff") if cb else Color("e9e4d4"))
		root.theme.set_color("font_color", "Button", Color("ffffff") if cb else Color("e9e4d4"))
	var vp := get_viewport()
	if vp != null:
		var q: String = AppSettings.get_s("quality")
		vp.msaa_2d = Viewport.MSAA_DISABLED if q == "low" else (Viewport.MSAA_2X if q == "medium" else Viewport.MSAA_4X)
	if refresh:
		render()


func _ok_color() -> Color:
	return Color("8ecbff") if AppSettings.get_b("colorblind") else Color("abd7b4")


func _bad_color() -> Color:
	return Color("ffb26b") if AppSettings.get_b("colorblind") else Color("edba8c")


const WHATS_NEW := """9.3.0 重制 M4 减负（二）
· 精致档草丛：近处仍是实拍草丛，远处换成细叶草
· 小山石、灌木不再投影子；大石、松、树、殿宇照旧
· 精致档每帧面数再降约四成（实机帧率待测）

9.2.0 重制 M4 压力测试后的减负
· 云下村子只画看得见的屋子，原先藏起来的旧屋、废墟不再白算
· 山石、灌木离远了自动换简模，近处和原来一样
· 精致档每帧面数约减一半，流畅档约减六成（实机帧率待测）

9.1.0 重制 M4 灵兽
· 白天不时有仙鹤从云外飞来，落在主峰空地上走动、啄食、引颈，弟子走近就振翅飞走；夜里不来
· 两只月白灵鹿在主峰空地上漫步吃草，绕开殿宇、不出岛，弟子走近会让开；夜里毛色微微发亮
· 守山战里妖兽扑咬前，地上先亮一圈红光预警
· 都是景致，不能点、不给奖励

9.0.0 重制 M4 动作衔接
· 端东西走路的步频按它自己的步幅配，脚不再往后滑
· 访客走路步频和走速对上（以前步子慢、人在飘）
· 走路转弯转得更干脆，边走边拧身的时间短了，支撑脚少打滑

8.99.0 重制 M4 人物：访客换真人
· 来山门拜访的客人换成和弟子同款的真人模型，走路、候着都是真动画，衣服按来客的颜色染，一眼和本门弟子分开
· 设置里勾了"简化弟子模型"时，访客也一起用简模

8.98.0 重制 M4 人物：访客不再是巨人
· 来山门拜访的客人原来比弟子高出一半，站在大殿前像巨人，现在缩到和弟子一样高
· 外门弟子的素衣调浅一点，不再一整块深色

8.97.0 重制 M4 人物：远看认得出、近看见得到脸
· 默认镜距下人物轮廓提亮一圈、衣色略提，草地上能认出人；拉近后不变
· 闲站的弟子不再蹲着把头埋到胸前（近看只见头顶），改成站着掐诀
· 黑发少泛灰光，不再像戴了头盔

8.96.0 重制 M4 人物第一步：身份层次
· 外门弟子换成深一档的素色道袍，不佩剑，远看就和内门、真传的白袍分开
· 内门弟子腰间都挂玉佩；真传弟子都佩剑，头顶加一顶小金冠
· 三位长老也戴金冠，右手执拂尘
· 修正：新人物模型上还叠着旧发髻 / 步摇，女弟子的步摇悬在头外，现在不再叠加

8.95.0 重制 M3 其余五套岛屿主题：
· 山岩岛：崖边立起层叠石峰
· 竹翠岛：崖肩再加一圈竹丛，岛上飘竹叶
· 花海岛：岛上局部落英
· 湖泽岛：水岸芦苇，低空一层薄雾
· 金秋岛：外沿种金黄银杏，岛上飘落叶
· 飘落效果流畅档不开；地貌编号、峰名、加成都没动

8.94.0 重制 M3 岛屿主题试点：
· 丹霞岛：崖边红岩阶地，外沿改种红叶枫，岛上不再长湿地羊齿丛
· 霜雪岛：崖口挂冰棱，岛上飘细雪（流畅档不飘），积雪地只零星露草，不种樱树
· 其他岛不变；地貌编号、峰名、加成都没动

8.93.0 重制 M3 瀑布：
· 主峰瀑布从崖口向外抛出再垂落，水帘更宽，两侧加岩边细流，崖口和半空有水雾，下段淡入云海

8.92.0 重制 M3 光照：
· 入夜后各建筑的窗纸亮起暖光，天亮自动熄
· 夜里环境光偏冷月色，暖色只留给窗光和灯

8.91.0 重制（续）：
· 其余十种建筑全部换成自制三款：钟楼、灵官殿、传功殿、功德堂、执法堂、祖师堂、灵兽园、洞府、灵石矿、山门，每款三档

8.90.0 重制（续）：
· 藏经阁改为自制三款（重楼、书院、八角经塔），演武场改为自制三款（木桩场、石台演武、射圃），各三档

8.89.0 重制（续）：
· 炼丹房改为自制三款（丹房小院、六角丹亭、崖下丹窟），炼器房改为自制三款（锻坊、铸剑台、山壁炉坊），各三档

8.88.0 重制（续）：
· 坊市改为自制三款（街口集市、临街茶楼、货栈），按编号轮换，每款三档

8.87.0 重制样板（续）：
· 建造、搬迁时的虚影和落成后的建筑是同一个模型（原来实景建筑的虚影是另一种方块模型）
· 樱树、灵木脚下添草丛和半埋小石
· 正午环境光压低一点，屋顶和阴影更分明
· 弟子舍改为自制三款（一进小院、林间木舍、石基廊屋），按编号轮换，每款三档随等级加建

8.85.0 重制样板（M1–M3 第一批）：
· 主殿重做：青石台基、五开间柱网、隔扇门窗、青黑瓦；中阶两重屋顶加石栏，高阶三层台基加东西侧廊；建造预览与落成同一模型
· 主殿不再压一整块方石板，改为门前石道，门口舒展、往外收窄转折；殿前加一对引路石灯
· 岛沿添老松抓崖，主殿正前方留出看云海的空当
· 新溪流：泉眼经草地流到崖口接瀑布；在溪上盖房会自动改道
· 草地黄绿噪点压低，屋瓦木柱更显

8.84.0 重制样板第一步（主峰）：
· 浮岛崖壁分层：土沿、岩肩、岩缝、内收底岩；凹岸、内孔、分离小岛的崖壁不再翻面露空
· 进宗门的默认镜头按主殿位置和屏幕比例取景，主殿更大更清楚

8.83.0 存档（云端安卓机实测后修）：
· 读档时如果主存档坏了、用了备份，现在会弹窗告诉你（原来提示从没显示），也记进错误日志
· 帧率很低时自动存档原来要好几分钟才存一次，现在至少每 30 秒存一次

8.82.0 执事代管（事务页，默认全关）：
· 律令自动发动：灵机满时按当前律令发动
· 自动晋升弟子：付完费用后灵石、灵丹不低于储备线才晋升（默认灵石 1000、灵丹 20，可调）
· 丹方自动切换：灵丹满了换聚灵炼丹，回落一半换回
· 只在游戏开着时代管，每次动作记进编年史；顶栏显示「代管中」，点它直达开关

8.81.0 稳定性：
· 主存档变成空文件或损坏时，会自动从备份恢复并告诉你用的是哪份备份、几时的进度（原来空文件会直接开新局）
· 写存档更稳：写坏了不会覆盖好存档，坏文件也不会挤掉好备份
· 拖音量、字体滑条更顺，停手后才保存；拖字体滑条不再中途失灵
· 手指按下时的查找只看界面，省一点耗时

8.80.0 美术：
· 宗门与九州之间切换时，云海涌过来盖住再散开
· 开宗、境界突破、渡劫、兽潮、魔劫、秘境、天骄大比、飞升天门，第一次发生时展开一张插画（展开时暂停，点按继续）；记录页「画卷」可重看，设置里可关
· 交谈时显示人物立绘（长老、胡三娘、八方首领），点长老或首领的人物卡有头像
· 弟子头像、启动图换新

8.79.0 妖兽重做：
· 守山之战的妖兽换成会动的新模型：狼妖、火鸦（2 阶起）、石甲兽（3 阶起）混编来袭
· 妖王按宗门阶数换样：赤焰狼（1～2 阶）、山魈（3～4 阶）、石甲兽王（5 阶起）
· 妖兽袭山的黑蛟换成会游动的蛟龙
· 只换模样和动作，血量、速度、伤害都没变
· 离线收益数字不再出现一长串小数

8.78.0（手机实测后的小修）：
· 宗门大殿建好后，底部卡片写「已建」，不再显示「免费」
· 关面板、换页、点声音按钮时收起软键盘（原来去过天机页后点声音会弹键盘）

8.77.0 手机触控修复（云端安卓按真实手指复测）：
· 下拉框（画质、帧率、丹方、律令等）点开后选项点不动、也关不掉：已修好
· 面板内容现在能用手指上下滑动（滑动时不会误点到按钮）；音量、字体大小旁加了「减 / 加」按钮
· 顶部时辰点一下可打开祈福页（原来手机上点不动）
· 宗门大殿升级改为消耗灵石、灵木（原来一路免费到满级）
· 大殿等唯一建筑已建时，营造页不再给「摆放」按钮
· 九州地图的州名不再被右侧按钮挡住；雨夜画面压暗，不再发白
· 摆放中切到九州导致摆放条卡死、性能浮窗出屏、开宗须知反复弹出（8.76.0 已修）"""


## v103：州中人物（凡人四方势力的掌事、路过的武者、驻在此州的修士），各有性格与对本宗的好感；可当面交谈
func realm_people_card(r: int) -> void:
	if runtime.realms == null:
		return
	var R: Realms = runtime.realms
	var people: Array = R.npcs_in(r)
	if people.is_empty():
		return
	begin_card("州中人物 · " + str(runtime.world.defs["REG"][r]["name"]), UiTheme.JADE, "RealmPeople", [["凡人武者与修士", UiTheme.GOLD_DIM]], "ally")
	var pw: Dictionary = R.st()["pw"].get(str(r), {})
	var orgs: Array = []
	for k in ["gov", "wu", "biao", "shang"]:
		if pw.has(k):
			orgs.append("%s 势%d" % [str(pw[k]["org"]), int(pw[k]["pow"])])
	lab(content, "　".join(PackedStringArray(orgs)), 16, UiTheme.DIM)
	var pdl := float((R.st().get("popd", {}) as Dictionary).get(str(r), 0.0))
	lab(content, "人口 %.1f 万（昨日 %s%.1f 万）· 九州合计 %.0f 万" % [R.pop(r), "+" if pdl >= 0.0 else "-", absf(pdl), R.total_pop()], 17, UiTheme.TEXT)
	lab(content, "乡野：" + R.town_word(r), 16, UiTheme.DIM)
	var rc: Dictionary = R.relief_cost()
	var rwhy: String = R.relief_block(r)
	action("赈济重建 · 灵石%d 木%d%s" % [int(rc["stone"]), int(rc["wood"]), "" if rwhy == "" else "（" + rwhy + "）"], "relief", {"r": r}, rwhy == "")
	var plv: int = R.palace_lvl(r)
	if WorldCore.is_player(runtime.world.W["regions"][r]["own"]) or plv > 0:
		if plv >= Realms.PALACE_MAX:
			lab(content, "州仙宫三级：每日声望 +30，本州供奉 +150%", 16, UiTheme.TEXT)
		else:
			var pc: Dictionary = Realms.PALACE_COST[plv + 1]
			var pwhy: String = R.palace_block(r)
			action("修州仙宫 %d 级 · 灵石%d 木%d 丹%d%s" % [plv + 1, int(pc["stone"]), int(pc["wood"]), int(pc["pill"]), "" if pwhy == "" else "（" + pwhy + "）"], "palace", {"r": r}, pwhy == "", "确认修建？每级每日声望 +10、本州供奉 +50%、村镇更兴旺。")
	# v111：飞升弟子下界开分宗
	if bool(runtime.state["ascended"]) and not bool(runtime.world.defs["REG"][r].get("home", false)):
		var blv: int = R.branch_lvl(r)
		if blv > 0:
			var bb: Dictionary = R.branches()[str(r)]
			lab(content, "浮空仙门分宗 %d 级 · 宗主 %s · 每日供奉 %d 灵石、修缮村舍%s" % [blv, str(bb["lead"]), int(round(120.0 * blv * R.pop_k(r))), "、繁荣 +1" if blv >= 2 else ""], 16, UiTheme.GOLD)
			if blv < Realms.FZ_MAX_LV:
				var uw: String = R.branch_up_block(r)
				action("扩建分宗至 %d 级 · %s%s" % [blv + 1, cost_text(Realms.FZ_COST[blv + 1]), "" if uw == "" else "（" + uw + "）"], "branch_up", {"r": r}, uw == "")
		else:
			var fw: String = R.branch_block(r)
			action("遣弟子下界开分宗 · %s%s" % [cost_text(Realms.FZ_COST[1]), "" if fw == "" else "（" + fw + "）"], "branch", {"r": r}, fw == "", "将派出一名境界最高的在宗弟子常驻此州做分宗宗主（离开本宗）。分宗每日供奉灵石、修缮村舍、每 12 日荐一名门徒，魔劫来袭时损毁减半、镇压胜算更高。确认？")
	if WorldCore.is_player(runtime.world.W["regions"][r]["own"]):
		var t: Dictionary = R.tribute_of(r)
		if bool(t["unrest"]):
			lab(content, "凡间供奉：四方离心，拒交供奉，州中繁荣日减（多帮他们除妖、调停可挽回）", 17, UiTheme.SEAL)
		else:
			lab(content, "凡间供奉：每日 %d 灵石（人口越多、势越强、对本宗越亲近越多）· 昨日九州合计 %d" % [int(t["stone"]), int(R.st().get("trib", 0))], 17, UiTheme.GOLD)
	else:
		lab(content, "凡间供奉：此州归入本宗后，四方按势力与好感每日供奉灵石", 16, UiTheme.DIM)
	for n in people:
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 8)
		content.add_child(h)
		var cls := {"凡": "凡人", "武": "武者", "修": "修士"}.get(str(n["cls"]), "凡人") as String
		var l := lab(h, "%s · %s\n性格%s · 好感 %d" % [cls, plain(R.full_name(n)), Realms.traits_text(n), int(n["fav"])], 17)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var id := str(n["id"])
		var b := button(h, "交谈", func(): talk_target = id; open_page("talk"), "talk_" + id)
		b.custom_minimum_size = Vector2(88, 0)
	var news: Array = (R.st()["log"] as Array).filter(func(e): return int(e.get("r", -1)) == r)
	if not news.is_empty():
		lab(content, "江湖近闻", 17, UiTheme.GOLD_DIM)
		for e in news.slice(-4):
			lab(content, "· " + plain(str(e["t"])), 16, UiTheme.DIM)
	end_card()


## v117：滑条旁加「减 / 加」按钮（手机上滑条不好拖），数值标签随改随变
func _stepper(title_txt: String, key: String, lo: float, hi: float, step: float, after: Callable) -> Label:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	content.add_child(row)
	var lb := Label.new()
	lb.text = "%s（%d%%）" % [title_txt, int(round(AppSettings.get_f(key) * 100.0))]
	lb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(lb)
	for d in [-1, 1]:
		var b := Button.new()
		b.text = "减" if d < 0 else "加"
		b.name = key + ("_dec" if d < 0 else "_inc")
		b.custom_minimum_size = Vector2(88, UiTheme.TAP)
		var dd: int = d
		b.pressed.connect(func() -> void:
			var v := clampf(snappedf(AppSettings.get_f(key) + step * dd, 0.01), lo, hi)
			AppSettings.setv(key, v)
			after.call()
			if is_instance_valid(lb):
				lb.text = "%s（%d%%）" % [title_txt, int(round(v * 100.0))]
			for sl in content.find_children("*", "HSlider", true, false):
				if (sl as HSlider).has_meta("key") and str((sl as HSlider).get_meta("key")) == key:
					(sl as HSlider).set_value_no_signal(v))
		row.add_child(b)
	return lb


func settings_page() -> void:
	heading("设置")
	lab(content, "独立保存在 settings.json，与存档互不影响。", 17, UiTheme.DIM)
	begin_card("声音与振动", UiTheme.GOLD_DIM, "SoundCard")
	var vol_lb := _stepper("音量", "volume", 0.0, 1.0, 0.1, func() -> void: AudioKit.refresh())
	var vol := HSlider.new()
	vol.min_value = 0.0
	vol.max_value = 1.0
	vol.step = 0.05
	vol.value = AppSettings.get_f("volume")
	vol.set_meta("key", "volume")
	vol.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vol.custom_minimum_size = Vector2(0, 36)
	vol.value_changed.connect(func(v: float) -> void:
		AppSettings.setv("volume", v, false)   # 即时试听，停手后合并写盘
		AudioKit.refresh()
		if is_instance_valid(vol_lb):
			vol_lb.text = "音量（%d%%）" % int(round(v * 100.0)))
	content.add_child(vol)
	var mute := CheckBox.new()
	mute.text = "静音（BGM + 提示音）"
	mute.button_pressed = AppSettings.get_b("muted")
	mute.toggled.connect(func(on: bool): AppSettings.setv("muted", on); AudioKit.refresh())
	content.add_child(mute)
	var vib := CheckBox.new()
	vib.text = "振动反馈（成就解锁时）"
	vib.button_pressed = AppSettings.get_b("vibrate")
	vib.toggled.connect(func(on: bool): AppSettings.setv("vibrate", on))
	content.add_child(vib)
	button(content, "试听提示音", func(): status.text = "已播放提示音" if AudioKit.sfx("ach") else "提示音素材缺失", "sfx_preview")
	end_card()
	begin_card("画面与性能", UiTheme.GOLD_DIM, "GfxCard")
	label("画质（帧率偏低时自动降档）")
	var q := OptionButton.new()
	for qt in ["流畅（无阴影 · 3D 0.75 倍）", "均衡（软阴影 + 2× 抗锯齿 · 原生分辨率）", "精致（4× 抗锯齿 + 泛光 · 原生分辨率）"]:
		q.add_item(qt)
	q.selected = maxi(0, AppSettings.QUALITIES.find(AppSettings.get_s("quality")))
	q.item_selected.connect(func(i: int): AppSettings.setv("quality", AppSettings.QUALITIES[mini(i, AppSettings.QUALITIES.size() - 1)]); apply_settings())
	content.add_child(q)
	label("帧率上限（高刷屏封顶可减少发热降频）")
	var fpsb := OptionButton.new()
	fpsb.name = "fps_cap"
	for ft in ["30 帧（省电）", "60 帧"]:
		fpsb.add_item(ft)
	fpsb.selected = 0 if AppSettings.fps_cap() == 30 else 1
	fpsb.item_selected.connect(func(i: int): AppSettings.setv("fps", 30 if i == 0 else 60); Engine.max_fps = AppSettings.engine_fps())
	content.add_child(fpsb)
	var phb := CheckBox.new()
	phb.name = "perf_hud"
	phb.text = "显示性能浮窗（帧率 / 绘制次数，测卡顿用）"
	phb.button_pressed = AppSettings.get_b("perf_hud")
	phb.toggled.connect(func(on: bool): AppSettings.setv("perf_hud", on))
	content.add_child(phb)
	var qcb := CheckBox.new()
	qcb.name = "qchars"
	qcb.text = "简化弟子模型（画面异常或卡顿时可试）"
	qcb.button_pressed = AppSettings.get_b("qchars")
	qcb.toggled.connect(func(on: bool) -> void:
		AppSettings.setv("qchars", on)
		if not is_map:
			scene_requested.emit("sect"))
	content.add_child(qcb)
	end_card()
	begin_card("画风", UiTheme.GOLD_DIM, "StyleCard")
	label("整体滤镜（经典最省电；水墨 / 青绿山水 / 暖金多一次全屏处理）")
	var sto := OptionButton.new()
	sto.name = "style_opt"
	for i in PostFx.STYLE_NAMES.size():
		sto.add_item(PostFx.STYLE_NAMES[i])
	sto.selected = PostFx.style_index(AppSettings.get_s("style"))
	sto.item_selected.connect(func(i: int): AppSettings.setv("style", PostFx.STYLES[clampi(i, 0, PostFx.STYLES.size() - 1)]); status.text = "画风：" + PostFx.STYLE_NAMES[clampi(i, 0, PostFx.STYLE_NAMES.size() - 1)])
	content.add_child(sto)
	var shk := CheckBox.new()
	shk.name = "shake_cb"
	shk.text = "震屏与冲击波（天劫、妖王、灵潮时）"
	shk.button_pressed = AppSettings.get_b("shake")
	shk.toggled.connect(func(on: bool): AppSettings.setv("shake", on))
	content.add_child(shk)
	var cgb := CheckBox.new()
	cgb.name = "cg_cb"
	cgb.text = "关键时刻插画（开宗、突破、兽潮、魔劫等第一次发生时展开）"
	cgb.button_pressed = AppSettings.get_b("cg_on")
	cgb.toggled.connect(func(on: bool): AppSettings.setv("cg_on", on))
	content.add_child(cgb)
	end_card()
	begin_card("阅读", UiTheme.GOLD_DIM, "ReadCard")
	var fs_lb := _stepper("字体大小", "font_scale", 0.85, 1.3, 0.05, func() -> void: apply_settings())
	var fs := HSlider.new()
	fs.min_value = 0.85
	fs.max_value = 1.3
	fs.step = 0.05
	fs.value = AppSettings.get_f("font_scale")
	fs.set_meta("key", "font_scale")
	fs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fs.custom_minimum_size = Vector2(0, 36)
	fs.value_changed.connect(func(v: float) -> void:
		AppSettings.setv("font_scale", v, false)
		if is_instance_valid(fs_lb):
			fs_lb.text = "字体大小（%d%%）" % int(round(v * 100.0))
		_font_pending = true
		_font_at = Time.get_ticks_msec())
	content.add_child(fs)
	var cbx := CheckBox.new()
	cbx.text = "色弱友好配色（高对比白字 + 蓝/橙状态色）"
	cbx.button_pressed = AppSettings.get_b("colorblind")
	cbx.toggled.connect(func(on: bool): AppSettings.setv("colorblind", on); apply_settings())
	content.add_child(cbx)
	end_card()
	begin_card("错误日志", UiTheme.GOLD_DIM, "LogCard", [["%d 条 / 上限 %d" % [ErrorLog.size(), ErrorLog.CAP], UiTheme.DIM]])
	begin_grid(2)
	button(content, "一键复制日志", func(): DisplayServer.clipboard_set(ErrorLog.full_text()); status.text = "日志已复制（%d 条）" % ErrorLog.size(), "copy_errlog")
	button(content, "清空日志", func(): ErrorLog.clear(); render(), "clear_errlog")
	end_card()
	if ErrorLog.size() == 0:
		label("暂无错误记录。")
	else:
		label("摘要（重复的合并，脚本自检排前面）：")
		label(ErrorLog.summary(30))
	end_card()
	begin_card("本版更新 8.20.0", UiTheme.GOLD_DIM, "WhatsNewCard")
	lab(content, WHATS_NEW, 17, UiTheme.TEXT)
	end_card()
	begin_card("隐私政策与用户协议", UiTheme.GOLD_DIM, "PrivacyCard")
	lab(content, PRIVACY, 17, UiTheme.TEXT)
	button(content, "再看一遍新手引导", open_page.bind("guide"), "reopen_guide")
	end_card()
	begin_card("关于 · 音频署名", UiTheme.GOLD_DIM, "AboutCard")
	label(FileAccess.get_file_as_string("res://audio/CREDITS.txt") if FileAccess.file_exists("res://audio/CREDITS.txt") else "（署名文件缺失）")
	end_card()
	begin_card("关于 · 模型与贴图署名", UiTheme.GOLD_DIM, "ModelCreditsCard")
	label(FileAccess.get_file_as_string("res://models/CREDITS.txt") if FileAccess.file_exists("res://models/CREDITS.txt") else "（署名文件缺失）")
	end_card()


func preview_contract(f:int)->void:
	var offer:=runtime.world.contract_offer(f)
	pending=execute.bind("contract",{"offer":offer})
	confirmation.dialog_text="每%s交付%s×%d → %d灵石，为期%s。违约会损失好感25、声望40。签订？" % [DayClock.dur(float(offer["every"]), ""),runtime.world.defs["GOODS"][offer["good"]]["n"],offer["qty"],offer["pay"],DayClock.dur(float(offer["days"]), "")]
	_popup(confirmation,Vector2i(560,260))

## 任务9：弹窗统一规则——最大高度 = 视口 − 安全区 − 边距；超出部分由内容区自己滚动。
const POPUP_MARGIN := 24

## 画布尺寸：基准 720×1280（横屏 1280×720），stretch aspect=expand 时较长的一边按屏幕比例延伸
## （例如 20:9 的手机竖屏为 720×1600）。HUD 和弹窗都按这个尺寸排版，底栏才贴到屏幕底部。
func design_size() -> Vector2i:
	var window := get_tree().root
	var px: Vector2i = window.size
	return GameUI.canvas_for(px)


static func canvas_for(px: Vector2i, land := -1) -> Vector2i:
	var is_land := px.x > px.y if land < 0 else land == 1
	var base := Vector2i(1280, 720) if is_land else Vector2i(720, 1280)
	if px.x <= 0 or px.y <= 0:
		return base
	var k := minf(float(px.x) / float(base.x), float(px.y) / float(base.y))
	return Vector2i(maxi(base.x, roundi(float(px.x) / k)), maxi(base.y, roundi(float(px.y) / k)))


## 安全区在设计分辨率下的四边内缩：x=左 y=上 z=右 w=下。
func safe_insets() -> Vector4:
	var window := get_tree().root
	var px: Vector2i = window.size
	if px.x <= 0 or px.y <= 0:
		return Vector4.ZERO
	var sa: Rect2i = DisplayServer.get_display_safe_area()
	var scr: Vector2i = DisplayServer.window_get_size()
	if sa.size.x <= 0 or sa.size.y <= 0 or scr.x <= 0 or scr.y <= 0:
		return Vector4.ZERO
	var d := design_size()
	var kx: float = float(d.x) / float(scr.x)
	var ky: float = float(d.y) / float(scr.y)
	return Vector4(maxf(0.0, sa.position.x * kx), maxf(0.0, sa.position.y * ky),
		maxf(0.0, (scr.x - sa.end.x) * kx), maxf(0.0, (scr.y - sa.end.y) * ky))


func max_popup_size() -> Vector2i:
	var d := design_size()
	var si := safe_insets()
	return Vector2i(int(d.x - si.x - si.z - 2 * POPUP_MARGIN), int(d.y - si.y - si.w - 2 * POPUP_MARGIN))


func fit_size(want: Vector2i) -> Vector2i:
	var m := max_popup_size()
	return Vector2i(mini(want.x, m.x), mini(want.y, m.y))


func _popup(dlg: Window, want: Vector2i) -> void:
	var sz := fit_size(want)
	dlg.max_size = max_popup_size()
	if dlg.has_meta("summary_scroll"):
		var sc: ScrollContainer = dlg.get_meta("summary_scroll")
		# 内容区高度 = 弹窗高度 − 标题栏 − 按钮行（约 150）
		sc.custom_minimum_size = Vector2(maxi(240, sz.x - 60), clampi(sz.y - 150, 100, 460))
	dlg.min_size = Vector2i(mini(300, sz.x), 0)
	dlg.popup_centered(sz)


func choice_grid(parent: Node = null, cols := 0) -> GridContainer:
	var g := GridContainer.new()
	g.columns = cols if cols > 0 else (2 if design_size().x > design_size().y else 1)
	g.add_theme_constant_override("h_separation", 8)
	g.add_theme_constant_override("v_separation", 8)
	g.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	(parent if parent != null else content).add_child(g)
	return g


# ---------------------------------------------------------------- v39 卡片 ----
func card(parent: Node = null, accent := UiTheme.GOLD_DIM, key := "") -> VBoxContainer:
	var pc := PanelContainer.new()
	pc.name = key if key != "" else "Card"
	pc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pc.add_theme_stylebox_override("panel", UiTheme.card_box(accent))
	(parent if parent != null else content).add_child(pc)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", UiTheme.GAP_S)
	pc.add_child(v)
	return v


func lab(parent: Node, text: String, size := 0, col := Color(0, 0, 0, 0)) -> Label:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if size > 0:
		l.add_theme_font_size_override("font_size", int(round(size * AppSettings.get_f("font_scale"))))
	if col.a > 0.0:
		l.add_theme_color_override("font_color", col)
	parent.add_child(l)
	return l


func chip(parent: Node, text: String, col: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.name = "Chip" + str(parent.get_child_count())
	l.add_theme_stylebox_override("normal", UiTheme.chip_box(col))
	l.add_theme_color_override("font_color", col.lightened(0.15))
	l.add_theme_font_size_override("font_size", int(round(17.0 * AppSettings.get_f("font_scale"))))
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	parent.add_child(l)
	return l


## 等级星位：实心金块 = 已达等级
func pips(parent: Node, lvl: int, mx := 5) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.name = "Pips"
	h.add_theme_constant_override("separation", 4)
	h.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	for i in mx:
		var p := Panel.new()
		p.custom_minimum_size = Vector2(14, 14)
		p.add_theme_stylebox_override("panel", UiTheme.box(UiTheme.GOLD if i < lvl else Color(0, 0, 0, 0.3), UiTheme.GOLD_DIM, 1, 3, 0, 0))
		p.mouse_filter = Control.MOUSE_FILTER_IGNORE
		h.add_child(p)
	parent.add_child(h)
	return h


## v40：把 label()/action()/choose() 等原有写法临时导向一张卡片（或卡片里的网格）
var _content_stack: Array = []


func begin_card(title: String, accent := UiTheme.GOLD_DIM, key := "", chips: Array = [], icon := "") -> VBoxContainer:
	var c := card(content, accent, key)
	if title != "":
		var h := card_head(c, title, 23, icon)
		var hl := h.get_node("HeadText") as Label
		hl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		for ch in chips:
			chip(h, str(ch[0]), ch[1])
	_content_stack.push_back(content)
	content = c
	return c


func begin_grid(cols := 2) -> GridContainer:
	var g := choice_grid(content, cols)
	_content_stack.push_back(content)
	content = g
	return g


func end_card() -> void:
	if not _content_stack.is_empty():
		content = _content_stack.pop_back()


func card_head(parent: Node, text: String, size := 23, icon := "") -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", UiTheme.GAP_S)
	parent.add_child(h)
	if icon != "" and UiTheme.icon(icon) != null:
		var ir := UiTheme.icon_rect(icon, 34)
		ir.name = "HeadIcon"
		ir.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(ir)
	var l := lab(h, text, size, UiTheme.GOLD)
	l.name = "HeadText"
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	return h


func responsive()->void:
	var window:=get_tree().root
	var physical:Vector2i=window.size
	var landscape:=physical.x>physical.y
	var target:=Vector2i(1280,720) if landscape else Vector2i(720,1280)
	if window.content_scale_size!=target:window.set_deferred("content_scale_size",target)
	var si:=safe_insets()
	if landscape:
		# 横屏：面板占右半屏（营造时左半屏露出场景），分页按钮单行横向滚动
		for b in nav.get_children(): (b as Control).custom_minimum_size=Vector2(92,UiTheme.TAP)
		sheet.anchor_left=0.5
		sheet.offset_left=8
		sheet.offset_right=-(14+si.z)
		sheet.offset_top=116+si.y
	else:
		for b in nav.get_children(): (b as Control).custom_minimum_size=Vector2(88,UiTheme.TAP)
		sheet.anchor_left=0
		sheet.offset_left=14+si.x
		sheet.offset_right=-(14+si.z)
		sheet.offset_top=150+si.y
	sheet.offset_bottom=-(16+si.w)
	if hud!=null:
		hud.layout(landscape,si)
		sheet.offset_top=hud.top_height()+8+si.y
		if not landscape and not sheet_full:
			sheet.offset_top=maxf(sheet.offset_top, round(design_size().y*0.36))
	if expand_btn!=null:
		expand_btn.visible=not landscape
		expand_btn.text="半屏" if sheet_full else "展开"
	status.offset_left=16+si.x
	status.offset_right=-(16+si.z)
	status.offset_top=-(60+si.w)

func select_build_tile(pos:Vector2i)->void:
	selected_tile=pos
	focused_building=-1
	for b in runtime.state["buildings"]:
		var size:int=runtime.sim.B[b["type"]]["s"]
		if pos.x>=b["x"] and pos.x<b["x"]+size and pos.y>=b["z"] and pos.y<b["z"]+size:
			focused_building=int(b["id"])
			break
	render()

func update_quote()->void:
	if page!="market" or not is_instance_valid(quote_label):return
	var w:=runtime.world
	quote_label.text="持有 %s %.0f · 买入 %d / 卖出 %d 灵石（当前数量 %d）" % [w.defs["GOODS"][selected_good]["n"],w.have(selected_good),w.quote(4,selected_good,quantity,false),w.quote(4,selected_good,quantity,true),quantity]


# ---------------------------------------------------------------- AI pages ----
func _on_ai_updated() -> void:
	if page == "talk": render()
func _on_ai_busy(kind: String, _label: String) -> void:
	if page == "talk" and kind == "npc": render()
func _on_ai_partial(text: String) -> void:
	if is_instance_valid(talk_reply): talk_reply.text = text
func _ai_feature_toggled(on: bool, feature: String) -> void:
	runtime.ai.cfg["on"][feature] = on
	runtime.ai.save_cfg()
func ai_page() -> void:
	var ai := runtime.ai
	heading("天机 · 云端 AI 设置")
	var info := ai.key_status()
	var has_key := bool(info.get("has", false))
	stat_strip([["qi", "云端", "已就绪" if ai.is_ready() else "未就绪"], ["contract", "Key", "已设置" if has_key else "未设置"], ["events", "推演间隔", "%d 天" % int(ai.cfg.get("every", 10))]], "AiStats")
	begin_card("状态", UiTheme.JADE if ai.is_ready() else UiTheme.OFF, "AiStatusCard", [["已就绪", UiTheme.JADE]] if ai.is_ready() else [["离线", UiTheme.OFF]], "qi")
	if runtime.ai != null: lab(content, runtime.ai.status_line(), 16, UiTheme.TEXT)
	lab(content, "密钥只保存在本机安全区域（或内存），不进存档、不进导出、不进日志。联网时只发送世界摘要与对话文本；世界规则始终由本机裁定，离线时游戏照常进行。", 16, UiTheme.DIM)
	label("状态：%s\n地址：%s\n模型：%s\nKey：%s" % [
		"已就绪" if ai.is_ready() else "未就绪（" + ai.offline_why() + "）",
		str(ai.cfg.get("base", "")) if str(ai.cfg.get("base", "")) != "" else "未填写",
		str(ai.cfg.get("model", "")) if str(ai.cfg.get("model", "")) != "" else "未填写",
		("已设置 · " + str(info.get("mask", "****")) + " · " + str(info.get("host", "")) + " · " + ("安全存储" if bool(info.get("secure", false)) else "内存存储")) if has_key else "未设置"])
	end_card()
	begin_card("服务商", UiTheme.GOLD_DIM, "AiProviderCard", [], "market")
	var pkeys: Array = AiController.PRESETS.keys()
	var pnames: Array = []
	for k in pkeys: pnames.append(str(AiController.PRESETS[k].get("n", k)))
	choose(content, pnames, pkeys.find(str(ai.cfg.get("preset", "custom"))), func(i):
		var pk: String = str(pkeys[i])
		ai.cfg["preset"] = pk
		var pd: Dictionary = AiController.PRESETS[pk]
		if str(pd.get("base", "")) != "": ai.cfg["base"] = pd["base"]
		if str(pd.get("model", "")) != "": ai.cfg["model"] = pd["model"]
		ai.save_cfg()
		status.text = "已选择 " + str(pd.get("n", pk))
		render()
	, "ai_preset")
	lab(content, "地址与模型（OpenAI 兼容 / 预设指定）", 16, UiTheme.DIM)
	ai_base_edit = LineEdit.new()
	ai_base_edit.name = "ai_base"
	ai_base_edit.text = str(ai.cfg.get("base", ""))
	ai_base_edit.placeholder_text = "https://api.example.com/v1"
	ai_base_edit.custom_minimum_size.y = 52
	content.add_child(ai_base_edit)
	ai_model_edit = LineEdit.new()
	ai_model_edit.name = "ai_model"
	ai_model_edit.text = str(ai.cfg.get("model", ""))
	ai_model_edit.placeholder_text = "模型名"
	ai_model_edit.custom_minimum_size.y = 52
	content.add_child(ai_model_edit)
	button(content, "保存地址与模型", func():
		var base := ai_base_edit.text.strip_edges()
		if not base.is_empty():
			var problem := runtime.ai_transport.url_check(base)
			if not problem.is_empty():
				status.text = "地址未保存：" + problem
				return
		ai.cfg["base"] = base
		ai.cfg["model"] = ai_model_edit.text
		ai.save_cfg()
		status.text = "已保存服务商设置"
		render()
	, "ai_save_cfg")
	end_card()
	begin_card("API Key（仅本机）", UiTheme.GOLD_DIM, "AiKeyCard", [], "contract")
	ai_key_edit = LineEdit.new()
	ai_key_edit.name = "ai_key"
	ai_key_edit.secret = true
	ai_key_edit.placeholder_text = "粘贴服务商提供的 Key"
	ai_key_edit.custom_minimum_size.y = 52
	content.add_child(ai_key_edit)
	var keyrow := choice_grid(content, 2)
	button(keyrow, "保存 Key", func():
		var base := str(ai.cfg.get("base", ""))
		if base.is_empty():
			status.text = "请先保存服务商地址"
			return
		var res := runtime.ai_transport.key_set(ai_key_edit.text, base)
		if str(res).begins_with("error:"): status.text = "未保存：" + str(res).substr(6)
		else: status.text = "Key 已保存（" + str(res) + "）"
		render()
	, "ai_key_set")
	UiTheme.danger(button(keyrow, "清除 Key", func():
		runtime.ai_transport.key_clear()
		status.text = "已清除本机 Key"
		render()
	, "ai_key_clear"))
	end_card()
	begin_card("开关与用量", UiTheme.GOLD_DIM, "AiSwitchCard", [], "settings")
	var en := CheckButton.new()
	en.name = "ai_enabled"
	en.text = "启用云端 AI（关闭时全部走离线规则）"
	en.button_pressed = bool(ai.cfg.get("enabled", false))
	en.custom_minimum_size.y = 52
	en.toggled.connect(func(on):
		ai.cfg["enabled"] = on
		ai.save_cfg()
		status.text = "云端 AI 已" + ("启用" if on else "关闭"))
	content.add_child(en)
	for feat in [["td", "天道推演"], ["npc", "NPC 对话"], ["sg", "史官"]]:
		var cb := CheckButton.new()
		cb.name = "ai_on_" + str(feat[0])
		cb.text = "允许：" + str(feat[1])
		cb.button_pressed = bool(ai.cfg.get("on", {}).get(str(feat[0]), true))
		cb.custom_minimum_size.y = 48
		cb.toggled.connect(_ai_feature_toggled.bind(str(feat[0])))
		content.add_child(cb)
	var row1 := row()
	var l1 := Label.new()
	l1.text = "推演间隔（天）"
	row1.add_child(l1)
	var sp1 := SpinBox.new()
	sp1.name = "ai_every"
	sp1.min_value = 3
	sp1.max_value = 60
	sp1.value = int(ai.cfg.get("every", 10))
	sp1.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sp1.value_changed.connect(func(v):
		ai.cfg["every"] = int(v)
		ai.save_cfg())
	row1.add_child(sp1)
	var row2 := row()
	var l2 := Label.new()
	l2.text = "超时（秒）"
	row2.add_child(l2)
	var sp2 := SpinBox.new()
	sp2.name = "ai_timeout"
	sp2.min_value = 5
	sp2.max_value = 120
	sp2.value = int(ai.cfg.get("timeout", 30))
	sp2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sp2.value_changed.connect(func(v):
		ai.cfg["timeout"] = int(v)
		ai.save_cfg())
	row2.add_child(sp2)
	var lc := CheckButton.new()
	lc.name = "ai_lowcost"
	lc.text = "省钱模式（更短摘要与更少动作）"
	lc.button_pressed = bool(ai.cfg.get("lowCost", false))
	lc.custom_minimum_size.y = 48
	lc.toggled.connect(func(on):
		ai.cfg["lowCost"] = on
		ai.save_cfg())
	content.add_child(lc)
	end_card()
	begin_card("手动执行", UiTheme.ACCENT_WORLD, "AiRunCard", [], "events")
	var runrow := choice_grid(content, 3)
	button(runrow, "测试连接", func():
		status.text = "连接测试中…"
		var r: Dictionary = await ai.test_conn()
		status.text = str(r.get("msg", "测试失败"))
		render()
	, "ai_test")
	button(runrow, "推演天道", func():
		status.text = "天道推演中…"
		var r: Dictionary = await ai.run_tiandao(true)
		if bool(r.get("busy", false)): status.text = "正在推演，请稍候"
		elif bool(r.get("stale", false)): status.text = "世界已切换，结果作废"
		elif bool(r.get("offline", false)): status.text = "离线规则天道已记下本期天机"
		elif bool(r.get("fallback", false)): status.text = "云端未回应，已用离线规则（" + str(r.get("err", "")) + "）"
		elif bool(r.get("ok", false)): status.text = str(r.get("report", {}).get("omen", "推演完成"))
		else: status.text = "推演失败：" + str(r.get("err", ""))
		render()
	, "ai_td_now")
	button(runrow, "撰写史书", func():
		status.text = "史官执笔中…"
		var r: Dictionary = await ai.run_shiguan(true)
		if bool(r.get("busy", false)): status.text = "史官正在写，请稍候"
		elif bool(r.get("stale", false)): status.text = "世界已切换，结果作废"
		elif bool(r.get("ok", false)): status.text = "《" + str(r.get("annal", {}).get("t", "")) + "》已完成"
		else: status.text = "撰写失败：" + str(r.get("err", ""))
		render()
	, "ai_sg_now")
	if not ai.busy.is_empty():
		lab(content, "进行中：" + "、".join(Array(ai.busy.values())), 16, UiTheme.GOLD)
	end_card()
	heading("最近天道报告")
	var reports: Array = runtime.world.W.get("ai", {}).get("reports", [])
	if reports.is_empty(): lab(content, "暂无报告。", 18, UiTheme.DIM)
	else:
		var view: Array = reports.slice(-5)
		view.reverse()
		for r in view:
			if not r is Dictionary: continue
			var llm := str(r.get("src", "")) == "llm"
			begin_card("第%d日 · %s" % [DayClock.vd(r.get("d", 0)), plain(str(r.get("omen", "")))], UiTheme.ACCENT_WORLD, "", [["天道", UiTheme.JADE]] if llm else [["规则", UiTheme.OFF]], "events")
			if r.get("note"): lab(content, str(r.get("note")), 17, UiTheme.DIM)
			for act in r.get("acts", []): _rec_row(true, str(act))
			for rj in r.get("rej", []):
				var hr := HBoxContainer.new()
				hr.add_theme_constant_override("separation", 8)
				content.add_child(hr)
				chip(hr, "驳回", UiTheme.ACCENT_EVENT)
				lab(hr, plain(str(rj)), 18, UiTheme.DIM)
			end_card()
	heading("最近史书")
	var annals: Array = runtime.world.W.get("ai", {}).get("annals", [])
	if annals.is_empty(): lab(content, "暂无史书。", 18, UiTheme.DIM)
	else:
		var av: Array = annals.slice(-3)
		av.reverse()
		for an in av:
			if not an is Dictionary: continue
			begin_card("《%s》" % str(an.get("t", "")), UiTheme.GOLD_DIM, "", [["第%d-%d日" % [DayClock.vd(an.get("d0", 0)), DayClock.vd(an.get("d1", 0))], UiTheme.GOLD_DIM]], "records")
			lab(content, "天道执笔" if str(an.get("src", "")) == "llm" else "史官（规则）", 15, UiTheme.DIM)
			lab(content, str(an.get("x", "")), 18)
			end_card()
const WX_NAMES := {"clear": "晴", "mist": "薄雾", "rain": "灵雨", "snow": "飞雪", "storm": "雷暴"}
const WX_FX := {"clear": "无加成", "mist": "秘境收获 +30%", "rain": "灵气产出 +50%", "snow": "修炼速度 +20%", "storm": "突破成功率 +6%"}
## 祈天：点顶部天象或事务页进入（对照 three.js prayUI）
func pray_page() -> void:
	var s := runtime.state
	var wx := str(s["wx"])
	heading("天象 · 祈天")
	stat_strip([["qi", "当前天象", str(WX_NAMES.get(wx, wx))], ["events", "剩余", ("%d 秒" % int(s["wxT"])) if float(s["wxT"]) > 0.0 else "自然轮转"], ["stone", "灵石", str(int(s["res"]["stone"]))]], "PrayStats")
	lab(content, "当前「%s」：%s。以天道之名改换天象，持续约 150 秒，花费随宗门等级提高。" % [WX_NAMES.get(wx, wx), WX_FX.get(wx, "")], 17, UiTheme.DIM)
	for o in GameCommands.PRAY_OPTS:
		var cost: Array = commands.pray_cost(o)
		var ok := int(s["res"]["stone"]) >= int(cost[0]) and int(s["res"]["pill"]) >= int(cost[1])
		var tags: Array = [["当前", UiTheme.JADE]] if str(o["id"]) == wx else []
		begin_card(str(o["nm"]) + " · " + str(o["wx"]), UiTheme.GOLD if ok else UiTheme.OFF, "Pray_" + str(o["id"]), tags, "qi")
		lab(content, str(o["fx"]), 18, UiTheme.GOLD)
		action("祈天 · %d 灵石%s" % [cost[0], (" + %d 灵丹" % cost[1]) if int(cost[1]) > 0 else ""], "pray", {"w": o["id"]}, ok)
		end_card()
## 交谈气泡：宗主靠右，对方靠左
func _bubble(text: String, mine: bool) -> void:
	var h := HBoxContainer.new()
	h.name = "Bubble"
	content.add_child(h)
	if mine:
		var sp := Control.new()
		sp.custom_minimum_size.x = 60
		h.add_child(sp)
	var c := card(h, UiTheme.GOLD if mine else UiTheme.JADE)
	c.get_parent().size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lab(c, text, 18)
	if not mine:
		var sp2 := Control.new()
		sp2.custom_minimum_size.x = 60
		h.add_child(sp2)
func talk_page() -> void:
	var ai := runtime.ai
	var w := runtime.world
	heading("当面交谈 · 模型只出主意")
	var ids: Array = []
	var names: Array = []
	ids.append("elder"); names.append("长老 · 传功长老·玄微子")
	ids.append("merchant"); names.append("行商 · 云游行商·胡三娘")
	for i in 8:
		if bool(w.W["fac"][i].get("alive", false)):
			ids.append("f" + str(i))
			names.append("势力 · " + str(w.defs["FAC"][i]["name"]))
	for d in runtime.state.get("disciples", []):
		ids.append(AiController.disciple_key(d))
		names.append("弟子 · " + str(d.get("name", "")))
	# v103：找上门的人物、豫州（宗门脚下）的凡人掌事、正在九州页看的那州的人物
	if runtime.realms != null:
		var seen := {}
		var people: Array = []
		for k in runtime.realms.knocking(): people.append(k["n"])
		people += runtime.realms.npcs_in(WorldIsles.HOME)
		if selected_region >= 0: people += runtime.realms.npcs_in(selected_region)
		for rn in people:
			if seen.has(rn["id"]): continue
			seen[rn["id"]] = true
			ids.append(str(rn["id"]))
			names.append("%s · %s（%s）" % [{"凡": "凡人", "武": "武者", "修": "修士"}.get(str(rn["cls"]), "凡人"), plain(runtime.realms.full_name(rn)), Realms.traits_text(rn)])
	if talk_target == "" or not talk_target in ids: talk_target = str(ids[0])
	var n: Variant = ai.npc_of(talk_target)
	var m := ai.mem(talk_target)
	var who_title := plain(str(n["name"])) if n is Dictionary else "交谈对象"
	begin_card(who_title, UiTheme.JADE, "TalkWho", [["印象 %d" % int(m.get("imp", 0)), UiTheme.GOLD_DIM]], "ally")
	var lh := ArtKit.lihui(talk_target)
	if lh != null:
		var tr := TextureRect.new()
		tr.name = "TalkLihui"
		tr.texture = lh
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tr.custom_minimum_size = Vector2(0, 360)
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		content.add_child(tr)
	choose(content, names, ids.find(talk_target), func(i):
		talk_target = str(ids[i])
		talk_status = ""
		talk_deals = []
		talk_rej = []
		talk_done = []
		render()
	, "talk_pick")
	end_card()
	begin_card("", UiTheme.GOLD_DIM, "TalkLog")
	var log: Array = m.get("log", [])
	if log.is_empty(): lab(content, "（还没有交谈记录）", 17, UiTheme.DIM)
	for t in log.slice(-6):
		if not t is Dictionary: continue
		var mine := str(t.get("r", "")) == "p"
		_bubble(("宗主：" if mine else "对方：") + str(t.get("t", "")), mine)
	talk_reply = Label.new()
	talk_reply.name = "talk_reply"
	talk_reply.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	talk_reply.text = talk_status
	talk_reply.add_theme_color_override("font_color", UiTheme.GOLD)
	content.add_child(talk_reply)
	for line in talk_done: _rec_row(true, "已生效：" + str(line))
	for line in talk_rej:
		var hr := HBoxContainer.new()
		hr.add_theme_constant_override("separation", 8)
		content.add_child(hr)
		chip(hr, "已拦截", UiTheme.ACCENT_EVENT)
		lab(hr, str(line), 18, UiTheme.DIM)
	for i in talk_deals.size():
		var deal: Dictionary = talk_deals[i]
		if bool(deal.get("done", false)):
			_rec_row(true, "已成交 · " + str(deal.get("label", "")))
		else:
			action("成交 · " + str(deal.get("label", "")), "ai_deal", {"target": talk_target, "deal": deal}, true, "确认执行这笔交易？")
	end_card()
	begin_card("说点什么", UiTheme.GOLD_DIM, "TalkInput", [], "contract")
	var te := TextEdit.new()
	te.name = "talk_edit"
	te.custom_minimum_size.y = 140
	te.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	te.text = talk_text
	te.text_changed.connect(func():
		if is_instance_valid(te): talk_text = te.text)
	content.add_child(te)
	var brow := choice_grid(content, 2)
	button(brow, "发送", _talk_send, "talk_send")
	button(brow, "取消回复", func():
		ai.cancel_talk()
		status.text = "已请求取消"
	, "talk_cancel")
	lab(content, "未配置 AI 或云端失败时自动使用离线规则回复；模型输出的任何结果都经本机白名单与上限校验后才生效。", 15, UiTheme.DIM)
	end_card()
func _talk_send() -> void:
	var ai := runtime.ai
	var text := talk_text.strip_edges()
	if text.is_empty():
		status.text = "说点什么吧"
		return
	talk_status = "对方思索中…"
	talk_done = []
	talk_rej = []
	talk_deals = []
	render()
	var r: Dictionary = await ai.say(talk_target, text)
	if bool(r.get("busy", false)):
		talk_status = "上一句还没说完，请稍候或先取消"
	elif bool(r.get("cancelled", false)):
		talk_status = "已取消"
	elif r.has("err") and not r.has("reply"):
		talk_status = "未完成：" + str(r["err"])
	else:
		var prefix := ""
		if bool(r.get("offline", false)):
			prefix = "（离线规则" + ("：" + str(r.get("why", "")) if str(r.get("why", "")) != "" else "") + "）"
		talk_status = prefix + str(r.get("reply", ""))
		talk_done = r["done"] if r.get("done") is Array else []
		talk_rej = r["rej"] if r.get("rej") is Array else []
		talk_deals = r["deals"] if r.get("deals") is Array else []
		if bool(r.get("inj", false)):
			talk_rej = talk_rej.duplicate()
			talk_rej.append("检测到套话：正向结果已作废")
		talk_text = ""
		if bool(r.get("limit", false)): talk_status = str(r.get("reply", ""))
	status.text = "交谈完成" if r.has("reply") else "交谈未完成"
	render()
