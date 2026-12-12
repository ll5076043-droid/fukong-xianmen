extends SceneTree
## v32 建筑图鉴：所有程序化建筑排成网格，单独渲染一张，用来人工检查造型
func _init() -> void:
	call_deferred("run")


func run() -> void:
	var w := Node3D.new()
	root.add_child(w)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.62, 0.74, 0.86)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.75, 0.78, 0.85)
	env.environment.ambient_light_energy = 0.6
	w.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(-50), deg_to_rad(-35), 0)
	sun.light_energy = 1.2
	sun.shadow_enabled = true
	w.add_child(sun)
	var tier := int(OS.get_environment("TIER")) if OS.get_environment("TIER") != "" else 0
	var cols := 6
	var i := 0
	for k in ArchGen.KINDS:
		var mi := MeshInstance3D.new()
		mi.mesh = ArchGen.mesh(k, tier)
		mi.position = Vector3((i % cols) * 4.6, 0, (i / cols) * 4.6)
		w.add_child(mi)
		var lb := Label3D.new()
		lb.text = k
		lb.font_size = 64
		lb.position = mi.position + Vector3(0, 0.05, 2.0)
		lb.rotation = Vector3(-PI * 0.5, 0, 0)
		w.add_child(lb)
		i += 1
	var g := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(40, 30)
	g.mesh = pm
	g.position = Vector3(11.5, -0.01, 9)
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.36, 0.52, 0.27)
	g.material_override = gm
	w.add_child(g)
	var cam := Camera3D.new()
	w.add_child(cam)
	cam.fov = 40
	cam.position = Vector3(11.5, 19, 30)
	cam.look_at(Vector3(11.5, 0, 9.5))
	for k in 10:
		await process_frame
	await RenderingServer.frame_post_draw
	var out := OS.get_environment("HOME") + "/mcp_out/v32/"
	DirAccess.make_dir_recursive_absolute(out)
	root.get_texture().get_image().save_png(out + "gallery_t%d.png" % tier)
	print("GALLERY_DONE")
	quit()
