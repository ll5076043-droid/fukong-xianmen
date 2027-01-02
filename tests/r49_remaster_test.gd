extends SceneTree
## 重制 M1–M3：主殿三档轮廓、建造预览与实体同模、默认构图、崖松、门前石道、溪流随建筑改道。
var fails := 0


func ok(name: String, c: bool, info := "") -> void:
	if c:
		print("PASS ", name)
	else:
		fails += 1
		print("FAIL ", name, " ", info)


func _init() -> void:
	run.call_deferred()


func run() -> void:
	# 1 主殿三档：中阶比初建高（两重屋顶），高阶比中阶宽（侧廊）
	var a0 := ArchGen.mesh("hall", 0).get_aabb()
	var a1 := ArchGen.mesh("hall", 1).get_aabb()
	var a2 := ArchGen.mesh("hall", 2).get_aabb()
	ok("hall_tier1_taller", a1.size.y > a0.size.y + 0.3, "%s %s" % [a0.size, a1.size])
	var f1 := ArchGen.mesh("hall", 1).get_faces().size()
	var f2 := ArchGen.mesh("hall", 2).get_faces().size()
	ok("hall_tier2_wider", a2.size.x >= a1.size.x and f2 > f1 * 1.15, "%s %s %d %d" % [a1.size, a2.size, f1, f2])
	ok("hall_fits_footprint", a2.size.z <= 4.6 and a0.size.x <= 4.4, "%s %s" % [a0.size, a2.size])
	for lvl in range(1, 10):
		if load("res://scenes/sect.gd").variant_of("hall", lvl, 1) != "":
			ok("hall_no_glb_lvl%d" % lvl, false)
	ok("hall_no_glb", true)
	SaveData.dir = "/tmp/r49-rm/"
	DirAccess.make_dir_recursive_absolute(SaveData.dir)
	for f in DirAccess.get_files_at(SaveData.dir):
		DirAccess.remove_absolute(SaveData.dir.path_join(f))
	var main: Node = load("res://main.gd").new()
	root.add_child(main)
	for i in 4:
		await process_frame
	main.go("sect")
	for i in 6:
		await process_frame
	var sect: Node = main._cur
	var hall: Dictionary = {}
	for b in main.runtime.state["buildings"]:
		if str(b["type"]) == "hall":
			hall = b
	ok("has_hall", not hall.is_empty())
	var ent: MeshInstance3D = sect._bld_nodes[int(hall["id"])][0]
	var pv: Dictionary = sect.mesh_for("hall", int(hall["lvl"]))
	ok("preview_same_mesh", pv["mesh"] == ent.mesh)
	# 2 默认构图：竖屏主殿约占画面三成
	var dv: Dictionary = sect.default_view(Vector2(540, 1170))
	ok("default_view_dist", float(dv.get("dist", 0)) > 22.0 and float(dv.get("dist", 0)) < 40.0, str(dv))
	# 3 门前石道：门前有路、殿后不铺满石板
	var c := Vector3((float(hall["x"]) + 0.5) * 2.0, 0, (float(hall["z"]) + 0.5) * 2.0)
	var fw := Basis(Vector3.UP, deg_to_rad(float(hall.get("rot", 0)) * 90.0)) * Vector3.BACK
	var front: Vector3 = c + fw * 4.0
	var back: Vector3 = c - fw * 2.2
	var pmax := 0.0
	for k in 12:
		var q: Vector3 = c + fw * (2.5 + k * 0.5)
		pmax = maxf(pmax, sect.path_at(q.x, q.z))
	ok("path_in_front", pmax > 0.5, "%s %s %f" % [hall, c, pmax])
	ok("no_slab_behind", sect.path_at(back.x, back.z) < 0.5, str(sect.path_at(back.x, back.z)))
	# 4 崖松：有几株，且都在岛上、树根贴地
	var props: SectProps = sect.props
	ok("cliff_pines", props.pine_pos.size() >= 2, str(props.pine_pos.size()))
	var rooted := true
	for pp in props.pine_pos:
		var p: Vector3 = pp[0]
		if absf(p.y - (sect.ground(p.x, p.z) - 0.05)) > 0.3:
			rooted = false
	ok("pines_rooted", rooted)
	# 5 溪流：存在，且不穿建筑；在溪上盖房后重算，不再经过该格
	ok("stream_exists", props.stream_tiles.size() >= 5 and props.stream.mesh != null, str(props.stream_tiles.size()))
	var occ := {}
	for b in main.runtime.state["buildings"]:
		var s := int(main.runtime.sim.B[b["type"]]["s"])
		for i in s:
			for j in s:
				occ[Vector2i(int(b["x"]) + i, int(b["z"]) + j)] = 1
	var clear := true
	for t in props.stream_tiles:
		if occ.has(t):
			clear = false
	ok("stream_avoids_buildings", clear)
	if props.stream_tiles.size() >= 5:
		var mid: Vector2i = props.stream_tiles[props.stream_tiles.size() / 2]
		main.runtime.state["buildings"].append({"id": 9901, "type": "field", "x": mid.x, "z": mid.y, "lvl": 1, "rot": 0})
		sect.refresh_state()
		for i in 3:
			await process_frame
		ok("stream_reroutes", not props.stream_tiles.has(mid), str(props.stream_tiles))
	# 6 林下组：树脚下有羊齿和小石
	ok("understory", int(props.flora_counts.get("understory", 0)) >= 1, str(props.flora_counts))
	# 7 弟子舍（自制三款按编号轮换）的建造虚影与落成同模；三款各不相同
	var did := int(main.runtime.state["nextId"])
	var gv: Dictionary = sect.mesh_for("dorm", 1, did)
	main.runtime.state["buildings"].append({"id": did, "type": "dorm", "x": int(hall["x"]) - 4, "z": int(hall["z"]) - 4, "lvl": 1, "rot": 0})
	main.runtime.state["nextId"] = did + 1
	sect.refresh_state()
	await process_frame
	ok("dorm_styles_differ", ArchGen.mesh("dorm0", 0) != ArchGen.mesh("dorm1", 0) and ArchGen.mesh("dorm1", 0) != ArchGen.mesh("dorm2", 0))
	var SectView: GDScript = load("res://scenes/sect.gd")
	ok("market_styles", SectView.arch_kind("market", 4) == "market1" and SectView.variant_of("market", 1, 4) == "" and ArchGen.mesh("market0", 2) != ArchGen.mesh("market2", 2))
	ok("alchemy_forge_styles", SectView.arch_kind("alchemy", 5) == "alchemy2" and SectView.arch_kind("forge", 3) == "forge0" and SectView.variant_of("forge", 1, 4) == "" and SectView.variant_of("alchemy", 1, 2) == "" and not SectView.props_for("alchemy", 1).size() > 0 and ArchGen.mesh("alchemy1", 1) != null and ArchGen.mesh("forge2", 2) != null)
	ok("library_train_styles", SectView.arch_kind("library", 7) == "library1" and SectView.arch_kind("train", 2) == "train2" and SectView.variant_of("library", 1, 4) == "" and SectView.variant_of("train", 1, 4) == "" and ArchGen.mesh("library2", 2) != null and ArchGen.mesh("train0", 1) != null)
	var all_own := true
	for k in ["bell", "lingguan", "chuangong", "merit", "law", "ancestor", "beast", "cave", "mine", "shanmen"]:
		for id in 3:
			var ak: String = SectView.arch_kind(k, id)
			if ak != "%s%d" % [k, id] or SectView.variant_of(k, 1, id) != "" or ArchGen.mesh(ak, 2) == null:
				all_own = false
	ok("rest_own_styles", all_own)
	var hm: ArrayMesh = ArchGen.mesh("hall", 0)
	var cols: PackedColorArray = hm.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
	var has_win := false
	for cc in cols:
		if cc.a < 0.5:
			has_win = true
			break
	ArchGen.set_night(0.0)
	var e_day := ArchGen.win_glow()
	ArchGen.set_night(1.0)
	var e_night := ArchGen.win_glow()
	ArchGen.set_night(0.0)
	var wf: MeshInstance3D = SectDeco.waterfall(Vector3(0, 10, 0), Vector3(0, 0, 1), -20.0)
	var wa: Array = wf.mesh.surface_get_arrays(0)
	var wc: PackedColorArray = wa[Mesh.ARRAY_COLOR]
	var mist := 0
	var slow := 0
	for cc in wc:
		if cc.g > 0.5:
			mist += 1
		elif cc.r < 0.9:
			slow += 1
	var wv: PackedVector3Array = wa[Mesh.ARRAY_VERTEX]
	var top_out := 0.0
	for v in wv:
		if v.y > 9.0:
			top_out = maxf(top_out, v.z)
	ok("waterfall_layers", wf.mesh.get_surface_count() == 1 and mist >= 24 and slow > 0 and top_out >= 0.5, "%d %d %f" % [mist, slow, top_out])
	wf.free()
	var trims := {}
	var tcens := {}
	for ii in [0, 2, 3]:
		var rr := PackedVector3Array()
		for a in 60:
			var ang := TAU * float(a) / 60.0
			rr.append(Vector3(cos(ang) * 9.0 + ii * 40.0, 0.0, sin(ang) * 9.0))
		trims[ii] = rr
		tcens[ii] = Vector3(ii * 40.0, 0, 0)
	var tsc := SectThemeScape.new()
	root.add_child(tsc)
	tsc.setup(trims, tcens, false)
	var c2: Dictionary = tsc.counts
	var mesa_ok := tsc.has_node("DanxiaMesas") and int(c2.get("mesa_layer", 0)) >= int(c2.get("mesa", 0)) * 4
	ok("theme_scape", SectSim.isle_theme(2) == 2 and SectSim.isle_theme(3) == 3 and int(c2.get("mesa", 0)) >= 5 and int(c2.get("maple", 0)) >= 5 and int(c2.get("icicle", 0)) >= 60 and int(c2.get("snowfx", 0)) == 1 and mesa_ok, str(c2))
	var orims := {}
	var ocens := {}
	for ii in [1, 4, 5, 6, 7]:
		var rr2 := PackedVector3Array()
		for a in 60:
			var ang2 := TAU * float(a) / 60.0
			rr2.append(Vector3(cos(ang2) * 9.0 + ii * 40.0, 0.0, sin(ang2) * 9.0 + 200.0))
		orims[ii] = rr2
		ocens[ii] = Vector3(ii * 40.0, 0, 200.0)
	var tot := SectThemeScape.new()
	root.add_child(tot)
	tot.setup(orims, ocens, false)
	var c5: Dictionary = tot.counts
	ok("theme_scape_five", int(c5.get("spire", 0)) >= 4 and int(c5.get("bamboo2", 0)) >= 8 and int(c5.get("reed", 0)) >= 20 and int(c5.get("ginkgo", 0)) >= 4 and int(c5.get("drift", 0)) == 4, str(c5))
	tot.queue_free()
	# 重制 M4 身份层次
	var tier_ok := true
	for ti in 60:
		var kk := 0.21 + float(ti) * 0.913
		var p0 := CharDress.pick(kk, ti % 2, 0)
		var p1 := CharDress.pick(kk, ti % 2, 1)
		var p2 := CharDress.pick(kk, ti % 2, 2)
		if p0["sword"] or not (int(p0["belt"]) in [0, 2]) or p0["crown"]: tier_ok = false
		if int(p1["belt"]) != 1 or p1["crown"]: tier_ok = false
		if not p2["sword"] or int(p2["belt"]) != 1 or not p2["crown"]: tier_ok = false
	var hch := DiscipleAnim.instantiate_character(0)
	root.add_child(hch)
	CharDress.dress(hch, 0.5, 0, 2)
	var hsk := hch.get_node("Armature/Skeleton3D")
	var crown_ok := (not bool(hch.get_meta("hd", false))) or hsk.get_node_or_null("Dress_Hair") != null
	var sel := SectElders.new()
	root.add_child(sel)
	var eln := sel.make_elder(0)
	var whisk_ok := eln == null or eln.get_node_or_null("Armature/Skeleton3D/Dress_Whisk") != null
	ok("m4_tiers", tier_ok and hch.has_meta("hd") and crown_ok and whisk_ok, "hd=%s crown=%s whisk=%s" % [str(hch.get_meta("hd", null)), str(crown_ok), str(whisk_ok)])
	hch.queue_free()
	if eln != null: eln.free()
	sel.queue_free()
	var rsh := FileAccess.get_file_as_string("res://models/chars/mint_robe.gdshader")
	ok("m4_guest_scale", absf(MainlandLife.GUEST_K - 0.7) < 0.01)
	ok("m4_gait_sync", DiscipleAnim.CARRY_NATIVE < DiscipleAnim.WALK_NATIVE * 0.8 and DiscipleAnim.WALK_TURN_K >= 16.0)
	ok("m4_guest_chars", MainlandLife.GUEST_CHAR_MAX == 9 and MainlandLife.new().has_method("_guest_char"))
	ok("m4_idle_read", not ("Crouch_Idle_Loop" in DiscipleAnim.IDLE_SET) and DiscipleAnim.IDLE_SET.size() == 6 and "rim * far" in rsh)
	var tlow := SectThemeScape.new()
	root.add_child(tlow)
	tlow.setup(trims, tcens, true)
	ok("theme_scape_low", not tlow.counts.has("snowfx"), str(tlow.counts))
	tsc.queue_free()
	tlow.queue_free()
	ok("night_windows", has_win and e_day == 0.0 and e_night > 1.0, "%s %f %f" % [str(has_win), e_day, e_night])
	ok("dorm_ghost_same_mesh", sect._bld_nodes.has(did) and gv["mesh"] == (sect._bld_nodes[did][0] as MeshInstance3D).mesh)
	print("R49_REMASTER_ALL_PASS" if fails == 0 else "R49_REMASTER_FAILED %d" % fails)
	quit(0 if fails == 0 else 1)
