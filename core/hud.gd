class_name Hud
extends CanvasLayer
## 最简界面：顶部状态栏 + 右下角切换按钮（高 52px，手机可点）。

signal switch_pressed

var _title: Label
var _btn: Button


func _ready() -> void:
	var theme := Theme.new()
	theme.default_font = load("res://fonts/wenkai.ttf") as FontFile
	theme.default_font_size = 24
	var root := Control.new()
	root.theme = theme
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	var bar := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.12, 0.09, 0.06, 0.72)
	sb.content_margin_left = 20
	sb.content_margin_right = 20
	sb.content_margin_top = 14
	sb.content_margin_bottom = 14
	bar.add_theme_stylebox_override("panel", sb)
	root.add_child(bar)
	bar.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_title = Label.new()
	_title.add_theme_color_override("font_color", Color(0.98, 0.9, 0.7))
	bar.add_child(_title)
	_btn = Button.new()
	_btn.custom_minimum_size = Vector2(150, 52)
	root.add_child(_btn)
	_btn.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_MINSIZE, 28)
	_btn.pressed.connect(func() -> void: switch_pressed.emit())


func show_info(title: String, btn: String) -> void:
	_title.text = title
	_btn.text = btn
