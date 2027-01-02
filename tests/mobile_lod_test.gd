extends SceneTree
## 手机性能回归：固定 60 个显示帧，不依赖测试机帧率或桌面 GPU。
var fails := 0


func _init() -> void:
	run.call_deferred()


func check(ok: bool, label: String) -> void:
	if not ok:
		fails += 1
	print("PASS " if ok else "FAIL ", label)


func triangles(mesh: ArrayMesh) -> int:
	var count := 0
	for i in mesh.get_surface_count():
		var indices := mesh.surface_get_array_index_len(i)
		count += indices if indices > 0 else mesh.surface_get_array_len(i)
	return count / 3


func corridors(sect: Node, buildings: Array) -> void:
	var full := GlbKit.mesh("corridor")
	var mid := ArchGen.corridor_lod_mesh(false)
	var far := ArchGen.corridor_lod_mesh(true)
	print("corridor triangles: ", triangles(full), " / ", triangles(mid), " / ", triangles(far))
	check(triangles(mid) < triangles(full) / 10 and triangles(far) < triangles(mid), "reduced geometry")
	for mesh: Mesh in [mid, far]:
		check(mesh.get_surface_count() == 1, "single material")
		var b := mesh.get_aabb()
		check(b.size.distance_to(full.get_aabb().size) < 0.01 and absf(b.position.y) < 0.001, "same footprint and height")
	var id := 1
	for b in buildings:
		id = maxi(id, int(b["id"]) + 1)
	buildings.append({"id": id, "type": "corridor", "x": 2, "z": 2, "rot": 1, "lvl": 1})
	sect.refresh_state()
	var mi: MeshInstance3D = sect._bld_nodes[id][0]
	var xf := mi.transform
	sect.set_building_hidden(id, true)
	for pair in [[10, full], [34, full], [60, mid], [32, mid], [100, far], [81, far], [60, mid], [10, full]]:
		sect._update_corridors(mi.global_position + Vector3.BACK * pair[0])
		check(mi.mesh == pair[1], "corridor LOD at %s" % pair[0])
	check(not mi.visible and mi.transform == xf and sect.has_building(id), "visibility and transform preserved")
	buildings.pop_back()
	sect.refresh_state()
	check(not sect._corridors.has(id), "demolished corridor unregistered")


func vegetation(sect: Node) -> void:
	var props: SectProps = sect.props
	var rim: MultiMeshInstance3D = sect.get_node("LiveSect/RimFlora")
	var edge := rim.multimesh
	# 重制 M4：草丛分块成近（实拍）/ 远（细叶）两层，每层实例数相同
	var total := 0
	for c in props.grass_far:
		total += (c as MultiMeshInstance3D).multimesh.instance_count
	var near_total := 0
	for c in props.grass_near:
		near_total += (c as MultiMeshInstance3D).multimesh.instance_count
	check(total > 0 and near_total == total and props.grass.multimesh.instance_count == 0, "grass split into near/far chunks")
	var near_mesh: Mesh = (props.grass_near[0] as MultiMeshInstance3D).multimesh.mesh
	var far_mesh: Mesh = (props.grass_far[0] as MultiMeshInstance3D).multimesh.mesh
	var count := total + edge.instance_count
	var saved: String = JSON.stringify(sect.runtime.state)
	var rng_count: int = sect.runtime.sim.rng_n
	props.apply_quality("high")
	var original := triangles(near_mesh) * total + triangles(edge.mesh) * edge.instance_count
	props.apply_quality("medium")
	var reduced := triangles(far_mesh) * total + triangles(edge.mesh) * edge.instance_count
	print("grass triangles: ", original, " / ", reduced)
	check(reduced > 0 and reduced < original / 10, "balanced grass budget")
	check(near_mesh.get_surface_count() == 1 and far_mesh.get_surface_count() == 1 and edge.mesh.get_surface_count() == 1, "one surface per grass batch")
	var h := far_mesh.get_aabb().size.y
	var rim_h := edge.mesh.get_aabb().size.y
	check(h > 0.36 and h < 0.55 and rim_h > 0.25 and rim_h < 0.40, "grass stays below waist")
	check(not (props.grass_near[0] as Node3D).visible and (props.grass_far[0] as GeometryInstance3D).visibility_range_begin == 0.0, "medium uses blades only")
	props.apply_quality("low")
	var dens := true
	for c in props.grass_far:
		var mm := (c as MultiMeshInstance3D).multimesh
		dens = dens and mm.visible_instance_count == mm.instance_count / 3
	check(dens, "low grass density")
	props.apply_quality("high")
	var far0 := props.grass_far[0] as GeometryInstance3D
	var near0 := props.grass_near[0] as GeometryInstance3D
	check(near_mesh == Flora.grass_mesh("high") and near0.visible and near0.visibility_range_end == SectProps.GRASS_NEAR and far0.visibility_range_begin == SectProps.GRASS_NEAR and edge.mesh == Flora.grass_mesh("high", true), "restore scanned grass near, blades far")
	props.apply_quality("medium")
	check(far_mesh == Flora.grass_mesh("medium") and edge.mesh == Flora.grass_mesh("medium", true), "cached blades")
	check(count == total + edge.instance_count and (props.grass_far[0] as MultiMeshInstance3D).multimesh.visible_instance_count == -1, "preserve grass placement count")
	check(saved == JSON.stringify(sect.runtime.state) and rng_count == sect.runtime.sim.rng_n, "quality leaves save and RNG intact")


func samples(anim: DiscipleAnim, ap: AnimationPlayer) -> int:
	var n := 0
	for i in 60:
		var before := ap.current_animation_position
		anim._write(1.0 / 60.0)
		if not is_equal_approx(ap.current_animation_position, before):
			n += 1
	return n


func run() -> void:
	var meizu_cn := String.chr(0x9B45) + "族 20"
	for model in ["MEIZU 20", "m381q", "Meizu M381Q", meizu_cn]:
		check(AppSettings.initial_quality(model) == "medium", "balanced: " + model)
	for model in ["Meizu 20 Pro", "MEIZU 20 INFINITY", "", "Other"]:
		check(AppSettings.initial_quality(model) == "high", "unchanged: " + model)
	check(SkyLook.scale_for("medium") == 1.0 and AppSettings.defaults()["fps"] == 60, "native / 60")
	SaveData.dir = "/tmp/fk-mobile-lod/"
	DirAccess.make_dir_recursive_absolute(SaveData.dir)
	AppSettings.load_settings()
	AppSettings._d["qchars"] = false
	var main: Node = load("res://main.gd").new()
	root.add_child(main)
	await process_frame
	var rt: GameRuntime = main.runtime
	check(rt.import_game(FileAccess.get_file_as_string("res://tests/scen/s2_full.json")), "import")
	rt.running = false
	main.go("sect")
	await process_frame
	var sect: Node = main._cur
	vegetation(sect)
	corridors(sect, rt.state["buildings"])
	var anim: DiscipleAnim = sect.anim
	anim.paused = true
	var cam := root.get_camera_3d()
	var key: Variant = anim.brains.keys()[0]
	var br: Dictionary = anim.brains[key]
	var ch: Node3D = anim.chars[key]
	var ap: AnimationPlayer = ch.get_node("AP")
	# 下方只注入姿态以隔离 LOD 采样；推进移动状态机前恢复真实计划。
	var real_mode: String = br["mode"]
	var real_act: String = br["act"]
	br["mode"] = "arrive"
	br["act"] = "secl"
	var p: Vector3 = br["pos"]
	cam.global_position = p + Vector3.UP * 10.0
	anim._write()
	var near_samples := samples(anim, ap)
	cam.global_position = p + Vector3.UP * 60.0
	var mid_samples := samples(anim, ap)
	cam.global_position = p + Vector3.UP * 200.0
	var far_samples := samples(anim, ap)
	print("bone samples: ", near_samples, " / ", mid_samples, " / ", far_samples)
	check(near_samples == 60 and mid_samples == 30 and far_samples == 0, "bone update cadence")
	var proxies := 0
	for mm: MultiMeshInstance3D in anim._mm.values():
		proxies += mm.multimesh.visible_instance_count
		check(absf(mm.multimesh.mesh.get_aabb().size.y - 1.24) < 0.01, "proxy height")
	check(proxies == anim.count() and anim.chars.values().all(func(c): return not c.visible), "no duplicates at distance")
	cam.global_position = p + Vector3.UP * 84.0
	anim._write()
	check(not ch.visible, "hysteresis")
	var frozen := ap.current_animation_position
	cam.global_position = p + Vector3.UP * 10.0
	anim._write()
	check(ch.visible and is_equal_approx(ap.current_animation_position, frozen), "same clip resumes without rewind")
	cam.global_position = p + Vector3.UP * 200.0
	anim._write()
	br["mode"] = "walk"
	anim._write()
	check(not ch.visible and ap.current_animation.begins_with("Walk_"), "new clip selected while distant")
	cam.global_position = p + Vector3.UP * 7.0
	anim._write(1.0 / 60.0)
	check(ch.visible and ap.current_animation.begins_with("Walk_") and is_equal_approx(ap.speed_scale, maxf(0.25, float(br.get("walk_speed", DiscipleAnim.WALK_SPEED)) / DiscipleAnim.WALK_NATIVE)), "resume correct clip")   # v76：起步加速中的速度也算对
	var saved := JSON.stringify(rt.state)
	br["mode"] = real_mode
	br["act"] = real_act
	anim.advance(1.0 / 60.0)
	check(saved == JSON.stringify(rt.state), "save unaffected")
	if fails == 0:
		print("MOBILE_LOD_ALL_PASS")
	AudioKit.quit_tree(self, 0 if fails == 0 else 1)
