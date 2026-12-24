extends SceneTree
## v61：宗门三位长老（大殿 / 传功殿 / 执法堂门前）、施法护法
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
	SaveData.dir = "/tmp/v61-elders/"
	DirAccess.make_dir_recursive_absolute(SaveData.dir)
	var main: Node = load("res://main.gd").new()
	root.add_child(main)
	await process_frame
	var rt: GameRuntime = main.runtime
	rt.import_game(FileAccess.get_file_as_string("res://tests/scen/s2_full.json"))
	rt.running = false
	main.go("sect")
	for i in 10:
		await process_frame
	var sect: Node = main._cur
	var el: SectElders = sect.get("elders")
	ok(el != null, "sect has elders node")
	var want := 0
	for p in SectElders.POSTS:
		for b in rt.state["buildings"]:
			if String(b["type"]) == String(p["t"]):
				want += 1
				break
	ok(want >= 1 and el.names().size() == want, "one elder per post building %d/%d" % [el.names().size(), want])
	var e: Dictionary = {}
	for x in el.elders:
		if not x.is_empty():
			e = x
			break
	if e.is_empty():
		ok(false, "no elder")
		print("V61_ELDERS_FAIL %d" % fails)
		quit(1)
		return
	var n: Node3D = e["node"]
	var ap: AnimationPlayer = n.get_node("AP")
	ok(ap.is_playing() and ap.current_animation == SectElders.IDLE, "idle fold-arms playing")
	for clip in [SectElders.IDLE, SectElders.CAST_IN, SectElders.CAST_LOOP]:
		ok(ap.has_animation(clip), "has clip " + clip)
	ok(not n.find_children("Beard", "MeshInstance3D", true, false).is_empty(), "elder has beard")
	var hair := n.find_children("Hair", "MeshInstance3D", true, false)
	var robe := n.find_children("Robe", "MeshInstance3D", true, false)
	# v95：长老用新模型，银发由道袍着色器的 silver 参数给出；旧模型则是 Hair 换银发材质
	var silver_ok := (not hair.is_empty() and (hair[0] as MeshInstance3D).material_override == el.hair_material()) or (not robe.is_empty() and float((robe[0] as GeometryInstance3D).get_instance_shader_parameter("silver")) > 0.5)
	ok(silver_ok, "silver hair")
	ok(not robe.is_empty() and (robe[0] as GeometryInstance3D).get_instance_shader_parameter("robe_col") != DiscipleAnim.ROBE_COLS[0][0], "elder robe colour")
	var p: Vector3 = e["pos"]
	ok(absf(p.y - float(sect.call("ground", p.x, p.z))) < 0.01, "stands on ground")
	# 站在建筑门前（离建筑中心 0.8~2.6）
	var bp := Vector3.ZERO
	for b in rt.state["buildings"]:
		if int(b["id"]) == int(e["bid"]):
			var def: Dictionary = rt.sim.B[b["type"]]
			bp = Vector3((float(b["x"]) + (float(def["s"]) - 1.0) * 0.5) * 2.0, 0, (float(b["z"]) + (float(def["s"]) - 1.0) * 0.5) * 2.0)
	var dd := Vector2(p.x - bp.x, p.z - bp.z).length()
	ok(dd > 0.8 and dd < 3.0, "next to its building " + str(dd))
	for x in el.elders:
		if not x.is_empty():
			ok(not el.blocked(x["pos"], int(x["bid"])), "not inside another building: " + String(x["name"]))
	# 突破 → 最近长老施法，冷却内不重复
	var hit := el.on_break(p + Vector3(1, 0, 1), 2)
	ok(hit == 1 and float(e["cast"]) > 0.0 and String(e["clip"]) == SectElders.CAST_IN, "nearest elder casts")
	ok(el.on_break(p + Vector3(1, 0, 1), 2) == 0, "no recast while casting")
	ap.seek(ap.current_animation_length, true)
	ap.stop(true)
	el._process(1.0 / 30.0)
	ok(String(e["clip"]) == SectElders.CAST_LOOP, "cast loop after shoot " + String(e["clip"]))
	for i in 100:
		el._process(1.0 / 30.0)
	ok(String(e["clip"]) == SectElders.IDLE and float(e["cast"]) <= 0.0, "back to idle")
	if el.names().size() >= 2:
		ok(el.on_break(p, 4) == el.names().size(), "high realm: all elders cast")
	# 拆掉大殿外的建筑 → 长老离开；重建 → 回来
	var before := el.names().size()
	var saved: Array = rt.state["buildings"].duplicate(true)
	var kept: Array = []
	for b in rt.state["buildings"]:
		if String(b["type"]) != "law" and String(b["type"]) != "chuangong":
			kept.append(b)
	rt.state["buildings"] = kept
	el.sync()
	ok(el.names().size() <= 1, "elders leave with buildings")
	rt.state["buildings"] = saved
	el.sync()
	ok(el.names().size() == before, "elders back")
	# 突破特效钩子
	var src := FileAccess.get_file_as_string("res://core/sect_vfx.gd")
	ok(src.contains("on_break("), "vfx calls elders on breakthrough")
	print("V61_ELDERS_ALL_PASS" if fails == 0 else "V61_ELDERS_FAIL %d" % fails)
	quit(0 if fails == 0 else 1)
