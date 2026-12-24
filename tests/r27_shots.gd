extends SceneTree
## v94 新弟子模型近景：CLIPS 各动作下男女弟子正面 / 侧面
## OUT=a xvfb-run godot ... -s tests/r27_shots.gd → ~/mcp_out/r27/<OUT>/
func _init() -> void:
	call_deferred("run")


func run() -> void:
	DiscipleAnim.char_assets()
	var out := OS.get_environment("HOME") + "/mcp_out/r27/" + OS.get_environment("OUT") + "/"
	DirAccess.make_dir_recursive_absolute(out)
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.70, 0.78, 0.82)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.75, 0.78, 0.82)
	e.ambient_light_energy = 0.6
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.environment = e
	root.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, 30, 0)
	sun.light_energy = 1.4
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
	var lib: AnimationLibrary = load("res://models/chars/anims.res")
	var chs: Array = []
	var cols := [[Color(0.92, 0.94, 0.96), Color(0.25, 0.45, 0.75)], [Color(0.95, 0.9, 0.85), Color(0.65, 0.25, 0.3)], [Color(0.85, 0.92, 0.88), Color(0.25, 0.55, 0.4)], [Color(0.9, 0.88, 0.95), Color(0.45, 0.3, 0.65)]]
	for i in 4:
		var ch := DiscipleAnim.instantiate_character(i % 2)
		root.add_child(ch)
		ch.position = Vector3(-1.8 + i * 1.2, 0, 0)
		var ap := AnimationPlayer.new()
		ch.add_child(ap)
		ap.add_animation_library("", lib)
		for mi in ch.find_children("Robe", "MeshInstance3D", true, false):
			(mi as GeometryInstance3D).set_instance_shader_parameter("robe_col", cols[i][0])
			(mi as GeometryInstance3D).set_instance_shader_parameter("trim_col", cols[i][1])
		chs.append([ch, ap])
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.current = true
	var clips := (OS.get_environment("CLIPS") if OS.has_environment("CLIPS") else "Idle_Loop,Walk_Loop,Sword_Attack,Sitting_Idle_Loop,Spell_Simple_Shoot").split(",")
	for clip in clips:
		for c in chs:
			var ap: AnimationPlayer = c[1]
			if ap.has_animation(clip):
				ap.play(clip)
				ap.seek(0.4, true)
		for view in ["front", "side"]:
			cam.position = Vector3(0, 1.1, 4.6) if view == "front" else Vector3(4.2, 1.1, 1.2)
			cam.look_at(Vector3(0, 0.95, 0))
			for k in 4:
				await process_frame
			await RenderingServer.frame_post_draw
			root.get_viewport().get_texture().get_image().save_png(out + "%s_%s.png" % [clip, view])
	# 近景头像
	cam.position = Vector3(-1.8, 1.55, 1.0)
	cam.look_at(Vector3(-1.8, 1.45, 0))
	for k in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png(out + "face_m.png")
	cam.position = Vector3(-0.6, 1.4, 0.9)
	cam.look_at(Vector3(-0.6, 1.32, 0))
	for k in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png(out + "face_f.png")
	print("R27 SHOTS DONE")
	quit()
