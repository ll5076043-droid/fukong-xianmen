extends SceneTree
## v103：两界互通——凡人四方势力、武者、修士人物各有性格；天道按性格派事（州中自生事、找上门）；
## 找上门的事件可处理并改好感、收徒；存档往返；对拍旧版规则时不挂；云海小字、赶路人物、山门外候着的人。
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
	SaveData.dir = "/tmp/r34-test/"
	DirAccess.make_dir_recursive_absolute(SaveData.dir)
	var main: Node = load("res://main.gd").new()
	root.add_child(main)
	await process_frame
	var rt: GameRuntime = main.runtime
	rt.import_game(FileAccess.get_file_as_string("res://tests/scen/s2_full.json"))
	rt.running = false
	var R: Realms = rt.realms
	ok("realms_on", R != null and rt.world.realms == R)
	var S: Dictionary = R.st()
	var npcs: Dictionary = S["npcs"]
	var kinds := {}
	var names := {}
	var trs := {}
	for id in npcs:
		var p: Dictionary = npcs[id]
		kinds[str(p["kind"])] = int(kinds.get(str(p["kind"]), 0)) + 1
		names[str(p["n"])] = true
		trs[Realms.traits_text(p)] = true
		if (p["tr"] as Array).size() != 2 or str(p["tr"][0]) == str(p["tr"][1]):
			ok("two_traits_" + str(id), false)
	ok("npc_counts", int(kinds.get("gov", 0)) == 9 and int(kinds.get("wu", 0)) == 9 and int(kinds.get("biao", 0)) == 9 and int(kinds.get("shang", 0)) == 9 and int(kinds.get("wander", 0)) == 12 and int(kinds.get("cult", 0)) == 16, str(kinds))
	ok("unique_names", names.size() == npcs.size(), "%d/%d" % [names.size(), npcs.size()])
	ok("varied_traits", trs.size() >= 40, str(trs.size()))
	ok("powers", (S["pw"] as Dictionary).size() == 9 and (S["pw"]["4"] as Dictionary).size() == 4)
	# 性格影响行为：好斗者闯山门的权重高于淡泊者
	var hot := {"tr": ["haodou", "aoman"]}
	var cool := {"tr": ["danbo", "jinshen"]}
	ok("trait_values", Realms.val(hot, "b") * Realms.val(hot, "p") > 3.0 * Realms.val(cool, "b") * Realms.val(cool, "p"))
	# 天道拨动：州中自生事写进编年
	var c0: int = rt.world.W["chron"].size()
	var rn0: int = rt.sim.rng_n
	for i in 30:
		R.step()
	var npc_chron := 0
	for c in rt.world.W["chron"]:
		if str(c.get("k", "")) == "npc":
			npc_chron += 1
	ok("npc_acts_log", (S["log"] as Array).size() >= 25, str((S["log"] as Array).size()))
	ok("npc_acts_chron_some", npc_chron >= 4 and npc_chron <= 22, str(npc_chron))
	ok("world_rng_untouched", rt.sim.rng_n == rn0, "%d %d" % [rt.sim.rng_n, rn0])
	# 找上门：每种都能排上并处理
	rt.world.W["evq"].clear()
	for id in Realms.KNOCK:
		rt.world.W["evq"].clear()
		var who: Dictionary = {}
		for pid in npcs:
			var p: Dictionary = npcs[pid]
			var want := {"rm_seek": "wander", "rm_challenge": "wu", "rm_tribute": "gov", "rm_beast": "gov", "rm_trade": "shang", "rm_feud": "gov", "rm_cult": "cult"}[id] as String
			if str(p["kind"]) == want and int(p.get("go", -1)) < 0:
				who = p
				break
		var okq := R.queue(id, who)
		var ev: Dictionary = rt.world.W["evq"][0] if not rt.world.W["evq"].is_empty() else {}
		var body: Dictionary = rt.world.build_body(id, ev.get("data", {})) if not ev.is_empty() else {}
		ok("knock_" + id, okq and not ev.is_empty() and str(body.get("txt", "")).contains(str(who["n"])) and (body.get("ch", []) as Array).size() >= 2, str(body.get("txt", "")))
		if ev.is_empty():
			continue
		var fav0 := int(who["fav"])
		rt.state["res"]["stone"] = 99999
		rt.state["res"]["pill"] = 99
		var d0: int = rt.state["disciples"].size()
		var res: Dictionary = rt.world.resolve_event(int(ev["uid"]), 0)
		ok("resolve_" + id, bool(res.get("ok", false)) and rt.world.W["evq"].is_empty(), str(res))
		if id == "rm_seek":
			var dl: Array = rt.state["disciples"]
			var cap: int = rt.actions.capacity()
			if d0 < cap:
				var nd: Dictionary = dl[dl.size() - 1]
				var pv: Dictionary = rt.world.profile_view(nd)
				ok("seek_joined", dl.size() == d0 + 1 and str(nd["name"]) == str(who["n"]) and str(pv["pers"]) == Realms.traits_text(who), "%s %s" % [str(nd["name"]), str(pv["pers"])])
				ok("seek_replaced", str(R.npc(str(who["id"]))["n"]) != str(who["n"]))
		elif id != "rm_trade":
			ok("fav_changed_" + id, int(who["fav"]) != fav0 or id in ["rm_tribute"], "%d->%d" % [fav0, int(who["fav"])])
	# 天道随机找上门（多拨几次一定会来）
	rt.world.W["evq"].clear()
	S["lk"] = -99.0
	var got := false
	for i in 80:
		R.step()
		if not rt.world.W["evq"].is_empty():
			got = true
			break
		S["lk"] = -99.0
	ok("tiandao_knocks", got, R.last_knock)
	# v104：凡间供奉——本宗领地按势与好感每日交灵石；离心不交、繁荣下降
	var home := -1
	for r in rt.world.W["regions"].size():
		if WorldCore.is_player(rt.world.W["regions"][r]["own"]):
			home = r
			break
	ok("has_home_region", home >= 0)
	if home >= 0:
		for k in ["gov", "wu", "biao", "shang"]:
			S["pw"][str(home)][k]["fav"] = 50
			S["pw"][str(home)][k]["pow"] = 60
		var t: Dictionary = R.tribute_of(home)
		ok("tribute_amount", int(t["stone"]) >= 20 and not bool(t["unrest"]), str(t))
		rt.state["res"]["stone"] = 1000
		var s0: float = rt.state["res"]["stone"]
		S["pd"] = int(floor(float(rt.world.W["d"]))) - 1
		R.step()
		ok("tribute_paid", float(rt.state["res"]["stone"]) >= s0 + float(t["stone"]) - 1.0 and int(S["trib"]) >= int(t["stone"]), "%s -> %s" % [str(s0), str(rt.state["res"]["stone"])])
		var hi := int(t["stone"])
		for k in ["gov", "wu", "biao", "shang"]:
			S["pw"][str(home)][k]["fav"] = 90
		ok("more_fav_more_tribute", int(R.tribute_of(home)["stone"]) > hi)
		for k in ["gov", "wu", "biao", "shang"]:
			S["pw"][str(home)][k]["fav"] = -60
		var pros0: float = rt.world.W["regions"][home]["pros"]
		ok("unrest_no_tribute", bool(R.tribute_of(home)["unrest"]) and int(R.tribute_of(home)["stone"]) == 0)
		S["pd"] = int(floor(float(rt.world.W["d"]))) - 1
		R.step()
		ok("unrest_pros_drop", float(rt.world.W["regions"][home]["pros"]) < pros0, "%s %s" % [str(pros0), str(rt.world.W["regions"][home]["pros"])])
		# 掌事人好感带动势力
		var head: Dictionary = R.npc("m%dgov" % home)
		var pf: int = S["pw"][str(home)]["gov"]["fav"]
		R._fav(head, 20)
		ok("head_moves_power", int(S["pw"][str(home)]["gov"]["fav"]) == pf + 10)
		var other := (home + 1) % 9
		if not WorldCore.is_player(rt.world.W["regions"][other]["own"]):
			ok("no_tribute_foreign", int(R.tribute_of(other)["stone"]) == 0)
	# v105：九州人口
	var tp: float = R.total_pop()
	ok("pop_init", R.pops().size() == 9 and tp > 300.0 and tp < 1500.0, str(R.pops()))
	var peace := -1
	var warr := -1
	for r in 9:
		var rg: Dictionary = rt.world.W["regions"][r]
		rg["dis"] = ""
		if peace < 0 and r != home:
			peace = r
		elif warr < 0 and r != home:
			warr = r
	rt.world.W["regions"][peace]["pros"] = 90
	rt.world.W["regions"][peace]["war"] = 0
	rt.world.W["regions"][warr]["war"] = 1
	var p0: float = R.pop(peace)
	var w0: float = R.pop(warr)
	R.grow_pop()
	ok("pop_grows_prosperous", R.pop(peace) > p0, "%s -> %s" % [str(p0), str(R.pop(peace))])
	ok("pop_falls_war", R.pop(warr) < w0, "%s -> %s" % [str(w0), str(R.pop(warr))])
	rt.world.W["regions"][warr]["war"] = 0
	if home >= 0:
		for k in ["gov", "wu", "biao", "shang"]:
			S["pw"][str(home)][k]["fav"] = 50
		S["pop"][str(home)] = 50.0
		var lo := int(R.tribute_of(home)["stone"])
		S["pop"][str(home)] = 180.0
		var hi2 := int(R.tribute_of(home)["stone"])
		ok("pop_scales_tribute", hi2 > lo * 2, "%d %d" % [lo, hi2])
	# 妖兽袭村不管：人口折损
	rt.world.W["evq"].clear()
	var gv: Dictionary = R.npc("m%dgov" % peace)
	R.queue("rm_beast", gv)
	var bev: Dictionary = rt.world.W["evq"][0]
	var bp0: float = R.pop(peace)
	rt.world.resolve_event(int(bev["uid"]), 2)
	ok("beast_ignored_pop_loss", R.pop(peace) < bp0, "%s -> %s" % [str(bp0), str(R.pop(peace))])
	# v106：村镇兴衰
	var sb: Dictionary = R.settlement(peace)
	sb["h"] = 0.3
	sb["up"] = 0.0
	sb["ru"] = 0.0
	rt.world.W["regions"][peace]["war"] = 0
	rt.world.W["regions"][peace]["pros"] = 90
	S["pop"][str(peace)] = 160.0
	R.grow_towns()
	ok("town_builds", float(sb["h"]) > 0.3 and float(sb["up"]) > 0.0, str(sb))
	rt.world.W["regions"][peace]["war"] = 1
	var h1 := float(sb["h"])
	R.grow_towns()
	ok("town_war_burns", float(sb["ru"]) > 0.05 and float(sb["h"]) <= h1, str(sb))
	ok("town_word_ruin", R.town_word(peace).find("焚毁") >= 0, R.town_word(peace))
	rt.world.W["regions"][peace]["war"] = 0
	var ru1 := float(sb["ru"])
	R.grow_towns()
	ok("town_rebuilds", float(sb["ru"]) < ru1, str(sb))
	# v107：赈济、州仙宫、供奉溢出、失地罢兵
	var Sx: Dictionary = rt.state
	Sx["res"]["stone"] = 9000.0
	Sx["res"]["wood"] = 5000.0
	Sx["res"]["pill"] = 500.0
	sb["ru"] = 0.5
	var pros0 := float(rt.world.W["regions"][peace]["pros"])
	var rl: Dictionary = rt.realms.relief(peace)
	ok("relief_ok", bool(rl["ok"]) and float(sb["ru"]) < 0.25, str(rl) + str(sb))
	ok("relief_gap", R.relief_block(peace) != "", R.relief_block(peace))
	if home >= 0:
		Sx["level"] = 3
		ok("palace_need_lv4", R.palace_block(home).find("4") >= 0, R.palace_block(home))
		Sx["level"] = 4
		rt.world.W["regions"][home]["war"] = 0
		var t0 := int(R.tribute_of(home)["stone"])
		var bp: Dictionary = R.build_palace(home)
		ok("palace_build", bool(bp["ok"]) and R.palace_lvl(home) == 1 and float(Sx["res"]["stone"]) <= 9000.0 - 4000.0 + 1.0, str(bp))
		ok("palace_tribute", int(R.tribute_of(home)["stone"]) > t0, "%d -> %d" % [t0, int(R.tribute_of(home)["stone"])])
		var rep0 := float(Sx["rep"])
		Sx["res"]["stone"] = float(2000 + 2500 * 4)
		R.pay_tribute()
		ok("tribute_overflow_rep", float(Sx["rep"]) >= rep0 + 10.0 and int(R.st().get("trib_over", 0)) > 0, "rep %s -> %s over %s" % [str(rep0), str(Sx["rep"]), str(R.st().get("trib_over"))])
	var enemy := -1
	for f in rt.world.W["fac"].size():
		if bool(rt.world.W["fac"][f]["alive"]) and rt.world.regions_of(f).is_empty():
			enemy = f
	if enemy < 0:
		for f in rt.world.W["fac"].size():
			if bool(rt.world.W["fac"][f]["alive"]):
				enemy = f
				for rg in rt.world.regions_of(f):
					rg["own"] = "P"
				break
	rt.world.W["wars"].append({"a": "P", "b": enemy, "since": rt.world.W["d"], "score": 0})
	var ended: int = rt.world.end_landless_wars()
	ok("landless_peace", ended >= 1 and rt.world.war_of("P", enemy).is_empty(), str(ended))
	# v108：仙阶、魔劫
	var Sy: Dictionary = rt.state
	Sy["ascended"] = false
	ok("xj_need_asc", rt.sim.xj_block().find("飞升") >= 0, rt.sim.xj_block())
	Sy["ascended"] = true
	Sy["level"] = 5
	Sy["rep"] = 50000.0
	var cap0: float = rt.sim.res_cap("stone")
	for k in ["stone", "wood", "herb", "pill"]:
		Sy["res"][k] = rt.sim.res_cap(k)
	var cmds := GameCommands.new(rt)
	var xr: Dictionary = cmds.run("xianjie", {})
	ok("xj_up", bool(xr["ok"]) and rt.sim.xj() == 1 and rt.sim.res_cap("stone") > cap0 * 1.19 and float(Sy["rep"]) <= 40000.0, str(xr) + " cap " + str(rt.sim.res_cap("stone")))
	var m: Dictionary = R.mj()
	m["t"] = float(rt.world.W["d"]) - 1.0
	R.mojie_daily()
	var mr: int = R.mojie_at()
	ok("mojie_start", mr >= 0 and not bool(rt.world.defs["REG"][mr].get("home", false)), str(m))
	var ru0 := float(R.settlement(mr)["ru"])
	var pp0: float = R.pop(mr)
	R.mojie_daily()
	ok("mojie_burns", float(R.settlement(mr)["ru"]) > ru0 and R.pop(mr) < pp0, "%s %s" % [str(R.settlement(mr)), str(R.pop(mr))])
	ok("mojie_no_tribute", int(R.tribute_of(mr)["stone"]) == 0, str(R.tribute_of(mr)))
	Sy["res"]["pill"] = 9999.0
	Sy["res"]["stone"] = 9999.0
	var tries := 0
	while R.mojie_at() >= 0 and tries < 30:
		cmds.run("suppress", {})
		tries += 1
	ok("mojie_suppressed", R.mojie_at() < 0 and int(R.mj()["n"]) == 1 and float(R.mj()["t"]) > float(rt.world.W["d"]) + 9.0, "tries %d %s" % [tries, str(R.mj())])
	ok("mojie_stronger", R.mojie_power() > 600.0, str(R.mojie_power()))
	# 自己退去
	R.mj()["t"] = float(rt.world.W["d"]) - 1.0
	R.mojie_daily()
	R.mj()["d0"] = float(rt.world.W["d"]) - 9.0
	R.mojie_daily()
	ok("mojie_leaves", R.mojie_at() < 0 and int(R.mj()["n"]) == 2, str(R.mj()))
	# 重制版宗门字段存档：仙阶、拓岛
	Sy["isle_pick"] = 2
	Sy["grow"] = {"1": 1}
	Sy["xt"] = [[3, 4, 1]]
	var raw2: String = rt.export_game()
	rt.import_game(raw2)
	R = rt.realms
	ok("gx_saved", rt.sim.xj() == 1 and rt.sim.isle_picks() == 2 and rt.sim.grow_rings(1) == 1 and (rt.state["xt"] as Array).size() == 1 and int(R.mj()["n"]) == 2, str(rt.state.get("xt")))
	# 存档往返
	var raw: String = rt.export_game()
	var nm0: String = str(R.npc("m4gov")["n"])
	rt.import_game(raw)
	ok("save_roundtrip", rt.realms != null and str(rt.realms.npc("m4gov")["n"]) == nm0 and not (rt.realms.st()["log"] as Array).is_empty(), nm0)
	R = rt.realms
	# 交谈对象：凡人人物
	var nn: Variant = rt.ai.npc_of("m4gov")
	ok("talk_npc", nn is Dictionary and str(nn["kind"]) == "realm" and rt.ai.situ(nn).contains("性格"), str(rt.ai.situ(nn)) if nn is Dictionary else "null")
	# v109：AI 关着时与州中人物交谈走离线答话（原来报错）
	var sr: Dictionary = await rt.ai.say("m4gov", "贵州近来收成如何？")
	ok("talk_offline_realm", str(sr.get("reply", "")).contains("道") and bool(sr.get("offline", false)), str(sr))
	# 画面：赶路的人、山门外的人、云海小字
	main.go("sect")
	await wait(10)
	var L: MainlandLife = main._cur.mainland.life
	R.st()["npcs"]["w0"]["go"] = 1 if int(R.st()["npcs"]["w0"]["r"]) != 1 else 2
	R.st()["npcs"]["w0"]["gt"] = 0.5
	rt.world.W["evq"].clear()
	R.queue("rm_seek", R.npc("w1"))
	L.sync()
	L._upd_realm()
	ok("traveler_shown", L.traveler_count >= 1, str(L.traveler_count))
	ok("gate_folk", L.gate_count + L.guest_walking == 1, "%d+%d" % [L.gate_count, L.guest_walking])
	# v111：访客从山门走到大殿：推时钟看到有人在走，且走在岛面上
	var seen_walk := false
	var door := L.hall_door()
	var near_hall := false
	for kk in 90:
		L._clock += 1.0
		L._upd_realm()
		if L.guest_walking > 0: seen_walk = true
		if L.gate_count > 0 and Vector2(L.gate_folk.first.x - door.x, L.gate_folk.first.z - door.z).length() < 3.0: near_hall = true
	ok("guest_walks_to_hall", seen_walk and near_hall, "door %s" % str(door))
	rt.world.visit_daily(true, "greet")
	L._upd_realm()
	ok("visit_delegation", L.gate_count + L.guest_walking == 4, "%d+%d" % [L.gate_count, L.guest_walking])
	rt.world.W["evq"].clear()
	R.queue("rm_seek", R.npc("w1"))
	L._upd_tags(null)
	var vis := 0
	var has_trav_tag := false
	for t in L._tag_pool:
		if (t as Label3D).visible:
			vis += 1
			if (t as Label3D).text.contains("往"):
				has_trav_tag = true
	ok("cloud_tags", vis >= 1 and has_trav_tag and L.tag_count <= MainlandLife.TAG_MAX, "%d %d" % [vis, L.tag_count])
	ok("tag_small", (L._tag_pool[0] as Label3D).font_size <= 20 and (L._tag_pool[0] as Label3D).fixed_size)
	# 九州页州中人物卡
	main.ui.selected_region = 4
	main.ui.open_page("world")
	await wait(3)
	ok("people_card", main.ui.find_child("RealmPeople", true, false) != null)
	main.ui.close()
	# 对拍旧版规则时不挂
	WorldExtended.JS_COMPAT = true
	rt.import_game(raw)
	ok("compat_off", rt.realms == null and rt.world.realms == null)
	WorldExtended.JS_COMPAT = false
	print("R34_REALMS_SUMMARY %d / %d" % [n - fails, n])
	if fails == 0:
		print("R34_REALMS_ALL_PASS")
	quit(1 if fails else 0)
