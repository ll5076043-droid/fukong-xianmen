extends SceneTree
## R5 炼丹：真实存档里的炼丹房丹师按 抓药 -> 投药 -> 催火 -> 看火 轮转（时长按 ALCH_CYCLE），
## 两位丹师错开半轮、不同时做同一道工序；催火时炉口冒火星（只在近景）；远景回来接着当前工序，不从头播。
## 不写 br 状态，只推进时间、挪相机。SHOTS=<dir> 出一张炉前截图。
const DT := 1.0 / 30.0
var fails := 0

func _init() -> void:
	call_deferred("run")

func check(value: bool, label: String, detail := "") -> bool:
	if not value:
		fails += 1
	print("PASS " if value else "FAIL ", label, " ", detail)
	return value

func finish() -> void:
	if fails == 0:
		print("R13_ALCHEMY_ALL_PASS")
	AudioKit.quit_tree(self, 0 if fails == 0 else 1)

func run() -> void:
	SaveData.dir = "/tmp/fk-r13-alch-%d/" % OS.get_process_id()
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
	var cam := root.get_camera_3d()
	var alch_id := -1
	for b in rt.state["buildings"]:
		if str(b["type"]) == "alchemy":
			alch_id = int(b["id"])
	cam.global_position = Vector3(0, 10, -4)
	for i in 900:
		anim.advance(DT)
	var ws: Array = []
	for k in anim.brains:
		var br: Dictionary = anim.brains[k]
		if str(br.act) == "work" and int(br.plan.get("bid", -1)) == alch_id and anim.chars.has(k):
			ws.append(k)
	if not check(ws.size() == 2, "two alchemists at the furnace", str(ws.size())):
		finish()
		return
	var b0: Dictionary = anim.brains[ws[0]]
	var b1: Dictionary = anim.brains[ws[1]]
	var furnace: Vector3 = anim.furnace_mouth(anim._bld(alch_id))
	print("INFO mouth=", furnace, " centre=", b0.face, " w0=", b0.pos)
	cam.global_position = furnace + Vector3(0, 6, 4)
	cam.look_at(furnace)
	check(b0.has("alch_step") and b1.has("alch_step"), "alchemy cycle running from the station")
	# 轮转顺序与时长：记录 b0 每段开始时间
	var seq: Array = []
	var starts: Array = []
	var same := 0
	var frames := 0
	var sparks_fire := 0
	var sparks_other := 0
	var last := ""
	var t := 0.0
	var ap0: AnimationPlayer = anim.chars[ws[0]].get_node("AP")
	var shots := OS.get_environment("SHOTS")
	var shot_done := false
	while t < 30.0:
		var n0 := anim._sparks.size()
		anim.advance(DT)
		t += DT
		frames += 1
		var c := ap0.current_animation
		if c != last:
			seq.append(c)
			starts.append(t)
			last = c
		if int(b0.alch_step) == int(b1.alch_step):
			same += 1
		var fire := int(b0.alch_step) == DiscipleAnim.ALCH_FIRE or int(b1.alch_step) == DiscipleAnim.ALCH_FIRE
		var grew := anim._sparks.size() > n0
		if grew and fire:
			sparks_fire += 1
		if not shots.is_empty() and not shot_done and int(b0.alch_step) == DiscipleAnim.ALCH_FIRE and float(b0.alch_time) > 1.5:
			shot_done = true
			var mid: Vector3 = (b0.pos + b1.pos) * 0.5
			var side: Vector3 = (mid - furnace)
			side.y = 0
			var sn := side.normalized()
			cam.global_position = furnace + sn * 5.5 + sn.cross(Vector3.UP) * 1.2 + Vector3(0, 0.9, 0)
			cam.look_at(furnace)
			for fr in 4:
				await process_frame
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("%s/alchemy.png" % shots)
	print("INFO seq=", seq.slice(0, 9))
	var names: Array = []
	for st in DiscipleAnim.ALCH_CYCLE:
		names.append(str(st[0]))
	var order_ok := seq.size() >= 6
	var dur_ok := true
	for i in range(1, seq.size() - 1):
		var idx := names.find(str(seq[i]))
		order_ok = order_ok and idx >= 0 and str(seq[i + 1]) == names[(idx + 1) % names.size()]
		var d := float(starts[i + 1]) - float(starts[i])
		dur_ok = dur_ok and absf(d - float(DiscipleAnim.ALCH_CYCLE[idx][1])) < DT * 2.5
	check(order_ok, "pick herbs -> add to furnace -> stoke fire -> watch fire, in order")
	check(dur_ok, "each step lasts its ALCH_CYCLE time")
	check(float(same) / float(frames) < 0.25, "the two alchemists stay out of step", "%.2f" % (float(same) / float(frames)))
	check(sparks_fire > 20, "fire sparks at the furnace mouth while stoking", str(sparks_fire))
	# 远景：火星停、工序时钟照走，拉回后接着当前工序
	cam.global_position = furnace + Vector3.UP * 200.0
	anim._write()   # v76：先按新机位刷新 LOD，再开始计数（否则第一帧还是近景 LOD，随机数排到就会冒火星）
	var far_new := 0
	for i in 150:
		anim.advance(DT)
		for sp in anim._sparks:
			# v76：只认炉火色的火星（地块外扩后，别的弟子御剑的剑光可能恰好掠过炉口）
			if (sp[0] as Vector3).distance_to(furnace) < 0.5 and float(sp[2]) > float(sp[3]) - DT * 1.5 and (sp[4] as Color).b < 0.5:
				far_new += 1   # 刚生成于炉口的火星
	check(far_new == 0, "no furnace sparks while far away")
	var step_far := int(b0.alch_step)
	var time_far := float(b0.alch_time)
	cam.global_position = furnace + Vector3(0, 6, 4)
	anim.advance(DT)
	var clip_back := ap0.current_animation
	var ok_resume: bool = clip_back == names[step_far] or clip_back == names[int(b0.alch_step)]
	var clip_len := ap0.get_animation(clip_back).length
	check(ok_resume and absf(ap0.current_animation_position - fmod(float(b0.alch_time), clip_len)) < 0.06,
		"returning from far resumes the current step", "%s %.2f/%.2f" % [clip_back, ap0.current_animation_position, fmod(float(b0.alch_time), clip_len)])
	print("INFO far step=%d t=%.2f" % [step_far, time_far])
	if not shots.is_empty():
		# 采药搬运截图：等任一农夫抱药走到半路
		var got := false
		for i in 3000:
			anim.advance(DT)
			for k in anim.brains:
				var br: Dictionary = anim.brains[k]
				if br.has("carry_t") and float(br.carry_t) > 0.9 and float(br.carry_t) < 1.0 and not got:
					got = true
					var p: Vector3 = br.pos
					var fwd := Vector3(sin(float(br.yaw)), 0, cos(float(br.yaw)))
					cam.global_position = p + fwd.cross(Vector3.UP) * 3.5 + fwd * 1.5 + Vector3(0, 1.6, 0)
					cam.look_at(p + Vector3.UP * 0.7)
			if got:
				anim.advance(DT)
				for fr in 4:
					await process_frame
				await RenderingServer.frame_post_draw
				root.get_texture().get_image().save_png("%s/herb_carry.png" % shots)
				break
	finish()
