extends SceneTree
## v25 天空/昼夜/画质测试：godot --headless --path . --script res://tests/v25_sky_test.gd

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
	# 1 昼夜插值
	var noon := SkyLook.sample(0.5)
	var mid := SkyLook.sample(0.0)
	var dawn := SkyLook.sample(0.27)
	var dusk := SkyLook.sample(0.73)
	ok("noon_is_day", not noon["is_night"] and noon["night"] < 0.05)
	ok("midnight_is_night", mid["is_night"] and mid["night"] > 0.95)
	ok("noon_brighter_than_night", (noon["hor"] as Color).get_luminance() > (mid["hor"] as Color).get_luminance() + 0.4)
	ok("sun_stronger_at_noon", noon["sun_energy"] > mid["sun_energy"] * 3.0)
	ok("dawn_warm_horizon", (dawn["hor"] as Color).r > (dawn["hor"] as Color).b)
	ok("dusk_warm_horizon", (dusk["hor"] as Color).r > (dusk["hor"] as Color).b)
	ok("keyframe_exact", (SkyLook.sample(0.36)["top"] as Color).is_equal_approx(Color("5aa2e0")))
	ok("wraps_around", (SkyLook.sample(1.25)["top"] as Color).is_equal_approx(SkyLook.sample(0.25)["top"]))
	var cont := true
	var prev: Color = SkyLook.sample(0.0)["hor"]
	for i in range(1, 400):
		var c: Color = SkyLook.sample(i / 400.0)["hor"]
		if absf(c.get_luminance() - prev.get_luminance()) > 0.06:
			cont = false
		prev = c
	ok("continuous_no_jumps", cont)
	# 2 天气压暗
	ok("storm_darker", SkyLook.sample(0.5, "storm")["sun_energy"] < noon["sun_energy"] * 0.75)
	ok("clear_unchanged", (SkyLook.sample(0.5, "clear")["hor"] as Color).is_equal_approx(noon["hor"]))
	# 3 自动降档
	ok("downgrade_high", SkyLook.downgrade_target("high", 20.0) == "medium")
	ok("downgrade_medium", SkyLook.downgrade_target("medium", 20.0) == "low")
	ok("no_downgrade_low", SkyLook.downgrade_target("low", 5.0) == "")
	ok("no_downgrade_fast", SkyLook.downgrade_target("high", 45.0) == "")
	# 4 节点与画质
	var holder := Node3D.new()
	root.add_child(holder)
	var sl := SkyLook.create(holder, "sect", -26.0, 90.0)
	await process_frame
	ok("auto_quality_off_in_tests", not sl.auto_quality)
	ok("sky_background", sl.env.background_mode == Environment.BG_SKY and sl.env.sky != null)
	ok("agx_tonemap", sl.env.tonemap_mode == Environment.TONE_MAPPER_AGX)
	ok("cloud_sea_exists", sl.sea != null and sl.sea.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	var ridges := SkyLook.ridge_mesh()
	ok("cached_ridges", sl.mountains.mesh == ridges and ridges.get_surface_count() == 1)
	ok("ridge_budget", ridges.surface_get_array_index_len(0) == 2048 * 3 and sl.mountains.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	var verts: PackedVector3Array = ridges.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	for layer in 2:
		var start := layer * (SkyLook.RIDGE_STEPS + 1) * 2
		var end := start + SkyLook.RIDGE_STEPS * 2
		ok("closed_ridge_%d" % layer, verts[start] == verts[end] and verts[start + 1] == verts[end + 1])
	for q in ["low", "medium", "high"]:
		sl.apply_quality(q)
		ok("quality_%s_ridges" % q, sl.mountains.visible == (q != "low") and sl._sea_mat.get_shader_parameter("jade_sea") == sl.mountains.visible)
		ok("quality_%s_shadow" % q, sl.sun.shadow_enabled == (q != "low"))
		ok("quality_%s_glow" % q, sl.env.glow_enabled == (q != "low"))
		ok("quality_%s_msaa" % q, root.msaa_3d == [Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X][["low", "medium", "high"].find(q)])
	ok("default_quality_high", AppSettings.defaults()["quality"] == "high")
	sl.apply_quality("medium")
	sl.fixed_day_frac = 0.0
	sl.update_daynight(0.0)
	var e_night := sl.sun.light_energy
	sl.update_daynight(0.5)
	ok("sun_follows_time", sl.sun.light_energy > e_night * 2.0)
	ok("sun_above_horizon", sl.sun.global_transform.basis.z.y > 0.3)
	print("V25_SKY_SUMMARY %d / %d" % [n - fails, n])
	if fails == 0:
		print("V25_SKY_ALL_PASS")
	holder.queue_free()
	await process_frame
	quit(0 if fails == 0 else 1)
