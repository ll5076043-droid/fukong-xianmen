extends SceneTree
## R14 发丝衣摆截图台：单个角色在空场景里播指定片段，从侧面/背面按时间取若干帧拼图。
## CLIP=Walk_Loop VIEW=side|back G=0|1 N=6 OUT=<dir> MOVE=1（按走速平移并驱动衣摆惯性）
func _init() -> void:
	call_deferred("run")

func run() -> void:
	var out := OS.get_environment("OUT")
	var clip := OS.get_environment("CLIP") if OS.get_environment("CLIP") != "" else "Walk_Loop"
	var view := OS.get_environment("VIEW") if OS.get_environment("VIEW") != "" else "side"
	var g := int(OS.get_environment("G")) if OS.get_environment("G") != "" else 0
	var n := int(OS.get_environment("N")) if OS.get_environment("N") != "" else 6
	var move := OS.get_environment("MOVE") == "1"
	var w := Node3D.new()
	root.add_child(w)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.78, 0.82, 0.85)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.7, 0.72, 0.75)
	w.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 30, 0)
	w.add_child(sun)
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(40, 40)
	ground.mesh = pm
	w.add_child(ground)
	var anim := DiscipleAnim.new()
	w.add_child(anim)
	var ch := anim._make_char(0.0 if g == 0 else 0.001, 0)
	var ap: AnimationPlayer = ch.get_node("AP")
	ap.play(clip)
	var cloth: Object = (load("res://core/cloth_sway.gd") as GDScript).new() if ResourceLoader.exists("res://core/cloth_sway.gd") and OS.get_environment("NOCLOTH") != "1" else null
	var cam := Camera3D.new()
	cam.fov = 30
	w.add_child(cam)
	await process_frame
	var len := ap.current_animation_length
	var imgs: Array[Image] = []
	var speed := DiscipleAnim.WALK_SPEED if clip.begins_with("Walk") else (DiscipleAnim.JOG_SPEED if clip.begins_with("Jog") else 0.0)
	var t := 0.0
	var dt := 1.0 / 60.0
	var pos := Vector3.ZERO
	# 先走 1 秒让惯性稳定
	var total := 1.0 + len
	var next_shot := 1.0
	var shot_i := 0
	var stop := OS.get_environment("PROFILE") == "stop"
	if stop:
		total = 1.5 + 1.2
		next_shot = 1.5 + 0.05
	while t < total and shot_i < n:
		t += dt
		ap.advance(dt)
		if stop and t >= 1.5 and ap.current_animation != "Idle_Loop":
			ap.play("Idle_Loop", 0.2)
		if move and not (stop and t >= 1.5):
			pos.z += speed * dt
			ch.position = pos
		if cloth != null:
			cloth.call("step", ch, dt)
			cloth.call("feet", ch)
		if t >= next_shot:
			next_shot += (1.1 / float(n)) if stop else (len / float(n))
			shot_i += 1
			var c := pos + Vector3(0, 0.75, 0)
			cam.position = c + (Vector3(4.6, 0.1, 0) if view == "side" else Vector3(0.6, 0.2, -4.6))
			cam.look_at(c)
			for f in 2:
				await process_frame
			await RenderingServer.frame_post_draw
			var im := root.get_texture().get_image()
			imgs.append(im)
	var tw := imgs[0].get_width()
	var th := imgs[0].get_height()
	var grid := Image.create_empty(tw * imgs.size(), th, false, Image.FORMAT_RGBA8)
	for i in imgs.size():
		imgs[i].convert(Image.FORMAT_RGBA8)
		grid.blit_rect(imgs[i], Rect2i(0, 0, tw, th), Vector2i(i * tw, 0))
	DirAccess.make_dir_recursive_absolute(out)
	grid.save_png("%s/%s_%s_g%d%s%s.png" % [out, clip, view, g, "_stop" if stop else "", "_nocloth" if cloth == null else ""])
	print("SHOT_DONE")
	quit()
