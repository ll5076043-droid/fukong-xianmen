class_name TouchFix
extends Node
## v117：手机上面板滑不动、音量滑条拖不动（云端安卓按真实手指复测）。
## 原因：卡片、按钮会吃掉触摸，ScrollContainer 收不到拖动；HSlider 只认鼠标事件。
## 做法：在 GUI 之前截获单指触摸——
##   · 按在滑条上：按手指横向位置直接设值；
##   · 在可滚动区域里拖过 14 像素：按主方向滚动最内层能滚的容器，并把按下的按钮「松开在屏外」，松手时不会误触；
##   · 其余（点按、场景拖动）原样交给 GUI 和场景。

const DEADZONE := 14.0

var ui_root: Control
var _start := Vector2.ZERO
var _down := false
var _cands: Array = []          # 按下点下的 ScrollContainer，由内到外
var _sc: ScrollContainer = null
var _axis := ""                 # "h" / "v"
var _sl: Range = null
var _dragging := false
var _eat_up := false
var _synth := false


func _input(ev: InputEvent) -> void:
	if _synth or ui_root == null or not is_instance_valid(ui_root):
		return
	if ev is InputEventScreenTouch:
		var t: InputEventScreenTouch = ev
		if t.index != 0:
			return
		if t.pressed:
			_begin(t.position)
		else:
			var ate := _dragging or _sl != null
			_reset()
			if ate:
				_eat_up = true
				get_viewport().set_input_as_handled()
	elif ev is InputEventScreenDrag:
		var d: InputEventScreenDrag = ev
		if d.index != 0 or not _down:
			return
		if _sl != null:
			if not is_instance_valid(_sl):   # 页面重建把滑条换掉了：这次拖动作废
				_reset()
				return
			_set_slider(_sl, d.position)
			get_viewport().set_input_as_handled()
			return
		if not _dragging:
			var mv := d.position - _start
			if mv.length() < DEADZONE:
				return
			_axis = "h" if absf(mv.x) > absf(mv.y) else "v"
			_sc = _pick(_axis)
			if _sc == null:
				_down = false   # 不是面板里的拖动，交给场景
				return
			_dragging = true
			_cancel_press()
		if _axis == "h":
			_sc.scroll_horizontal -= int(round(d.relative.x))
		else:
			_sc.scroll_vertical -= int(round(d.relative.y))
		get_viewport().set_input_as_handled()
	elif ev is InputEventMouseButton:
		# 触摸模拟出来的鼠标：滑条按下、或滚动结束后的那一下松开，不再交给按钮
		var mb: InputEventMouseButton = ev
		if mb.device != InputEvent.DEVICE_ID_EMULATION or mb.button_index != MOUSE_BUTTON_LEFT:
			return
		if mb.pressed and _sl != null:
			get_viewport().set_input_as_handled()
		elif not mb.pressed and _eat_up:
			_eat_up = false
			get_viewport().set_input_as_handled()
	elif ev is InputEventMouseMotion:
		var mm: InputEventMouseMotion = ev
		if mm.device == InputEvent.DEVICE_ID_EMULATION and (_dragging or _sl != null):
			get_viewport().set_input_as_handled()


func _begin(p: Vector2) -> void:
	_reset()
	_eat_up = false
	_down = true
	_start = p
	_sl = _slider_at(p)
	if _sl != null:
		_set_slider(_sl, p)
		get_viewport().set_input_as_handled()
		return
	_cands = _scrolls_at(p)


func _reset() -> void:
	_down = false
	_dragging = false
	_sc = null
	_sl = null
	_cands = []
	_axis = ""


## 只在界面子树里找、隐藏的分支整枝跳过（原来每次按下对整棵场景树 find_children 两遍；沙箱新局宗门约 1300 节点，0.84 ms → 0.35 ms）。
## 不缓存：页面随时重建、弹窗随时开关，每次按下现找最稳，只走可见界面节点很便宜。
static func visible_of(n: Node, cls: String, out: Array) -> void:
	for c in n.get_children():
		if c is CanvasItem and not (c as CanvasItem).visible:
			continue
		if c is Window and not (c as Window).visible:
			continue
		if c.is_class(cls):
			out.append(c)
		visible_of(c, cls, out)


## 按下点下所有可见的滚动容器，由内到外（越深越先）
func _scrolls_at(p: Vector2) -> Array:
	var out: Array = []
	var found: Array = []
	visible_of(ui_root, "ScrollContainer", found)
	for n in found:
		var s := n as ScrollContainer
		if s.is_visible_in_tree() and s.get_global_rect().has_point(p):
			out.append(s)
	out.sort_custom(func(a: ScrollContainer, b: ScrollContainer) -> bool: return a.get_path().get_name_count() > b.get_path().get_name_count())
	return out


func _pick(axis: String) -> ScrollContainer:
	for s in _cands:
		if not is_instance_valid(s):
			continue
		var sc := s as ScrollContainer
		if axis == "h" and sc.horizontal_scroll_mode != ScrollContainer.SCROLL_MODE_DISABLED and sc.get_h_scroll_bar().max_value > sc.size.x + 1.0:
			return sc
		if axis == "v" and sc.vertical_scroll_mode != ScrollContainer.SCROLL_MODE_DISABLED and sc.get_v_scroll_bar().max_value > sc.size.y + 1.0:
			return sc
	return null


func _slider_at(p: Vector2) -> Range:
	var found: Array = []
	visible_of(ui_root, "HSlider", found)
	for n in found:
		var s := n as HSlider
		if s.is_visible_in_tree() and s.editable and s.get_global_rect().grow(8.0).has_point(p):
			return s
	return null


func _set_slider(s: Range, p: Vector2) -> void:
	if not is_instance_valid(s):
		return
	var r := (s as Control).get_global_rect()
	if r.size.x <= 1.0:
		return
	var k := clampf((p.x - r.position.x) / r.size.x, 0.0, 1.0)
	s.value = s.min_value + k * (s.max_value - s.min_value)


## 开始滚动时，把这根手指按下的按钮「松开在屏外」，按钮不触发
func _cancel_press() -> void:
	_synth = true
	var far := Vector2(-10000, -10000)
	var t := InputEventScreenTouch.new()
	t.index = 0
	t.position = far
	t.pressed = false
	get_viewport().push_input(t)
	var m := InputEventMouseButton.new()
	m.device = InputEvent.DEVICE_ID_EMULATION
	m.button_index = MOUSE_BUTTON_LEFT
	m.position = far
	m.global_position = far
	m.pressed = false
	get_viewport().push_input(m)
	_synth = false
	_eat_up = true
