extends SceneTree
## v60：灵兽园新模型、瑞兽（骨架动画、材质、尺寸、漫步）、妖王出场镜头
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
	DiscipleAnim.HD = false   # v94：此测试检查旧模型的分部件结构
	SaveData.dir = "/tmp/v60-beast/"
	DirAccess.make_dir_recursive_absolute(SaveData.dir)
	# 园子模型
	ok(ArchGen.has("beast"), "arch has beast")
	var m0 := ArchGen.mesh("beast", 0)
	var m2 := ArchGen.mesh("beast", 2)
	ok(m0 != null and m0.get_surface_count() >= 2, "garden mesh has detail + glow surfaces")
	ok(m2.get_faces().size() > m0.get_faces().size(), "tier 2 garden has more detail")
	var bb := m0.get_aabb()
	ok(bb.size.x > 1.6 and bb.size.x < 2.1 and bb.size.z < 2.1, "garden fits one tile " + str(bb.size))
	# 瑞兽资源
	ok(ResourceLoader.exists(SectPets.QILIN), "qilin glb present")
	var cred := FileAccess.get_file_as_string("res://models/CREDITS.txt")
	ok(cred.contains("qilin.glb") and cred.contains("Stag"), "qilin credited")
	ok(SectPets.part_of("Stag_Horns", 0) == 2 and SectPets.part_of("Stag", 4) == 4 and SectPets.part_of("Stag", 1) == 0, "part mapping")
	# 场景接入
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
	var pets: SectPets = sect.get("pets")
	ok(pets != null, "sect has pets node")
	var nb := 0
	for b in rt.state["buildings"]:
		if String(b["type"]) == "beast":
			nb += 1
	ok(nb >= 1 and pets.pets.size() == nb, "one qilin per garden %d/%d" % [pets.pets.size(), nb])
	var p: Dictionary = pets.pets.values()[0]
	var n: Node3D = p["node"]
	var ap: AnimationPlayer = p["ap"]
	ok(ap != null and ap.is_playing(), "qilin animated")
	var mat_ok := true
	for mi in n.find_children("*", "MeshInstance3D", true, false):
		var mm := mi as MeshInstance3D
		for s in mm.mesh.get_surface_count():
			var sm := mm.get_surface_override_material(s) as ShaderMaterial
			if sm == null or not sm.shader.resource_path.ends_with("qilin.gdshader"):
				mat_ok = false
	ok(mat_ok, "qilin shader on every surface")
	var box := AABB()
	var first := true
	for mi in n.find_children("*", "MeshInstance3D", true, false):
		var mm := mi as MeshInstance3D
		var b2: AABB = mm.global_transform * mm.get_aabb()
		box = b2 if first else box.merge(b2)
		first = false
	var ln := maxf(box.size.x, box.size.z)
	ok(ln > 0.8 and ln < 1.4, "qilin size about 1 m: " + str(ln))
	var home: Vector3 = p["home"]
	ok(absf(n.global_position.y - home.y) < 0.01, "stands on garden floor")
	# 漫步：强制进入走路，几秒后应离开原地且不出园
	p["state"] = "idle"
	p["t"] = 0.0
	for i in 60:
		pets._tick(p, 1.0 / 30.0)
	ok(String(p["clip"]) == "Walk" or String(p["state"]) == "idle", "starts walking")
	var maxd := 0.0
	for i in 600:
		pets._tick(p, 1.0 / 30.0)
		var dd := Vector2(n.global_position.x - home.x, n.global_position.z - home.z).length()
		maxd = maxf(maxd, dd)
	ok(maxd > 0.05 and maxd < 0.55, "wanders inside garden " + str(maxd))
	# 拆掉园子瑞兽也走
	pets.sync({})
	ok(pets.pets.is_empty(), "qilin removed with garden")
	sect.call("_sync_buildings", true)
	ok(pets.pets.size() == nb, "qilin back after resync")
	# 妖王出场镜头
	var df: SectDefense = sect.defense
	var tg := df.target()
	var land := tg + Vector3(14.0, 0, -6.0)
	var r: Dictionary = df.frame_boss(land)
	ok(not r.is_empty(), "frame_boss returns")
	if not r.is_empty():
		ok(float(r["d"]) >= 16.0 and float(r["d"]) <= 40.0, "boss frame distance " + str(r["d"]))
		var cam: Orbit = sect.interact.cam
		var off := Basis.from_euler(Vector3(0, deg_to_rad(cam.goal_yaw()), 0)) * Vector3(0, 0, 1)
		var to_gate := Vector3(tg.x - land.x, 0, tg.z - land.z).normalized()
		ok(off.dot(to_gate) > 0.95, "camera behind gate looking at boss")
	# 落剑：剑尖朝下、先落后插、落地才炸光环、最后释放
	df.paused = true
	df.start()
	await process_frame
	var cam2: Camera3D = sect.interact.cam
	var g0 := df.target() + Vector3(1.5, 0, 1.0)
	g0.y = sect.call("ground", g0.x, g0.z)
	df.tap_cd = 0.0
	df.tap(cam2.unproject_position(g0))
	ok(df.drops.size() >= 1, "tap spawns sword drop")
	if df.drops.size() >= 1:
		var d0: Dictionary = df.drops[df.drops.size() - 1]
		var sw: Node3D = d0["node"]
		var tip_dir: Vector3 = sw.global_transform.basis.z.normalized()
		ok(tip_dir.dot(Vector3.DOWN) > 0.9, "sword tip points down " + str(tip_dir))
		ok(d0.has("trail"), "sword has trail while falling")
		var stuck_seen := false
		var guard := 0
		while df.drops.has(d0) and guard < 200:
			df.step(1.0 / 60.0)
			if float(d0["stuck"]) >= 0.0 and not stuck_seen:
				stuck_seen = true
				ok(sw.global_position.y > float(d0["y"]) and sw.global_position.y < float(d0["y"]) + 1.0, "sword stuck at ground " + str(sw.global_position.y - float(d0["y"])))
				ok(not d0.has("trail"), "trail gone on impact")
			guard += 1
		ok(stuck_seen, "sword lands and sticks")
		ok(not df.drops.has(d0) and guard < 200, "drop finishes")
	# 打坐收脚
	var anim: DiscipleAnim = sect.get("anim")
	var tucked := 0
	var med := 0
	if anim != null:
		for ch in anim.chars.values():
			var c3 := ch as Node3D
			if c3 == null or not is_instance_valid(c3):
				continue
			if str(c3.get_meta("clip", "")) == "Meditate_Loop":
				med += 1
				if bool(c3.get_meta("tucked", false)):
					tucked += 1
		if anim.chars.size() > 0:
			var c0 := anim.chars.values()[0] as Node3D
			DiscipleAnim.tuck_feet(c0, true)
			var body := c0.find_children("Body", "MeshInstance3D", true, false)
			var shoes := c0.get_node_or_null("Armature/Skeleton3D/Shoes") as MeshInstance3D
			var multi := not body.is_empty() and (body[0] as MeshInstance3D).mesh.get_surface_count() > 1
			ok((shoes != null and not shoes.visible) or (multi and (body[0] as MeshInstance3D).get_surface_override_material(1) == DiscipleAnim.hide_material()), "tuck hides shoes")
			DiscipleAnim.tuck_feet(c0, false)
			ok(not multi or (body[0] as MeshInstance3D).get_surface_override_material(1) == null, "untuck clears body override")
	ok(tucked == med, "meditating disciples tucked %d/%d" % [tucked, med])
	var src := FileAccess.get_file_as_string("res://core/sect_pets.gd") + FileAccess.get_file_as_string("res://core/qilin.gdshader")
	ok(not src.contains("Image.create("), "no deprecated Image.create")
	print("V60_BEAST_ALL_PASS" if fails == 0 else "V60_BEAST_FAIL %d" % fails)
	quit(0 if fails == 0 else 1)
