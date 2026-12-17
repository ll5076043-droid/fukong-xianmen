extends SceneTree
## R5 行礼/社交：真实宗门存档里让闲着的弟子自然走动 120 秒（不写 br 状态），检查：
## 两两碰面会成对出现，双方都播 Bow、行礼时面对面（误差 < 30°）、相距 < SOC_R，聊完后冷却期内不再作揖；
## 有差事的弟子不社交；长老在近旁时弟子转向长老行礼（场景里碰上才计，INFO）。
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
		print("R12_SOCIAL_ALL_PASS")
	AudioKit.quit_tree(self, 0 if fails == 0 else 1)

func run() -> void:
	SaveData.dir = "/tmp/fk-r12-social-%d/" % OS.get_process_id()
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
	# 拆掉修炼位、再拆部分产业（真实建筑操作），让一部分弟子闲下来
	for pass_i in 2:
		var ids: Array[int] = []
		for b in rt.state["buildings"]:
			var d: Dictionary = rt.sim.bdef(b)
			if (pass_i == 0 and d.has("slots")) or (pass_i == 1 and d.has("prod") and d.has("workers")):
				ids.append(int(b["id"]))
		for id in ids:
			var idle_now: int = rt.state["disciples"].filter(func(x): return str(x.get("job", "")) == "idle").size()
			if idle_now >= 6:
				break
			rt.actions.demolish(id)
			rt.sim.step()
	sect.refresh_state()
	check(DiscipleAnim.char_assets() and DiscipleAnim._char_lib.has_animation("Bow"), "baked Bow clip merged into the character library")
	var idle_n := 0
	for k in anim.brains:
		if str(anim.brains[k].act) == "idle":
			idle_n += 1
	print("INFO idle disciples ", idle_n, " of ", anim.brains.size())
	var pairs := 0
	var elder_bows := 0
	var face_err := 0.0
	var dist_max := 0.0
	var both_bow := true
	var busy_social := false
	var bow_times := {}      # key -> [start times of bows]
	var seen_pair := {}
	var t := 0.0
	var cool_ok := true
	var shots_dir := OS.get_environment("SHOTS")
	var shot_n := 0
	var cam := root.get_camera_3d()
	while t < 120.0:
		anim.advance(DT)
		t += DT
		for k in anim.brains:
			var br: Dictionary = anim.brains[k]
			if not br.has("social"):
				continue
			if str(br.act) != "idle":
				busy_social = true
			var so: Dictionary = br.social
			var clip := anim.clip_of(br)
			if clip == "Bow" and float(so.t) <= 0.0001:
				var lst: Array = bow_times.get(k, [])
				if not lst.is_empty() and t - float(lst[-1]) < DiscipleAnim.SOC_COOL:
					cool_ok = false
				lst.append(t)
				bow_times[k] = lst
				if so.get("elder", false):
					elder_bows += 1
			if clip == "Bow" and float(so.t) > 0.8 and float(so.t) < 1.2:
				var p: Vector3 = br.pos
				var f: Vector3 = so.face
				face_err = maxf(face_err, absf(rad_to_deg(angle_difference(float(br.yaw), atan2(f.x - p.x, f.z - p.z)))))
				if so.has("with"):
					var o: Dictionary = anim.brains.get(so.with, {})
					if o.is_empty() or not o.has("social"):
						both_bow = false
					else:
						dist_max = maxf(dist_max, p.distance_to(o.pos))
						var key := "%s|%s" % [str(minf(k, so.with)), str(maxf(k, so.with))]
						if not seen_pair.has(key):
							seen_pair[key] = true
							pairs += 1
						if anim.clip_of(o) != "Bow":
							both_bow = false
						if not shots_dir.is_empty() and shot_n < 2 and float(so.t) > 0.95:
							shot_n += 1
							var mid: Vector3 = (p + (o.pos as Vector3)) * 0.5
							var side := (p - (o.pos as Vector3)).cross(Vector3.UP).normalized()
							cam.global_position = mid + side * 5.0 + Vector3(0, 1.4, 0)
							cam.look_at(mid + Vector3.UP * 0.75)
							for fr in 3:
								await process_frame
							await RenderingServer.frame_post_draw
							root.get_texture().get_image().save_png("%s/bow_pair_%d.png" % [shots_dir, shot_n])
	print("INFO pairs=%d elder_bows=%d" % [pairs, elder_bows])
	check(pairs >= 1, "idle disciples meet and bow in pairs", str(pairs))
	check(both_bow, "both partners bow together")
	check(face_err < 30.0, "bowing toward the other (deg)", "%.1f" % face_err)
	check(dist_max < DiscipleAnim.SOC_R + 0.01, "pairs stand within SOC_R", "%.2f" % dist_max)
	check(cool_ok, "no one bows again inside the cooldown")
	check(not busy_social, "disciples with a job never socialize")
	# 有对话的弟子聊完会离开（social 结束、重新走动）
	var still := 0
	for k in anim.brains:
		if anim.brains[k].has("social") and float(anim.brains[k].social.t) > 15.0:
			still += 1
	check(still == 0, "no conversation runs past its length")
	finish()
