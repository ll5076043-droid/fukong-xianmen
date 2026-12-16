extends SceneTree
## R5 打坐过渡：打坐弟子的修炼建筑被搬走（真实建筑操作）→ 先蹲起、站直（原地不动）→ 赶路 →
## 到了新位置先屈膝下蹲、再盘腿入坐。不写 br.mode / 动画，只用宗门结算与建筑操作。SHOTS=<dir> 出关键帧。
const DT := 1.0 / 60.0
var fails := 0
var shots_dir := OS.get_environment("SHOTS")

func _init() -> void:
	call_deferred("run")

func check(value: bool, label: String, detail := "") -> bool:
	if not value:
		fails += 1
	print("PASS " if value else "FAIL ", label, " ", detail)
	return value

func finish() -> void:
	if fails == 0:
		print("R11_SIT_ALL_PASS")
	AudioKit.quit_tree(self, 0 if fails == 0 else 1)

func run() -> void:
	SaveData.dir = "/tmp/fk-r11-sit-%d/" % OS.get_process_id()
	DirAccess.make_dir_recursive_absolute(SaveData.dir)
	AppSettings.load_settings()
	AppSettings._d["qchars"] = false
	var main: Node = load("res://main.gd").new()
	root.add_child(main)
	await process_frame
	var rt: GameRuntime = main.runtime
	rt.running = false
	if not check(rt.import_game(FileAccess.get_file_as_string("res://tests/scen/s2_full.json")), "import sect fixture"):
		finish()
		return
	rt.sim.step()
	main.go("sect")
	var sect = main._cur
	var anim: DiscipleAnim = sect.anim
	anim.paused = true
	await process_frame
	var camera := root.get_camera_3d()
	for i in 900:
		anim.advance(1.0 / 30.0)
	# 打坐中的弟子（修炼/闭关，非剑场），且所在建筑能挪动
	var pick = null
	var b := {}
	for k in anim.brains:
		var br: Dictionary = anim.brains[k]
		if br.mode != "arrive" or not anim.meditates(br) or not anim.chars.has(k):
			continue
		if float(br.get("sit_t", 0.0)) < DiscipleAnim.SIT_CROUCH or str(anim.chars[k].get_meta("clip")) != "Meditate_Loop":
			continue
		var bb := rt.actions.find_building(int(br.plan.get("bid", -1)))
		if bb.is_empty():
			continue
		pick = k
		b = bb
		break
	if not check(pick != null, "a seated meditating disciple exists"):
		finish()
		return
	var br: Dictionary = anim.brains[pick]
	var ch: Node3D = anim.chars[pick]
	var ap: AnimationPlayer = ch.get_node("AP")
	var start_clip := ap.current_animation
	var moved := false
	for r in range(3, 10):
		for dir in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			if rt.actions.move_building(int(b.id), int(b.x) + int(dir.x) * r, int(b.z) + int(dir.y) * r, int(b.rot)):
				moved = true
				break
		if moved:
			break
	if not check(moved, "moved the meditation building"):
		finish()
		return
	sect.refresh_state()
	check(br.mode == "rise", "replan starts with rising, not walking off seated", str(br.mode))
	var seat: Vector3 = br.pos
	var seq: Array[String] = [start_clip]
	if ap.current_animation != start_clip:
		seq.append(ap.current_animation)
	var rise_still := true
	var walked_seated := false
	var frame := 0
	var shots := {}
	while frame < 60 * 40:
		camera.global_position = (br.pos as Vector3) + Vector3(0, 2.2, 3.2)
		camera.look_at((br.pos as Vector3) + Vector3.UP * 0.4)
		anim.advance(DT)
		await process_frame
		frame += 1
		var c := ap.current_animation
		if seq.is_empty() or seq[-1] != c:
			seq.append(c)
			if not shots_dir.is_empty() and not shots.has(c + str(seq.size() > 3)):
				shots[c + str(seq.size() > 3)] = true
				for f in 12:
					anim.advance(DT)
					await process_frame
				await RenderingServer.frame_post_draw
				root.get_texture().get_image().save_png("%s/%02d-%s.png" % [shots_dir, seq.size(), c])
		if br.mode == "rise" and (br.pos as Vector3).distance_to(seat) > 0.001:
			rise_still = false
		if (br.mode == "walk" or br.mode == "fly") and c == "Meditate_Loop":
			walked_seated = true
		if br.mode == "arrive" and c == "Meditate_Loop" and seq.size() > 4:
			break
	var s := " > ".join(seq)
	check(seq.size() >= 3 and seq[0] == "Meditate_Loop" and seq[1] == "Crouch_Idle_Loop" and seq[2] == "Idle_Loop", "stand up: meditate > crouch > stand", s)
	check(rise_still, "stays on the seat while standing up")
	check(not walked_seated, "never travels in the seated pose")
	var n := seq.size()
	check(n >= 5 and seq[n - 1] == "Meditate_Loop" and seq[n - 2] == "Crouch_Idle_Loop" and not seq[n - 3] in ["Crouch_Idle_Loop", "Meditate_Loop"], "sit down: one crouch > meditate at new seat", s)
	check(seq.count("Crouch_Idle_Loop") == 2, "exactly one crouch each way", s)
	check((br.pos as Vector3).distance_to(seat) > 1.0, "actually relocated", "%.2f" % (br.pos as Vector3).distance_to(seat))
	finish()
