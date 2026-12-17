extends SceneTree
## 行礼片段预览：左正面、右侧面，取 0 / 0.5 / 1.05 / 1.9 秒。OUT=<dir>
func _init() -> void:
	call_deferred("run")

func run() -> void:
	var out := OS.get_environment("OUT")
	if out.is_empty():
		out = "/tmp"
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.55, 0.6, 0.65)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.8, 0.8, 0.8)
	root.add_child(env)
	var l := DirectionalLight3D.new()
	l.rotation_degrees = Vector3(-40, 30, 0)
	root.add_child(l)
	DiscipleAnim.char_assets()
	var lib: AnimationLibrary = load("res://models/chars/anims.res")
	var cam := Camera3D.new()
	root.add_child(cam)
	var aps: Array[AnimationPlayer] = []
	for i in 2:
		var ch := DiscipleAnim.instantiate_character(i)
		root.add_child(ch)
		ch.position = Vector3(-0.5 + i, 0, 0)
		ch.rotation_degrees.y = 0.0 if i == 0 else 90.0
		var ap := AnimationPlayer.new()
		ch.add_child(ap)
		ap.add_animation_library("", lib)
		ap.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
		ap.play("Bow", 0.0)
		aps.append(ap)
	cam.position = Vector3(0, 1.0, 3.0)
	cam.look_at(Vector3(0, 0.9, 0))
	for t in [0.0, 0.5, 1.05, 1.9]:
		for ap in aps:
			ap.seek(t, true)
			ap.advance(0.0)
		for f in 3:
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("%s/bow_%d.png" % [out, int(t * 100)])
	print("BOW_SHOTS_DONE")
	quit()
