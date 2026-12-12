extends SceneTree
## v35 材质测试：godot --headless --path . --script res://tests/v35_material_test.gd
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
	var ta: Texture2D = load("res://textures/detail_a.png")
	var tb: Texture2D = load("res://textures/detail_b.png")
	ok("tex_a", ta != null and ta.get_width() == 512)
	ok("tex_b", tb != null and tb.get_width() == 512)
	ok("tex_mipmaps", ta.get_image().has_mipmaps() and tb.get_image().has_mipmaps())
	ok("license_note", FileAccess.file_exists("res://textures/CC0.md") and "CC0" in FileAccess.get_file_as_string("res://textures/CC0.md"))
	var am := ArchGen.material()
	var im := IslandGen.material()
	ok("arch_shader", am is ShaderMaterial and (am as ShaderMaterial).get_shader_parameter("mode") == 0)
	ok("island_shader", im is ShaderMaterial and (im as ShaderMaterial).shader.resource_path.ends_with("terrain.gdshader"))  # R2：浮岛改用 PBR 地形材质
	ok("shared_arch", ArchGen.material() == am)
	ok("shared_island", IslandGen.material() == im)
	ok("hall_uses_detail", ArchGen.mesh("hall", 1).surface_get_material(0) == am)
	ok("disciple_plain", DiscipleAnim.robe_mesh(0).surface_get_material(0) is StandardMaterial3D)
	ok("sword_plain", DiscipleAnim.sword_mesh().surface_get_material(0) is StandardMaterial3D)
	DetailMat.set_quality("low")
	ok("low_off", float(am.get_shader_parameter("detail_on")) == 0.0 and float(im.get_shader_parameter("detail_on")) == 0.0)
	ok("low_glow_1", ArchGen.glow_material().albedo_color.r <= 1.0)
	DetailMat.set_quality("high")
	ok("high_on", float(am.get_shader_parameter("detail_on")) == 1.0)
	ok("high_glow_boost", ArchGen.glow_material().albedo_color.r > 1.2)
	DetailMat.set_quality("medium")
	ok("medium_on", float(im.get_shader_parameter("detail_on")) == 1.0 and ArchGen.glow_material().albedo_color.r <= 1.0)
	var sh: Shader = load("res://core/detail.gdshader")
	ok("shader_loads", sh != null and sh.code.length() > 100)
	# 网格仍是最多 2 个面（一个细节材质 + 一个发光），不增加绘制
	var worst := 0
	for k in ArchGen.KINDS:
		if GlbKit.has(k):
			continue  # R2：现成模型按原材料分面，另在 r2_glb_test 限制
		for t in 3:
			worst = maxi(worst, ArchGen.mesh(k, t).get_surface_count())
	ok("surfaces_le_2", worst <= 2, str(worst))
	print("V35 %d/%d" % [n - fails, n])
	if fails == 0:
		print("V35_MATERIAL_ALL_PASS")
	quit(0 if fails == 0 else 1)
