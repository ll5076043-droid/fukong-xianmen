extends SceneTree
## v99 截图：大地上的村落（不再用茅草木屋）。输出 ~/mcp_out/r30/<OUT>/
func _init() -> void:
	run.call_deferred()

func snap(path: String) -> void:
	for i in 6:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(path)

func run() -> void:
	var out := OS.get_environment("HOME") + "/mcp_out/r30/" + OS.get_environment("OUT") + "/"
	DirAccess.make_dir_recursive_absolute(out)
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.7, 0.8, 0.9)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.75, 0.75, 0.8)
	e.ambient_light_energy = 0.7
	env.environment = e
	root.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 30, 0)
	sun.light_energy = 1.3
	root.add_child(sun)
	var ml := Mainland.new()
	root.add_child(ml)
	for i in 10:
		await process_frame
	var cam := Camera3D.new()
	cam.far = 4000.0
	root.add_child(cam)
	cam.current = true
	var n := 0
	for c in ml.find_children("Village_sh_house*", "MultiMeshInstance3D", true, false):
		var mmi: MultiMeshInstance3D = c
		for k in [0, 7]:
			if k >= mmi.multimesh.instance_count or n >= 3:
				continue
			var p: Vector3 = mmi.global_transform * mmi.multimesh.get_instance_transform(k).origin
			cam.position = p + Vector3(16, 13, 16)
			cam.look_at(p, Vector3.UP)
			await snap(out + "village_%d.png" % n)
			n += 1
	print("R30_SHOTS ", n)
	quit()
