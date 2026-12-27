extends SceneTree
## v102：云下九州人事接上世界模拟——行军、围城、商队、村民、出征御剑、来访使者、分舵、九州传闻与下云查看。
## godot --headless --path . --script res://tests/r33_life_test.gd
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
	SaveData.dir = "/tmp/r33-test/"
	DirAccess.make_dir_recursive_absolute(SaveData.dir)
	var main: Node = load("res://main.gd").new()
	root.add_child(main)
	await process_frame
	var rt: GameRuntime = main.runtime
	rt.import_game(FileAccess.get_file_as_string("res://tests/scen/s2_full.json"))
	rt.running = false
	var rn0: int = rt.sim.rng_n
	main.go("sect")
	await wait(10)
	var sect: Node = main._cur
	var ml: Mainland = sect.mainland
	ok("life_built", ml.life != null)
	var L: MainlandLife = ml.life
	ok("figures_baked", L.frames.has("fig_walk0_0") and L.frames.has("horse_walk0") and (L.frames["fig_walk0_0"] is ArrayMesh))
	ok("village_pts", ml.village_pts.size() >= 40, str(ml.village_pts.size()))
	L._upd_villagers()
	ok("villagers", L.villager_count >= 100 and L.villagers[0].mm.visible_instance_count > 0, str(L.villager_count))
	# v106：村镇兴衰——建成 / 翻新 / 焚毁 随州情显隐，村民随人口
	var R: Realms = rt.realms
	ok("vil_slots", ml.vil_slots.size() >= ml.village_count * 10 and ml.village_reg.size() == ml.village_count, "%d slots" % ml.vil_slots.size())
	var stb: Dictionary = R.settlements()
	for k in stb:
		stb[k] = {"h": 0.3, "up": 0.0, "ru": 0.0}
	L.sync()
	var small: int = int(ml.vil_shown["base"])
	for k in stb:
		stb[k] = {"h": 1.0, "up": 0.0, "ru": 0.0}
	L.sync()
	var big: int = int(ml.vil_shown["base"])
	ok("vil_grow", big > small + ml.village_count * 3 and int(ml.vil_shown["up"]) == 0, "%d -> %d" % [small, big])
	for k in stb:
		stb[k] = {"h": 1.0, "up": 1.0, "ru": 0.0}
	L.sync()
	ok("vil_upgrade", int(ml.vil_shown["up"]) > big * 0.8, str(ml.vil_shown))
	var rr: int = int(ml.village_reg[0])
	var nv0 := 0
	for g in L._vill_groups:
		if int(g["r"]) == rr:
			nv0 += int(g["n"])
	stb[str(rr)] = {"h": 1.0, "up": 1.0, "ru": 0.6}
	L.sync()
	var nv1 := 0
	for g in L._vill_groups:
		if int(g["r"]) == rr:
			nv1 += int(g["n"])
	ok("vil_ruin", int(ml.vil_shown["ruin"]) > 10 and L.town_smoke_count >= 1 and nv1 < nv0, "%s smoke %d folk %d->%d" % [str(ml.vil_shown), L.town_smoke_count, nv0, nv1])
	# v107：州仙宫立在州城外
	var pr := -1
	for k in ml.cities:
		pr = int(k)
		break
	R.palaces()[str(pr)] = 2
	L.sync()
	ok("palace_model", L.palace_count == 1 and L.palace_node.get_child_count() == 1, str(L.palace_count))
	R.palaces().clear()
	L.sync()
	ok("palace_cleared", L.palace_count == 0, str(L.palace_count))
	R.st().erase("bld")
	L.sync()
	ok("vil_restore", int(ml.vil_shown["ruin"]) == 0 and L.town_smoke_count == 0, str(ml.vil_shown))
	L._upd_caravans()
	ok("caravans", L.caravans.size() >= 10 and L.caravan_on >= 5, "%d on %d" % [L.caravans.size(), L.caravan_on])
	var w := rt.world
	# 战事
	for war in w.W["wars"].duplicate():
		w.W["wars"].erase(war)
	var a := -1
	var b := -1
	for f in w.W["fac"].size():
		if w.W["fac"][f]["alive"] and not w.regions_of(f).is_empty():
			if a < 0: a = f
			elif b < 0: b = f
	w.W["wars"].append({"a": a, "b": b, "since": w.W["d"], "score": 0})
	L.sync()
	ok("army_spawned", L.army_count == 1 and L.soldier_count == MainlandLife.ATT_N + MainlandLife.DEF_N, "%d %d" % [L.army_count, L.soldier_count])
	var A: Dictionary = L.army_mm.values()[0]
	L._upd_armies(0.1)
	var p0: Vector3 = (A["att"] as MainlandLife.Crowd).first
	L._upd_armies(5.0)
	var p1: Vector3 = (A["att"] as MainlandLife.Crowd).first
	ok("army_marches", p0.distance_to(p1) > 10.0, str(p0.distance_to(p1)))
	ok("army_on_ground", absf(p1.y - L.gy(p1.x, p1.z)) < 0.5)
	L._upd_armies(10000.0)
	ok("army_camps", float(A["d"]) >= float(A["len"]) - 0.01 and (A["att"] as MainlandLife.Crowd).fr.size() == 1)
	var camp_p: Vector3 = (A["att"] as MainlandLife.Crowd).first
	ok("camp_outside_city", camp_p.distance_to(L.city_pos(int(A["tgt"]))) > 60.0, str(camp_p.distance_to(L.city_pos(int(A["tgt"])))))
	w.W["wars"][0]["score"] = 3
	L.sync()
	ok("battle_puff", L._puffs.size() >= 1)
	# 与本宗交战：敌军开到宗门正下方
	w.W["wars"].append({"a": b, "b": "P", "since": w.W["d"], "score": 0})
	L.sync()
	var toP: Dictionary = L.army_mm.get("%d_P" % b, {})
	ok("war_on_us", not toP.is_empty() and int(toP["tgt"]) == WorldIsles.HOME, str(L.army_mm.keys()))
	w.W["wars"].pop_back()
	L.sync()
	ok("army_removed", L.army_count == 1 and L.get_node_or_null("Army_%d_P" % b) == null or L.army_count == 1)
	# 围城
	var cr: int = ml.cities.keys()[0]
	w.W["regions"][cr]["war"] = 1
	L.sync()
	ok("siege_smoke", L.siege_count >= 1 and L.smokes.get_child_count() >= 3, str(L.siege_count))
	w.W["regions"][cr]["war"] = 0
	# 商路：交战双方之间的商队停下
	var stopped := false
	for c in L.caravans:
		if not c["on"] and (int(c["a"]) == cr or int(c["b"]) == cr):
			stopped = true
	ok("caravan_stops_at_war", stopped)
	# 出征
	var r_go: int = int(w.regions_of(a)[0]["id"])
	var res: Dictionary = w.dispatch("envoy", r_go, {})
	ok("dispatch", not res.has("err"), str(res))
	L._upd_flyers()
	ok("flyer", L.flyer_count >= 1, str(L.flyer_count))
	var m: Dictionary = w.W["missions"][w.W["missions"].size() - 1]
	m["p"] = 0.5
	L._upd_flyers()
	var fp: Vector3 = L.flyer_pos[L.flyer_count - 1]
	var dst := L.mission_target(m)
	ok("flyer_midway", fp.distance_to(MainlandLife.SECT_DEPART) > 50.0 and fp.distance_to(dst) > 50.0, str(fp))
	m["ph"] = "stay"
	L._upd_flyers()
	fp = L.flyer_pos[L.flyer_count - 1]
	ok("flyer_over_city", Vector2(fp.x - dst.x, fp.z - dst.z).length() < 20.0 and fp.y > dst.y + 20.0, str(fp))
	# 来访
	w.visit_daily(true, "greet", b)
	L.sync()
	L._upd_flyers()
	ok("envoys", L.envoy_count == 3, str(L.envoy_count))
	L._clock += 100.0
	L._upd_flyers()
	var ep: Vector3 = L.flyer_pos[L.flyer_count]
	ok("envoy_at_gate", ep.distance_to(MainlandLife.SECT_GATE) < 12.0, str(ep))
	w.W["evq"].clear()
	L.sync()
	L._upd_flyers()
	ok("envoys_leave", L.envoy_count == 0)
	# 分舵
	w.W["regions"][r_go]["own"] = "P"   # 分舵只能设在本宗据有的州
	w.ensure()["br"][str(r_go)] = {"lvl": 1, "since": 0, "earn": 0}
	L.sync()
	var nbr: int = w.ensure()["br"].size()
	ok("branch_hall", L.branch_count >= 1 and L.branch_count <= nbr and L.branches.get_node_or_null("Branch_%d" % r_go) != null, "%d %d" % [L.branch_count, nbr])
	# 九州传闻 + 下云
	var mv: MainlandView = sect.mview
	ok("mview", mv != null)
	w.chron("⚔️ " + w.fname(a) + "向" + w.fname(b) + "宣战。", "war")
	mv._cool = 0.0
	await wait(2)
	ok("rumor_shown", mv.rumor.visible and mv.rumor_btn.visible and mv.last_rumor.contains("宣战"), mv.last_rumor)
	mv.rumor_btn.pressed.emit()
	await wait(2)
	ok("dive", mv.viewing and mv.back_btn.visible and mv.cam.bound > 1000.0)
	var cam := mv.cam
	for i in 120:
		await process_frame
	ok("cam_below_clouds", cam.global_position.y < -60.0, str(cam.global_position))
	mv.leave()
	for i in 120:
		await process_frame
	ok("back_to_sect", not mv.viewing and cam.global_position.y > -10.0 and cam.bound < 200.0, str(cam.global_position))
	# 九州页「下到云海看此州」：从地图回宗门并下云
	main.ui.is_map = true
	main.go("map")
	await wait(4)
	main.go("dive:%d" % r_go)
	await wait(4)
	var mv2: MainlandView = main._cur.get("mview")
	ok("dive_from_map", main._which == "sect" and mv2 != null and mv2.viewing and not main.ui.is_map)
	main._notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	ok("back_key_leaves_view", not mv2.viewing)
	# v109：域外魔潮画面
	var L9: MainlandLife = main._cur.mainland.life if main._cur.get("mainland") != null else null
	if rt.realms != null and L9 != null:
		var rm := -1
		for k in L9.ml.cities:
			if int(k) != WorldIsles.HOME:
				rm = int(k)
				break
		rt.state["ascended"] = true
		rt.realms.mj()["r"] = rm
		rt.realms.mj()["d0"] = float(rt.world.W["d"])
		L9.sync()
		for i in 10:
			await process_frame
		L9._upd_mojie()
		ok("mojie_view", L9.mojie != null and L9.mojie.visible and L9.mojie_count == MainlandLife.MO_MEN + MainlandLife.MO_WOLF / 2 + 1 and L9.mo_men.mm.visible_instance_count == MainlandLife.MO_MEN, "count %d" % L9.mojie_count)
		ok("mojie_wolf_frames", L9.mo_wolves.fr.size() == 4)
		# v111：心魔 / 妖兽两型的画面
		rt.realms.mj()["k"] = "xin"
		L9.sync()
		L9._upd_mojie()
		ok("mojie_xin_view", L9.mojie_count == 18 and not L9.mo_dragon.visible, "count %d" % L9.mojie_count)
		rt.realms.mj()["k"] = "yao"
		L9.sync()
		L9._upd_mojie()
		ok("mojie_yao_view", L9.mojie_count == MainlandLife.MO_WOLF + 1 and L9.mo_men.mm.visible_instance_count == 0, "count %d" % L9.mojie_count)
		rt.realms.mj()["k"] = "tian"
		L9.sync()
		# v111：分宗
		rt.realms.branches()[str(rm)] = {"lead": "测试", "realm": 4, "lv": 2, "d0": 0.0}
		L9.sync()
		ok("fenzong_view", L9.fz_count == 1 and L9.fz_node.get_child_count() == 1, str(L9.fz_count))
		rt.realms.branches().erase(str(rm))
		L9.sync()
		var rift_at: Vector3 = L9.mo_rift.position
		ok("mojie_rift_above", rift_at.y > L9.city_pos(rm).y + 150.0, str(rift_at))
		rt.realms.mj()["win"] = rm
		rt.realms.mj()["r"] = -1
		rt.realms.mj()["n"] = int(rt.realms.mj()["n"]) + 1
		L9.sync()
		L9._upd_flyers()
		ok("mojie_strike", not L9._strike.is_empty() and L9.strike_count == 10, str(L9.strike_count))
		L9._strike["t0"] = L9._clock - MainlandLife.STRIKE_T - 1.0
		L9._upd_mojie()
		ok("mojie_gone", not L9.mojie.visible and L9.mojie_count == 0)
	ok("rng_untouched", rt.sim.rng_n == rn0)
	print("R33_LIFE_SUMMARY %d / %d" % [n - fails, n])
	if fails == 0:
		print("R33_LIFE_ALL_PASS")
	quit(1 if fails else 0)
