class_name UiTheme
extends RefCounted
## v38 P2 第一轮：统一的古风界面主题（墨色底板、金色描边、统一间距）。
## 只管外观；所有页面仍由 GameUI 生成，按钮、下拉、输入框、滚动条、弹窗都从这里取样式。

const INK := Color(0.07, 0.058, 0.047, 0.95)
const PANEL := Color(0.085, 0.07, 0.055, 0.95)
const PANEL_SOFT := Color(0.085, 0.07, 0.055, 0.86)
const WOOD := Color("3a2a1c")
const WOOD_HI := Color("57401f")
const GOLD := Color("d9b56a")
const GOLD_DIM := Color("8c7246")
const SEAL := Color("a8382b")
const JADE := Color("7fae92")
const TEXT := Color("f1e7d0")
const TEXT_HI := Color("fff4da")
const DIM := Color("b9aa8c")
const OFF := Color(0.55, 0.5, 0.42)
## 间距：小 / 中 / 大
const GAP_S := 6
const GAP_M := 10
const GAP_L := 16
## 最小点按高度
const TAP := 48


static func box(bg: Color, border := Color(0, 0, 0, 0), bw := 1, radius := 6, mx := 14, my := 10) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.set_corner_radius_all(radius)
	if border.a > 0.0:
		s.border_color = border
		s.set_border_width_all(bw)
	s.content_margin_left = mx
	s.content_margin_right = mx
	s.content_margin_top = my
	s.content_margin_bottom = my
	s.anti_aliasing = true
	return s


## 面板外框：金色双线感（2 像素描边 + 阴影）
static func sheet_box() -> StyleBox:
	return frame("panel", 30, 18, 16, PANEL, GOLD_DIM)


## 分节标题：金字，下方一条细金线
static func heading_box() -> StyleBoxFlat:
	var s := box(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0, 0, 2, 4)
	s.border_color = GOLD_DIM
	s.border_width_bottom = 1
	s.content_margin_top = 8
	return s


## 分页标签：选中 = 金底深字；未选 = 透明底
static func tab_box(active: bool) -> StyleBox:
	if active:
		return frame("tab_on", 10, 12, 8, GOLD, GOLD)
	return frame("tab_off", 10, 12, 8, Color(0, 0, 0, 0.18), GOLD_DIM.darkened(0.2))


static func build(font_scale: float, colorblind: bool) -> Theme:
	var t := Theme.new()
	t.default_font = load("res://fonts/wenkai.ttf")
	t.default_font_size = int(round(22.0 * font_scale))
	var text := Color.WHITE if colorblind else TEXT
	# 按钮
	var normal := frame("button", 12, 14, 10, WOOD, GOLD_DIM)
	var hover := frame("button_hi", 12, 14, 10, WOOD_HI, GOLD)
	var pressed := frame("button_down", 12, 14, 11, GOLD.darkened(0.45), GOLD)
	var disabled := frame("button_off", 12, 14, 10, Color(0.12, 0.10, 0.085, 0.9), Color(0.3, 0.26, 0.2))
	for cls in ["Button", "OptionButton", "MenuButton"]:
		t.set_stylebox("normal", cls, normal)
		t.set_stylebox("hover", cls, hover)
		t.set_stylebox("pressed", cls, pressed)
		t.set_stylebox("hover_pressed", cls, pressed)
		t.set_stylebox("disabled", cls, disabled)
		t.set_stylebox("focus", cls, StyleBoxEmpty.new())
		t.set_color("font_color", cls, text)
		t.set_color("font_hover_color", cls, TEXT_HI)
		t.set_color("font_pressed_color", cls, TEXT_HI)
		t.set_color("font_hover_pressed_color", cls, TEXT_HI)
		t.set_color("font_focus_color", cls, text)
		t.set_color("font_disabled_color", cls, OFF)
	# 勾选
	for cls in ["CheckBox", "CheckButton"]:
		t.set_stylebox("normal", cls, box(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0, 6, 6, 8))
		t.set_stylebox("hover", cls, box(Color(1, 1, 1, 0.04), Color(0, 0, 0, 0), 0, 6, 6, 8))
		t.set_stylebox("pressed", cls, box(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0, 6, 6, 8))
		t.set_stylebox("focus", cls, StyleBoxEmpty.new())
		t.set_color("font_color", cls, text)
		t.set_color("font_hover_color", cls, TEXT_HI)
		t.set_color("font_pressed_color", cls, GOLD)
	t.set_icon("unchecked", "CheckBox", check_icon(false))
	t.set_icon("checked", "CheckBox", check_icon(true))
	# 输入
	var field := box(Color(0.045, 0.037, 0.03, 0.92), GOLD_DIM, 1, 6, 12, 8)
	var field_focus := box(Color(0.045, 0.037, 0.03, 0.95), GOLD, 1, 6, 12, 8)
	for cls in ["LineEdit", "TextEdit", "SpinBox"]:
		t.set_stylebox("normal", cls, field)
		t.set_stylebox("focus", cls, field_focus)
		t.set_stylebox("read_only", cls, box(Color(0.06, 0.05, 0.04, 0.8), Color(0.3, 0.26, 0.2), 1, 6, 12, 8))
		t.set_color("font_color", cls, text)
		t.set_color("font_placeholder_color", cls, DIM.darkened(0.2))
		t.set_color("caret_color", cls, GOLD)
		t.set_color("selection_color", cls, Color(GOLD, 0.35))
	# 文字
	t.set_color("font_color", "Label", text)
	t.set_color("font_color", "RichTextLabel", text)
	t.set_color("default_color", "RichTextLabel", text)
	# 容器与面板
	t.set_stylebox("panel", "PanelContainer", frame("card", 12, 12, 10, PANEL_SOFT, GOLD_DIM))
	t.set_constant("separation", "VBoxContainer", GAP_M)
	t.set_constant("separation", "HBoxContainer", GAP_S + 2)
	t.set_constant("h_separation", "GridContainer", GAP_S + 2)
	t.set_constant("v_separation", "GridContainer", GAP_S + 2)
	# 下拉菜单
	var pm := box(INK, GOLD_DIM, 1, 8, 8, 8)
	t.set_stylebox("panel", "PopupMenu", pm)
	t.set_stylebox("hover", "PopupMenu", box(WOOD_HI, Color(0, 0, 0, 0), 0, 4, 8, 6))
	t.set_color("font_color", "PopupMenu", text)
	t.set_color("font_hover_color", "PopupMenu", GOLD)
	t.set_color("font_disabled_color", "PopupMenu", OFF)
	t.set_constant("v_separation", "PopupMenu", 14)
	# 弹窗
	var win := frame("panel", 30, 18, 16, PANEL, GOLD)
	t.set_stylebox("embedded_border", "Window", win)
	t.set_stylebox("embedded_unfocused_border", "Window", win)
	t.set_stylebox("panel", "AcceptDialog", box(PANEL, Color(0, 0, 0, 0), 0, 0, 16, 14))
	t.set_color("title_color", "Window", GOLD)
	t.set_font_size("title_font_size", "Window", int(round(22.0 * font_scale)))
	# 滚动条：细金条
	var track := box(Color(0, 0, 0, 0.25), Color(0, 0, 0, 0), 0, 3, 3, 3)
	var grab := box(GOLD_DIM, Color(0, 0, 0, 0), 0, 3, 3, 3)
	var grab_hi := box(GOLD, Color(0, 0, 0, 0), 0, 3, 3, 3)
	for cls in ["VScrollBar", "HScrollBar"]:
		t.set_stylebox("scroll", cls, track)
		t.set_stylebox("grabber", cls, grab)
		t.set_stylebox("grabber_highlight", cls, grab_hi)
		t.set_stylebox("grabber_pressed", cls, grab_hi)
	# 进度条
	t.set_stylebox("background", "ProgressBar", box(Color(0, 0, 0, 0.35), GOLD_DIM, 1, 4, 0, 0))
	t.set_stylebox("fill", "ProgressBar", box(JADE, Color(0, 0, 0, 0), 0, 4, 0, 0))
	t.set_color("font_color", "ProgressBar", text)
	# 滑条
	t.set_stylebox("slider", "HSlider", box(Color(0, 0, 0, 0.4), GOLD_DIM, 1, 4, 0, 4))
	t.set_stylebox("grabber_area", "HSlider", box(GOLD.darkened(0.15), Color(0, 0, 0, 0), 0, 4, 0, 4))
	t.set_stylebox("grabber_area_highlight", "HSlider", box(GOLD, Color(0, 0, 0, 0), 0, 4, 0, 4))
	# 分隔线
	var sep := StyleBoxLine.new()
	sep.color = GOLD_DIM
	sep.thickness = 1
	t.set_stylebox("separator", "HSeparator", sep)
	return t


## v39：卡片底板（左侧一条彩色竖边表示类别）
## v40：深色底上看得清的勾选框（未勾为金边空框，勾选为金底）
static func check_icon(on: bool, n := 24) -> ImageTexture:
	var img := Image.create_empty(n, n, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for y in range(2, n - 2):
		for x in range(2, n - 2):
			var edge := x < 4 or y < 4 or x >= n - 4 or y >= n - 4
			if edge:
				img.set_pixel(x, y, GOLD if on else GOLD_DIM.lightened(0.25))
			elif on:
				img.set_pixel(x, y, GOLD.darkened(0.1))
			else:
				img.set_pixel(x, y, Color(0, 0, 0, 0.35))
	if on:
		for i in range(n - 12):
			var x0 := 7 + i
			var y0 := 12 + i if i < 4 else 16 - (i - 4)
			for k in 2:
				img.set_pixel(x0, clampi(y0 + k, 0, n - 1), Color("1a1410"))
	return ImageTexture.create_from_image(img)


static func card_box(accent: Color) -> StyleBoxFlat:
	var s := box(Color(0.12, 0.095, 0.07, 0.94), Color(accent, 0.8), 1, 10, 14, 10)
	s.border_width_left = 4
	s.shadow_color = Color(0, 0, 0, 0.35)
	s.shadow_size = 3
	s.shadow_offset = Vector2(0, 2)
	s.content_margin_left = 16
	return s


## 小标签（品阶、境界、状态）
static func chip_box(col: Color) -> StyleBoxFlat:
	return box(Color(col, 0.16), Color(col, 0.85), 1, 9, 8, 2)


## 危险操作（拆除、解除等）
static func danger(b: Button) -> void:
	b.add_theme_stylebox_override("normal", box(Color("3a1a14"), Color("a8503a")))
	b.add_theme_stylebox_override("hover", box(Color("552419"), Color("d9704f")))
	b.add_theme_stylebox_override("pressed", box(Color("6b2a1c"), Color("d9704f")))
	b.add_theme_color_override("font_color", Color("f3c7b5"))


const RANK_COL := [Color("a39a88"), Color("d8ccb0"), Color("7fae92"), Color("d9b56a")]
const ACCENT_EVENT := Color("d9824f")
const ACCENT_WORLD := Color("8fa8c8")


# ---------------------------------------------------------- R6 贴图框体 ----
## 框体贴图（art/ui/frames，本作自制，tools/ui/make_frames.py 生成）。缺图时退回纯色框，绝不返回 null。
static var _tex_cache: Dictionary = {}


static func tex(path: String) -> Texture2D:
	if _tex_cache.has(path):
		return _tex_cache[path]
	var t: Texture2D = null
	if ResourceLoader.exists(path):
		t = load(path) as Texture2D
	_tex_cache[path] = t
	return t


static func frame(name: String, margin := 12, mx := 14, my := 10, fallback_bg := PANEL, fallback_border := GOLD_DIM) -> StyleBox:
	var t := tex("res://art/ui/frames/%s.png" % name)
	if t == null:
		return box(fallback_bg, fallback_border, 1, 8, mx, my)
	var s := StyleBoxTexture.new()
	s.texture = t
	s.texture_margin_left = margin
	s.texture_margin_right = margin
	s.texture_margin_top = margin
	s.texture_margin_bottom = margin
	s.content_margin_left = mx
	s.content_margin_right = mx
	s.content_margin_top = my
	s.content_margin_bottom = my
	return s


## 图标（art/ui/icons，game-icons.net CC BY 3.0，署名见 models/CREDITS.txt）；缺图返回 null，调用方要判空
static func icon(name: String) -> Texture2D:
	return tex("res://art/ui/icons/%s.png" % name)


## 建筑缩略图（art/ui/thumbs，用场景同款模型离线渲染）
static func thumb(kind: String) -> Texture2D:
	return tex("res://art/ui/thumbs/%s.png" % kind)


static func icon_rect(name: String, px: int) -> TextureRect:
	var r := TextureRect.new()
	r.texture = icon(name)
	r.custom_minimum_size = Vector2(px, px)
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


## 按下回弹（轻微缩放），只动 scale，不影响布局
static func press_pop(b: Control) -> void:
	b.button_down.connect(func():
		b.pivot_offset = b.size * 0.5
		var tw := b.create_tween()
		tw.tween_property(b, "scale", Vector2(0.94, 0.94), 0.06))
	b.button_up.connect(func():
		var tw := b.create_tween()
		tw.tween_property(b, "scale", Vector2.ONE, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT))


## 面板弹出：淡入 + 由 96% 放大到原大。只动 modulate 和 scale，不碰位置
## （动位置会和「展开 / 半屏」改 offset 打架，v52 测试抓到过）
static func pop_in(c: Control, _dy := 24.0) -> void:
	c.pivot_offset = Vector2(c.size.x * 0.5, c.size.y)
	c.modulate.a = 0.0
	c.scale = Vector2(0.96, 0.96)
	var tw := c.create_tween().set_parallel(true)
	tw.tween_property(c, "modulate:a", 1.0, 0.18)
	tw.tween_property(c, "scale", Vector2.ONE, 0.24).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
