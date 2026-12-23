extends SceneTree
## v93：把实景松树（Flora.PINE lod1）从侧面正交渲染成一张透明底贴图，供大地远景林的远处十字面片用。
## 运行：xvfb-run godot --path . --rendering-driver opengl3 --rendering-method gl_compatibility -s tools/bake_impostor.gd
const OUT := "res://models/trees/%s_impostor.png"

func _init() -> void:
	run.call_deferred()

func run() -> void:
	for v in Flora.TREE_FILES[Flora.PINE].size():
		var name: String = Flora.TREE_FILES[Flora.PINE][v]
		var mesh: ArrayMesh = Flora.real_tree(Flora.PINE, v, 1)
		var vp := SubViewport.new()
		var a := mesh.get_aabb()
		var wide := maxf(a.size.x, a.size.z) * 1.04
		var tall := a.size.y * 1.02
		vp.size = Vector2i(512, int(round(512.0 * tall / wide))) if tall > wide else Vector2i(int(round(512.0 * wide / tall)), 512)
		vp.size = Vector2i(vp.size.x * 2, vp.size.y * 2) if maxi(vp.size.x, vp.size.y) < 1024 else vp.size
		vp.transparent_bg = true
		vp.own_world_3d = true
		vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		root.add_child(vp)
		var env := WorldEnvironment.new()
		var e := Environment.new()
		e.background_mode = Environment.BG_CLEAR_COLOR
		e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		e.ambient_light_color = Color(0.62, 0.66, 0.7)
		e.ambient_light_energy = 0.9
		env.environment = e
		vp.add_child(env)
		var sun := DirectionalLight3D.new()
		sun.rotation = Vector3(deg_to_rad(-40), deg_to_rad(30), 0)
		sun.light_energy = 1.1
		vp.add_child(sun)
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		vp.add_child(mi)
		var cam := Camera3D.new()
		cam.projection = Camera3D.PROJECTION_ORTHOGONAL
		var h := tall
		cam.keep_aspect = Camera3D.KEEP_HEIGHT
		cam.size = h
		cam.position = Vector3(a.get_center().x, a.position.y + h * 0.5, 60)
		vp.add_child(cam)
		cam.current = true
		for i in 6:
			await process_frame
		await RenderingServer.frame_post_draw
		var img := vp.get_texture().get_image()
		img.convert(Image.FORMAT_RGBA8)
		# 半透明边缘的颜色向内扩，免得缩小后透出黑边
		img.fix_alpha_edges()
		img.save_png(ProjectSettings.globalize_path(OUT % name))
		print("IMPOSTOR ", name, " size=", vp.size, " w=", wide, " h=", h, " aabb=", a)
		vp.queue_free()
	quit()
