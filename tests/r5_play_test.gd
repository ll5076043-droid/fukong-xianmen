extends SceneTree
## R5 玩法补齐：灵光连击、灵晶聚气、灵潮极光、一键布局、新手引导 / 隐私、坊市保留、法阵特效。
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
	SaveData.dir = "/tmp/r5-play/"
	DirAccess.make_dir_recursive_absolute(SaveData.dir)
	var main: Node = load("res://main.gd").new()
	root.add_child(main)
	await process_frame
	var ui: GameUI = main.ui
	var rt: GameRuntime = main.runtime
	var s: Dictionary = rt.state
	ok(not GameUI.should_onboard(), "no guide popup under test runner")
	ok(not ui.sheet.visible, "sheet closed at start in tests")
	# ---- 灵光连击 ----
	for i in 3:
		rt.sim.spawn_orb()
	var uids: Array = rt.sim.orb_payloads.map(func(o): return int(o["uid"]))
	ok(uids.size() >= 3, "orbs spawned")
	s["res"]["qi"] = 0.0
	var base := 12 + 4 * int(s["level"])
	var r1: Dictionary = ui.commands.run("orb", {"uid": uids[0], "now": 100.0})
	var r2: Dictionary = ui.commands.run("orb", {"uid": uids[1], "now": 101.0})
	var r3: Dictionary = ui.commands.run("orb", {"uid": uids[2], "now": 110.0})
	ok(r1["ok"] and int(r1["combo"]) == 1 and int(r1["gain"]) >= base, "first orb no combo")
	ok(int(r2["combo"]) == 2 and int(r2["gain"]) > int(r1["gain"]) - (8 + 2 * int(s["level"])), "second orb within 3.5s combos")
	ok(str(r2["txt"]).contains("连击"), "combo text")
	ok(int(r3["combo"]) == 1, "combo resets after gap")
	# ---- 灵晶聚气 ----
	var cid := -1
	for b in s["buildings"]:
		if str(b["type"]) == "crystal":
			cid = int(b["id"])
	if cid < 0:
		s["buildings"].append({"id": 9901, "type": "crystal", "x": 30, "z": 30, "lvl": 1, "rot": 0})
		cid = 9901
	s["res"]["qi"] = 0.0
	var c1: Dictionary = ui.commands.run("crystal", {"id": cid, "now": 500.0})
	var c2: Dictionary = ui.commands.run("crystal", {"id": cid, "now": 510.0})
	var c3: Dictionary = ui.commands.run("crystal", {"id": cid, "now": 531.0})
	ok(c1["ok"] and int(c1["gain"]) >= 30 and s["res"]["qi"] > 0.0, "crystal gathers qi")
	ok(not c2["ok"] and str(c2["txt"]).contains("回气"), "crystal cooldown")
	ok(c3["ok"], "crystal ready after 30s")
	ok(not ui.commands.run("crystal", {"id": int(s["buildings"][0]["id"]) if str(s["buildings"][0]["type"]) != "crystal" else -5})["ok"], "non-crystal refused")
	if cid == 9901:
		s["buildings"] = s["buildings"].filter(func(b): return int(b["id"]) != 9901)
	# ---- 一键布局 ----
	var before: int = s["buildings"].size()
	var lr: Dictionary = ui.execute("layout")
	ok(lr["ok"], "layout ran: " + str(lr.get("txt", "")))
	var hall: Dictionary = {}
	for b in s["buildings"]:
		if str(b["type"]) == "hall":
			hall = b
	ok(not hall.is_empty() and int(hall["x"]) == -1 and int(hall["z"]) == -1, "hall on axis")
	# 没有任何两座建筑重叠
	var occ := {}
	var overlap := false
	for b in s["buildings"]:
		var sz := int(rt.sim.B[b["type"]]["s"])
		for i in sz:
			for j in sz:
				var k := Vector2i(int(b["x"]) + i, int(b["z"]) + j)
				if occ.has(k):
					overlap = true
				occ[k] = true
	ok(not overlap, "no overlapping buildings after layout")
	ok(s["buildings"].size() <= before, "layout never adds buildings")
	# ---- 灵潮 / 极光 / 法阵 ----
	var sect: Node = main._cur
	var vfx: SectVfx = sect.vfx
	ok(vfx.tide_k == 0.0, "aurora off normally")
	var fired0 := int(vfx.fired.get("tide", 0))
	s["_tide"]["next"] = 0
	s["day"] = maxi(1, int(s["day"]))
	rt.sim.tide_tick()
	ok(int(s["_tide"]["on"]) == 1, "tide started")
	for i in 90:
		await process_frame
	ok(int(vfx.fired.get("tide", 0)) == fired0 + 1, "tide fx fired once %d->%d" % [fired0, int(vfx.fired.get("tide", 0))])
	ok(vfx.tide_k > 0.0 and float(vfx.sky._sky_mat.get_shader_parameter("aur_k")) > 0.0, "aurora fades in")
	ok(int(vfx.fired.get("rune", 0)) >= 1, "rune circle used")
	ok(load("res://art/fx/rune_circle.png") != null, "rune texture")
	ui.open_page("overview")
	await process_frame
	ok(ui.content.find_child("TideLine", true, false) != null, "tide line in overview")
	ok(ui.content.find_child("LayoutCard", true, false) != null, "layout card in overview")
	s["_tide"]["t"] = 1
	rt.sim.tide_tick()
	ok(int(s["_tide"]["on"]) == 0, "tide ends")
	var f0 := int(vfx.fired.get("text", 0))
	vfx.fx_orb(Vector3(0, 3, 0), 20, 3)
	ok(int(vfx.fired.get("text", 0)) == f0 + 1, "orb float text")
	# ---- 坊市保留 / 引导 / 隐私 ----
	ui.open_page("market")
	await process_frame
	var mk: Label = ui.content.find_child("MarketKeep", true, false)
	ok(mk != null and mk.text.contains(str(int(rt.sim.mkt_keep()))), "market keep shown")
	ui.open_page("guide")
	await process_frame
	ok(ui.content.find_child("ConsentLine", true, false) != null, "consent line on guide")
	ok(ui.content.find_children("Guide_*", "", true, false).size() == GameUI.GUIDE_ROWS.size(), "guide rows")
	var gs: Button = ui.content.find_child("guide_start", true, false)
	ok(gs != null, "guide start button")
	ui.open_page("settings")
	await process_frame
	ok(ui.content.find_child("PrivacyCard", true, false) != null, "privacy card in settings")
	ok(AppSettings.KEYS.has("onboard") and AppSettings.KEYS.has("consent"), "settings keys")
	ui.close()
	if fails == 0:
		print("R5_PLAY_ALL_PASS")
	AudioKit.quit_tree(self)
