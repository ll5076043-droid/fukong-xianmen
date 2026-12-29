class_name GameHud
extends Control
## v27 场景界面（参考页布局）：顶栏资源与每秒增速、时辰天气、目标卡、事件横幅、右侧图标按钮、底部分页建造栏、提示条。
## 只读状态、只调用 GameUI 已有的 open_page / execute；不改任何数值和存档。原来的菜单面板（15 个分页）保持不变。

const CHIPS := [["stone", "灵石"], ["wood", "灵木"], ["herb", "灵药"], ["pill", "灵丹"], ["qi", "灵气"], ["rep", "声望"]]
const RATE_KEY := {"stone": "stoneNet", "wood": "woodNet", "herb": "herbNet", "pill": "pill", "qi": "qi"}
const TABS := [["prod", "生产"], ["cult", "修炼"], ["sect", "宗门"], ["view", "景致"]]
const TAB_OF := {
	"field": "prod", "wood": "prod", "mine": "prod", "market": "prod", "forge": "prod", "alchemy": "prod", "beast": "prod", "crystal": "prod",
	"train": "cult", "array": "cult", "pond": "cult", "library": "cult", "chuangong": "cult", "cave": "cult", "arena": "cult", "mystic": "cult", "resonance": "cult",
	"hall": "sect", "dorm": "sect", "merit": "sect", "law": "sect", "lingguan": "sect", "shanmen": "sect", "bell": "sect", "ancestor": "sect", "tele": "sect", "shield": "sect", "pillar": "sect", "gate": "sect",
	"tree": "view", "lamp": "view", "corridor": "view"}
## 目标卡：按这个顺序取第一项尚未达成的成就（复用 15 项成就，不新增奖励）
const GOAL_ORDER := ["b10", "d8", "isl3", "orb10", "r2", "exp3", "u3", "bg1", "ax1", "df1", "zc1", "alc5", "shield", "u6", "df10", "r5", "asc", "u9", "mj1", "xj3", "fz1", "dp3", "dp6", "xj9", "dp9", "tm"]
const SHICHEN := "子丑寅卯辰巳午未申酉戌亥"
const WX := {"clear": "晴", "mist": "雾", "rain": "雨", "snow": "雪", "storm": "雷暴"}
const SIDE := [["scene_switch", "州", "九州"], ["disciples", "弟", "弟子"], ["build", "营", "营造"], ["events", "事", "事件"], ["records", "鉴", "图鉴"], ["settings", "设", "设置"], ["menu", "单", "菜单"]]
const SIDE_ICON := {"scene_switch": "map", "disciples": "disciples", "build": "build", "events": "events", "records": "records", "settings": "settings", "menu": "menu"}
const C_PANEL := UiTheme.PANEL_SOFT
const C_GOLD := UiTheme.GOLD
const C_TEXT := UiTheme.TEXT
const C_DIM := UiTheme.DIM
const C_UP := Color("abd7b4")
## R6 建造卡尺寸（竖屏 / 横屏）
const CARD_W := 124
const CARD_H := 156
const CARD_H_LAND := 92
const C_DOWN := Color("edba8c")

var ui: Node
var topbar: PanelContainer
var brand: Label
var clock_label: Label
var sound_btn: Button
var chips: Dictionary = {}
var goal: Button
var goal_title: Label
var goal_desc: Label
var goal_bar: ProgressBar
var banner: PanelContainer
var banner_title: Label
var banner_desc: Label
var banner_btn: Button
var side: VBoxContainer
var side_btns: Dictionary = {}
var badge: Label
var buildbar: PanelContainer
var tab_btns: Dictionary = {}
var cards_box: HBoxContainer
var cards_scroll: ScrollContainer
var collapse_btn: Button
var toast: Label
var tab := "prod"
var collapsed := false
var landscape := false
var _t := 0.0
var _toast_t := 0.0
var _last_status := ""
var _cards_sig := ""
var _banner_sig := ""


static func _style(c: Color, radius := 10, border := Color(0, 0, 0, 0)) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = c
	s.set_corner_radius_all(radius)
	if border.a > 0.0:
		s.border_color = border
		s.set_border_width_all(1)
	s.content_margin_left = 10
	s.content_margin_right = 10
	s.content_margin_top = 6
	s.content_margin_bottom = 6
	return s


## v38：顶栏底部一条金线
static func _top_style() -> StyleBox:
	var t := UiTheme.tex("res://art/ui/frames/topbar.png")
	if t == null:
		var f := _style(Color(0.06, 0.05, 0.04, 0.9), 0)
		f.border_color = UiTheme.GOLD_DIM
		f.border_width_bottom = 2
		return f
	var s := StyleBoxTexture.new()
	s.texture = t
	s.texture_margin_bottom = 16
	s.texture_margin_top = 4
	s.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_TILE
	s.content_margin_left = 10
	s.content_margin_right = 10
	s.content_margin_top = 6
	s.content_margin_bottom = 14
	return s


## R6：红印章（贴图底 + 金白字）
func _seal(parent: Node, ch: String, px: int, fs: int) -> Control:
	var p := PanelContainer.new()
	p.custom_minimum_size = Vector2(px, px)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var t := UiTheme.tex("res://art/ui/frames/seal.png")
	if t != null:
		var sb := StyleBoxTexture.new()
		sb.texture = t
		sb.texture_margin_left = 10
		sb.texture_margin_right = 10
		sb.texture_margin_top = 10
		sb.texture_margin_bottom = 10
		p.add_theme_stylebox_override("panel", sb)
	else:
		p.add_theme_stylebox_override("panel", _style(UiTheme.SEAL, 8))
	parent.add_child(p)
	var l := _lbl(p, ch, fs, Color("fbe6b0"))
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return p


func _clock_input(e: InputEvent) -> void:
	var tap: bool = (e is InputEventMouseButton and (e as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT and not e.pressed)
	if tap:
		AudioKit.sfx("open")
		ui.open_page("pray")


func _brand_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and (e as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT and not e.pressed:
		if ui != null and ui.runtime != null and Steward.any_on(ui.runtime.state):
			AudioKit.sfx("open")
			ui.open_page("operations")


func _lbl(parent: Node, text: String, size: int, col := C_TEXT) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l


func _btn(parent: Node, text: String, cb: Callable, key: String, size := 20, minsz := Vector2(52, 52)) -> Button:
	var b := Button.new()
	b.text = text
	b.name = key
	b.custom_minimum_size = minsz
	b.add_theme_font_size_override("font_size", size)
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(func(): AudioKit.sfx("click"))
	b.pressed.connect(cb)
	parent.add_child(b)
	UiTheme.press_pop(b)
	return b


func _ready() -> void:
	name = "Hud"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_top()
	_build_goal()
	_build_banner()
	_build_side()
	_build_buildbar()
	toast = Label.new()
	toast.name = "Toast"
	toast.add_theme_stylebox_override("normal", _style(Color(0.05, 0.04, 0.03, 0.9), 14))
	toast.add_theme_font_size_override("font_size", 20)
	toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	toast.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	toast.visible = false
	add_child(toast)
	layout(false, Vector4.ZERO)
	refresh()


# ---------------------------------------------------------------- 顶栏 ----
func _build_top() -> void:
	topbar = PanelContainer.new()
	topbar.name = "TopBar"
	topbar.add_theme_stylebox_override("panel", _top_style())
	add_child(topbar)
	var v := VBoxContainer.new()
	v.name = "TopV"
	v.add_theme_constant_override("separation", 4)
	topbar.add_child(v)
	var r1 := HBoxContainer.new()
	r1.name = "Row1"
	v.add_child(r1)
	var seal := _seal(r1, "仙", 40, 24)
	seal.name = "BrandSeal"
	brand = _lbl(r1, "", 21, C_GOLD)
	brand.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# v122：开着执事代管时，点「代管中」打开宗门事务页的开关
	brand.mouse_filter = Control.MOUSE_FILTER_STOP
	brand.gui_input.connect(_brand_input)
	clock_label = _lbl(r1, "", 19, C_TEXT)
	# v59：点时辰天象 = 祈天
	clock_label.name = "hud_clock"
	clock_label.mouse_filter = Control.MOUSE_FILTER_STOP
	clock_label.gui_input.connect(_clock_input)
	sound_btn = _btn(r1, "", _toggle_sound, "hud_sound", 17, Vector2(84, 44))
	sound_btn.expand_icon = false
	sound_btn.add_theme_constant_override("icon_max_width", 26)
	var r2 := HBoxContainer.new()
	r2.name = "Chips"
	r2.add_theme_constant_override("separation", 6)
	v.add_child(r2)
	for c in CHIPS:
		var p := PanelContainer.new()
		p.name = "chip_" + c[0]
		p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		p.add_theme_stylebox_override("panel", UiTheme.frame("chip", 8, 4, 3, Color(1, 1, 1, 0.06), Color(0, 0, 0, 0)))
		p.mouse_filter = Control.MOUSE_FILTER_IGNORE
		p.tooltip_text = c[1]
		r2.add_child(p)
		var cv := VBoxContainer.new()
		cv.add_theme_constant_override("separation", -2)
		p.add_child(cv)
		# R6：资源名换成图标（名字留作极小字，方便新手认）
		var ih := HBoxContainer.new()
		ih.alignment = BoxContainer.ALIGNMENT_CENTER
		ih.add_theme_constant_override("separation", 2)
		ih.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cv.add_child(ih)
		ih.add_child(UiTheme.icon_rect(c[0], 26))
		var n := _lbl(ih, c[1], 12, C_DIM)
		n.name = "name"
		var val := _lbl(cv, "0", 19, C_TEXT)
		val.name = "value"
		val.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		var rate := _lbl(cv, "", 13, C_UP)
		rate.name = "rate"
		rate.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		chips[c[0]] = {"value": val, "rate": rate, "panel": p}


func _toggle_sound() -> void:
	ui.drop_text_focus()
	AppSettings.setv("muted", not AppSettings.get_b("muted"))
	AudioKit.refresh()
	refresh()


# -------------------------------------------------------------- 目标卡 ----
func _build_goal() -> void:
	goal = Button.new()
	goal.name = "GoalCard"
	goal.custom_minimum_size = Vector2(280, 96)
	goal.focus_mode = Control.FOCUS_NONE
	goal.add_theme_stylebox_override("normal", UiTheme.frame("card", 12, 10, 6, C_PANEL, UiTheme.GOLD_DIM))
	goal.add_theme_stylebox_override("hover", UiTheme.frame("card", 12, 10, 6, C_PANEL, UiTheme.GOLD))
	goal.add_theme_stylebox_override("pressed", UiTheme.frame("card", 12, 10, 6, C_PANEL, UiTheme.GOLD))
	UiTheme.press_pop(goal)
	goal.pressed.connect(func(): AudioKit.sfx("click"); ui.open_page(_goal_page()))
	add_child(goal)
	var v := VBoxContainer.new()
	v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 8)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_theme_constant_override("separation", 2)
	goal.add_child(v)
	var h := HBoxContainer.new()
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(h)
	var tag := _lbl(h, "目标", 14, Color("1a130c"))
	tag.add_theme_stylebox_override("normal", UiTheme.frame("tab_on", 8, 8, 2, C_GOLD, C_GOLD))
	goal_title = _lbl(h, "", 18, C_GOLD)
	goal_desc = _lbl(v, "", 15, C_TEXT)
	goal_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	goal_bar = ProgressBar.new()
	goal_bar.show_percentage = false
	goal_bar.custom_minimum_size = Vector2(0, 8)
	goal_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var fill := StyleBoxFlat.new()
	fill.bg_color = C_GOLD
	fill.set_corner_radius_all(4)
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(1, 1, 1, 0.12)
	bg.set_corner_radius_all(4)
	goal_bar.add_theme_stylebox_override("fill", fill)
	goal_bar.add_theme_stylebox_override("background", bg)
	v.add_child(goal_bar)


## v64：一统九州的目标点开九州页，其余点开图鉴
func _goal_page() -> String:
	var g := current_goal()
	return "world" if not g.is_empty() and str(g[0]).begins_with("u") else "records"


## 当前目标：[id, 名称, 说明, 当前值, 目标值]；全部达成返回空数组
func current_goal() -> Array:
	var rt: GameRuntime = ui.runtime
	var S: Dictionary = rt.state
	var ach: Dictionary = S["ach"]
	var names := {}
	for a in Codex.ACH:
		names[a[0]] = a
	for id in GOAL_ORDER:
		if ach.get(id, 0):
			continue
		var p := _progress(id, S, rt)
		return [id, names[id][1], names[id][2], p.x, p.y]
	return []


func _progress(id: String, S: Dictionary, rt: GameRuntime) -> Vector2:
	var st: Dictionary = S["stats"]
	var ds: Array = S["disciples"]
	var best := 0
	for d in ds:
		best = maxi(best, int(d["realm"]))
	match id:
		"b10": return Vector2(S["buildings"].size(), 10)
		"d8": return Vector2(ds.size(), 8)
		"isl3": return Vector2(S["owned"].filter(func(x): return x).size(), 3)
		"orb10": return Vector2(int(st.get("orb", 0)), 10)
		"r2": return Vector2(mini(best, 2), 2)
		"r5": return Vector2(mini(best, 5), 5)
		"exp3": return Vector2(int(st.get("exp", 0)), 3)
		"bg1": return Vector2(int(st.get("big", 0)), 1)
		"df1": return Vector2(int(st.get("def", 0)), 1)
		"df10": return Vector2(int(st.get("kill", 0)), 100)
		"ax1": return Vector2(int(rt.sim.axis()["score"]), 4)
		"zc1": return Vector2(1 if ds.any(func(d): return int(d["rank"]) >= 3) else 0, 1)
		"alc5":
			var lv := 0
			for b in S["buildings"]:
				if b["type"] == "alchemy":
					lv = maxi(lv, int(b["lvl"]))
			return Vector2(lv, 5)
		"shield": return Vector2(1 if S["buildings"].any(func(b): return b["type"] == "shield") else 0, 1)
		"u3": return Vector2(mini(rt.sim.owned_regions(), 3), 3)
		"u6": return Vector2(mini(rt.sim.owned_regions(), 6), 6)
		"u9": return Vector2(mini(rt.sim.owned_regions(), 9), 9)
		# v114：飞升后
		"xj3": return Vector2(mini(rt.sim.xj(), 3), 3)
		"xj9": return Vector2(rt.sim.xj(), 9)
		"mj1": return Vector2(mini(int(rt.realms.mj()["n"]), 1) if rt.realms != null else 0, 1)
		"fz1": return Vector2(mini(rt.realms.branches().size(), 1) if rt.realms != null else 0, 1)
		"dp3", "dp6", "dp9":
			var k := int(id.substr(2))
			return Vector2(1 if rt.world.has_relic(k) else 0, 1)
		"tm":
			var got := 0
			for k2 in range(1, 10):
				if rt.world.has_relic(k2): got += 1
			var fzn: int = rt.realms.branches().size() if rt.realms != null else 0
			return Vector2(mini(rt.sim.xj(), 9) + got + mini(fzn, 4), 22)
	return Vector2(0, 1)


# -------------------------------------------------------------- 事件横幅 ----
## v39：事件改为顶栏下方一条窄警报（印章 + 标题 + 一行摘要 + 处理按钮）
func _build_banner() -> void:
	banner = PanelContainer.new()
	banner.name = "EventBanner"
	var st := _style(Color(0.22, 0.10, 0.06, 0.92), 10, Color("d9824f"))
	st.content_margin_top = 4
	st.content_margin_bottom = 4
	st.border_width_left = 4
	banner.add_theme_stylebox_override("panel", st)
	banner.visible = false
	add_child(banner)
	var h := HBoxContainer.new()
	h.name = "StripRow"
	h.add_theme_constant_override("separation", 10)
	banner.add_child(h)
	var seal := _seal(h, "急", 40, 22)
	seal.name = "Seal"
	seal.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(v)
	banner_title = _lbl(v, "", 18, Color("ffd9a8"))
	banner_title.clip_text = true
	banner_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	banner_desc = _lbl(v, "", 14, C_TEXT)
	banner_desc.clip_text = true
	banner_desc.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	banner_btn = _btn(h, "处理", _banner_pressed, "banner_open", 18, Vector2(96, 48))
	banner_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER


func strip_height() -> float:
	return 64.0


## 待办事件：宗门随机事件 + 九州天机待办
func pending_events() -> Array:
	var rt: GameRuntime = ui.runtime
	var out: Array = []
	for e in rt.sim.event_payloads:
		out.append([str(Codex.SECT_EVENTS.get(e["id"], e["id"])), "宗门有事待决"])
	for e in rt.world.W["evq"]:
		out.append([str(e.get("t", "")), str(e.get("txt", ""))])
	return out


# -------------------------------------------------------------- 右侧按钮 ----
func _build_side() -> void:
	side = VBoxContainer.new()
	side.name = "SideBar"
	side.add_theme_constant_override("separation", 6)
	add_child(side)
	for s in SIDE:
		var key: String = s[0]
		# R6：圆钮 + 图标 + 小字（原来是「字 + 两字名」两行纯文字）
		var b := _btn(side, "", _side_cb(key), "side_" + key, 13, Vector2(72, 72))
		b.add_theme_stylebox_override("normal", UiTheme.frame("round", 36, 0, 0, C_PANEL, UiTheme.GOLD_DIM))
		b.add_theme_stylebox_override("hover", UiTheme.frame("round", 36, 0, 0, C_PANEL, UiTheme.GOLD))
		b.add_theme_stylebox_override("pressed", UiTheme.frame("round", 36, 0, 0, C_PANEL, UiTheme.GOLD))
		var bv := VBoxContainer.new()
		bv.name = "Face"
		bv.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		bv.alignment = BoxContainer.ALIGNMENT_CENTER
		bv.add_theme_constant_override("separation", -2)
		bv.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(bv)
		var ic := UiTheme.icon_rect(SIDE_ICON.get(key, "menu"), 34)
		ic.name = "Icon"
		ic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		bv.add_child(ic)
		var cap := _lbl(bv, s[2], 14, C_TEXT)
		cap.name = "Cap"
		cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.tooltip_text = s[2]
		side_btns[key] = b
	badge = Label.new()
	badge.name = "Badge"
	badge.add_theme_stylebox_override("normal", _style(Color("c0392b"), 10))
	badge.add_theme_font_size_override("font_size", 14)
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge.visible = false
	side_btns["events"].add_child(badge)
	badge.position = Vector2(48, -4)


func _side_cb(key: String) -> Callable:
	match key:
		"scene_switch":
			return func(): ui.is_map = not ui.is_map; ui.scene_requested.emit("map" if ui.is_map else "sect"); refresh()
		"menu":
			return func(): AudioKit.sfx("open"); ui.open_page("overview")
	return func(): ui.open_page(key)


# ------------------------------------------------------------ 底部建造栏 ----
func _build_buildbar() -> void:
	buildbar = PanelContainer.new()
	buildbar.name = "BuildBar"
	buildbar.add_theme_stylebox_override("panel", UiTheme.frame("panel", 30, 14, 12, Color(0.06, 0.05, 0.04, 0.9), UiTheme.GOLD_DIM))
	add_child(buildbar)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	buildbar.add_child(v)
	var tabs := HBoxContainer.new()
	tabs.name = "Tabs"
	tabs.add_theme_constant_override("separation", 6)
	v.add_child(tabs)
	for t in TABS:
		var key: String = t[0]
		var b := _btn(tabs, t[1], func(): tab = key; collapsed = false; _cards_sig = ""; refresh(), "btab_" + key, 18, Vector2(0, 46))
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.icon = UiTheme.icon(key)
		b.expand_icon = false
		b.add_theme_constant_override("icon_max_width", 26)
		tab_btns[key] = b
	collapse_btn = _btn(tabs, "", func(): collapsed = not collapsed; refresh(), "btab_collapse", 16, Vector2(72, 46))
	cards_scroll = ScrollContainer.new()
	cards_scroll.name = "CardsScroll"
	cards_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	cards_scroll.custom_minimum_size = Vector2(0, CARD_H)
	cards_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	v.add_child(cards_scroll)
	cards_box = HBoxContainer.new()
	cards_box.add_theme_constant_override("separation", 8)
	cards_scroll.add_child(cards_box)


func kinds_in_tab(t: String) -> Array:
	var out: Array = []
	for k in ui.runtime.sim.B:
		if TAB_OF.get(k, "view") == t:
			out.append(k)
	out.sort_custom(func(a, b): return int(ui.runtime.sim.B[a]["lvl"]) < int(ui.runtime.sim.B[b]["lvl"]))
	return out


func _rebuild_cards() -> void:
	var rt: GameRuntime = ui.runtime
	var S: Dictionary = rt.state
	# v31：只有分页、宗门阶数或「买得起/买不起」变化时才重建卡片（原来灵石每涨 10 就把整排按钮销毁重建一次）
	var sig := tab + "|" + str(S["level"]) + "|" + str(landscape) + "|"
	for k in kinds_in_tab(tab):
		sig += "1" if rt.sim.can_pay(rt.sim.B[k].get("cost", {})) else "0"
		sig += "u" if _built_unique(k) else ""
	if tab == "sect":
		var ni := next_isle()
		sig += "|p%d" % rt.sim.isle_picks()
		sig += "|i%d%s" % [ni, "1" if ni >= 0 and float(S["res"]["stone"]) >= SectSim.isle_price(ni)[0] and float(S["rep"]) >= SectSim.isle_price(ni)[1] else "0"]
	if sig == _cards_sig:
		return
	_cards_sig = sig
	for c in cards_box.get_children():
		cards_box.remove_child(c)
		c.queue_free()
	if tab == "sect":
		_isle_card()
	for k in kinds_in_tab(tab):
		var d: Dictionary = rt.sim.B[k]
		var locked: bool = int(d["lvl"]) > int(S["level"])
		var cost: Dictionary = d.get("cost", {})
		var afford: bool = rt.sim.can_pay(cost)
		var line2: String = ("%d 阶解锁" % int(d["lvl"])) if locked else ui.cost_text(cost)
		# v118：唯一建筑（宗门大殿等）已建时卡片写「已建」，不再显示「免费」
		var built: bool = _built_unique(k)
		if built:
			line2 = "已建（唯一）"
		var b := _card(k, str(d["name"]), cost, locked or built, afford, ("%d 阶解锁" % int(d["lvl"])) if locked else ("已建" if built else ""))
		b.set_meta("kind", k)
		b.set_meta("locked", locked)
		b.set_meta("afford", afford)
		b.set_meta("line2", line2)
		b.pressed.connect(func(): AudioKit.sfx("click"); pick_kind(k))
		cards_box.add_child(b)


## R6 建造卡：缩略图 + 名字 + 费用（资源小图标 + 数字）。买不起 = 数字转橙；未解锁 = 暗框 + 锁字
func _built_unique(k: String) -> bool:
	var rt: GameRuntime = ui.runtime
	return bool(rt.sim.B[k].get("unique", false)) and rt.actions.count_building(k) > 0


func _card(k: String, title: String, cost: Dictionary, locked: bool, afford: bool, lock_txt: String) -> Button:
	var b := Button.new()
	b.name = "card_" + k
	b.tooltip_text = title
	b.custom_minimum_size = Vector2(CARD_W, CARD_H_LAND if landscape else CARD_H)
	b.focus_mode = Control.FOCUS_NONE
	var fr := "bcard_lock" if locked else "bcard"
	b.add_theme_stylebox_override("normal", UiTheme.frame(fr, 14, 6, 6))
	b.add_theme_stylebox_override("hover", UiTheme.frame("bcard", 14, 6, 6))
	b.add_theme_stylebox_override("pressed", UiTheme.frame("bcard", 14, 6, 6))
	b.add_theme_stylebox_override("disabled", UiTheme.frame("bcard_lock", 14, 6, 6))
	UiTheme.press_pop(b)
	var v := VBoxContainer.new()
	v.name = "Face"
	v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 6)
	v.add_theme_constant_override("separation", 0)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(v)
	var th := TextureRect.new()
	th.name = "Thumb"
	th.texture = UiTheme.thumb(k)
	th.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	th.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	th.custom_minimum_size = Vector2(0, 40 if landscape else 84)
	th.size_flags_vertical = Control.SIZE_EXPAND_FILL
	th.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if locked:
		th.modulate = Color(0.45, 0.42, 0.38, 0.8)
	v.add_child(th)
	var nm := _lbl(v, title, 17, C_GOLD if not locked else C_DIM)
	nm.name = "Name"
	nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	nm.clip_text = true
	nm.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	var row := HBoxContainer.new()
	row.name = "Cost"
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 2)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(row)
	if locked:
		_lbl(row, lock_txt, 14, C_DIM)
	elif cost.is_empty():
		_lbl(row, "免费", 14, C_UP)
	else:
		var keys := cost.keys()
		for i in mini(keys.size(), 3):
			var rk: String = keys[i]
			row.add_child(UiTheme.icon_rect(rk, 18))
			var have: float = float(ui.runtime.state["res"].get(rk, 0.0))
			_lbl(row, fmt(float(cost[rk])), 14, C_TEXT if have >= float(cost[rk]) else C_DOWN)
	return b


## 选建筑：转到营造页并选中该建筑（落点仍在营造页里选，v30 改为场景内虚影）
func pick_kind(k: String) -> void:
	ui.selected_kind = k
	ui.focused_building = -1
	var owned: Array = ui.runtime.state["owned"]
	if not owned[ui.selected_island]:
		ui.selected_island = 0
	# R1：宗门场景里直接出虚影摆放；其它情况退回建造页
	if ui.place_hook.is_valid() and not ui.is_map:
		ui.place_hook.call(k)
		return
	ui.open_page("build")


# ---------------------------------------------------------------- 刷新 ----
static func fmt(v: float) -> String:
	if absf(v) >= 100000.0:
		return "%.1f万" % (v / 10000.0)
	return str(int(floor(v)))


static func rate_text(r: float) -> String:
	if absf(r) < 0.005:
		return ""
	return ("+" if r > 0 else "") + ("%.2f" % r if absf(r) < 10.0 else "%.0f" % r) + "/秒"


func shichen(t: float) -> String:
	var h := fmod(6.0 + t * 24.0, 24.0)
	return SHICHEN[int(floor(fmod(h + 1.0, 24.0) / 2.0)) % 12] + "时"


func refresh() -> void:
	if ui == null or ui.runtime == null:
		return
	var rt: GameRuntime = ui.runtime
	var S: Dictionary = rt.state
	brand.text = " 浮空仙门 · %d 阶" % int(S["level"]) + ("" if rt.running else " · 已暂停") + (" · 代管中" if Steward.any_on(S) else "")
	clock_label.text = "第%d日 %s · %s " % [DayClock.sect_day(S), shichen(DayClock.sect_frac(S)), WX.get(S["wx"], S["wx"])]
	var muted := AppSettings.get_b("muted")
	sound_btn.text = "关" if muted else "开"
	if sound_btn.get_meta("m", -1) != int(muted):
		sound_btn.set_meta("m", int(muted))
		sound_btn.icon = UiTheme.icon("sound_off" if muted else "sound_on")
	var rates: Dictionary = S.get("rates", {})
	for c in CHIPS:
		var k: String = c[0]
		var v: float = float(S["rep"]) if k == "rep" else float(S["res"].get(k, 0.0))
		(chips[k]["value"] as Label).text = fmt(v)
		var r := 0.0
		if RATE_KEY.has(k):
			r = float(rates.get(RATE_KEY[k], 0.0))
		var rl: Label = chips[k]["rate"]
		rl.text = rate_text(r)
		_set_font_color(rl, C_UP if r >= 0 else C_DOWN)
		var cap := rt.sim.res_cap(k) if k in ["stone", "wood", "herb", "pill"] else (rt.sim.qi_cap() if k == "qi" else INF)
		_set_font_color(chips[k]["value"], C_DOWN if v >= cap * 0.98 else C_TEXT)
	var g := current_goal()
	goal.visible = not g.is_empty() and not _sheet_open()
	if not g.is_empty():
		goal_title.text = " " + str(g[1]) + "  %d/%d" % [int(minf(g[3], g[4])), int(g[4])]
		goal_desc.text = str(g[2])
		goal_bar.max_value = float(g[4])
		goal_bar.value = minf(float(g[3]), float(g[4]))
	var ev := pending_events()
	var was_vis := banner.visible
	banner.visible = not ev.is_empty() and not _sheet_open()
	if was_vis != banner.visible:
		_place_goal()
	if not ev.is_empty():
		var raid_e := _raid_event()
		if not raid_e.is_empty():
			var left := int(ceil(GameCommands.RAID_TIME - float(raid_e.get("raid_t", 0.0))))
			banner_title.text = "妖兽袭山 · %d 秒后抵达" % maxi(0, left)
			banner_desc.text = "黑蛟扑向%s！点黑蛟或迎战，胜率约 %d%%" % [SectSim.load_data()["islands"][ui.commands.raid_target(raid_e)]["name"], int(ui.commands.raid_chance() * 100)]
			banner_btn.text = "⚔ 迎战"
			banner.set_meta("raid", int(raid_e["uid"]))
		else:
			banner_btn.text = "处理"
			banner.set_meta("raid", -1)
	if not ev.is_empty() and int(banner.get_meta("raid", -1)) < 0:
		banner_title.text = ev[0][0] + ("  等 %d 件" % ev.size() if ev.size() > 1 else "")
		var txt: String = ev[0][1]
		banner_desc.text = txt.replace("\n", " ")
	# v31：横幅文字变了就把高度收回到内容高度（自动换行的标签量过一次窄宽度后，面板会一直保持被撑高的高度）
	if banner.visible:
		var bsig := banner_title.text + banner_desc.text
		if bsig != _banner_sig:
			_banner_sig = bsig
			banner.size = Vector2(banner.custom_minimum_size.x, strip_height())
	badge.visible = not ev.is_empty()
	badge.text = str(ev.size())
	var sw: Button = side_btns["scene_switch"]
	var sw_cap: Label = sw.get_node("Face/Cap")
	if sw_cap.text != ("宗门" if ui.is_map else "九州"):
		sw_cap.text = "宗门" if ui.is_map else "九州"
		(sw.get_node("Face/Icon") as TextureRect).texture = UiTheme.icon("sect" if ui.is_map else "map")
	side.visible = not _sheet_open()
	buildbar.visible = not _sheet_open() and not ui.is_map and not ui.placing
	for k in tab_btns:
		var on: bool = k == tab and not collapsed
		var tb: Button = tab_btns[k]
		if tb.get_meta("on", -1) != int(on):
			tb.set_meta("on", int(on))
			tb.add_theme_stylebox_override("normal", UiTheme.tab_box(on))
			tb.add_theme_stylebox_override("hover", UiTheme.tab_box(on))
			tb.add_theme_color_override("font_color", Color("1a130c") if on else C_TEXT)
			tb.add_theme_color_override("font_hover_color", Color("1a130c") if on else UiTheme.TEXT_HI)
	collapse_btn.text = "展开" if collapsed else "收起"
	cards_scroll.visible = not collapsed
	if not collapsed:
		_rebuild_cards()
	var st: String = ui.status.text if ui.status != null else ""
	if st != _last_status:
		_last_status = st
		if st != "" and not st.begins_with("点击菜单"):
			show_toast(st)
	toast.visible = _toast_t > 0.0


## v31：颜色没变就不重设主题覆盖（每次重设都会触发控件重新布局）
static func _set_font_color(c: Control, col: Color) -> void:
	if c.has_meta("fc") and c.get_meta("fc") == col:
		return
	c.set_meta("fc", col)
	c.add_theme_color_override("font_color", col)


func _sheet_open() -> bool:
	return ui.sheet != null and ui.sheet.visible


func show_toast(t: String) -> void:
	toast.text = t
	_toast_t = 3.5
	toast.visible = true


func _process(delta: float) -> void:
	var _p0 := Prof.t0()
	_process_body(delta)
	Prof.add("界面HUD", _p0)


func _process_body(delta: float) -> void:
	_t += delta
	if _toast_t > 0.0:
		_toast_t -= delta
		if _toast_t <= 0.0:
			toast.visible = false
	if _t >= 0.5:
		_t = 0.0
		refresh()


## 布局：竖屏 720×1280 / 横屏 1280×720（GameUI.responsive 已把 content_scale_size 设为这两个之一）
func layout(is_land: bool, si: Vector4) -> void:
	landscape = is_land
	# 按实际画布排版（20:9 等长屏比 720×1280 更高），底栏贴住屏幕底边
	var px: Vector2i = get_tree().root.size if is_inside_tree() else Vector2i.ZERO
	var cv := Vector2i(1280, 720) if is_land else Vector2i(720, 1280)
	if px.x > 0 and px.y > 0 and (px.x > px.y) == is_land:
		cv = GameUI.canvas_for(px, 1 if is_land else 0)
	var W := float(cv.x)
	var H := float(cv.y)
	topbar.position = Vector2(0, 0)
	topbar.size = Vector2(W, 0)
	topbar.custom_minimum_size = Vector2(W, 0)
	(topbar.get_node("TopV") as VBoxContainer).add_theme_constant_override("separation", 2 if is_land else 4)
	var top_h := top_height()
	topbar.add_theme_stylebox_override("panel", _top_style())
	var pad := 12.0
	goal.size = Vector2(300 if is_land else 330, 0)
	# 警报条：顶栏正下方，宽到右侧按钮列之前
	var strip_w := W - pad * 2 - si.x - si.z - 72 - pad
	if is_land:
		strip_w = minf(strip_w, 640.0)
	banner.position = Vector2(pad + si.x, top_h + si.y + 6)
	banner.custom_minimum_size = Vector2(strip_w, strip_height())
	banner.size = Vector2(strip_w, strip_height())
	_place_goal()
	side.position = Vector2(W - 72 - pad - si.z, top_h + si.y + 10)
	var bb_h := 134.0 if is_land else 170.0
	cards_scroll.custom_minimum_size = Vector2(0, CARD_H_LAND if is_land else CARD_H)
	_cards_sig = ""
	buildbar.add_theme_stylebox_override("panel", UiTheme.frame("panel", 30, 10 if is_land else 14, 6 if is_land else 12, Color(0.06, 0.05, 0.04, 0.9), UiTheme.GOLD_DIM))
	if is_land and ui != null and ui.runtime != null:
		_rebuild_cards()
	buildbar.custom_minimum_size = Vector2(W - pad * 2 - si.x - si.z - (90 if is_land else 0), 0)
	buildbar.size = Vector2(buildbar.custom_minimum_size.x, 0)
	buildbar.reset_size()
	bb_h = maxf(buildbar.get_combined_minimum_size().y, 100.0)
	buildbar.position = Vector2(pad + si.x, H - bb_h - pad - si.w)
	toast.position = Vector2(W * 0.5 - 260, H - bb_h - pad - si.w - 70)
	toast.size = Vector2(520, 0)
	toast.custom_minimum_size = Vector2(520, 0)


func _place_goal() -> void:
	var si: Vector4 = ui.safe_insets() if ui != null and ui.has_method("safe_insets") else Vector4.ZERO
	var y := top_height() + si.y + 10
	if banner.visible:
		y += strip_height() + 4
	goal.position = Vector2(12.0 + si.x, y)


func top_height() -> float:
	return 108.0 if not landscape else 104.0


## 界面上会显示的所有固定汉字（测试用：检查字体子集里都有）
static func fixed_text() -> String:
	var s := "仙浮空门阶已暂停第日时音关开目标前往处理宗门有事待决等件生产修炼宗门景致收起展开解锁万秒急免费已建唯一" + SHICHEN
	for c in CHIPS:
		s += c[1]
	for k in WX:
		s += WX[k]
	for x in SIDE:
		s += x[1] + x[2]
	for t in TABS:
		s += t[1]
	return s


## v29：「宗门」页第一张卡片 = 召唤下一座浮岛（规则和费用沿用原「购入浮岛」：灵石 600/1500/3500/8000，声望 150/600/1600/3500）


func next_isle() -> int:
	var owned: Array = ui.runtime.state["owned"]
	for i in range(1, owned.size()):
		if not owned[i]:
			return i
	return -1


func _isle_card() -> void:
	var i := next_isle()
	var b := Button.new()
	b.name = "card_isle"
	b.custom_minimum_size = Vector2(150, CARD_H_LAND if landscape else CARD_H)
	b.add_theme_font_size_override("font_size", 16)
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_stylebox_override("normal", UiTheme.frame("bcard", 14, 8, 8))
	b.add_theme_stylebox_override("hover", UiTheme.frame("bcard", 14, 8, 8))
	b.add_theme_stylebox_override("pressed", UiTheme.frame("bcard", 14, 8, 8))
	b.add_theme_stylebox_override("disabled", UiTheme.frame("bcard_lock", 14, 8, 8))
	b.icon = UiTheme.icon("sect")
	b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
	b.expand_icon = false
	b.add_theme_constant_override("icon_max_width", 56)
	UiTheme.press_pop(b)
	var picks: int = ui.runtime.sim.isle_picks()
	if picks > 0:
		# v101：升阶得到的拓岛机会：点开宗门页二选一（解锁新岛 / 扩大选中的岛）
		b.text = "升阶拓岛 ×%d\n解锁新岛或扩岛" % picks
		b.add_theme_color_override("font_color", UiTheme.GOLD)
		b.pressed.connect(func(): AudioKit.sfx("click"); ui.open_page("overview"))
	elif i < 0:
		b.text = "召唤浮岛\n群峰已齐"
		b.disabled = true
	else:
		var S: Dictionary = ui.runtime.state
		var nm: String = SectSim.load_data()["islands"][i]["name"]
		var pr := SectSim.isle_price(i)
		b.text = "召唤%s\n灵石 %d · 声望 %d" % [nm, pr[0], pr[1]]
		if float(S["res"]["stone"]) < pr[0] or float(S["rep"]) < pr[1]:
			b.add_theme_color_override("font_color", C_DOWN)
		b.pressed.connect(func(): AudioKit.sfx("click"); ui.execute("island", {"index": i}); _cards_sig = ""; refresh())
	b.set_meta("isle", i)
	cards_box.add_child(b)

func _raid_event() -> Dictionary:
	if ui.is_map:
		return {}
	for e in ui.runtime.sim.event_payloads:
		if e.get("id") == "beast":
			return e
	return {}


func _banner_pressed() -> void:
	var u := int(banner.get_meta("raid", -1))
	if u >= 0:
		ui.execute("sect_event", {"uid": u, "mode": "duel"})
		refresh()
	else:
		ui.open_page("events")
