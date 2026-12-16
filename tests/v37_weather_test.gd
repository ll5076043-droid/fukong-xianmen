extends SceneTree
## v37 云海 / 天气 / 昼夜测试：godot --headless --path . --script res://tests/v37_weather_test.gd
var fails := 0
var n := 0


func ok(name: String, c: bool, info := "") -> void:
	n += 1
	if c:
		print("PASS ", name)
	else:
		fails += 1
		print("FAIL ", name, " ", info)


func _init() -> void:
	call_deferred("run")


func frames(k: int) -> void:
	for i in k:
		await process_frame


func run() -> void:
	SaveData.dir = "/tmp/v37-wx/"
	DirAccess.make_dir_recursive_absolute(SaveData.dir)
	AppSettings.setv("quality", "medium")
	# 纯函数
	ok("approach_up", is_equal_approx(DetailMat.approach(0.0, 1.0, 10.0, 0.05, 0.02), 0.5))
	ok("approach_down", is_equal_approx(DetailMat.approach(1.0, 0.0, 10.0, 0.05, 0.02), 0.8))
	ok("approach_clamp", DetailMat.approach(0.9, 1.0, 100.0, 0.05, 0.02) == 1.0 and DetailMat.approach(0.1, 0.0, 100.0, 0.05, 0.02) == 0.0)
	var main: Node = load("res://main.gd").new()
	root.add_child(main)
	await process_frame
	var rt: GameRuntime = main.runtime
	ok("import", rt.import_game(FileAccess.get_file_as_string("res://tests/scen/s2_full.json")))
	rt.running = false
	rt.state["wx"] = "snow"
	main.go("sect")
	await frames(4)
	var sect: Node = main._cur
	var sky: SkyLook = sect.sky_look
	var snap := JSON.stringify(rt.state)
	ok("load_snow_full", sky.snow_amt == 1.0 and DetailMat.snow == 1.0)
	ok("arch_param_snow", float(DetailMat.arch().get_shader_parameter("snow")) == 1.0 and float(DetailMat.island().get_shader_parameter("snow")) == 1.0)
	rt.state["wx"] = "clear"
	sky.weather_tick(30.0)
	ok("snow_melts_slowly", sky.snow_amt > 0.4 and sky.snow_amt < 0.6, str(sky.snow_amt))
	sky.weather_tick(60.0)
	ok("snow_gone", sky.snow_amt == 0.0 and float(DetailMat.island().get_shader_parameter("snow")) == 0.0)
	rt.state["wx"] = "rain"
	sky.weather_tick(6.0)
	ok("rain_wets", sky.wet_amt > 0.4 and sky.wet_amt < 0.6, str(sky.wet_amt))
	sky.weather_tick(20.0)
	ok("rain_full", sky.wet_amt == 1.0 and float(DetailMat.arch().get_shader_parameter("wet")) == 1.0)
	rt.state["wx"] = "storm"
	sky.weather_tick(5.0)
	ok("storm_wet", sky.wet_amt == 1.0)
	rt.state["wx"] = "clear"
	sky.weather_tick(100.0)
	ok("dry", sky.wet_amt == 0.0)
	# 昼夜：夜里灯更亮，云海亮光换月光色
	sky.update_daynight(0.5)
	sky.weather_tick(0.1)
	var day_glow: float = ArchGen.glow_material().albedo_color.r
	var day_lc: Color = sky._sea_mat.get_shader_parameter("light_col")
	sky.update_daynight(0.0)
	sky.weather_tick(0.1)
	var night_glow: float = ArchGen.glow_material().albedo_color.r
	var night_lc: Color = sky._sea_mat.get_shader_parameter("light_col")
	ok("night_glow", night_glow > day_glow * 1.2, "%f %f" % [day_glow, night_glow])
	ok("moonlight_sea", night_lc.b > night_lc.r and day_lc != night_lc)
	ok("sea_horizon", sky._sea_mat.get_shader_parameter("hor") != null and sky._sea_mat.shader.code.contains("CAMERA_POSITION_WORLD"))
	sky.update_daynight(0.45)
	sky.weather_tick(0.1)
	# 柔边云
	var sc: SectScenery = sect.scenery
	ok("soft_clouds", sc.clouds.name == "SoftClouds" and sc.clouds.multimesh.instance_count == 14 and sc.clouds.multimesh.mesh.surface_get_material(0) is ShaderMaterial)
	ok("cloud_mesh_5_puffs", SectScenery.cloud_mesh().surface_get_array_len(0) == 30)
	SectScenery.tint_clouds(SkyLook.sample(0.0))
	var night_lit: Color = SectScenery._cloud_mat.get_shader_parameter("lit")
	SectScenery.tint_clouds(SkyLook.sample(0.5))
	var day_lit: Color = SectScenery._cloud_mat.get_shader_parameter("lit")
	ok("cloud_tint_daynight", day_lit.get_luminance() > night_lit.get_luminance() + 0.2)
	var prev_day := sky.fixed_day_frac
	sky.fixed_day_frac = 0.5
	sc._process_body(0.016)
	sky.fixed_day_frac = 0.0
	sc._process_body(0.016)
	ok("night_clouds_on_first_frame", SectScenery._cloud_mat.get_shader_parameter("lit") == night_lit)
	sky.fixed_day_frac = prev_day
	# 常驻粒子不画空槽黑斑
	var vfx: SectVfx = sect.vfx
	ok("mist_shader", (vfx.mist.mesh as QuadMesh).material is ShaderMaterial and ((vfx.mist.mesh as QuadMesh).material as ShaderMaterial).shader.code.contains("discard"))
	ok("motes_shader", (vfx.motes.mesh as QuadMesh).material is ShaderMaterial)
	# 低画质：积雪仍然生效（不依赖细节贴图）
	DetailMat.set_quality("low")
	rt.state["wx"] = "snow"
	sky.weather_tick(100.0)
	ok("low_snow", float(DetailMat.island().get_shader_parameter("detail_on")) == 0.0 and float(DetailMat.island().get_shader_parameter("snow")) == 1.0)
	DetailMat.set_quality("medium")
	rt.state["wx"] = "clear"
	sky.weather_tick(100.0)
	rt.state["wx"] = "snow"
	ok("save_untouched", JSON.stringify(rt.state) == snap)
	print("V37 %d/%d" % [n - fails, n])
	if fails == 0:
		print("V37_WEATHER_ALL_PASS")
	quit(0 if fails == 0 else 1)
