extends SceneTree
## 工具：逐个渲染目录里的 GLB 预览（运行时读取，不需导入）。DIR=目录 OUT=输出目录 ONLY=逗号分隔的文件名前缀（可选）
func _init() -> void:
	run.call_deferred()

func run() -> void:
	var dir := OS.get_environment("DIR")
	var out := OS.get_environment("OUT")
	var only := OS.get_environment("ONLY")
	DirAccess.make_dir_recursive_absolute(out)
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.75, 0.82, 0.9)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.7, 0.7, 0.75)
	e.ambient_light_energy = 0.6
	env.environment = e
	root.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-45, 35, 0)
	sun.light_energy = 1.4
	root.add_child(sun)
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.current = true
	for f in DirAccess.get_files_at(dir):
		if not f.ends_with(".glb"):
			continue
		if only != "" and not Array(only.split(",")).any(func(p): return f.begins_with(p)):
			continue
		var doc := GLTFDocument.new()
		var st := GLTFState.new()
		if doc.append_from_file(dir + "/" + f, st) != OK:
			print("LOADFAIL ", f)
			continue
		var n: Node3D = doc.generate_scene(st)
		root.add_child(n)
		var box := AABB()
		var first := true
		var tris := 0
		for mi in n.find_children("*", "MeshInstance3D", true, false):
			var m := mi as MeshInstance3D
			if m.mesh == null:
				continue
			var b := m.global_transform * m.mesh.get_aabb()
			box = b if first else box.merge(b)
			first = false
			for s in m.mesh.get_surface_count():
				var a := m.mesh.surface_get_arrays(s)
				var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
				tris += idx.size() / 3 if idx.size() > 0 else (a[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3
		var c := box.get_center()
		var r := box.size.length() * 0.62
		cam.global_position = c + Vector3(0.7, 0.45, 1.0).normalized() * r * 1.35
		cam.look_at(c)
		cam.far = r * 10.0
		cam.near = r * 0.01
		for i in 4:
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(out + "/" + f.get_basename() + ".png")
		print("GLB ", f, " size=", box.size, " tris=", tris)
		n.queue_free()
		await process_frame
	print("PREVIEW_DONE")
	quit()
