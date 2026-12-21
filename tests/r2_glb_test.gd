extends SceneTree
## R2 现成建筑模型测试：godot --headless --path . --script res://tests/r2_glb_test.gd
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


func run() -> void:
	for k in ["arena", "corridor"]:
		ok(k + "_has", GlbKit.has(k))
		var m: ArrayMesh = GlbKit.mesh(k)
		ok(k + "_mesh", m != null and m.get_surface_count() > 0)
		if m == null:
			continue
		var b: AABB = m.get_aabb()
		var w: float = float(GlbKit.SPECS[k]["w"])
		ok(k + "_width", absf(maxf(b.size.x, b.size.z) - w) < 0.02, str(b))
		ok(k + "_base", absf(b.position.y) < 0.02, str(b))
		ok(k + "_center", absf(b.get_center().x) < 0.05 and absf(b.get_center().z) < 0.05, str(b))
		ok(k + "_height", b.size.y > 0.4 and b.size.y < 4.0, str(b))
		ok(k + "_via_archgen", ArchGen.mesh(k, 0) == m and ArchGen.mesh(k, 2) == m)
		var textured := false
		for s in m.get_surface_count():
			var mat: Material = m.surface_get_material(s)
			if mat is BaseMaterial3D and (mat as BaseMaterial3D).albedo_texture != null:
				textured = true
		ok(k + "_textured", textured)
		ok(k + "_surfaces_le_8", m.get_surface_count() <= 8, str(m.get_surface_count()))
		ok(k + "_cached", GlbKit.mesh(k) == m)
	ok("corridor_long_x", GlbKit.mesh("corridor").get_aabb().size.x > GlbKit.mesh("corridor").get_aabb().size.z)
	ok("hall_procedural", not GlbKit.has("hall") and ArchGen.mesh("hall", 0) != null)
	var cr := FileAccess.get_file_as_string("res://models/CREDITS.txt")
	ok("credits_file", cr.contains("zhuoyi0904") and cr.contains("shineSUU") and cr.contains("CC BY 4.0"))
	var ui_src := FileAccess.get_file_as_string("res://core/game_ui.gd")
	ok("credits_in_settings", ui_src.contains("res://models/CREDITS.txt"))
	var pre := FileAccess.get_file_as_string("res://export_presets.cfg")
	ok("txt_exported", pre.contains("include_filter=\"*.txt") and pre.contains("models/geo/*.bin"))
	print("R2_GLB n=%d fails=%d" % [n, fails])
	if fails == 0:
		print("R2_GLB_ALL_PASS")
	quit(0 if fails == 0 else 1)
