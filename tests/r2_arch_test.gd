extends SceneTree
## R2 建筑 PBR 材质测试：godot --headless --path . --script res://tests/r2_arch_test.gd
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
	AppSettings.setv("quality", "high")
	var am: ShaderMaterial = DetailMat.arch()
	ok("arch_shader_path", am.shader.resource_path.ends_with("arch.gdshader"))
	ok("arch_shader_code", am.shader.code.contains("roof_ao") and am.shader.code.length() > 1000)
	ok("shared", ArchGen.material() == am)
	for k in ["roof_ao", "roof_n", "wood_a", "wood_n", "stone_a", "stone_n", "plaster_a", "plaster_n"]:
		var t: Variant = am.get_shader_parameter(k)
		ok("tex_" + k, t is Texture2D and (t as Texture2D).get_width() >= 1024, str(t))
	for f in ["roof_ao", "roof_nor", "wood_diff", "wood_nor", "stone_diff", "stone_nor", "plaster_diff", "plaster_nor"]:
		ok("file_" + f, ResourceLoader.exists("res://art/archtex/%s.jpg" % f))
	ok("cc0_note", FileAccess.file_exists("res://art/archtex/CC0.md") and FileAccess.get_file_as_string("res://art/archtex/CC0.md").contains("RoofingTiles006"))
	DetailMat.set_quality("low")
	ok("low_off", float(am.get_shader_parameter("detail_on")) == 0.0)
	DetailMat.set_quality("high")
	ok("high_on", float(am.get_shader_parameter("detail_on")) == 1.0 and float(am.get_shader_parameter("bump")) > 0.2)
	DetailMat.set_weather(1.0, 0.0, 0.0)
	ok("snow_param", float(am.get_shader_parameter("snow")) == 1.0)
	DetailMat.set_weather(0.0, 0.0, 0.0)
	# 建筑网格仍带顶点色（底色来源）
	var mesh: ArrayMesh = ArchGen.mesh("hall", 1)
	ok("hall_mesh", mesh != null and mesh.get_surface_count() > 0)
	if mesh != null and mesh.get_surface_count() > 0:
		var arr: Array = mesh.surface_get_arrays(0)
		ok("vertex_color", arr[Mesh.ARRAY_COLOR] != null and (arr[Mesh.ARRAY_COLOR] as PackedColorArray).size() > 0)
	print("R2_ARCH n=%d fails=%d" % [n, fails])
	if fails == 0:
		print("R2_ARCH_ALL_PASS")
	quit(0 if fails == 0 else 1)
