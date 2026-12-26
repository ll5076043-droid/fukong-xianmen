class_name MainlandView
extends Node
## v102：从宗门下到云下看九州。
## · 九州传闻：世界大事（宣战、结盟、议和、天灾、天道异象）发生时，屏幕上方弹一条传闻，点「去看看」镜头穿过云海落到事发处
##   （交战找行军中的大军或前线，天灾找州城，其他找相关势力的州城）。
## · 云下时右上角「回到宗门」，镜头回到原来的位置。
## 只读世界状态，不改存档。

const SHOW_KINDS := ["war", "ally", "peace", "dis", "tiandao"]
const RUMOR_T := 9.0
const VIEW_D := 120.0

var sect: Node3D
var runtime: GameRuntime
var cam: Orbit
var layer: CanvasLayer
var rumor: PanelContainer
var rumor_lab: Label
var rumor_btn: Button
var back_btn: Button
var viewing := false
var _saved := {}
var _seen_chron := -1
var _rumor_t := 0.0
var _rumor_at := Vector3.INF
var _cool := 0.0
var last_rumor := ""            # 测试读数


func setup(s: Node3D, rt: GameRuntime, c: Orbit) -> void:
	sect = s
	runtime = rt
	cam = c
	name = "MainlandView"
	layer = CanvasLayer.new()
	layer.name = "MainlandUI"
	layer.layer = 6
	add_child(layer)
	var font := load("res://fonts/wenkai.ttf") as Font
	rumor = PanelContainer.new()
	rumor.name = "Rumor"
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.06, 0.05, 0.04, 0.86)
	sb.border_color = UiTheme.GOLD_DIM
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(12)
	sb.content_margin_left = 16
	sb.content_margin_right = 12
	sb.content_margin_top = 10
	sb.content_margin_bottom = 10
	rumor.add_theme_stylebox_override("panel", sb)
	rumor.anchor_left = 0.04
	rumor.anchor_right = 0.86
	rumor.anchor_top = 0.25
	rumor.visible = false
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 10)
	rumor.add_child(hb)
	rumor_lab = Label.new()
	rumor_lab.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rumor_lab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rumor_lab.add_theme_font_size_override("font_size", 19)
	rumor_lab.add_theme_color_override("font_color", UiTheme.TEXT)
	if font != null:
		rumor_lab.add_theme_font_override("font", font)
	hb.add_child(rumor_lab)
	rumor_btn = Button.new()
	rumor_btn.name = "GoLook"
	rumor_btn.text = "去看看"
	rumor_btn.custom_minimum_size = Vector2(110, 52)
	rumor_btn.add_theme_font_size_override("font_size", 20)
	if font != null:
		rumor_btn.add_theme_font_override("font", font)
	rumor_btn.pressed.connect(func() -> void:
		AudioKit.sfx("click")
		if _rumor_at != Vector3.INF:
			look_at_point(_rumor_at)
		rumor.visible = false)
	hb.add_child(rumor_btn)
	layer.add_child(rumor)
	back_btn = Button.new()
	back_btn.name = "BackToSect"
	back_btn.text = "回到宗门"
	back_btn.anchor_left = 0.3
	back_btn.anchor_right = 0.7
	back_btn.anchor_top = 0.72
	back_btn.anchor_bottom = 0.77
	back_btn.add_theme_font_size_override("font_size", 24)
	if font != null:
		back_btn.add_theme_font_override("font", font)
	back_btn.visible = false
	back_btn.pressed.connect(func() -> void:
		AudioKit.sfx("click")
		leave())
	layer.add_child(back_btn)
	if runtime != null and runtime.world != null:
		_seen_chron = (runtime.world.W["chron"] as Array).size()


func life() -> MainlandLife:
	var ml: Variant = sect.get("mainland")
	if ml is Mainland and (ml as Mainland).life != null:
		return (ml as Mainland).life
	return null


## 镜头下到云下的 p（世界坐标）
func look_at_point(p: Vector3) -> void:
	if cam == null:
		return
	if not viewing:
		_saved = {"t": cam._g_target, "d": cam._g_dist, "y": cam._g_yaw, "bound": cam.bound, "tilt": cam.tilt_off}
	viewing = true
	cam.bound = Mainland.SIZE * 0.5
	cam.tilt_off = -16.0          # 云下看得更俯一些，免得被山挡住
	cam.focus_at(p + Vector3(0, 6.0, 0), VIEW_D)
	back_btn.visible = true


## 看某州（有行军就看大军，没有看州城）
func look_region(r: int) -> void:
	var L := life()
	if L == null:
		return
	look_at_point(L.focus_of_region(r))


func leave() -> void:
	if not viewing:
		return
	viewing = false
	cam.bound = float(_saved.get("bound", 175.0))
	cam.tilt_off = float(_saved.get("tilt", 0.0))
	cam.focus_at(_saved.get("t", Vector3.ZERO), float(_saved.get("d", 60.0)))
	cam.set_goal(null, -1.0, float(_saved.get("y", 20.0)))
	back_btn.visible = false


func _process(dt: float) -> void:
	if runtime == null or runtime.world == null:
		return
	if rumor.visible:
		_rumor_t -= dt
		if _rumor_t <= 0.0:
			rumor.visible = false
	_cool = maxf(0.0, _cool - dt)
	var ch: Array = runtime.world.W["chron"]
	if _seen_chron < 0 or _seen_chron > ch.size():
		_seen_chron = ch.size()
		return
	while _seen_chron < ch.size():
		var e: Dictionary = ch[_seen_chron]
		_seen_chron += 1
		if str(e.get("k", "")) in SHOW_KINDS and _cool <= 0.0:
			show_rumor(str(e.get("t", "")), str(e.get("k", "")))


func show_rumor(text: String, kind: String) -> void:
	var L := life()
	var at := L.locate(text, kind) if L != null else Vector3.INF
	last_rumor = GameUI.plain(text)
	rumor_lab.text = "九州传闻：" + last_rumor
	_rumor_at = at
	rumor_btn.visible = at != Vector3.INF
	rumor.visible = true
	_rumor_t = RUMOR_T
	_cool = 6.0
