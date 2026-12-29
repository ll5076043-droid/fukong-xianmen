extends SceneTree
## v120 美术接入：godot --headless --path . --script res://tests/r42_art_test.gd
## 立绘 / 头像 / 插画 / 转场图都在；交谈页有立绘、人物卡有头像；插画弹出时暂停、关掉恢复；画卷与开关在。
var main: Node
var fails := 0


func ok(name: String, c: bool, info := "") -> void:
	if c:
		print("PASS ", name)
	else:
		fails += 1
		print("FAIL ", name, " ", info)


func _init() -> void:
	call_deferred("run")


func run() -> void:
	SaveData.dir = "/tmp/r42-art/"
	DirAccess.make_dir_recursive_absolute(SaveData.dir)
	# 素材
	var ids := ["elder", "merchant", "zongzhu", "elder:0", "elder:1", "elder:2"]
	for f in 8:
		ids.append("f" + str(f))
	var miss: Array = []
	for id in ids:
		if ArtKit.lihui(id) == null or ArtKit.face(id) == null:
			miss.append(id)
	ok("lihui_all", miss.is_empty(), str(miss))
	ok("lihui_none_for_disciple", ArtKit.lh_key("d123") == "" and ArtKit.lh_key("f12") == "")
	var cmiss: Array = []
	for k in ArtKit.CG_ORDER:
		if ArtKit.cg_tex(k) == null:
			cmiss.append(k)
	ok("cg_all", cmiss.is_empty() and ArtKit.CG_ORDER.size() == ArtKit.CG.size(), str(cmiss))
	for p in ["res://art/ui/fx/cloudwipe.png", "res://art/ui/fx/tupo_bg.png", "res://art/ui/splash.png"]:
		ok("tex " + p.get_file(), UiTheme.tex(p) != null)
	var por: Texture2D = UiTheme.tex("res://art/ui/portraits/0_0.png")
	ok("portrait_hd", por != null and por.get_width() >= 256, str(por.get_width()) if por != null else "")
	ok("splash_set", str(ProjectSettings.get_setting("application/boot_splash/image")) == "res://art/ui/splash.png")
	ok("settings_keys", AppSettings.KEYS.has("cg_on") and AppSettings.KEYS.has("cg_seen"))
	# 看过记录
	AppSettings.setv("cg_seen", "")
	ArtKit.mark_seen("tupo")
	ArtKit.mark_seen("tupo")
	ArtKit.mark_seen("nope")
	ok("seen_list", ArtKit.cg_seen() == ["tupo"], str(ArtKit.cg_seen()))
	ok("no_auto_headless", not CgShow.can_auto())
	main = load("res://main.gd").new()
	root.add_child(main)
	await process_frame
	await process_frame
	var ui: GameUI = main.ui
	# 交谈页立绘
	ui.talk_target = "elder"
	ui.open_page("talk")
	await process_frame
	var lh: TextureRect = ui.content.find_child("TalkLihui", true, false)
	ok("talk_lihui", lh != null and lh.texture != null)
	ui.close()
	# 开宗须知有宗主立绘
	ui.open_page("guide")
	await process_frame
	ok("guide_lihui", ui.content.find_child("Lihui_zongzhu", true, false) != null)
	ui.close()
	# 人物卡头像
	var it: SectInteract = main._cur.interact
	it.start_follow_npc("elder:0")
	await process_frame
	ok("npc_card_face", it.follow_por.visible and it.follow_por.texture != null)
	# 插画：手动打开，整局暂停；关掉后恢复
	var s := CgShow.show_cg(ui, "dujie", ui.root.theme)
	await process_frame
	ok("cg_shown", is_instance_valid(s) and s.img.texture != null and s.glow != null)
	ok("cg_pauses", paused)
	var t: Label = s.box.find_child("CgTitle", true, false)
	ok("cg_title", t != null and t.text == "渡劫")
	var s2 := CgShow.show_cg(ui, "dabi", ui.root.theme)
	await process_frame
	await process_frame
	ok("cg_replace_keeps_pause", paused and not is_instance_valid(s))
	s2.dismiss()
	for i in 40:
		await process_frame
		if not is_instance_valid(s2):
			break
	ok("cg_unpaused", not paused and not is_instance_valid(s2))
	# 画卷、开关
	ui.open_page("records")
	await process_frame
	var gb: Button = ui.content.find_child("cg_tupo", true, false)
	var gk: Button = ui.content.find_child("cg_kaizong", true, false)
	ok("gallery", gb != null and not gb.disabled and gk != null and gk.disabled)
	ui.close()
	ui.open_page("settings")
	await process_frame
	ok("cg_toggle", ui.content.find_child("cg_cb", true, false) != null)
	ui.close()
	# 转场：无界面时直接换
	var hit := [false]
	CloudWipe.run(main, func() -> void: hit[0] = true)
	ok("wipe_headless_immediate", hit[0])
	main.go_ui("map")
	await process_frame
	ok("go_ui_switches", main._which == "map")
	main.go_ui("sect")
	await process_frame
	ok("go_ui_back", main._which == "sect")
	AppSettings.setv("cg_seen", "")
	print("R42_ART_ALL_PASS" if fails == 0 else "R42_ART_FAILS %d" % fails)
	quit(0 if fails == 0 else 1)
