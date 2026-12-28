extends SceneTree
## v115：昼夜光影过渡——灯光有亮度时方向不甩、晨昏够长、日月交接时亮度为 0、海面高光不硬切、夜里环境光不过亮
var fails := 0
var n := 0

func ok(name: String, c: bool, info := "") -> void:
	n += 1
	if c: print("PASS ", name)
	else:
		fails += 1
		print("FAIL ", name, " ", info)

func _init() -> void:
	var day_s := 360.0
	var steps := 3600
	var max_turn := 0.0
	var max_turn_f := 0.0
	var max_de := 0.0
	var prev: Dictionary = SkyLook.sample(0.0)
	var handoff_e := 99.0
	var max_dn := 0.0
	var max_dsea := 0.0
	for i in range(1, steps + 1):
		var f := float(i) / float(steps)
		var s: Dictionary = SkyLook.sample(f)
		var e := float(s["sun_energy"])
		var ang := rad_to_deg((prev["sun_dir"] as Vector3).angle_to(s["sun_dir"]))
		var e_min := minf(e, float(prev["sun_energy"]))
		# 每 0.1 秒：有光（>0.05）时方向最多转多少
		if e_min > 0.05 and ang > max_turn:
			max_turn = ang
			max_turn_f = f
		if ang > 5.0:
			handoff_e = minf(handoff_e, maxf(e, float(prev["sun_energy"])))
		max_de = maxf(max_de, absf(e - float(prev["sun_energy"])))
		max_dn = maxf(max_dn, absf(float(s["night"]) - float(prev["night"])))
		max_dsea = maxf(max_dsea, absf((s["sun"] as Color).lerp(Color(0.75, 0.82, 1.0), float(s["night"])).get_luminance() - (prev["sun"] as Color).lerp(Color(0.75, 0.82, 1.0), float(prev["night"])).get_luminance()))
		prev = s
	ok("no_shadow_swing", max_turn < 0.6, "%.2f deg per 0.1 s at f=%.3f" % [max_turn, max_turn_f])
	ok("handoff_dark", handoff_e < 0.02, "energy at direction jump %.3f" % handoff_e)
	ok("energy_smooth", max_de < 0.03, "%.3f" % max_de)
	ok("night_smooth", max_dn < 0.01, "%.4f" % max_dn)
	ok("sea_light_smooth", max_dsea < 0.01, "%.4f" % max_dsea)
	# 晨昏长度：夜色 0.1 → 0.9 所用秒数
	var span := func(a: float, b: float, rising: bool) -> float:
		var t0 := -1.0
		var t1 := -1.0
		for i in range(int(a * 3600), int(b * 3600)):
			var nn := float(SkyLook.sample(i / 3600.0)["night"])
			if rising:
				if t0 < 0.0 and nn >= 0.1: t0 = i / 3600.0
				if t1 < 0.0 and nn >= 0.9: t1 = i / 3600.0
			else:
				if t0 < 0.0 and nn <= 0.9: t0 = i / 3600.0
				if t1 < 0.0 and nn <= 0.1: t1 = i / 3600.0
		return (t1 - t0) * day_s
	var dusk: float = span.call(0.6, 0.95, true)
	var dawn: float = span.call(0.1, 0.4, false)
	ok("dusk_long", dusk >= 35.0, "%.1f s" % dusk)
	ok("dawn_long", dawn >= 35.0, "%.1f s" % dawn)
	# 天空图换夜景时灯光也已经入夜（同一条时间轴）
	var sk := SkyLook.sky_sample(0.83)
	ok("sky_light_sync", str(sk["b"]) == "night" and float(SkyLook.sample(0.83)["night"]) > 0.6 and float(SkyLook.sample(0.72)["night"]) < 0.2)
	ok("golden_grade", float(SkyLook.sample(0.73)["sat"]) > float(SkyLook.sample(0.5)["sat"]) and float(SkyLook.sample(0.0)["sat"]) < 1.0)
	ok("weather_fade_slow", SkyLook.WX_FADE >= 30.0)
	# 场景里：夜里环境光不超过白天的 2 倍；接触阴影、光柱存在
	run_scene.call_deferred()

func run_scene() -> void:
	SaveData.dir = "/tmp/r39-test/"
	DirAccess.make_dir_recursive_absolute(SaveData.dir)
	var main: Node = load("res://main.gd").new()
	root.add_child(main)
	await process_frame
	var rt: GameRuntime = main.runtime
	rt.import_game(FileAccess.get_file_as_string("res://tests/scen/s2_full.json"))
	rt.running = false
	rt.state["wx"] = "clear"
	main.go("sect")
	main.ui.close()
	for i in 10: await process_frame
	var sect: Node = main._cur
	var sky: SkyLook = sect.find_child("SkyLook", true, false)
	ok("sky_found", sky != null)
	if sky != null:
		sky.update_daynight(0.5)
		var day_amb := sky.env.ambient_light_energy
		sky.update_daynight(0.0)
		var night_amb := sky.env.ambient_light_energy
		ok("night_ambient_not_flat", night_amb < day_amb * 2.0, "%.2f vs %.2f" % [night_amb, day_amb])
		ok("shafts_exist", sky.shafts != null)
		sky.update_daynight(0.74)
		ok("shafts_at_dusk", sky.golden > 0.3, "%.2f" % sky.golden)
		sky.update_daynight(0.5)
		ok("no_shafts_noon", sky.golden < 0.01)
	var cnt := 0
	for c in sect.find_children("ContactAO", "MeshInstance3D", true, false):
		cnt += 1
	ok("contact_ao", cnt >= rt.state["buildings"].size(), "%d vs %d" % [cnt, rt.state["buildings"].size()])
	print("R39_LIGHT_SUMMARY %d / %d" % [n - fails, n])
	print("R39_LIGHT_ALL_PASS" if fails == 0 else "R39_LIGHT_FAIL %d" % fails)
	quit(0 if fails == 0 else 1)
