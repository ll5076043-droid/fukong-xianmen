extends SceneTree
## v74：真实树模型、灵气团外观、雨雪闪电
var fails := 0
func ok(n: String, c: bool) -> void:
	print(("PASS " if c else "FAIL ") + n)
	if not c: fails += 1

func _init() -> void:
	run.call_deferred()

func run() -> void:
	# 树：每个品种两档都能读到，高度归一，基部在地面，叶片用风摆着色器
	for k in [Flora.BLOSSOM, Flora.GREEN]:
		var files: Array = Flora.TREE_FILES[k]
		for v in files.size():
			for l in 2:
				var m := Flora.real_tree(k, v, l)
				var nm := "%s_%d" % [files[v], l]
				ok("tree_" + nm, m != null)
				if m == null:
					continue
				var a := m.get_aabb()
				ok("tree_h_" + nm, absf(a.size.y - float(Flora.TREE_H[k])) < 0.05 and absf(a.position.y) < 0.05)
				var leafy := 0
				for si in m.get_surface_count():
					if m.surface_get_material(si) is ShaderMaterial:
						leafy += 1
				ok("tree_leaf_" + nm, leafy >= 1)
	ok("tree_lod_lighter", Flora.real_tree(Flora.BLOSSOM, 0, 1).get_faces().size() < Flora.real_tree(Flora.BLOSSOM, 0, 0).get_faces().size())
	ok("tree_api", Flora.tree_mesh(Flora.GREEN, 1) == Flora.real_tree(Flora.GREEN, 1, 0))
	ok("proc_fallback", Flora.proc_tree_mesh(Flora.BLOSSOM, 0).get_surface_count() == 2)
	# 灵气团
	var o := OrbLook.make(7, true)
	ok("orb_parts", o.get_node_or_null("Core") != null and o.get_node_or_null("Halo") != null and o.get_node_or_null("Motes") != null)
	var o2 := OrbLook.make(8, false)
	ok("orb_low", o2.get_node_or_null("Motes") == null)
	o.free()
	o2.free()
	# 雨雪闪电
	var fx := SectFx.new()
	root.add_child(fx)
	await process_frame
	ok("rain_layers", fx.rain != null and fx.rain_far != null and fx.rain.particle_flag_align_y)
	ok("snow_layers", fx.snow != null and fx.snow_far != null)
	ok("wind_storm", SectFx.wind_of("storm").length() > SectFx.wind_of("rain").length())
	ok("flash_curve", SectFx.flash_curve(0.0) == 0.0 and SectFx.flash_curve(0.06) > 0.95 and SectFx.flash_curve(0.14) < 0.3 and SectFx.flash_curve(0.2) > 0.8 and SectFx.flash_curve(0.8) == 0.0)
	fx.queue_free()
	print("R17_SCENE_ALL_PASS" if fails == 0 else "R17_SCENE_FAILS %d" % fails)
	quit()
