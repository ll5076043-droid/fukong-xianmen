class_name CgShow
extends CanvasLayer
## v120 关键时刻插画：全屏一张（缓慢推近），底部标题一行、说明一行，点按或 7 秒后淡出。
## 弹出时暂停整局，关掉后继续。每张插画每台设备只在第一次发生时自动弹一次（记在设置里），之后可在「记录」页的画卷里重看；设置里可关。

signal closed

const HOLD := 7.0
var key := ""
var box: Control
var img: TextureRect
var glow: TextureRect
var _t := 0.0
var _closing := false
var _paused := false   # 插画在时整局暂停（守山之战是实时的，不能边看边挨打）


static func can_auto() -> bool:
	if DisplayServer.get_name() == "headless":
		return false
	return AppSettings.get_b("cg_on")


## 第一次发生时弹出；看过或关掉了就不弹。返回是否弹了
static func first_time(parent: Node, k: String, th: Theme) -> bool:
	if not ArtKit.CG.has(k) or k in ArtKit.cg_seen() or not can_auto():
		return false
	ArtKit.mark_seen(k)
	show_cg(parent, k, th)
	return true


static func show_cg(parent: Node, k: String, th: Theme) -> CgShow:
	for c in parent.get_children():
		if c is CgShow:
			var old := c as CgShow
			if old._paused:
				old._paused = false
				parent.get_tree().paused = false
			old.queue_free()
	var s := CgShow.new()
	s.key = k
	s.name = "CgShow"
	parent.add_child(s)
	s.build(th)
	return s


func build(th: Theme) -> void:
	layer = 40
	process_mode = Node.PROCESS_MODE_ALWAYS
	if not get_tree().paused:
		get_tree().paused = true
		_paused = true
	var tex := ArtKit.cg_tex(key)
	var info: Array = ArtKit.CG.get(key, ["", "", ""])
	box = Control.new()
	box.name = "CgBox"
	box.set_anchors_preset(Control.PRESET_FULL_RECT)
	box.mouse_filter = Control.MOUSE_FILTER_STOP
	if th != null:
		box.theme = th
	box.modulate.a = 0.0
	add_child(box)
	var bg := ColorRect.new()
	bg.color = Color(0.02, 0.02, 0.03, 1.0)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(bg)
	img = TextureRect.new()
	img.name = "CgImage"
	img.texture = tex
	img.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	img.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	img.set_anchors_preset(Control.PRESET_FULL_RECT)
	img.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(img)
	if key in ["tupo", "dujie"]:
		glow = TextureRect.new()
		glow.name = "CgGlow"
		glow.texture = UiTheme.tex("res://art/ui/fx/tupo_bg.png")
		glow.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		glow.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		var mat := CanvasItemMaterial.new()
		mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		glow.material = mat
		glow.modulate = Color(1, 1, 1, 0.55)
		glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.add_child(glow)
	var shade := TextureRect.new()
	var gt := GradientTexture2D.new()
	var gr := Gradient.new()
	gr.set_color(0, Color(0, 0, 0, 0))
	gr.set_color(1, Color(0.03, 0.02, 0.01, 0.82))
	gt.gradient = gr
	gt.fill_from = Vector2(0, 0)
	gt.fill_to = Vector2(0, 1)
	gt.width = 4
	gt.height = 64
	shade.texture = gt
	shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shade.stretch_mode = TextureRect.STRETCH_SCALE
	shade.anchor_left = 0.0
	shade.anchor_right = 1.0
	shade.anchor_top = 0.62
	shade.anchor_bottom = 1.0
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(shade)
	var v := VBoxContainer.new()
	v.name = "CgText"
	v.anchor_left = 0.0
	v.anchor_right = 1.0
	v.anchor_top = 0.76
	v.anchor_bottom = 0.97
	v.add_theme_constant_override("separation", 10)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(v)
	var t := Label.new()
	t.name = "CgTitle"
	t.text = str(info[1])
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t.add_theme_font_size_override("font_size", 46)
	t.add_theme_color_override("font_color", Color(0.98, 0.86, 0.55))
	t.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
	t.add_theme_constant_override("shadow_offset_y", 2)
	v.add_child(t)
	var s := Label.new()
	s.name = "CgSub"
	s.text = str(info[2])
	s.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	s.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	s.add_theme_font_size_override("font_size", 24)
	s.add_theme_color_override("font_color", Color(0.95, 0.93, 0.88))
	v.add_child(s)
	var h := Label.new()
	h.text = "点按继续"
	h.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	h.add_theme_font_size_override("font_size", 17)
	h.add_theme_color_override("font_color", Color(0.85, 0.82, 0.74, 0.7))
	v.add_child(h)
	box.gui_input.connect(_on_input)
	var tw := create_tween()
	tw.tween_property(box, "modulate:a", 1.0, 0.45)
	AudioKit.sfx("breakthrough" if key in ["tupo", "dujie", "feisheng"] else "event")


func _on_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and not (e as InputEventMouseButton).pressed:
		dismiss()
	elif e is InputEventScreenTouch and not (e as InputEventScreenTouch).pressed:
		dismiss()


func _process(delta: float) -> void:
	_t += delta
	if is_instance_valid(img):
		var vs := img.size
		img.pivot_offset = vs * 0.5
		var z := 1.0 + 0.06 * minf(_t / HOLD, 1.0)
		img.scale = Vector2(z, z)
	if is_instance_valid(glow) and is_instance_valid(box):
		var w := box.size.x * 0.9
		glow.size = Vector2(w, w)
		glow.position = Vector2((box.size.x - w) * 0.5, box.size.y * 0.42 - w * 0.5)
		glow.pivot_offset = glow.size * 0.5
		glow.rotation = _t * 0.25
		glow.modulate.a = 0.4 + 0.2 * sin(_t * 2.2)
	if _t >= HOLD:
		dismiss()


func dismiss() -> void:
	if _closing:
		return
	_closing = true
	var tw := create_tween()
	tw.tween_property(box, "modulate:a", 0.0, 0.4)
	tw.tween_callback(func() -> void:
		if _paused:
			get_tree().paused = false
			_paused = false
		closed.emit()
		queue_free())


func _exit_tree() -> void:
	if _paused and is_inside_tree():
		get_tree().paused = false
		_paused = false
