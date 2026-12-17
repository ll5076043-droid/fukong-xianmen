extends SceneTree
## R5 闲置/转身：站着转身限速并原地踏步（不整人瞬转、不滑步），闲置弟子会换姿势、偶尔四顾；
## 飞剑按真人比例缩小。全部由真实宗门结算与建筑操作触发，不写 br.mode / 动画播放器。
const DT := 1.0 / 60.0
var fails := 0
var rt: GameRuntime
var sect: Node
var anim: DiscipleAnim
var camera: Camera3D
var shots_dir := OS.get_environment("SHOTS")
var shot_lines: Array = []

func snap(name: String, ch: Node3D, info: String) -> void:
	for cl in root.find_children("*", "CanvasLayer", true, false):
		(cl as CanvasLayer).visible = false
	camera.global_position = ch.global_position + Vector3(2.2, 0.9, 2.4)
	camera.look_at(ch.global_position + Vector3.UP * 0.45)
	anim._write(0.0)
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [shots_dir, name])
	shot_lines.append(name + "," + info)

func _init() -> void:
	call_deferred("run")

func check(value: bool, label: String, detail := "") -> bool:
	if not value:
		fails += 1
	print("PASS " if value else "FAIL ", label, " ", detail)
	return value

func finish() -> void:
	if not shots_dir.is_empty():
		var f := FileAccess.open(shots_dir + "/shots.csv", FileAccess.WRITE)
		f.store_line("shot,clip,cursor")
		for l in shot_lines:
			f.store_line(l)
		f.close()
	if fails == 0:
		print("R9_IDLE_ALL_PASS")
	AudioKit.quit_tree(self, 0 if fails == 0 else 1)

func worker(bid: int) -> Dictionary:
	for seed_key in anim.brains:
		var br: Dictionary = anim.brains[seed_key]
		if br.act == "work" and int(br.plan.get("bid", -1)) == bid and anim.chars.has(seed_key):
			return {"br": br, "ch": anim.chars[seed_key], "ap": anim.chars[seed_key].get_node("AP")}
	return {}

func run() -> void:
	SaveData.dir = "/tmp/fk-r9-idle-%d/" % OS.get_process_id()
	DirAccess.make_dir_recursive_absolute(SaveData.dir)
	AppSettings.load_settings()
	AppSettings._d["qchars"] = false
	var main: Node = load("res://main.gd").new()
	root.add_child(main)
	await process_frame
	rt = main.runtime
	rt.running = false
	if not check(rt.import_game(FileAccess.get_file_as_string("res://tests/scen/s2_full.json")), "import sect fixture"):
		finish()
		return
	var woods: Array = rt.state.buildings.filter(func(b): return b.type == "wood")
	rt.sim.step()
	main.go("sect")
	sect = main._cur
	anim = sect.anim
	anim.paused = true
	await process_frame
	camera = root.get_camera_3d()
	camera.global_position = Vector3(0, 10, -4)
	for i in 600:
		anim.advance(1.0 / 30.0)
	# 2) 同一伐木场原地旋转 180 度：工位变到身后，弟子走过去后原地转身对准再开工
	if check(woods.size() >= 1, "fixture wood station"):
		var wid := int(woods[0].id)
		var w := worker(wid)
		if check(not w.is_empty(), "wood worker present"):
			var b := rt.actions.find_building(wid)
			var nr := (int(b.rot) + 2) % 4
			if check(rt.actions.move_building(wid, int(b.x), int(b.z), nr), "rotate wood station in place"):
				sect.refresh_state()
				var br: Dictionary = w.br
				var saw_turn := false
				var fast := false
				var py := float(br.yaw)
				for i in 1200:
					camera.global_position = (br.pos as Vector3) + Vector3(0, 8, 6)
					anim.advance(DT)
					if br.mode == "settle":
						var r := absf(wrapf(float(br.yaw) - py, -PI, PI)) / DT
						fast = fast or r > DiscipleAnim.TURN_RATE + 0.05
						saw_turn = saw_turn or (br.get("turning", false) and (w.ap as AnimationPlayer).current_animation.begins_with("Walk_"))
					py = float(br.yaw)
					if br.mode == "arrive" and i > 5:
						break
				var face: Vector3 = br.face
				var p: Vector3 = br.pos
				var want := atan2(face.x - p.x, face.z - p.z)
				check(br.mode == "arrive" and absf(angle_difference(float(br.yaw), want)) < deg_to_rad(8.0) and (w.ap as AnimationPlayer).current_animation == "TreeChopping_Loop", "re-faced station and resumed chopping")
				check(not fast, "settle turn within TURN_RATE")
				print("INFO settle stepping seen=", saw_turn)
	# 1) 闲置换姿势 + 四顾：拆掉修炼建筑让一部分弟子真正闲下来（结算分派 idle），任何站着的弟子角速度都不超过 TURN_RATE
	for b in rt.state.buildings.duplicate():
		if str(b.type) in DiscipleAnim.CULT_TYPES and str(b.type) != "corridor":
			rt.actions.demolish(int(b.id))
	rt.sim.step()
	sect.refresh_state()
	for i in 300:
		anim.advance(1.0 / 30.0)
	var watch = null
	for k in anim.brains:
		if anim.brains[k].act == "idle" and anim.chars.has(k):
			watch = k
			break
	var steps_seen := 0
	var snapped := {}
	var idle_clips := {}
	var looked := 0
	var max_rate := 0.0
	var step_ok := true
	var slide := 0.0
	var idle_n := 0
	var prev_yaw := {}
	var prev_pos := {}
	var carried := {}
	for frame in 60 * 90:
		if watch != null:
			camera.global_position = (anim.brains[watch].pos as Vector3) + Vector3(0, 6, 5)
		anim.advance(DT)
		if watch != null and not shots_dir.is_empty():
			var wb: Dictionary = anim.brains[watch]
			var wap: AnimationPlayer = anim.chars[watch].get_node("AP")
			var tag := ""
			if wb.mode == "arrive" and wb.get("turning", false):
				tag = "turn-step"
			elif wb.mode == "arrive" and wb.has("idle_clip") and wap.current_animation == str(wb.idle_clip) and wap.current_animation_position > 0.8:
				tag = "idle-" + str(wb.idle_clip)
			if tag != "" and not snapped.has(tag):
				snapped[tag] = true
				await snap(tag, anim.chars[watch], "%s,%.2f" % [wap.current_animation, wap.current_animation_position])
		for k in anim.brains:
			var br: Dictionary = anim.brains[k]
			var y := float(br.yaw)
			var p: Vector3 = br.pos
			var carrying: bool = br.has("carry_t") or carried.has(k)   # v70 采药搬运是走动，不算原地转身
			if br.has("carry_t"):
				carried[k] = true
			else:
				carried.erase(k)
			if prev_yaw.has(k) and br.mode == "arrive" and anim.combat == null and not br.has("aim") and not carrying:
				var rate := absf(wrapf(y - float(prev_yaw[k]), -PI, PI)) / DT
				max_rate = maxf(max_rate, rate)
				slide = maxf(slide, Vector2(p.x, p.z).distance_to(Vector2(prev_pos[k].x, prev_pos[k].z)))
				if br.get("turning", false) and anim.chars.has(k) and int(br.get("lod", 0)) == 0:
					var ap: AnimationPlayer = anim.chars[k].get_node("AP")
					step_ok = step_ok and ap.current_animation.begins_with("Walk_")
					steps_seen += 1
			if br.act == "idle" and br.mode == "arrive":
				if br.has("idle_clip"):
					idle_clips[str(br.idle_clip)] = true
				if br.has("look") and br.get("turning", false):
					looked += 1
			prev_yaw[k] = y
			prev_pos[k] = p
	for k in anim.brains:
		if anim.brains[k].act == "idle":
			idle_n += 1
	check(idle_n > 0, "fixture has idle disciples", str(idle_n))
	check(idle_clips.size() >= 3, "idle disciples vary their pose", ",".join(idle_clips.keys()))
	check(looked > 0, "idle disciples sometimes look around")
	check(max_rate <= DiscipleAnim.TURN_RATE + 0.05, "standing turns are rate-limited", "%.2f rad/s" % max_rate)
	check(slide < 0.002, "standing turns do not slide", "%.4f" % slide)
	check(step_ok and steps_seen > 0, "big standing turns step in place (walk clip at near LOD)", "frames=%d" % steps_seen)
	# 3) 飞剑在真人比例角色脚下按 SWORD_CHAR_K 缩
	check(is_equal_approx(DiscipleAnim.SWORD_CHAR_K, 0.5) and anim.use_chars, "sword scaled for real-proportion characters")
	finish()
