extends SceneTree
## v63：点弟子看详情（场景内弟子卡）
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


func frames(k: int) -> void:
	for i in k:
		await process_frame


func run() -> void:
	SaveData.dir = "/tmp/v63-card/"
	DirAccess.make_dir_recursive_absolute(SaveData.dir)
	main = load("res://main.gd").new()
	root.add_child(main)
	await process_frame
	var rt: GameRuntime = main.runtime
	rt.import_game(FileAccess.get_file_as_string("res://tests/scen/s2_full.json"))
	rt.running = false
	main.go("sect")
	await frames(4)
	var sect: Node = main._cur
	var it: SectInteract = sect.interact
	main.ui.close()
	await frames(2)
	var d: Dictionary = {}
	for x in rt.state["disciples"]:
		if not x.get("away", false):
			d = x
			break
	var seed := float(d["seed"])
	# 点中弟子 → 跟随 + 卡片
	var cam: Camera3D = root.get_viewport().get_camera_3d()
	(cam as Orbit).snap_goals()
	await frames(3)
	var sp := cam.unproject_position(sect.anim.pos_of(seed) + Vector3(0, 0.9, 0))
	var hit: Dictionary = it.pick(sp)
	ok("pick_disciple", hit.get("kind", "") == "disciple", str(hit))
	it.start_follow(seed)
	await frames(30)
	ok("card_visible", it.follow_bar.visible)
	ok("card_name", it.follow_label.text == str(d["name"]), it.follow_label.text)
	ok("card_info_rank_realm", it.follow_info.text.contains(SectInteract.RANKS[clampi(int(d["rank"]), 0, 3)]) and it.follow_info.text.contains(SectInteract.REALMS[clampi(int(d["realm"]), 0, 5)]), it.follow_info.text)
	ok("card_xp", it.follow_xp.visible and is_equal_approx(it.follow_xp.value, minf(float(d["xp"]), it.follow_xp.max_value)))
	ok("card_traits", it.follow_traits.text.contains("悟性 %d" % int(d["comp"])), it.follow_traits.text)
	ok("card_portrait", it.follow_por.texture != null)
	ok("card_inside_screen", root.get_viewport().get_visible_rect().encloses(it.follow_bar.get_global_rect()), str(it.follow_bar.get_global_rect()))
	# 卡片随状态刷新
	d["xp"] = float(d["xp"]) + 0.5
	await frames(45)
	it.refresh_card()
	ok("card_refresh", is_equal_approx(it.follow_xp.value, minf(float(d["xp"]), it.follow_xp.max_value)))
	# 晋升按钮：和门人录同一规则
	var i: int = it.disciple_index(seed)
	var pr: Dictionary = rt.actions.promotion(i)
	ok("promote_btn_matches", it.follow_promote.visible == (not pr.is_empty()))
	# 找一个可以晋升的弟子试按
	var done := false
	for j in rt.state["disciples"].size():
		var p2: Dictionary = rt.actions.promotion(j)
		if not p2.is_empty() and p2["ok"]:
			rt.state["res"]["stone"] = 999999.0
			for k in rt.state["res"]: rt.state["res"][k] = 999999.0
			var dj: Dictionary = rt.state["disciples"][j]
			var rk0 := int(dj["rank"])
			it.start_follow(float(dj["seed"]))
			it.refresh_card()
			ok("promote_enabled", not it.follow_promote.disabled)
			it.promote_followed()
			ok("promote_works", int(dj["rank"]) == rk0 + 1, str(dj["rank"]))
			done = true
			break
	print("promote tried: ", done)
	# 门人录
	it.open_roster()
	await frames(3)
	ok("roster_opens", main.ui.visible if "visible" in main.ui else true)
	main.ui.close()
	await frames(2)
	it.stop_follow()
	await frames(3)
	ok("card_hidden_after_stop", not it.follow_bar.visible)
	print("V63_CARD_ALL_PASS" if fails == 0 else "V63_CARD_FAIL %d" % fails)
	quit(0 if fails == 0 else 1)
