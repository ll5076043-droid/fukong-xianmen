extends SceneTree
## v113：点有名人物（长老、岛上访客与使团、云下官道上赶路的州中人物）弹人物卡、镜头跟随；交谈按钮；离开云下视角自动停止跟随。
var fails := 0
var n := 0


func ok(name: String, c: bool, info := "") -> void:
	n += 1
	if c:
		print("PASS ", name, " ", info)
	else:
		fails += 1
		print("FAIL ", name, " ", info)


func _init() -> void:
	run.call_deferred()


func wait(k: int) -> void:
	for i in k:
		await process_frame


func run() -> void:
	SaveData.dir = "/tmp/r38-test/"
	DirAccess.make_dir_recursive_absolute(SaveData.dir)
	var main: Node = load("res://main.gd").new()
	root.add_child(main)
	await process_frame
	var rt: GameRuntime = main.runtime
	rt.import_game(FileAccess.get_file_as_string("res://tests/scen/s2_full.json"))
	rt.running = false
	main.go("sect")
	main.ui.close()
	await wait(20)
	var sect: Node = main._cur
	var it: SectInteract = sect.interact
	var L: MainlandLife = sect.mainland.life
	var R: Realms = rt.realms
	var cam := root.get_viewport().get_camera_3d()
	# 访客
	rt.world.W["evq"].clear()
	R.queue("rm_seek", R.npc("w1"))
	rt.world.visit_daily(true, "greet")
	L._upd_realm()
	ok("guest_points", L.guest_pts.has("w1") and L.guest_pts.size() == 2, str(L.guest_pts.keys()))
	var gp: Vector3 = sect.npc_pos("w1")
	it.tap(cam.unproject_position(gp + Vector3.UP * 0.9))
	ok("tap_guest_follows", it.follow_npc == "w1" and it.following(), it.follow_npc)
	it.refresh_card()
	ok("guest_card", it.follow_label.text.contains(str(R.npc("w1")["n"])) and it.follow_info.text.contains("登门") and it.follow_traits.text.contains("性格"), it.follow_label.text + " | " + it.follow_info.text + " | " + it.follow_traits.text)
	ok("guest_card_buttons", it.follow_talk_btn.visible and not it.follow_roster.visible and not it.follow_xp.visible)
	var cf: Vector3 = it.cam.follow.call()
	ok("cam_follow_pos", cf.distance_to(gp) < 3.0, str(cf))
	it.talk_followed()
	await wait(2)
	ok("talk_opens", main.ui.talk_target == "w1" and main.ui.page == "talk", main.ui.page)
	main.ui.close()
	# 使团
	var env := ""
	for k in L.guest_pts:
		if str(k).begins_with("f"):
			env = str(k)
	it.start_follow_npc(env)
	it.refresh_card()
	ok("envoy_card", it.follow_info.text.contains("来访使团") and it.follow_traits.text.contains("好感"), it.follow_label.text + " | " + it.follow_info.text)
	# 长老
	var ep: Array = []
	for np in sect.npc_points():
		if str(np[0]).begins_with("elder:"):
			ep = np
	if not ep.is_empty():
		it.tap(cam.unproject_position(ep[1]))
		it.refresh_card()
		ok("tap_elder", it.follow_npc == str(ep[0]) and it.follow_info.text.contains("长老"), it.follow_label.text + " | " + it.follow_info.text)
	else:
		ok("elders_present", false, "no elders in save")
	# 弟子仍可点，卡上有交谈与门人录
	var d0: Dictionary = {}
	for d in rt.state["disciples"]:
		if not d.get("away", false):
			d0 = d
			break
	it.start_follow(float(d0["seed"]))
	it.refresh_card()
	ok("disciple_card", it.follow_npc == "" and it.follow_roster.visible and it.follow_talk_btn.visible and it.follow_talk == AiController.disciple_key(d0))
	# 云下官道上赶路的人
	R.st()["npcs"]["w0"]["go"] = 1 if int(R.st()["npcs"]["w0"]["r"]) != 1 else 2
	R.st()["npcs"]["w0"]["gt"] = 0.5
	L.sync()
	L._upd_realm()
	ok("traveler_hidden_above", not sect.npc_pos("w0") != Vector3.INF)
	sect.mview.look_at_point(L.to_global(L.trav_pts["w0"]))
	await wait(3)
	ok("traveler_point", sect.npc_pos("w0") != Vector3.INF)
	it.start_follow_npc("w0")
	it.refresh_card()
	ok("traveler_card", it.follow_info.text.contains("赶往"), it.follow_info.text)
	sect.mview.leave()
	await wait(3)
	ok("leave_stops_follow", not it.following() and it.follow_npc == "")
	print("R38_NPC_SUMMARY %d / %d" % [n - fails, n])
	if fails == 0:
		print("R38_NPC_ALL_PASS")
	quit(0 if fails == 0 else 1)
