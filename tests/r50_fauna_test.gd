extends SceneTree
## 重制 M4 灵兽：仙鹤从云外飞来落在主岛空地、走动啄食、弟子走近就飞走、夜里不来；
## 灵鹿在主岛空地漫步不进建筑不出岛、弟子走近让开；远处停骨骼动画但逻辑照走、回近处不重置。
var fails := 0


func ok(name: String, c: bool, info := "") -> void:
	if not c:
		fails += 1
	print("PASS " if c else "FAIL ", name, " ", info)


func _init() -> void:
	call_deferred("run")


func step(fa: SectFauna, sec: float) -> void:
	var n := int(sec * 30.0)
	for i in n:
		fa._process(1.0 / 30.0)


func run() -> void:
	SaveData.dir = "/tmp/r50-fauna-%d/" % OS.get_process_id()
	DirAccess.make_dir_recursive_absolute(SaveData.dir)
	AppSettings.load_settings()
	var main: Node = load("res://main.gd").new()
	root.add_child(main)
	await process_frame
	var rt: GameRuntime = main.runtime
	rt.import_game(FileAccess.get_file_as_string("res://tests/scen/s2_full.json"))
	rt.running = false
	main.go("sect")
	for i in 3:
		await process_frame
	var sect: Node3D = main._cur
	var fa: SectFauna = sect.get("fauna")
	ok("fauna_node", fa != null)
	if fa == null:
		_end()
		return
	fa.set_process(false)
	var anim: DiscipleAnim = sect.anim
	anim.paused = true
	ok("models", fa.cranes.size() == SectFauna.CRANE_N and fa.deer.size() == SectFauna.DEER_N)
	ok("free_tiles", fa._free_tiles().size() > 4, str(fa._free_tiles().size()))
	DetailMat.night = 0.0
	# 把弟子都挪远，免得一开始就被吓跑
	for k in anim.brains:
		anim.brains[k]["pos"] = Vector3(9999, 0, 9999)
	for e in fa.cranes:
		e["t"] = 9999.0
	step(fa, 2.0)
	var deer_ok := true
	for e in fa.deer:
		var n: Node3D = e["node"]
		deer_ok = deer_ok and bool(e["out"]) and fa._on_land(n.position) and absf(n.position.y - float(sect.ground(n.position.x, n.position.z))) < 0.05
	ok("deer_on_free_land", deer_ok)
	# 鹿走一分钟：始终在岛上空地
	var stray := 0
	var walked := 0.0
	var p0: Vector3 = (fa.deer[0]["node"] as Node3D).position
	for i in 60 * 30:
		fa._process(1.0 / 30.0)
		for e in fa.deer:
			if not fa._on_land((e["node"] as Node3D).position):
				stray += 1
	walked = (fa.deer[0]["node"] as Node3D).position.distance_to(p0)
	ok("deer_stays_on_land", stray == 0, str(stray))
	ok("deer_wanders", walked > 0.3, "%.2f" % walked)
	# 仙鹤：把第一只的等待清零，应飞来并落地
	var c: Dictionary = fa.cranes[0]
	c["t"] = 0.0
	step(fa, 2.2)
	ok("crane_flies_in", str(c["st"]) == "in" and bool(c["out"]), str(c["st"]))
	var high := (c["node"] as Node3D).position.y
	step(fa, SectFauna.FLY_T + 1.0)
	var cn: Node3D = c["node"]
	ok("crane_started_high", high > float(sect.ground(cn.position.x, cn.position.z)) + 10.0, "%.1f" % high)
	ok("crane_landed", str(c["st"]) in ["idle", "walk"] and fa._on_land(cn.position) and absf(cn.position.y - float(sect.ground(cn.position.x, cn.position.z))) < 0.05, str(c["st"]))
	var ap: AnimationPlayer = c["ap"]
	ok("crane_ground_clip", ap != null and ap.current_animation in ["Idle", "Peck", "Walk", "Call"], ap.current_animation if ap else "")
	# 远处：骨骼动画停、逻辑留着；回来接着原来的动作
	var cam := Camera3D.new()
	sect.add_child(cam)
	cam.current = true
	cam.global_position = cn.global_position + Vector3(0, 60, 60)
	var st_before := str(c["st"])
	fa._lod(c, cam)
	ok("far_anim_off", ap != null and not ap.active and cn.visible)
	cam.global_position = cn.global_position + Vector3(0, 3, 4)
	fa._lod(c, cam)
	ok("near_anim_back", ap != null and ap.active and str(c["st"]) == st_before)
	# 弟子走近：鹤飞走、鹿让开
	var k0 = anim.brains.keys()[0]
	anim.brains[k0]["pos"] = cn.position + Vector3(0.5, 0, 0)
	step(fa, 0.6)
	ok("crane_shy_leaves", str(c["st"]) == "leave", str(c["st"]))
	var d0: Dictionary = fa.deer[0]
	var dn: Node3D = d0["node"]
	d0["st"] = "idle"
	d0["t"] = 5.0
	anim.brains[k0]["pos"] = dn.position + Vector3(0.6, 0, 0)
	var dist0 := Vector2(dn.position.x - (dn.position.x + 0.6), 0).length()
	step(fa, 0.2)
	ok("deer_shy_walks", str(d0["st"]) == "walk", str(d0["st"]))
	step(fa, 4.0)
	var q: Vector3 = anim.brains[k0]["pos"]
	ok("deer_moved_away", Vector2(dn.position.x - q.x, dn.position.z - q.z).length() > dist0 + 0.4)
	anim.brains[k0]["pos"] = Vector3(9999, 0, 9999)
	# 夜里：鹤不来
	step(fa, SectFauna.FLY_T + 2.0)
	DetailMat.night = 1.0
	for e in fa.cranes:
		e["t"] = 0.0
		if str(e["st"]) != "away" and str(e["st"]) != "leave":
			e["stay"] = 99.0
	step(fa, SectFauna.FLY_T + 3.0)
	var any_in := false
	for e in fa.cranes:
		if str(e["st"]) != "away":
			any_in = true
	ok("night_no_cranes", not any_in)
	DetailMat.night = 0.0
	ok("pure_ambient", not fa.has_method("screen_hit") and fa.get_script().source_code.find("reward") < 0)
	_end()


func _end() -> void:
	if fails == 0:
		print("R50_FAUNA_ALL_PASS")
	AudioKit.quit_tree(self, 0 if fails == 0 else 1)
