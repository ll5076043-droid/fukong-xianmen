extends SceneTree
## v79 宗门摆件测试：godot --headless -s tests/r21_props_test.gd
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
	var SV: GDScript = load("res://scenes/sect.gd")
	var miss := []
	for k in SV.PROPS:
		for e in SV.PROPS[k]:
			if not GlbKit.has(e[0]): miss.append(e[0])
	for opt in SV.DORM_PROPS:
		for e in opt:
			if not GlbKit.has(e[0]): miss.append(e[0])
	ok("props_exist", miss.is_empty(), str(miss))
	ok("dorm_rotates", SV.props_for("dorm", 0) != SV.props_for("dorm", 1))
	ok("field_none", SV.props_for("field", 3).is_empty())
	# 摆件模型尺寸归一（宽 1），面数不过分
	var big := []
	for k in ["cz_guardian_lion_pair", "cz_bronze_tripod_cauldron", "cz_bamboo_clump"]:
		var m := GlbKit.mesh(k)
		var bb := m.get_aabb()
		if maxf(bb.size.x, bb.size.z) > 1.3 or maxf(bb.size.x, bb.size.z) < 0.7: big.append(k + str(bb.size))
	ok("normalized", big.is_empty(), str(big))
	SaveData.dir = "/tmp/r21-props/"
	DirAccess.make_dir_recursive_absolute(SaveData.dir)
	var main: Node = load("res://main.gd").new()
	root.add_child(main)
	await process_frame
	var rt: GameRuntime = main.runtime
	ok("import", rt.import_game(FileAccess.get_file_as_string("res://tests/scen/s2_full.json")))
	rt.running = false
	main.go("sect")
	for i in 4:
		await process_frame
	var live: Node = main._cur.get_node("LiveSect")
	var props := 0
	var halls := 0
	for c in live.get_children():
		if str(c.name).begins_with("Building_"):
			for p in c.get_children():
				if str(p.name).begins_with("Prop_"):
					props += 1
					if str(p.name) == "Prop_guardian_lion_pair": halls += 1
	ok("props_placed", props >= 6, str(props))
	ok("lions", halls >= 1, str(halls))
	print("R21_PROPS_ALL_PASS" if fails == 0 else "R21_PROPS_FAIL %d" % fails)
	quit()
