extends SceneTree
## R3 角色测试：godot --headless --path . --script res://tests/r3_chars_test.gd
## 真人比例骨架角色（Quaternius 身体 + 自制道袍 + UAL 动作）：资源齐全、每个弟子一个角色、
## 动作按差事选、骨架真的在动、品级换袍色、高度合适、弟子离开就回收、可退回 Q 版。
var fails := 0
var n := 0


func ok(name: String, c: bool, info := "") -> void:
	n += 1
	if c:
		print("PASS ", name)
	else:
		fails += 1
		print("FAIL ", name, " ", info)


func _init() -> void:
	call_deferred("run")


func frames(k: int) -> void:
	for i in k:
		await process_frame


func run() -> void:
	ok("assets", DiscipleAnim.char_assets())
	var lib: AnimationLibrary = load("res://models/chars/anims.res")
	var need := ["Idle_Loop", "Walk_Loop", "Walk_Formal_Loop", "Meditate_Loop", "Farm_Harvest", "TreeChopping_Loop", "Fixing_Kneeling",
		"Sword_Regular_Combo", "Idle_FoldArms_Loop", "Idle_Talking_Loop", "Crouch_Idle_Loop", "Interact", "PickUp_Table", "Spell_Simple_Idle_Loop", "Sword_Attack"]
	for c in need:
		ok("clip_" + c, lib.has_animation(c))
	var all_loop := true
	for c in lib.get_animation_list():
		if c == "Bow":   # v69 烘焙的拱手礼是一次性片段
			ok("bow_one_shot", lib.get_animation(c).loop_mode == Animation.LOOP_NONE)
			continue
		if lib.get_animation(c).loop_mode != Animation.LOOP_LINEAR:
			all_loop = false
	ok("clips_loop", all_loop)
	# 片段里每条轨道都指向角色场景里真实存在的骨架
	var scn: Node3D = DiscipleAnim.instantiate_character(0, false)
	root.add_child(scn)
	var sk: Skeleton3D = scn.get_node("Armature/Skeleton3D")
	ok("skeleton_65", sk != null and sk.get_bone_count() == 65)
	# 播放器和骨架会动不代表网格已蒙皮：两个性别的六个部件都必须实际绑定。
	for gender in 2:
		var actor: Node3D = scn if gender == 0 else DiscipleAnim.instantiate_character(1, false)
		if gender == 1:
			root.add_child(actor)
		var skeleton := actor.get_node("Armature/Skeleton3D") as Skeleton3D
		for part_name in ["Eyebrows", "Eyes", "Body", "Robe", "Hair", "Shoes"]:
			var part := skeleton.get_node_or_null(part_name) as MeshInstance3D
			var bound := part != null and part.skin != null and not part.skeleton.is_empty()
			bound = bound and part.get_node_or_null(part.skeleton) == skeleton and part.get_skin_reference() != null
			ok("skin_bound_%d_%s" % [gender, part_name], bound)
		if gender == 1:
			actor.queue_free()
	var bad := 0
	var a: Animation = lib.get_animation("Walk_Loop")
	for t in a.get_track_count():
		var p := String(a.track_get_path(t))
		if not p.begins_with("Armature/Skeleton3D:") or sk.find_bone(p.get_slice(":", 1)) < 0:
			bad += 1
	ok("tracks_resolve", bad == 0, str(bad))
	for nm in ["Body", "Robe", "Hair", "Shoes"]:
		ok("part_" + nm, scn.find_child(nm, true, false) is MeshInstance3D)
	for clip in ["Meditate_Loop", "Farm_PlantSeed", "Farm_Harvest"]:
		ok("shoes_under_robe_" + clip, DiscipleAnim._hides_shoes(clip))
	for clip in ["Fixing_Kneeling", "Farm_Watering", "Walk_Loop"]:
		ok("shoes_visible_" + clip, not DiscipleAnim._hides_shoes(clip))
	# 身体只留头颈手、外加脚（布鞋），不会和袍子穿插
	var body: MeshInstance3D = scn.find_child("Body", true, false)
	var tris := 0
	for s in body.mesh.get_surface_count():
		tris += body.mesh.surface_get_array_index_len(s) / 3
	ok("body_trimmed", tris > 500 and tris < 9000, str(tris))
	var robe: MeshInstance3D = scn.find_child("Robe", true, false)
	var rb: AABB = robe.mesh.get_aabb()
	ok("robe_full_length", rb.position.y < 0.12 and rb.end.y > 1.4, str(rb))
	ok("robe_skinned", robe.skin != null and robe.mesh.surface_get_format(0) & Mesh.ARRAY_FORMAT_BONES != 0)
	# 骨架真的在动：走路 0.1s 和 0.5s 大腿朝向不同
	var ap := AnimationPlayer.new()
	scn.add_child(ap)
	ap.add_animation_library("", lib)
	ap.play("Walk_Loop")
	ap.seek(0.1, true)
	var th := sk.find_bone("thigh_l")
	var q1 := sk.get_bone_pose_rotation(th)
	ap.seek(0.5, true)
	var q2 := sk.get_bone_pose_rotation(th)
	ok("walk_moves_leg", q1.angle_to(q2) > 0.1, str(q1.angle_to(q2)))
	# 打坐：骨盆落低、膝盖向外
	ap.play("Meditate_Loop")
	ap.seek(0.2, true)
	var pel := sk.get_bone_global_pose(sk.find_bone("pelvis")).origin
	var kl := sk.get_bone_global_pose(sk.find_bone("calf_l")).origin
	ok("meditate_low", pel.y < 0.45, str(pel))
	ok("meditate_knees_out", kl.x > 0.3 and kl.y < 0.35, str(kl))
	scn.queue_free()

	SaveData.dir = "/tmp/r3-chars/"
	DirAccess.make_dir_recursive_absolute(SaveData.dir)
	var main: Node = load("res://main.gd").new()
	root.add_child(main)
	await process_frame
	var rt: GameRuntime = main.runtime
	rt.import_game(FileAccess.get_file_as_string("res://tests/scen/s2_full.json"))
	rt.running = false
	main.go("sect")
	await frames(3)
	var sect: Node = main._cur
	var anim: DiscipleAnim = sect.anim
	anim.paused = true
	ok("use_chars", anim.use_chars)
	ok("char_per_brain", anim.chars.size() == anim.brains.size() and anim.chars.size() > 0, "%d/%d" % [anim.chars.size(), anim.brains.size()])
	ok("visible_count_chars", anim.visible_count() == anim.chars.size())
	var jobs := ["work", "cult", "secl", "idle"]
	var ji := 0
	for d in rt.state["disciples"]:
		d["job"] = jobs[ji % jobs.size()]
		ji += 1
	anim.sync()
	for q in 600:
		anim.advance(1.0 / 30.0)
	var seen := {}
	var height_ok := true
	for k in anim.brains:
		var br: Dictionary = anim.brains[k]
		var clip := anim.clip_of(br)
		ok("clip_exists_" + clip, lib.has_animation(clip)) if not seen.has(clip) else null
		seen[clip] = true
		var ch: Node3D = anim.chars[k]
		var s := ch.transform.basis.get_scale().y
		if absf(s * 1.82 - 1.24) > 0.08:    # v80 起身高 ±5%
			height_ok = false
		var ap2: AnimationPlayer = ch.get_node("AP")
		if str(br["mode"]) == "arrive":
			if str(br["act"]) == "secl" and clip != "Meditate_Loop":
				ok("secl_meditates", false, clip)
			if ap2.current_animation != clip:
				ok("playing_" + clip, false, ap2.current_animation)
	ok("height_about_1_24", height_ok)
	ok("varied_clips", seen.size() >= 4, str(seen.keys()))
	ok("some_meditate", seen.has("Meditate_Loop"))
	# 走路片段
	var k0: Variant = anim.brains.keys()[0]
	var b0: Dictionary = anim.brains[k0]
	b0["mode"] = "walk"
	ok("walk_clip", anim.clip_of(b0).begins_with("Walk_"))
	b0["mode"] = "fly"
	ok("fly_clip", anim.clip_of(b0) == "Idle_FoldArms_Loop")
	b0["mode"] = "arrive"
	# 品级换袍色
	var ch0: Node3D = anim.chars[k0]
	var robe0: GeometryInstance3D = ch0.find_child("Robe", true, false)
	b0["rank"] = 3
	anim._write()
	var c3: Color = robe0.get_instance_shader_parameter("robe_col")
	b0["rank"] = 0
	anim._write()
	var c0: Color = robe0.get_instance_shader_parameter("robe_col")
	var pal := int(CharDress.pick(float(ch0.get_meta("key")), int(ch0.get_meta("g")), 2)["pal"])
	ok("rank_recolors", c3 != c0 and c3.is_equal_approx(CharDress.PALETTES[2][pal][0]))
	# 弟子离开：角色回收
	var before := anim.chars.size()
	var d_first: Dictionary = rt.state["disciples"][0]
	d_first["away"] = true
	anim.sync()
	ok("away_frees_char", anim.chars.size() == before - 1 and anim.chars.size() == anim.brains.size())
	d_first["away"] = false
	anim.sync()
	ok("back_adds_char", anim.chars.size() == before)
	# 相机可拉近到能看清人
	var cam: Orbit = root.get_viewport().get_camera_3d()
	ok("cam_min_close", cam.min_d <= 8.0, str(cam.min_d))
	print("R3: %d checks, %d fails" % [n, fails])
	if fails == 0:
		print("R3_CHARS_ALL_PASS")
	quit(0 if fails == 0 else 1)
