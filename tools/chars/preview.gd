extends SceneTree
## 角色预览：男女两人 × 若干动作帧，排成一行拍照。OUT=目录 CLIPS=逗号分隔
func _init() -> void:
	run.call_deferred()

func snap(out: String, name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join(name + ".png"))

func run() -> void:
	var out := OS.get_environment("OUT")
	if out == "":
		out = "/tmp/charprev/"
	out = out.simplify_path()
	DirAccess.make_dir_recursive_absolute(out)
	var w := Node3D.new()
	root.add_child(w)
	var actors: Array[Node3D] = []
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.55, 0.62, 0.70)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.75, 0.78, 0.85)
	e.ambient_light_energy = 0.48
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	e.tonemap_exposure = 0.82
	env.environment = e
	w.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, 30, 0)
	sun.light_energy = 0.92
	sun.shadow_enabled = true
	w.add_child(sun)
	var floor_mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(20, 20)
	floor_mi.mesh = pm
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color(0.45, 0.42, 0.38)
	floor_mi.material_override = fm
	w.add_child(floor_mi)
	var lib: AnimationLibrary = load("res://models/chars/anims.res")
	var clips := OS.get_environment("CLIPS").split(",", false)
	if clips.is_empty():
		clips = PackedStringArray(["Idle_Loop", "Walk_Formal_Loop", "Meditate_Loop", "Farm_Harvest", "Sword_Regular_Combo"])
	var cols := [[Color(0.48, 0.62, 0.72), Color(0.30, 0.45, 0.60), Color(0.35, 0.52, 0.40)],
		[Color(0.86, 0.87, 0.88), Color(0.30, 0.48, 0.72), Color(0.28, 0.42, 0.66)],
		[Color(0.90, 0.87, 0.80), Color(0.78, 0.60, 0.25), Color(0.66, 0.22, 0.18)]]
	var n := 0
	for ci in clips.size():
		for g in ["m", "f"]:
			var ch: Node3D = DiscipleAnim.instantiate_character(0 if g == "m" else 1)
			w.add_child(ch)
			actors.append(ch)
			ch.position = Vector3((n - clips.size() + 0.5) * 0.9, 0, 0)
			var col: Array = cols[n % 3]
			for mi in ch.find_children("Robe", "MeshInstance3D", true, false):
				(mi as GeometryInstance3D).set_instance_shader_parameter("robe_col", col[0])
				(mi as GeometryInstance3D).set_instance_shader_parameter("trim_col", col[1])
				(mi as GeometryInstance3D).set_instance_shader_parameter("sash_col", col[2])
			var shoes := ch.get_node_or_null("Armature/Skeleton3D/Shoes") as MeshInstance3D
			if shoes != null:
				shoes.visible = not DiscipleAnim._hides_shoes(clips[ci])
			var ap := AnimationPlayer.new()
			ch.add_child(ap)
			ap.add_animation_library("", lib)
			ap.play(clips[ci])
			ap.seek(0.7, true)
			ap.pause()
			n += 1
	var cam := Camera3D.new()
	w.add_child(cam)
	cam.fov = 40
	var span := n * 0.9
	cam.position = Vector3(0, 1.2, span * 1.05 + 1.0)
	cam.look_at(Vector3(0, 0.85, 0))
	for k in 5:
		await process_frame
	await snap(out, "front")
	cam.position = Vector3(span * 0.6, 1.6, span * 0.75)
	cam.look_at(Vector3(0, 0.8, 0))
	for k in 3:
		await process_frame
	await snap(out, "side")
	# 近景：第一对
	cam.position = Vector3(-span * 0.5 + 0.45, 1.35, 2.2)
	cam.look_at(Vector3(-span * 0.5 + 0.45, 1.0, 0))
	for k in 3:
		await process_frame
	await snap(out, "close")
	for i in actors.size():
		var shoes := actors[i].get_node_or_null("Armature/Skeleton3D/Shoes") as MeshInstance3D
		print("SHOES_STATE ", i, " ", shoes.visible if shoes != null else false)
	print("PREVIEW_DONE")
	quit()
