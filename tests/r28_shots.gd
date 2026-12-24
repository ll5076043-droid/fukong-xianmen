extends SceneTree
## v95 长老、掌门近景：OUT=a xvfb-run godot ... -s tests/r28_shots.gd → ~/mcp_out/r28/<OUT>/
func _init() -> void:
	call_deferred("run")


func run() -> void:
	DiscipleAnim.char_assets()
	var out := OS.get_environment("HOME") + "/mcp_out/r28/" + OS.get_environment("OUT") + "/"
	DirAccess.make_dir_recursive_absolute(out)
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.70, 0.78, 0.82)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.75, 0.78, 0.82)
	e.ambient_light_energy = 0.5
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.environment = e
	root.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, 30, 0)
	sun.light_energy = 1.1
	sun.shadow_enabled = true
	root.add_child(sun)
	var el := SectElders.new()
	root.add_child(el)
	var ml := MapLeaders.new()
	root.add_child(ml)
	var xs := -1.5
	for i in 2:
		var ch: Node3D = el.make_elder(i) if el.has_method("make_elder") else null
		if ch == null:
			break
		root.add_child(ch)
		ch.position = Vector3(xs, 0, 0)
		xs += 1.0
	for i in [0, 1, 2]:
		var ch2: Node3D = ml.build(i, [Color(0.7, 0.2, 0.2), Color(0.2, 0.4, 0.7), Color(0.3, 0.55, 0.35)][i])
		if ch2 == null:
			continue
		ch2.visible = true
		ch2.transform = Transform3D(Basis.IDENTITY, Vector3(xs, 0, 0))
		xs += 1.0
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.current = true
	cam.position = Vector3(0, 1.2, 4.2)
	cam.look_at(Vector3(0, 1.0, 0))
	for k in 30:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png(out + "elders_leaders.png")
	cam.position = Vector3(-1.5, 1.6, 1.0)
	cam.look_at(Vector3(-1.5, 1.5, 0))
	for k in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png(out + "elder_face.png")
	print("R28 SHOTS DONE")
	quit()
