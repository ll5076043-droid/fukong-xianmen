extends SceneTree
## 脚底接地对照图：同一帧站姿，左边关 IK、右边开 IK，角色一只脚踩在 0.12 高的石阶上。
func _init() -> void:
	call_deferred("run")

func run() -> void:
	var out := OS.get_environment("OUT")
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.62, 0.72, 0.82)
	env.environment.ambient_light_color = Color.WHITE
	env.environment.ambient_light_energy = 0.35
	root.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.9, 0.6, 0.0)
	sun.shadow_enabled = true
	sun.light_energy = 0.8
	root.add_child(sun)
	var stone := StandardMaterial3D.new()
	stone.albedo_texture = load("res://textures/stone_tiles.png") if ResourceLoader.exists("res://textures/stone_tiles.png") else null
	stone.albedo_color = Color(0.45, 0.43, 0.4)
	stone.uv1_triplanar = true
	var floor_mi := MeshInstance3D.new()
	var fm := BoxMesh.new()
	fm.size = Vector3(4, 0.1, 4)
	floor_mi.mesh = fm
	floor_mi.position = Vector3(0, -0.05, 0)
	floor_mi.material_override = stone
	root.add_child(floor_mi)
	var step := MeshInstance3D.new()
	var sm := BoxMesh.new()
	sm.size = Vector3(2, 0.12, 4)
	step.mesh = sm
	step.position = Vector3(1.0, 0.06, 0)
	step.material_override = stone
	root.add_child(step)
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.look_at_from_position(Vector3(0.5, 0.45, 2.0), Vector3(0.05, 0.3, 0))
	var ch := DiscipleAnim.instantiate_character(0)
	root.add_child(ch)
	ch.scale = Vector3.ONE * DiscipleAnim.CH_SCALE
	ch.rotation.y = 0.35
	var sk: Skeleton3D = ch.get_node("Armature/Skeleton3D")
	var ap := AnimationPlayer.new()
	ch.add_child(ap)
	ap.add_animation_library("", load("res://models/chars/anims.res"))
	ap.play("Idle_Loop")
	ap.speed_scale = 0.0
	# 让一只脚正好落在石阶上：脚在 +x 侧
	ch.position.x = -0.02
	var fg := FootGround.attach(sk, func(x: float, _z: float) -> float: return 0.12 if x > 0.0 else 0.0)
	for mode in ["off", "on"]:
		fg.want = mode == "on"
		for i in 40:
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("%s/step-%s.png" % [out, mode])
	quit()
