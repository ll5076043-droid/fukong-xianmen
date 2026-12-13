extends SceneTree
## R6 界面：贴图框体、图标、建筑缩略图、HUD 新结构、动效不留残影。
var fails := 0


func ok(c: bool, m: String) -> void:
	if c:
		print("OK ", m)
	else:
		fails += 1
		print("FAIL ", m)


func _init() -> void:
	run.call_deferred()


func run() -> void:
	SaveData.dir = "/tmp/r6-ui/"
	DirAccess.make_dir_recursive_absolute(SaveData.dir)
	# 素材齐全
	for f in ["panel", "card", "button", "button_hi", "button_down", "button_off", "round", "tab_on", "tab_off", "bcard", "bcard_lock", "chip", "topbar", "seal"]:
		ok(UiTheme.tex("res://art/ui/frames/%s.png" % f) != null, "frame " + f)
	for c in GameHud.CHIPS:
		ok(UiTheme.icon(c[0]) != null, "chip icon " + str(c[0]))
	for k in GameHud.SIDE_ICON:
		ok(UiTheme.icon(GameHud.SIDE_ICON[k]) != null, "side icon " + str(k))
	for t in GameHud.TABS:
		ok(UiTheme.icon(t[0]) != null, "tab icon " + str(t[0]))
	for n in ["sound_on", "sound_off", "sect"]:
		ok(UiTheme.icon(n) != null, "icon " + n)
	var B: Dictionary = SectSim.load_data()["B"]
	var miss := []
	for k in B:
		if UiTheme.thumb(k) == null:
			miss.append(k)
	ok(miss.is_empty(), "thumb for every building kind " + str(miss))
	# 缺图时退回纯色框，不返回 null（v46-v50 的教训：null 样式会让整个界面散架）
	ok(UiTheme.frame("__nope__") is StyleBoxFlat, "missing frame falls back")
	ok(UiTheme.frame("panel") is StyleBoxTexture, "panel is textured")
	var th := UiTheme.build(1.0, false)
	ok(th.get_stylebox("normal", "Button") is StyleBoxTexture, "theme button textured")
	# HUD
	var main: Node = load("res://main.gd").new()
	root.add_child(main)
	await process_frame
	var hud: GameHud = main.ui.hud
	ok(hud != null, "hud exists")
	for k in hud.side_btns:
		var b: Button = hud.side_btns[k]
		var ic := b.get_node_or_null("Face/Icon") as TextureRect
		ok(ic != null and ic.texture != null, "side %s has icon" % k)
		ok(b.text == "", "side %s no duplicated text" % k)
	hud.tab = "prod"
	hud.collapsed = false
	hud._cards_sig = ""
	hud.refresh()
	var thumbs_ok := hud.cards_box.get_child_count() > 0
	for c in hud.cards_box.get_children():
		var t := c.get_node_or_null("Face/Thumb") as TextureRect
		if t == null or t.texture == null:
			thumbs_ok = false
	ok(thumbs_ok, "build cards show thumbnails")
	ok(hud.chips["stone"]["panel"].find_children("*", "TextureRect", true, false).size() > 0, "chip has icon")
	# 灵林、灵树改用枝叶树
	ok(load("res://scenes/sect.gd").flora_kind("wood") == Flora.GREEN, "wood uses flora tree")
	var mf: Dictionary = main._cur.mesh_for("tree", 1)
	ok(mf["mesh"] == Flora.tree_mesh(Flora.BLOSSOM, 0), "ghost of tree uses flora")
	# 弹出动效：打开后收尾时不透明、位置复原
	main.ui.close()
	var y0: float = main.ui.sheet.position.y
	main.ui.open_page("overview")
	for i in 30:
		await process_frame
	ok(is_equal_approx(main.ui.sheet.modulate.a, 1.0), "sheet faded in")
	ok(absf(main.ui.sheet.position.y - y0) < 1.0 and main.ui.sheet.scale.is_equal_approx(Vector2.ONE), "sheet back in place, full size")
	main.ui.close()
	# ---- R6b：页面内容 ----
	var ui = main.ui
	ui.open_page("overview")
	await process_frame
	var sg: GridContainer = ui.content.find_child("StatGrid", true, false)
	ok(sg != null and sg.get_child_count() == ui.overview_stats().size(), "overview stat grid")
	ok(sg != null and sg.get_child(0).find_children("*", "TextureRect", true, false).size() > 0, "stat tile has icon")
	ok(ui.content.find_child("TimeRow", true, false) != null, "time speed row")
	ui.open_page("build")
	await process_frame
	var kg: GridContainer = ui.content.find_child("KindGrid", true, false)
	ok(kg != null and kg.get_child_count() == main.runtime.sim.B.size(), "kind grid has every building")
	var kb: Button = ui.content.find_child("kind_tree", true, false)
	ok(kb != null and kb.find_children("*", "TextureRect", true, false).size() > 0, "kind card has thumbnail")
	ok(ui.content.find_child("place_in_scene", true, false) != null, "place in scene button")
	ok(ui.content.find_child("tile_0_0", true, false) == null, "tile grid folded by default")
	if kb != null:
		kb.pressed.emit()
		await process_frame
		ok(ui.selected_kind == "tree", "kind card selects")
	ui.show_tiles = true
	ui.render()
	await process_frame
	ok(ui.content.find_children("tile_*", "Button", true, false).size() > 0, "tile grid unfolds")
	ui.show_tiles = false
	ui.open_page("disciples")
	await process_frame
	var por: Node = ui.content.find_child("Portrait", true, false)
	ok(por != null, "disciple portrait shown")
	for g in 2:
		for r in 3:
			ok(UiTheme.tex("res://art/ui/portraits/%d_%d.png" % [g, r]) != null, "portrait %d_%d" % [g, r])
	ok(ui.portrait_key({"name": "甲"}, 3).ends_with("_2") and ui.portrait_key({"name": "甲"}, 0).ends_with("_0"), "portrait rank tier")
	ui.close()
	# 署名里写了图标作者
	ok(FileAccess.get_file_as_string("res://models/CREDITS.txt").contains("game-icons.net"), "icon credits")
	# 署名文字字体里都有
	var font: FontFile = load("res://fonts/wenkai.ttf")
	var t2 := FileAccess.get_file_as_string("res://models/CREDITS.txt")
	var missing := ""
	for i in t2.length():
		var cc := t2.unicode_at(i)
		if cc > 127 and not font.has_char(cc):
			missing += String.chr(cc)
	ok(missing == "", "credits glyphs in font " + missing)
	if fails == 0:
		print("R6_UI_ALL_PASS")
	AudioKit.quit_tree(self)
