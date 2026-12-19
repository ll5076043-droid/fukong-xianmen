extends SceneTree
## v80 弟子装扮近景：OUT=a xvfb-run godot ... -s tests/r22_shots.gd → ~/mcp_out/r22/<OUT>/
func _init() -> void:
	call_deferred("run")


func run() -> void:
	DiscipleAnim.char_assets()
	var out := OS.get_environment("HOME") + "/mcp_out/r22/" + OS.get_environment("OUT") + "/"
	DirAccess.make_dir_recursive_absolute(out)
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.70, 0.78, 0.82)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.75, 0.78, 0.82)
	e.ambient_light_energy = 0.55
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.environment = e
	root.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, 30, 0)
	sun.light_energy = 1.5
	sun.shadow_enabled = true
	root.add_child(sun)
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(30, 30)
	ground.mesh = pm
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.55, 0.60, 0.50)
	ground.material_override = gm
	root.add_child(ground)
	var clips := ["Idle_Loop", "Idle_FoldArms_Loop", "Idle_Talking_Loop", "Idle_Loop"]
	var n := 10
	for i in n:
		var key := 0.13 + float(i) * 2.371
		var g := i % 2
		var ch := DiscipleAnim.instantiate_character(g)
		root.add_child(ch)
		var r: int = [0, 0, 1, 1, 2, 0, 1, 2, 0, 1][i]
		var p := CharDress.dress(ch, key, g, r)
		var row: int = i / 5
		var hk: float = p["height"]
		ch.transform = Transform3D(Basis(Vector3.UP, 0.25 * float(i % 3 - 1) + (PI if row == 1 else 0.0)).scaled(Vector3.ONE * hk), Vector3((float(i % 5) - 2.0) * 0.9, 0, float(row) * -1.6))
		var ap := AnimationPlayer.new()
		ch.add_child(ap)
		ap.add_animation_library("", DiscipleAnim._char_lib)
		ap.play(clips[i % 4])
		ap.seek(float(i) * 0.37, true)
		print("char ", i, " g=", g, " r=", r, " ", p)
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.current = true
	cam.fov = 40
	cam.global_position = Vector3(0, 1.6, 4.6)
	cam.look_at(Vector3(0, 1.0, -0.8))
	for k in 8: await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out + "front.png")
	cam.global_position = Vector3(0.4, 1.7, -5.6)
	cam.look_at(Vector3(0, 1.0, -0.8))
	for k in 4: await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out + "back.png")
	cam.global_position = Vector3(-0.9, 1.75, 1.3)
	cam.look_at(Vector3(-0.9, 1.45, 0))
	for k in 4: await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out + "heads.png")
	print("R22_SHOTS_DONE")
	quit()
